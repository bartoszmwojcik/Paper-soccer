{-# LANGUAGE OverloadedStrings #-}

-- | Tournaments of people with an account and bots (E64-E66, spec
-- @.ai/specs/2026-12-30-tournament.md@): every contestant plays every other
-- once within a period (R23), a won match gives 1 point (R25), a match not
-- decided by the end scores zero for both (R24).
--
-- The rules, the table, the JSON and the saved format are pure functions
-- over 'League'. The file store at the end ('Leagues') keeps one file per
-- tournament under @DATA_DIR/tournaments@. The HTTP layer, the games and the
-- background worker are in "PaperSoccer.Server".
module PaperSoccer.League
  ( -- * The record
    League (..)
  , Settings (..)
  , Who (..)
  , Phase (..)
  , Match (..)
  , LiveKind (..)
  , LiveGame (..)
  , Account
    -- * Limits (T1)
  , minHours
  , maxHours
  , maxBots
  , maxContestants
  , maxActiveCreated
    -- * Creating and signing up (E64)
  , NewLeague (..)
  , parseNewLeague
  , validTitle
  , newLeague
  , signUp
  , startLeague
  , isActive
  , createdBy
  , personNo
  , involves
    -- * Playing (E65)
  , playable
  , gameIndex
  , starterOf
  , opponentOf
  , isBotMatch
  , beginGame
  , endGame
  , cutGame
  , setWaiting
  , setLiveGame
  , settle
  , forgetUser
    -- * The table (R25)
  , Row (..)
  , standings
  , matchScore
    -- * JSON
  , leagueJson
  , summaryJson
  , phaseText
    -- * The saved document
  , leagueFormat
  , encodeLeague
  , decodeLeague
    -- * The store of files
  , Leagues
  , memoryLeagues
  , openLeagues
  , leagueCells
  , lookupLeague
  , insertLeague
  , insertLeagueIf
  , saveLeague
  , dropLeague
  ) where

import Control.Concurrent.MVar (MVar, modifyMVar, modifyMVar_, newMVar, readMVar)
import Control.Exception (IOException, try)
import Control.Monad (forM)
import Data.Aeson (Value (..), eitherDecode, encode, object, (.:), (.=))
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Aeson.Types (Parser, parseEither, withObject)
import Data.ByteString.Lazy qualified as BL
import Data.Char (isAlphaNum)
import Data.List (sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes, isJust, isNothing)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time (UTCTime, addUTCTime)
import PaperSoccer.Api (ApiError (..), parseSizeField)
import PaperSoccer.Board (Size, parseSize, sizeLength, sizeName, sizeWidth)
import PaperSoccer.History (formatTimeMs, parseTimeMs, truncateMs)
import PaperSoccer.Pvp (validNickname)
import PaperSoccer.Series (seriesWinner, startsGame)
import System.Directory (createDirectoryIfMissing, listDirectory, removeFile, renameFile)
import System.FilePath (takeExtension, (</>))
import System.IO (IOMode (WriteMode), hFlush, hPutStrLn, stderr, withBinaryFile)
import System.Random.SplitMix (mkSMGen, nextWord64)

-- The record ---------------------------------------------------------------------------

-- | An account as a tournament knows it: the username and the account's
-- creation time, so a later account with a freed username is someone else
-- (T13).
type Account = (Text, UTCTime)

data Settings = Settings
  { sSize :: Size
  , sBestOf :: Int
  -- ^ 1, 3 or 5 (R14)
  , sHours :: Int
  -- ^ the period from the start ('minHours' .. 'maxHours')
  }
  deriving (Eq, Show)

-- | A contestant. A deleted account is a 'Person' with all three fields
-- 'Nothing' (T13).
data Who
  = Person
      { wUser :: Maybe Text
      , wSince :: Maybe UTCTime
      , wName :: Maybe Text
      }
  | BotC Text
  -- ^ a public level id
  deriving (Eq, Show)

data Phase
  = Open
  | Running UTCTime UTCTime
  -- ^ start and end
  | Ended UTCTime UTCTime UTCTime
  -- ^ start, end and when it ended
  | Cancelled UTCTime
  -- ^ its creator deleted their account before the start (T13)
  deriving (Eq, Show)

data LiveKind = LGame | LPvp | LMatch
  deriving (Eq, Show)

-- | The game on in a match; live only, never saved (T12).
data LiveGame = LiveGame
  { lgKind :: LiveKind
  , lgGame :: Text
  , lgBy :: Maybe Int
  -- ^ the person who opened it (the human of a game, the host of a pvp game)
  , lgWaiting :: Bool
  -- ^ a pvp game waiting for its guest
  }
  deriving (Eq, Show)

data Match = Match
  { maA :: Int
  , maB :: Int
  , maAFirst :: Bool
  -- ^ whether @a@ starts game 0 (R15)
  , maSeed :: Int
  -- ^ the seed of a bot-against-bot match's openings (R16)
  , maWins :: [Int]
  -- ^ the winner of each finished game, oldest first
  , maResult :: Maybe (Maybe Int)
  -- ^ 'Nothing' until decided, then the winner or 'Nothing' (zero, R24)
  , maLive :: Maybe LiveGame
  }
  deriving (Eq, Show)

data League = League
  { leId :: Text
  , leTitle :: Text
  , leCreatedAt :: UTCTime
  , leCreator :: Maybe Account
  -- ^ 'Nothing' once the creator deleted their account (T13)
  , leSettings :: Settings
  , leContestants :: [Who]
  -- ^ the contestant number is the index
  , lePhase :: Phase
  , leMatches :: [Match]
  }
  deriving (Eq, Show)

-- Limits (T1) ---------------------------------------------------------------------------

minHours, maxHours, maxBots, maxContestants, maxActiveCreated :: Int
minHours = 1
maxHours = 720
maxBots = 8
maxContestants = 16
maxActiveCreated = 5

-- Creating and signing up --------------------------------------------------------------

data NewLeague = NewLeague
  { nlTitle :: Text
  , nlSettings :: Settings
  , nlBots :: [Text]
  , nlPlay :: Maybe Text
  -- ^ the creator's name when they play (T3)
  }
  deriving (Eq, Show)

-- | A title (NewTournament): trimmed, at most 40 characters by the nickname
-- characters (P6), no two spaces in a row; empty is no title.
validTitle :: Text -> Maybe Text
validTitle raw
  | T.length t <= 40 && T.all allowed t && not ("  " `T.isInfixOf` t) = Just t
  | otherwise = Nothing
  where
    t = T.strip raw
    allowed c = isAlphaNum c || c `elem` (" -_.'" :: String)

-- | The NewTournament body (@docs/api.md@ › Tournaments); @level@ says
-- whether an id is a public level.
parseNewLeague :: (Text -> Bool) -> Maybe Value -> Either ApiError NewLeague
parseNewLeague level (Just v@(Object o)) = do
  title <- case KeyMap.lookup "title" o of
    Nothing -> Right ""
    Just Null -> Right ""
    Just (String t) | Just t' <- validTitle t -> Right t'
    _ -> bad "title" "a title is at most 40 letters, digits, spaces (not two in a row), - _ . or '"
  size <- either (const (bad "size" "use 10x8 or 8x8 (R05)")) Right (parseSizeField v)
  bestOf <- case KeyMap.lookup "bestOf" o of
    Nothing -> Right 1
    Just (Number n) | Just b <- toBoundedInteger n, b `elem` [1, 3, 5] -> Right b
    _ -> bad "bestOf" "bestOf is 1, 3 or 5 (R14)"
  hours <- case KeyMap.lookup "hours" o of
    Just (Number n) | Just h <- toBoundedInteger n, h >= minHours, h <= maxHours -> Right h
    _ -> bad "hours" "hours is a whole number from 1 to 720"
  bots <- case KeyMap.lookup "bots" o of
    Nothing -> Right []
    Just Null -> Right []
    Just (Array xs)
      | length xs <= maxBots
      , Just ids <- mapM botId (foldr (:) [] xs) ->
          Right ids
    _ -> bad "bots" "bots is a list of at most 8 public level ids"
  play <- case KeyMap.lookup "play" o of
    Nothing -> Right False
    Just (Bool b) -> Right b
    _ -> bad "play" "play is true or false"
  name <-
    if play
      then case KeyMap.lookup "name" o of
        Just (String t) | Just n <- validNickname t -> Right (Just n)
        _ -> Left BadNickname
      else Right Nothing
  if length bots + (if play then 1 else 0) > maxContestants
    then bad "bots" "a tournament has at most 16 contestants"
    else Right (NewLeague title (Settings size bestOf hours) bots name)
  where
    botId (String t) | level t = Just t
    botId _ = Nothing
    bad r m = Left (BadField r m)
parseNewLeague _ Nothing = Left (BadField "hours" "hours is a whole number from 1 to 720")
parseNewLeague _ (Just _) = Left (BadRequest "the body must be a JSON object")

-- | A new tournament, open for sign-up: the creator first when they play,
-- then the bots.
newLeague :: Text -> UTCTime -> Account -> NewLeague -> League
newLeague lid now creator nl =
  League
    { leId = lid
    , leTitle = nlTitle nl
    , leCreatedAt = truncateMs now
    , leCreator = Just creator
    , leSettings = nlSettings nl
    , leContestants = [person creator n | Just n <- [nlPlay nl]] <> map BotC (nlBots nl)
    , lePhase = Open
    , leMatches = []
    }

person :: Account -> Text -> Who
person (u, since) n = Person (Just u) (Just since) (Just n)

-- | Whether an account is this contestant.
isAccount :: Account -> Who -> Bool
isAccount (u, since) w = case w of
  Person (Just u') (Just s') _ -> u' == u && s' == since
  _ -> False

-- | Signs an account up (R26) under a name; a repeat changes nothing. The
-- people stay before the bots.
signUp :: Account -> Text -> League -> Either ApiError League
signUp acc name l
  | isJust (personNo acc l) = Right l
  | lePhase l /= Open = Left SignUpClosed
  | length (leContestants l) >= maxContestants = Left TournamentFull
  | otherwise =
      let (people, bots) = span isPerson (leContestants l)
       in Right l {leContestants = people <> [person acc name] <> bots}
  where
    isPerson Person {} = True
    isPerson _ = False

-- | Starts it (E64-S04): only the creator, while open, with at least 2
-- contestants. Every pair gets one match (R23); who starts game 0 of each is
-- drawn from @seed@ (R15).
startLeague :: UTCTime -> Int -> Account -> League -> Either ApiError League
startLeague now seed acc l
  | leCreator l /= Just acc = Left NotCreator
  | lePhase l /= Open = Left SignUpClosed
  | n < 2 = Left TooFewContestants
  | otherwise =
      Right
        l
          { lePhase = Running t (addUTCTime (fromIntegral (sHours (leSettings l) * 3600)) t)
          , leMatches = zipWith mk pairs (draws (mkSMGen (fromIntegral seed)))
          }
  where
    t = truncateMs now
    n = length (leContestants l)
    pairs = [(a, b) | a <- [0 .. n - 1], b <- [a + 1 .. n - 1]]
    draws g = let (w, g') = nextWord64 g in w : draws g'
    mk (a, b) w = Match a b (even (w `div` 2)) (fromIntegral (w `div` 4096)) [] Nothing Nothing

-- | Open or running.
isActive :: League -> Bool
isActive l = case lePhase l of
  Open -> True
  Running _ _ -> True
  _ -> False

createdBy :: Account -> League -> Bool
createdBy acc l = leCreator l == Just acc

-- | The contestant number of an account, if it signed up.
personNo :: Account -> League -> Maybe Int
personNo acc l = lookup True [(isAccount acc w, i) | (i, w) <- zip [0 ..] (leContestants l)]

-- | Whether the account created the tournament or plays in it.
involves :: Account -> League -> Bool
involves acc l = createdBy acc l || isJust (personNo acc l)

-- Playing ------------------------------------------------------------------------------

-- | The match an account may play now: running, before the end, undecided,
-- and the account one of its two contestants.
playable :: UTCTime -> Account -> Int -> League -> Either ApiError (Int, Match)
playable now acc k l = case (lookupMatch k l, personNo acc l) of
  (Nothing, _) -> Left (NotFound "no such match")
  (Just m, me)
    | maybe True (\p -> p /= maA m && p /= maB m) me -> Left NotYourMatch
    | not (running now l) -> Left MatchClosed
    | isJust (maResult m) -> Left MatchClosed
    | Just p <- me -> Right (p, m)
    | otherwise -> Left NotYourMatch

lookupMatch :: Int -> League -> Maybe Match
lookupMatch k l
  | k >= 0 && k < length (leMatches l) = Just (leMatches l !! k)
  | otherwise = Nothing

-- | Running and before its end: new games may start.
running :: UTCTime -> League -> Bool
running now l = case lePhase l of
  Running _ end -> now < end
  _ -> False

-- | The index of the match's next game.
gameIndex :: Match -> Int
gameIndex = length . maWins

-- | Who starts the match's next game (R15).
starterOf :: Match -> Int
starterOf m = if startsGame (maAFirst m) (gameIndex m) then maA m else maB m

opponentOf :: Match -> Int -> Int
opponentOf m p = if p == maA m then maB m else maA m

isBotMatch :: League -> Match -> Bool
isBotMatch l m = isBot (maA m) && isBot (maB m)
  where
    isBot i = case leContestants l !! i of
      BotC _ -> True
      _ -> False

onMatch :: Int -> (Match -> Match) -> League -> League
onMatch k f l = l {leMatches = [if i == k then f m else m | (i, m) <- zip [0 ..] (leMatches l)]}

beginGame :: Int -> LiveGame -> League -> League
beginGame k g = onMatch k (\m -> m {maLive = Just g})

-- | A game of the match finished, won by contestant @w@: it counts once,
-- and a decided series decides the match (R14).
endGame :: Int -> Int -> League -> League
endGame k w l = onMatch k f l
  where
    bestOf = sBestOf (leSettings l)
    f m
      | isJust (maResult m) = m {maLive = Nothing}
      | otherwise =
          let wins = maWins m <> [w]
              decided = seriesWinner bestOf [Just (if x == maA m then 0 else 1) | x <- wins]
           in m {maWins = wins, maLive = Nothing, maResult = fmap (\i -> Just (if i == 0 then maA m else maB m)) decided}

-- | The game of the match was cut (a restart, an expired invite): the match
-- is as before it, to be played again (T7, T12).
cutGame :: Int -> League -> League
cutGame k = onMatch k (\m -> m {maLive = Nothing})

-- | The id of the match's game on, once created (the bot worker reserves
-- the match first).
setLiveGame :: Int -> Text -> League -> League
setLiveGame k gid = onMatch k (\m -> m {maLive = fmap (\g -> g {lgGame = gid}) (maLive m)})

setWaiting :: Int -> Bool -> League -> League
setWaiting k w = onMatch k (\m -> m {maLive = fmap (\g -> g {lgWaiting = w}) (maLive m)})

-- | Decides what time and deletions have closed (T10, T11, T13): a match of
-- a running tournament past its end, or of a deleted contestant, with no
-- game on and no result, goes to the contestant ahead in games, or zero for
-- both when level. Once past the end every match has a result, the
-- tournament has ended.
settle :: UTCTime -> League -> League
settle now l = case lePhase l of
  Running start end ->
    let over = now >= end
        ms = map (decide over) (leMatches l)
        done = over && all (isJust . maResult) ms
     in l {leMatches = ms, lePhase = if done then Ended start end (max end (truncateMs now)) else lePhase l}
  _ -> l
  where
    deleted i = case leContestants l !! i of
      Person Nothing _ _ -> True
      _ -> False
    -- a pvp invite still waiting at the end was never started (R24)
    decide over m
      | over, Just g <- maLive m, lgWaiting g = decide over m {maLive = Nothing}
      | isJust (maResult m) || isJust (maLive m) = m
      | over || deleted (maA m) || deleted (maB m) =
          let (x, y) = matchScore m
           in m {maResult = Just (if x > y then Just (maA m) else if y > x then Just (maB m) else Nothing)}
      | otherwise = m

-- | Deleting an account (T13): before the start its sign-up goes, and a
-- creator's deletion cancels the tournament; after the start the contestant
-- stays as a deleted account and their open matches are decided ('settle').
forgetUser :: UTCTime -> Text -> League -> League
forgetUser now u l0 = settle now l2
  where
    mine (Just (u', _)) = u' == u
    mine Nothing = False
    l1 =
      if mine (leCreator l0)
        then l0 {leCreator = Nothing, lePhase = if lePhase l0 == Open then Cancelled (truncateMs now) else lePhase l0}
        else l0
    isU w = case w of
      Person (Just u') _ _ -> u' == u
      _ -> False
    l2 = case lePhase l1 of
      Open -> l1 {leContestants = filter (not . isU) (leContestants l1)}
      Cancelled _ | lePhase l0 == Open -> l1 {leContestants = filter (not . isU) (leContestants l1)}
      _ -> l1 {leContestants = map (\w -> if isU w then Person Nothing Nothing Nothing else w) (leContestants l1)}

-- The table ----------------------------------------------------------------------------

data Row = Row
  { rNo :: Int
  , rPlace :: Int
  , rPoints :: Int
  , rPlayed :: Int
  , rLeft :: Int
  }
  deriving (Eq, Show)

-- | Games won by @a@ and by @b@.
matchScore :: Match -> (Int, Int)
matchScore m = (length (filter (== maA m) (maWins m)), length (filter (== maB m) (maWins m)))

-- | The table (R25): 1 point a won match; equal points share a place
-- (1 + the number with more points); by place, then number. Empty while
-- open.
standings :: League -> [Row]
standings l
  | null (leMatches l) = []
  | otherwise = sortOn (\r -> (rPlace r, rNo r)) [row i | i <- [0 .. length (leContestants l) - 1]]
  where
    ms = leMatches l
    points i = length [() | m <- ms, maResult m == Just (Just i)]
    allPoints = map points [0 .. length (leContestants l) - 1]
    row i =
      let mine = [m | m <- ms, maA m == i || maB m == i]
          p = points i
       in Row i (1 + length (filter (> p) allPoints)) p (length (filter (isJust . maResult) mine)) (length (filter (isNothing . maResult) mine))

-- JSON ---------------------------------------------------------------------------------

phaseText :: Phase -> Text
phaseText p = case p of
  Open -> "open"
  Running _ _ -> "running"
  Ended {} -> "ended"
  Cancelled _ -> "cancelled"

times :: Phase -> (Maybe UTCTime, Maybe UTCTime, Maybe UTCTime)
times p = case p of
  Open -> (Nothing, Nothing, Nothing)
  Running s e -> (Just s, Just e, Nothing)
  Ended s e at -> (Just s, Just e, Just at)
  Cancelled at -> (Nothing, Nothing, Just at)

timeJson :: Maybe UTCTime -> Value
timeJson = maybe Null (String . formatTimeMs)

sizeJson :: Size -> Value
sizeJson s = object ["id" .= sizeName s, "length" .= sizeLength s, "width" .= sizeWidth s]

kindText :: LiveKind -> Text
kindText k = case k of
  LGame -> "game"
  LPvp -> "pvp"
  LMatch -> "match"

youJson :: Maybe Account -> League -> Value
youJson viewer l = case viewer of
  Just acc | involves acc l -> object ["creator" .= createdBy acc l, "no" .= personNo acc l]
  _ -> Null

-- | The Tournament object (@docs/api.md@) at @now@, as seen by the
-- session's account (if any). No username, game id or seat token in it
-- (T14).
leagueJson :: UTCTime -> Maybe Account -> League -> Value
leagueJson now viewer l =
  object
    [ "id" .= leId l
    , "title" .= leTitle l
    , "state" .= phaseText (lePhase l)
    , "now" .= formatTimeMs now
    , "createdAt" .= formatTimeMs (leCreatedAt l)
    , "startedAt" .= timeJson s
    , "endsAt" .= timeJson e
    , "endedAt" .= timeJson at
    , "hours" .= sHours st
    , "size" .= sizeJson (sSize st)
    , "bestOf" .= sBestOf st
    , "contestants" .= zipWith contestant [0 :: Int ..] (leContestants l)
    , "table" .= map rowJson (standings l)
    , "matches" .= zipWith matchJson [0 :: Int ..] (leMatches l)
    , "you" .= youJson viewer l
    ]
  where
    st = leSettings l
    (s, e, at) = times (lePhase l)
    contestant i w = case w of
      Person u _ n -> object ["no" .= i, "kind" .= ("person" :: Text), "name" .= n, "level" .= Null, "deleted" .= isNothing u]
      BotC lv -> object ["no" .= i, "kind" .= ("bot" :: Text), "name" .= Null, "level" .= lv, "deleted" .= False]
    rowJson r = object ["no" .= rNo r, "place" .= rPlace r, "points" .= rPoints r, "played" .= rPlayed r, "left" .= rLeft r]
    matchJson i m =
      let (x, y) = matchScore m
       in object
            [ "no" .= i
            , "a" .= maA m
            , "b" .= maB m
            , "wins" .= maWins m
            , "score" .= [x, y]
            , "result" .= fmap (\w -> object ["winner" .= w]) (maResult m)
            , "live" .= fmap (\g -> object ["kind" .= kindText (lgKind g), "by" .= lgBy g, "waiting" .= lgWaiting g]) (maLive m)
            ]

-- | A TournamentSummary for the account's own list.
summaryJson :: Account -> League -> Value
summaryJson acc l =
  object
    [ "id" .= leId l
    , "title" .= leTitle l
    , "state" .= phaseText (lePhase l)
    , "createdAt" .= formatTimeMs (leCreatedAt l)
    , "startedAt" .= timeJson s
    , "endsAt" .= timeJson e
    , "endedAt" .= timeJson at
    , "contestants" .= length (leContestants l)
    , "you" .= youJson (Just acc) l
    , "place" .= fmap rPlace own
    , "points" .= fmap rPoints own
    , "waiting" .= waitingFor acc l
    ]
  where
    (s, e, at) = times (lePhase l)
    own = personNo acc l >>= \p -> lookup p [(rNo r, r) | r <- standings l]

-- | The contestant names of the opponents who opened a match with the
-- account's own contestant and wait for it to join (#442), in match order:
-- a running tournament's undecided matches only, and names only, never a
-- username or a game id (T14). A deleted account's name is not given.
waitingFor :: Account -> League -> [Text]
waitingFor acc l = case (lePhase l, personNo acc l) of
  (Running _ _, Just me) ->
    [ n
    | m <- leMatches l
    , isNothing (maResult m)
    , me == maA m || me == maB m
    , Just g <- [maLive m]
    , lgKind g == LPvp
    , lgWaiting g
    , Just by <- [lgBy g]
    , by /= me
    , Person _ _ (Just n) <- [leContestants l !! by]
    ]
  _ -> []

-- The saved document -------------------------------------------------------------------

leagueFormat :: Int
leagueFormat = 1

-- | The saved document (format 1): everything but the live games (T12).
encodeLeague :: League -> Value
encodeLeague l =
  object
    [ "format" .= leagueFormat
    , "id" .= leId l
    , "title" .= leTitle l
    , "createdAt" .= formatTimeMs (leCreatedAt l)
    , "creator" .= fmap (\(u, since) -> object ["username" .= u, "since" .= formatTimeMs since]) (leCreator l)
    , "size" .= sizeName (sSize st)
    , "bestOf" .= sBestOf st
    , "hours" .= sHours st
    , "contestants" .= map who (leContestants l)
    , "state" .= phaseText (lePhase l)
    , "startedAt" .= timeJson s
    , "endsAt" .= timeJson e
    , "endedAt" .= timeJson at
    , "matches" .= map match (leMatches l)
    ]
  where
    st = leSettings l
    (s, e, at) = times (lePhase l)
    who w = case w of
      Person u since n -> object ["kind" .= ("person" :: Text), "username" .= u, "since" .= timeJson since, "name" .= n]
      BotC lv -> object ["kind" .= ("bot" :: Text), "level" .= lv]
    match m =
      object
        [ "a" .= maA m
        , "b" .= maB m
        , "aFirst" .= maAFirst m
        , "seed" .= maSeed m
        , "wins" .= maWins m
        , "decided" .= isJust (maResult m)
        , "winner" .= (maResult m >>= id)
        ]

decodeLeague :: Value -> Either String League
decodeLeague = parseEither $ withObject "tournament" $ \o -> do
  fmt <- o .: "format"
  if fmt /= leagueFormat then fail ("unknown format " <> show (fmt :: Int)) else pure ()
  lid <- o .: "id"
  title <- o .: "title"
  created <- o .: "createdAt" >>= time
  creator <- o .: "creator" >>= traverse (withObject "creator" (\c -> (,) <$> c .: "username" <*> (c .: "since" >>= time)))
  size <- o .: "size" >>= \t -> maybe (fail "bad size") pure (parseSize (T.unpack t))
  st <- Settings size <$> o .: "bestOf" <*> o .: "hours"
  cs <- o .: "contestants" >>= mapM who
  state <- o .: "state"
  s <- o .: "startedAt" >>= optTime
  e <- o .: "endsAt" >>= optTime
  at <- o .: "endedAt" >>= optTime
  phase <- case (state :: Text, s, e, at) of
    ("open", _, _, _) -> pure Open
    ("running", Just s', Just e', _) -> pure (Running s' e')
    ("ended", Just s', Just e', Just at') -> pure (Ended s' e' at')
    ("cancelled", _, _, Just at') -> pure (Cancelled at')
    _ -> fail "bad state"
  ms <- o .: "matches" >>= mapM match
  pure (League lid title created creator st cs phase ms)
  where
    time :: Text -> Parser UTCTime
    time t = maybe (fail ("bad time " <> T.unpack t)) pure (parseTimeMs t)
    optTime :: Maybe Text -> Parser (Maybe UTCTime)
    optTime = traverse time
    who = withObject "contestant" $ \c -> do
      k <- c .: "kind"
      case k :: Text of
        "person" -> Person <$> c .: "username" <*> (c .: "since" >>= optTime) <*> c .: "name"
        "bot" -> BotC <$> c .: "level"
        _ -> fail "bad contestant"
    match = withObject "match" $ \m -> do
      decided <- m .: "decided"
      w <- m .: "winner"
      Match
        <$> m .: "a"
        <*> m .: "b"
        <*> m .: "aFirst"
        <*> m .: "seed"
        <*> m .: "wins"
        <*> pure (if decided then Just w else Nothing)
        <*> pure Nothing

-- The store of files -------------------------------------------------------------------

-- | The tournaments, each under its own lock; with a data directory each
-- change is written to @DIR/tournaments/{id}.json@.
data Leagues = Leagues
  { lsDir :: Maybe FilePath
  , lsVar :: MVar (Map Text (MVar League))
  }

memoryLeagues :: IO Leagues
memoryLeagues = Leagues Nothing <$> newMVar Map.empty

leaguesDir :: FilePath -> FilePath
leaguesDir dir = dir </> "tournaments"

-- | The store over a data directory (created when missing), every saved
-- tournament loaded with no game on (T12); a file that does not parse is
-- logged and left. Without a directory it is in memory.
openLeagues :: Maybe FilePath -> IO Leagues
openLeagues Nothing = memoryLeagues
openLeagues (Just dir) = do
  createDirectoryIfMissing True (leaguesDir dir)
  names <- listDirectory (leaguesDir dir)
  loaded <- fmap catMaybes . forM names $ \n -> do
    let path = leaguesDir dir </> n
    if takeExtension n /= ".json"
      then pure Nothing
      else do
        r <- try (BL.readFile path >>= \bs -> BL.length bs `seq` pure bs)
        case r of
          Left (err :: IOException) -> Nothing <$ logLine ("tournaments: skipping " <> path <> ": " <> show err)
          Right bs -> case eitherDecode bs >>= decodeLeague of
            Left err -> Nothing <$ logLine ("tournaments: skipping " <> path <> ": " <> err)
            Right l -> pure (Just l)
  cells <- mapM (\l -> (,) (leId l) <$> newMVar l) loaded
  Leagues (Just dir) <$> newMVar (Map.fromList cells)

logLine :: String -> IO ()
logLine = hPutStrLn stderr

leagueCells :: Leagues -> IO [MVar League]
leagueCells ls = Map.elems <$> readMVar (lsVar ls)

lookupLeague :: Leagues -> Text -> IO (Maybe (MVar League))
lookupLeague ls lid = Map.lookup lid <$> readMVar (lsVar ls)

-- | Adds a new tournament and saves it.
insertLeague :: Leagues -> League -> IO (MVar League)
insertLeague ls l = do
  cell <- newMVar l
  saveLeague ls l
  modifyMVar_ (lsVar ls) (pure . Map.insert (leId l) cell)
  pure cell

-- | Adds a new tournament when @ok@ holds for those already there, under
-- the store's lock (the creation limit, T1); 'False' and nothing added
-- otherwise.
insertLeagueIf :: Leagues -> ([League] -> Bool) -> League -> IO Bool
insertLeagueIf ls ok l = modifyMVar (lsVar ls) $ \m -> do
  others <- mapM readMVar (Map.elems m)
  if ok others
    then do
      cell <- newMVar l
      saveLeague ls l
      pure (Map.insert (leId l) cell m, True)
    else pure (m, False)

-- | Writes a tournament's file through a temporary file and a rename; a
-- failure is logged, the tournament stays in memory.
saveLeague :: Leagues -> League -> IO ()
saveLeague ls l = case lsDir ls of
  Nothing -> pure ()
  Just dir -> do
    let path = leaguesDir dir </> (T.unpack (leId l) <> ".json")
        tmp = path <> ".tmp"
    r <- try $ do
      withBinaryFile tmp WriteMode $ \hd -> BL.hPut hd (encode (encodeLeague l)) >> hFlush hd
      renameFile tmp path
    case r of
      Left (err :: IOException) -> logLine ("tournaments: cannot write " <> path <> ": " <> show err)
      Right () -> pure ()

-- | Forgets a tournament and deletes its file (retention, T16).
dropLeague :: Leagues -> Text -> IO ()
dropLeague ls lid = do
  modifyMVar_ (lsVar ls) (pure . Map.delete lid)
  case lsDir ls of
    Nothing -> pure ()
    Just dir -> do
      r <- try (removeFile (leaguesDir dir </> (T.unpack lid <> ".json")))
      case r of
        Left (err :: IOException) -> logLine ("tournaments: cannot delete " <> lid' <> ": " <> show err)
        Right () -> pure ()
  where
    lid' = T.unpack lid
