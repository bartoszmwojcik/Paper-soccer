{-# LANGUAGE OverloadedStrings #-}

-- | The game behind the web API (@docs/api.md@), as pure functions: a game
-- record, the operations the endpoints perform, and their JSON. The HTTP
-- layer is "PaperSoccer.Server".
--
-- The readable engine holds the authoritative position. The bot searches
-- with the bitboard engine, rebuilt from the passes so far; the two agree on
-- every position (R10), and every bot pass is checked again by the readable
-- engine before it is recorded.
module PaperSoccer.Api
  ( -- * Games
    GameRecord (..)
  , isOver
  , PassRecord (..)
  , Side (..)
  , NewGame (..)
  , defaultNewGame
  , startGame
  , humanPass
  , resign
    -- * Held passes: take back and confirm (#440)
  , holdPass
  , undoPass
  , confirmPass
  , heldPassActive
  , parseHold
  , parsePendingCount
    -- * Training games (E61)
  , takeback
  , takebackCount
  , replayGame
  , noTrainingField
    -- * The bot's turn, split for the server (R11d)
  , Thinker
  , pureThinker
  , newRecord
  , humanPassOnly
  , botRequest
  , applyBotMove
  , botTurnWith
    -- * Bot against bot (creator mode, E16)
  , MatchRecord (..)
  , SeatPass (..)
  , NewMatch (..)
  , newMatch
  , matchRequest
  , applyMatchMove
  , matchNextWith
  , matchOver
  , openMatch
  , gameWinner
  , matchWinner
    -- * Series (E05)
  , SeriesRecord (..)
  , NewSeries (..)
  , MatchSeriesRecord (..)
  , NewMatchSeries (..)
  , seriesWinners
  , matchSeriesWinners
  , seriesJson
  , matchSeriesJson
  , parseNewSeries
  , parseNewMatchSeries
    -- * Errors
  , ApiError (..)
  , errorStatus
    -- * JSON
  , configJson
  , configJsonWith
  , gameJson
  , matchJson
  , errorJson
  , parseNewGame
  , parseNewGameWith
  , parseNewMatch
  , parsePoint
  , parseSizeField
  ) where

import Data.Aeson (Value (..), object, (.=))
import Data.Aeson.Types (Pair)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Maybe (isJust)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time (UTCTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), CatalogueEntry (..), Level (..), SearchConfig (..), SearchEval (..), catalogue, chooseMove, defaultLevel, groupName, levels, newGameLevel)
import PaperSoccer.Pending
import PaperSoccer.Readable qualified as R
import PaperSoccer.Series (seriesWinner, tally)

-- | Who plays a seat in this app: the person or the bot.
data Side = Human | Bot
  deriving (Eq, Show)

data PassRecord = PassRecord
  { prFrom :: Point
  , prTo :: Point
  , prBy :: Side
  , prMove :: Int
  -- ^ the move it belongs to, from 0
  , prBounce :: Bool
  -- ^ the same side passes again (R03)
  }
  deriving (Eq, Show)

data GameRecord = GameRecord
  { grId :: Text
  , grLevel :: Level
  , grHuman :: Player
  -- ^ the human's seat; 'First' attacks the top goal
  , grSeed :: Int
  -- ^ drives the bot's tie-breaks and playouts
  , grPosition :: R.Position
  , grPasses :: [PassRecord]
  -- ^ newest first
  , grDirections :: [Direction]
  -- ^ every pass as a direction, newest first (to rebuild the bitboard)
  , grMove :: Int
  -- ^ index of the move in progress
  , grResigned :: Bool
  , grSeries :: Maybe (Text, Int)
  -- ^ the series this game belongs to and its index there (E05)
  , grTraining :: Bool
  -- ^ a training game (E61): kept in memory only, never in the history,
  -- and open to 'takeback'
  , grPending :: Pending
  -- ^ the human's held passes of the move in progress, not yet confirmed
  -- (#440): never in 'grPasses', so never in the history or a saved game
  }
  deriving (Show)

data NewGame = NewGame
  { ngSize :: Size
  , ngLevel :: Level
  , ngFirst :: Side
  , ngTraining :: Bool
  -- ^ a training game (E61-S02); never a game of a series
  }
  deriving (Show)

defaultNewGame :: NewGame
defaultNewGame = NewGame Size10x8 defaultLevel Human False

data ApiError
  = BadRequest Text
  | NotFound Text
  | Rejected PassError
  | NotANeighbour
  | BotNoMove
  -- ^ the bot played no pass on a live match position (#89)
  | GameNotOver
  -- ^ @next@ on a series whose current game is still on (E05)
  | SeriesOver
  -- ^ @next@ on a decided series (R14)
  | Unauthorized
  -- ^ an admin endpoint without the admin token (spec admin view, H12)
  | BadNickname
  -- ^ a missing or invalid PvP nickname (E52, P6): @400 bad-request@,
  -- reason @nickname@
  | NotYourSeat
  -- ^ a PvP pass or resignation without a valid seat token (E52, P2)
  | NotStarted
  -- ^ a PvP pass or resignation before the guest joined (E52, J3)
  | GameTaken
  -- ^ a PvP join on a game that has a guest, or is over (E52, J2)
  | InviteExpiredError
  -- ^ a PvP join on an expired invite (E52, T1)
  | PvpNotOver
  -- ^ a PvP rematch while the game is waiting or on (#395): @409
  -- game-not-over@
  | NoRematch
  -- ^ a PvP rematch after an expired invite (#395)
  | NoProposal
  -- ^ declining or withdrawing a PvP rematch when none is pending (#395)
  | BadUsername
  -- ^ a username outside the limits (E53, L9): @400 bad-request@, reason
  -- @username@
  | BadCodeFormat
  -- ^ a code that is not 6 digits (E53): @400 bad-request@, reason @code@
  | BadContentType
  -- ^ an account @POST@ without @Content-Type: application/json@ (E53, L13)
  | BadCode
  -- ^ a wrong, used or unknown code or reset code (E53, L6, L8)
  | UsernameTaken
  -- ^ the username has an account (E53, S4)
  | TooManyAttempts Int
  -- ^ the username is locked for this many seconds (E53, L7)
  | NotLoggedIn
  -- ^ an own-history path without a valid session (E54, H8): @401
  -- unauthorized@
  | BadStoreGames
  -- ^ a store-games body without a boolean @on@ (E54): @400 bad-request@,
  -- reason @on@
  | AccountUnreadable
  -- ^ an admin deletion of an account whose file could not be read at
  -- start (#408): @409 account-unreadable@, nothing deleted
  | BadLinkBase
  -- ^ a NewPvp @linkBase@ outside the limits (E58): @400 bad-request@,
  -- reason @linkBase@
  | NotTraining
  -- ^ a takeback in a game that is not a training game (E61-S03)
  | NothingToTakeBack
  -- ^ a takeback with no move of the human's to remove (E61-S03)
  | Busy
  -- ^ a takeback while a request on the same game is processed (E61-S03)
  | ClaimNotOver
  -- ^ saving a game to the account before it is over (#415): @409
  -- game-not-over@
  | NotYourGame
  -- ^ saving a game this browser did not play (#415): @403 not-your-game@
  | SeatTaken
  -- ^ saving a game whose seat is another account's (#415): @409
  -- seat-taken@
  | TrainingNotSaved
  -- ^ saving a training game, which is never saved (#415, R19): @409
  -- training-not-saved@
  | BadField Text Text
  -- ^ a tournament body outside its rules (E64): @400 bad-request@ with
  -- the reason (the first text) and a message
  | NotCreator
  -- ^ starting a tournament by anyone but its creator (E64-S04)
  | NotYourMatch
  -- ^ playing a tournament match by anyone but its people (E65)
  | TooManyTournaments
  -- ^ an account with 5 tournaments it created that have not ended (T1)
  | SignUpClosed
  -- ^ signing up for, or starting, a tournament that is not open (E64)
  | TournamentFull
  -- ^ signing up for a tournament with 16 contestants (T1)
  | TooFewContestants
  -- ^ starting a tournament with fewer than 2 contestants (E64-S04)
  | MatchClosed
  -- ^ playing a decided match, or one of a tournament not running (E65)
  | AwaitingConfirmation
  -- ^ a pass while the held passes end the move (#440): confirm it or take
  -- a pass back first
  | MoveNotFinished
  -- ^ confirming held passes that do not end the move yet (#440)
  | NothingPending
  -- ^ taking back or confirming with no held pass (#440)
  | PendingChanged
  -- ^ the request's @pending@ count is not the number of held passes: it was
  -- sent for an older state (#440)
  deriving (Eq, Show)

errorStatus :: ApiError -> Int
errorStatus e = case e of
  BadRequest _ -> 400
  NotFound _ -> 404
  Rejected _ -> 409
  NotANeighbour -> 409
  BotNoMove -> 500
  GameNotOver -> 409
  SeriesOver -> 409
  Unauthorized -> 401
  BadNickname -> 400
  NotYourSeat -> 403
  NotStarted -> 409
  GameTaken -> 409
  InviteExpiredError -> 409
  PvpNotOver -> 409
  NoRematch -> 409
  NoProposal -> 409
  BadUsername -> 400
  BadCodeFormat -> 400
  BadContentType -> 400
  BadCode -> 401
  UsernameTaken -> 409
  TooManyAttempts _ -> 429
  NotLoggedIn -> 401
  BadStoreGames -> 400
  AccountUnreadable -> 409
  BadLinkBase -> 400
  NotTraining -> 409
  NothingToTakeBack -> 409
  Busy -> 409
  ClaimNotOver -> 409
  NotYourGame -> 403
  SeatTaken -> 409
  TrainingNotSaved -> 409
  BadField _ _ -> 400
  NotCreator -> 403
  NotYourMatch -> 403
  TooManyTournaments -> 409
  SignUpClosed -> 409
  TournamentFull -> 409
  AwaitingConfirmation -> 409
  MoveNotFinished -> 409
  NothingPending -> 409
  PendingChanged -> 409
  TooFewContestants -> 409
  MatchClosed -> 409

sideOf :: GameRecord -> Player -> Side
sideOf g p = if p == grHuman g then Human else Bot

isOver :: GameRecord -> Bool
isOver g = grResigned g || isJust (R.ending (grPosition g))

-- | How the bot picks its move: the level, the seed and the position to
-- move from. The server thinks with the clock ('chooseMoveTimed'); the pure
-- path and the tests use 'pureThinker' (node budgets, deterministic).
type Thinker = Level -> Int -> B.Position -> IO (Maybe [Direction])

pureThinker :: Thinker
pureThinker l seed p = pure (chooseMove l seed p)

-- | A new game. When the bot moves first, it plays its first move at once;
-- the second result is that move's passes. Pure: the bot uses its node
-- budget.
startGame :: Text -> Int -> NewGame -> (GameRecord, [PassRecord])
startGame gid seed ng = botTurn (newRecord gid seed ng)

-- | A new game before anyone has moved.
newRecord :: Text -> Int -> NewGame -> GameRecord
newRecord gid seed ng = record
  where
    record =
      GameRecord
        { grId = gid
        , grLevel = ngLevel ng
        , grHuman = if ngFirst ng == Human then First else Second
        , grSeed = seed
        , grPosition = R.newGame (ngSize ng)
        , grPasses = []
        , grDirections = []
        , grMove = 0
        , grResigned = False
        , grSeries = Nothing
        , grTraining = ngTraining ng
        , grPending = noPending
        }

-- | Records one pass already accepted by the readable engine.
recordPass :: GameRecord -> Direction -> R.Position -> GameRecord
recordPass g d pos' =
  g
    { grPosition = pos'
    , grPasses = PassRecord from (R.ball pos') (sideOf g mover) (grMove g) bounce : grPasses g
    , grDirections = d : grDirections g
    , grMove = if moveEnded then grMove g + 1 else grMove g
    }
  where
    pos = grPosition g
    from = R.ball pos
    mover = R.toMove pos
    over = isJust (R.ending pos')
    moveEnded = not over && R.toMove pos' /= mover
    bounce = not over && R.toMove pos' == mover

-- | The human passes to a point. When that ends the human's move and the game
-- goes on, the bot answers with its whole move; the second result lists the
-- bot's passes. Pure: the bot uses its node budget.
humanPass :: Point -> GameRecord -> Either ApiError (GameRecord, [PassRecord])
humanPass to g = fmap botTurn (humanPassOnly to g)

-- | Only the human's pass, without the bot's answer.
humanPassOnly :: Point -> GameRecord -> Either ApiError GameRecord
humanPassOnly to g0
  | grResigned g0 = Left (Rejected GameOver)
  | pendingEnds (grHuman g0) (grPending g0) = Left AwaitingConfirmation
  | otherwise = do
      -- a pass without @hold@ confirms the passes held before it (#440)
      let g = flushPending g0
          pos = grPosition g
      d <- maybe (Left NotANeighbour) Right (directionTo (R.ball pos) to)
      pos' <- either (Left . Rejected) Right (R.passAs (grHuman g) d pos)
      pure (recordPass g d pos')

-- | While the game is on and the bot is to move, the bot plays its move.
botTurn :: GameRecord -> (GameRecord, [PassRecord])
botTurn g = applyBotMove g (botRequest g >>= \(l, seed, bpos) -> chooseMove l seed bpos)

-- | 'botTurn' with a thinker that may use IO (the clock).
botTurnWith :: Thinker -> GameRecord -> IO (GameRecord, [PassRecord])
botTurnWith think g = case botRequest g of
  Nothing -> pure (g, [])
  Just (l, seed, bpos) -> applyBotMove g <$> think l seed bpos

-- | What the bot has to think about, when it is the bot's turn: its level,
-- the seed for this move and the position on the bitboard engine.
botRequest :: GameRecord -> Maybe (Level, Int, B.Position)
botRequest g
  | isOver g || R.toMove (grPosition g) == grHuman g = Nothing
  | otherwise = case B.replay (R.size (grPosition g)) (reverse (grDirections g)) of
      Left _ -> Nothing -- cannot happen while the engines agree (R10)
      Right bpos -> Just (grLevel g, grSeed g + length (grDirections g), bpos)

-- | Plays the bot's chosen move, every pass checked again by the readable
-- engine; the second result lists the bot's passes. A move chosen for an
-- older state of the game stops at its first rejected pass.
applyBotMove :: GameRecord -> Maybe [Direction] -> (GameRecord, [PassRecord])
applyBotMove g mm = case mm of
  _ | isOver g || R.toMove (grPosition g) == grHuman g -> (g, [])
  Nothing -> (g, [])
  Just move -> let g' = playAll g move in (g', take (length (grPasses g') - length (grPasses g)) (grPasses g'))
  where
    playAll acc [] = acc
    playAll acc (d : ds) = case R.pass d (grPosition acc) of
      Right p' -> playAll (recordPass acc d p') ds
      Left _ -> acc

resign :: GameRecord -> Either ApiError GameRecord
resign g
  | isOver g = Left (Rejected GameOver)
  | otherwise = Right g {grResigned = True, grPending = noPending}

-- Held passes (#440) ----------------------------------------------------------------

-- | The human's pass at @now@, held (@"hold": true@): checked by the readable
-- engine from the position after the passes already held, but not entering
-- the game until 'confirmPass'. The bot does not answer it.
holdPass :: UTCTime -> Point -> GameRecord -> Either ApiError GameRecord
holdPass now to g
  | isOver g = Left (Rejected GameOver)
  | R.toMove (grPosition g) /= grHuman g = Left (Rejected NotYourTurn)
  | otherwise = do
      let from = R.ball (pendingPosition (grPosition g) (grPending g))
      d <- maybe (Left NotANeighbour) Right (directionTo from to)
      case holdStep now (grHuman g) (grPosition g) d (grPending g) of
        Left Nothing -> Left AwaitingConfirmation
        Left (Just e) -> Left (Rejected e)
        Right p -> Right g {grPending = p}

-- | Whether the human holds passes of the move in progress.
heldPassActive :: GameRecord -> Bool
heldPassActive g = pendingCount (grPending g) > 0

-- | The client's idea of how many passes are held (@"pending": n@), when it
-- sent one, must match (a double press or a repeated request never takes
-- back or confirms twice).
checkCount :: Maybe Int -> GameRecord -> Either ApiError ()
checkCount expected g = case expected of
  Just n | n /= pendingCount (grPending g) -> Left PendingChanged
  _ -> Right ()

-- | Takes back the newest held pass: @409 nothing-pending@ when none is held.
undoPass :: Maybe Int -> GameRecord -> Either ApiError GameRecord
undoPass expected g = do
  checkCount expected g
  maybe (Left NothingPending) (\p -> Right g {grPending = p}) (undoStep (grPending g))

-- | Confirms the held move: its passes enter the game, and the bot may
-- answer. @409 nothing-pending@ with nothing held, @409 move-not-finished@
-- when the held passes do not end the move yet.
confirmPass :: Maybe Int -> GameRecord -> Either ApiError GameRecord
confirmPass expected g = do
  checkCount expected g
  if not (heldPassActive g)
    then Left NothingPending
    else
      if not (pendingEnds (grHuman g) (grPending g))
        then Left MoveNotFinished
        else Right (flushPending g)

-- | The held passes entered into the game as they were checked.
flushPending :: GameRecord -> GameRecord
flushPending g = (foldl enter g (reverse (pnSteps (grPending g)))) {grPending = noPending}
  where
    enter acc (d, pos') = recordPass acc d pos'

-- | The optional @"hold": true@ of a pass body.
parseHold :: Maybe Value -> Either ApiError Bool
parseHold body = case body >>= field "hold" of
  Nothing -> Right False
  Just (Bool b) -> Right b
  Just Null -> Right False
  Just _ -> Left (BadRequest "hold must be true or false")

-- | The optional @"pending": n@ of a take-back or confirm body.
parsePendingCount :: Maybe Value -> Either ApiError (Maybe Int)
parsePendingCount body = case body >>= field "pending" of
  Nothing -> Right Nothing
  Just Null -> Right Nothing
  Just (Number n) | Just i <- toBoundedInteger n, i >= 0 -> Right (Just i)
  Just _ -> Left (BadRequest "pending must be a whole number of held passes")

-- Training games (E61) ------------------------------------------------------------

-- | Takes back in a training game (E61-S03, spec
-- @.ai/specs/2026-12-26-training-mode.md@, API Contracts): the human's
-- passes of an unfinished move if there are any; otherwise the human's last
-- complete move and every bot pass after it. A finished game reopens; a
-- resignation goes together with the move before it. The game is rebuilt by
-- replaying the passes that remain ('replayGame'), so no rule is decided
-- here. @409 not-training@ for an ordinary game, @409
-- nothing-to-take-back@ when the human has made no pass (seated second,
-- only the bot has moved) and has not resigned.
takeback :: GameRecord -> Either ApiError GameRecord
takeback g
  | not (grTraining g) = Left NotTraining
  -- held passes go first: they are the human's unfinished move (#440)
  | heldPassActive g = Right g {grPending = noPending}
  | n == 0 && not (grResigned g) = Left NothingToTakeBack
  | otherwise = replayGame g (reverse (drop n (grDirections g)))
  where
    n = takebackCount g

-- | How many of the newest passes a 'takeback' removes: the bot's passes
-- after the human's latest move, and every pass of that move. 0 when the
-- human has not passed yet.
takebackCount :: GameRecord -> Int
takebackCount g = case rest of
  [] -> 0
  p : _ -> length bots + length (takeWhile (\q -> prBy q == Human && prMove q == prMove p) rest)
  where
    (bots, rest) = span ((== Bot) . prBy) (grPasses g)

-- | The game rebuilt from its start by replaying the given passes (oldest
-- first) with the readable engine, as they were recorded; not resigned. Its
-- id, level, seats, seed, series and training mark are kept.
replayGame :: GameRecord -> [Direction] -> Either ApiError GameRecord
replayGame g = go fresh
  where
    fresh = g {grPosition = R.newGame (R.size (grPosition g)), grPasses = [], grDirections = [], grMove = 0, grResigned = False, grPending = noPending}
    go acc [] = Right acc
    go acc (d : ds) = case R.pass d (grPosition acc) of
      Right p' -> go (recordPass acc d p') ds
      Left e -> Left (Rejected e)

-- | Series and PvP starts take no @training@ (E61-S02): the field is
-- accepted only when it is @false@.
noTrainingField :: Text -> Value -> Either ApiError ()
noTrainingField what v = case field "training" v of
  Nothing -> Right ()
  Just (Bool False) -> Right ()
  Just _ -> Left (BadRequest (what <> " is never a training game: training is only for a single game against a bot"))

-- Bot against bot (creator mode, E16) --------------------------------------------

-- | One pass of a match, by seat.
data SeatPass = SeatPass
  { spFrom :: Point
  , spTo :: Point
  , spBy :: Player
  , spMove :: Int
  , spBounce :: Bool
  , spOpening :: Bool
  -- ^ a random opening pass of a bot series (R16), not the bot's
  }
  deriving (Eq, Show)

-- | Two catalogue bots playing each other (spec M1-M4). 'First' attacks the
-- top goal, as in a game.
data MatchRecord = MatchRecord
  { mrId :: Text
  , mrFirst :: Level
  , mrSecond :: Level
  , mrSeed :: Int
  -- ^ the match's seed; the move with index @n@ is thought with
  -- @seed * 1000 + n@, as in @bot-tune@ ('PaperSoccer.Ladder.playGame')
  , mrPosition :: R.Position
  , mrPasses :: [SeatPass]
  -- ^ newest first
  , mrDirections :: [Direction]
  -- ^ newest first
  , mrMove :: Int
  -- ^ index of the next move
  , mrLastMove :: [SeatPass]
  -- ^ the passes of the move played last, in order
  , mrSeries :: Maybe (Text, Int)
  -- ^ the bot series this match belongs to and its index there (E05)
  , mrOpening :: Int
  -- ^ the random opening passes it started with (R16); 0 outside a series
  }
  deriving (Show)

data NewMatch = NewMatch
  { nmSize :: Size
  , nmFirst :: Level
  , nmSecond :: Level
  , nmSeed :: Maybe Int
  -- ^ 'Nothing': the seed comes from the match id
  }
  deriving (Show)

-- | A new match before any move, with the given id and seed.
newMatch :: Text -> Int -> NewMatch -> MatchRecord
newMatch mid seed nm =
  MatchRecord
    { mrId = mid
    , mrFirst = nmFirst nm
    , mrSecond = nmSecond nm
    , mrSeed = seed
    , mrPosition = R.newGame (nmSize nm)
    , mrPasses = []
    , mrDirections = []
    , mrMove = 0
    , mrLastMove = []
    , mrSeries = Nothing
    , mrOpening = 0
    }

-- | Plays the random opening of a bot series (R16, spec O1) on a new match:
-- each pass by the side to move, by the rules, marked as an opening pass and
-- numbered in the move it belongs to. It stops at a rejected pass or when
-- the game ends; the opening becomes 'mrLastMove'.
openMatch :: [Direction] -> MatchRecord -> MatchRecord
openMatch ds m0 = m' {mrLastMove = reverse (take n (mrPasses m')), mrOpening = n}
  where
    m' = go m0 ds
    n = length (mrPasses m') - length (mrPasses m0)
    go acc [] = acc
    go acc (d : rest) = case R.pass d (mrPosition acc) of
      Left _ -> acc
      Right p' ->
        let pos = mrPosition acc
            over = isJust (R.ending p')
            bounce = not over && R.toMove p' == R.toMove pos
            acc' =
              acc
                { mrPosition = p'
                , mrPasses = SeatPass (R.ball pos) (R.ball p') (R.toMove pos) (mrMove acc) bounce True : mrPasses acc
                , mrDirections = d : mrDirections acc
                , mrMove = if over || bounce then mrMove acc else mrMove acc + 1
                }
         in if over then acc' else go acc' rest

matchOver :: MatchRecord -> Bool
matchOver m = isJust (R.ending (mrPosition m))

-- | What the side to move has to think about: its level, the seed for this
-- move and the position on the bitboard engine. 'Nothing' once it is over.
matchRequest :: MatchRecord -> Maybe (Level, Int, B.Position)
matchRequest m
  | matchOver m = Nothing
  | otherwise = case B.replay (R.size pos) (reverse (mrDirections m)) of
      Left _ -> Nothing -- cannot happen while the engines agree (R10)
      Right bpos -> Just (lvl, mrSeed m * 1000 + mrMove m, bpos)
  where
    pos = mrPosition m
    lvl = if R.toMove pos == First then mrFirst m else mrSecond m

-- | Plays the chosen move, every pass checked again by the readable engine;
-- it stops at a rejected pass. The move becomes 'mrLastMove'. A move that
-- plays no pass on a live position (the bot found none, or its first pass
-- is rejected) is @500 bot-no-move@ and leaves the match as it was: a match
-- answered unchanged would have play/pause asking again forever (#89). It
-- cannot happen while the engines agree, as a legal pass always exists
-- until the game ends. On a match that is over it is @409 game-over@.
applyMatchMove :: MatchRecord -> Maybe [Direction] -> Either ApiError MatchRecord
applyMatchMove m0 mm = case mm of
  _ | matchOver m0 -> Left (Rejected GameOver)
  Nothing -> Left BotNoMove
  Just move ->
    let m' = playAll m0 move
        played = reverse (take (length (mrPasses m') - length (mrPasses m0)) (mrPasses m'))
     in if null played then Left BotNoMove else Right m' {mrMove = mrMove m0 + 1, mrLastMove = played}
  where
    playAll acc [] = acc
    playAll acc (d : ds) = case R.pass d (mrPosition acc) of
      Right p' -> playAll (record acc d p') ds
      Left _ -> acc
    record acc d p' =
      let pos = mrPosition acc
          over = isJust (R.ending p')
          bounce = not over && R.toMove p' == R.toMove pos
       in acc
            { mrPosition = p'
            , mrPasses = SeatPass (R.ball pos) (R.ball p') (R.toMove pos) (mrMove m0) bounce False : mrPasses acc
            , mrDirections = d : mrDirections acc
            }

-- | One complete move by the side to move (spec M2); @409 game-over@ when
-- the match is over, @500 bot-no-move@ when the bot plays no pass (or the
-- live position cannot be replayed on the bitboard engine, R10).
matchNextWith :: Thinker -> MatchRecord -> IO (Either ApiError MatchRecord)
matchNextWith think m = case matchRequest m of
  Nothing -> pure (Left (if matchOver m then Rejected GameOver else BotNoMove))
  Just (l, seed, bpos) -> applyMatchMove m <$> think l seed bpos

-- JSON -------------------------------------------------------------------------

pointJson :: Point -> Value
pointJson (x, y) = object ["x" .= x, "y" .= y]

sizeJson :: Size -> Value
sizeJson s = object ["id" .= sizeName s, "length" .= sizeLength s, "width" .= sizeWidth s]

sideText :: Side -> Text
sideText Human = "human"
sideText Bot = "bot"

levelJson :: Level -> Value
levelJson l = object (["id" .= levelId l, "rank" .= levelRank l] <> algo (levelAlgorithm l))
  where
    algo (AlphaBeta d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d]
    algo (Mcts n) = ["algorithm" .= ("mcts" :: Text), "iterations" .= n]
    algo (Search c) = ["algorithm" .= ("search" :: Text), "timeMs" .= scTimeMs c] <> searchEval (scEval c)
    -- the retreat evaluation (E10, E11): @ab-retreat4@ is on the wire since
    -- issue #60, with the extra field @evaluation@; @mcts-retreat@ stays
    -- offline only
    algo (AlphaBetaRetreat d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d, "evaluation" .= ("retreat" :: Text)]
    algo (MctsRetreat n) = ["algorithm" .= ("mcts" :: Text), "iterations" .= n, "evaluation" .= ("retreat" :: Text)]
    -- catalogue-only bots (E13), never public levels
    algo (AlphaBetaTrap d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d, "evaluation" .= ("trap" :: Text)]
    algo (AlphaBetaGuard d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d, "evaluation" .= ("guard" :: Text)]
    algo (AlphaBetaAccess _ d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d, "evaluation" .= ("access" :: Text)]
    algo (AlphaBetaPhase _ d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d, "evaluation" .= ("phase" :: Text)]
    algo (AlphaBetaRetreatSafe _ d) = ["algorithm" .= ("alpha-beta" :: Text), "depth" .= d, "evaluation" .= ("retreat-safe" :: Text)]

-- | The leaf evaluation of a search level on the wire (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, P2, Q3; additive):
-- @goal-access@ for @search-access@, @phase@ for @search-phase:N@, @learned@
-- for a learned model. The
-- trap-aware and the old evaluation carry no field, so @strong@ is unchanged.
searchEval :: SearchEval -> [Pair]
searchEval e = case e of
  AccessEval _ -> ["evaluation" .= ("goal-access" :: Text)]
  PhaseEval _ -> ["evaluation" .= ("phase" :: Text)]
  TrapAware _ -> []
  OldEval -> []
  -- the public level 5 @search-learned-mlp@; in creator mode also
  -- @search-learned:N@, @search-learned-g3:N@ and the MLPs
  LearnedEval _ -> ["evaluation" .= ("learned" :: Text)]
  -- @search-moves@ (#206) is a bot-tune level only, in no catalogue, so it
  -- never reaches the wire; the case keeps the match total
  MovesEval _ -> ["evaluation" .= ("moves" :: Text)]

-- | The Config object with creator mode off.
configJson :: Value
configJson = configJsonWith False

-- | The Config object; with creator mode on it also lists the 'catalogue'
-- (spec S3, additive).
configJsonWith :: Bool -> Value
configJsonWith creator =
  object $
    [ "sizes" .= map sizeJson allSizes
    , "levels" .= map levelJson levels
    , "defaults"
        .= object
          [ "size" .= sizeName (ngSize defaultNewGame)
          , "level" .= levelId (ngLevel defaultNewGame)
          , "first" .= sideText (ngFirst defaultNewGame)
          ]
    ]
      <> ["catalogue" .= map entryJson catalogue | creator]
  where
    entryJson e = object ["id" .= ceId e, "group" .= groupName (ceGroup e), "description" .= ceDescription e]

passJson :: PassRecord -> Value
passJson p =
  object
    [ "from" .= pointJson (prFrom p)
    , "to" .= pointJson (prTo p)
    , "by" .= sideText (prBy p)
    , "move" .= prMove p
    , "bounce" .= prBounce p
    ]

resultJson :: GameRecord -> Value
resultJson g
  | grResigned g = result "resign" Human Bot Null
  | otherwise = case R.ending (grPosition g) of
      Nothing -> Null
      Just e@(Goal p) -> result "goal" (sideOf g p) (sideOf g (winner e)) (String "R04")
      Just e@(OwnGoal p) -> result "own-goal" (sideOf g p) (sideOf g (winner e)) (String "R04")
      Just e@(Stuck p) -> result "stuck" (sideOf g p) (sideOf g (winner e)) (String "R07")
  where
    result :: Text -> Side -> Side -> Value -> Value
    result kind by win rule = object ["kind" .= kind, "by" .= sideText by, "winner" .= sideText win, "rule" .= rule]

-- | The Game object; the passes are this request's bot reply.
gameJson :: GameRecord -> [PassRecord] -> Value
gameJson g botMove =
  object $
    [ "id" .= grId g
    , "size" .= sizeJson (R.size pos)
    , "level" .= levelId (grLevel g)
    , "human" .= (if grHuman g == First then "first" else "second" :: Text)
    , "turn" .= (if isOver g then Null else String (sideText (sideOf g (R.toMove pos))))
    , "inMove" .= (not (isOver g) && inMove)
    , "ball" .= pointJson (R.ball pos)
    , "legal" .= (if humansTurn && not ends then map (pointJson . (`step` R.ball held)) (R.legalPasses held) else [])
    , "passes" .= map passJson (reverse (grPasses g))
    , "botMove" .= map passJson botMove
    , "result" .= resultJson g
    , "training" .= grTraining g
    , "pending" .= [passJson (PassRecord f t Human (grMove g) b) | (f, t, b) <- pendingSteps (grHuman g) pos (grPending g)]
    , "awaitingConfirm" .= ends
    , "pendingResult" .= heldResultJson (sideOf g) held
    ]
      <> seriesTag (grSeries g)
  where
    pos = grPosition g
    held = pendingPosition pos (grPending g)
    ends = pendingEnds (grHuman g) (grPending g)
    humansTurn = not (isOver g) && R.toMove pos == grHuman g
    inMove = case grPasses g of
      (p : _) -> prBounce p
      [] -> False

seatText :: Player -> Text
seatText First = "first"
seatText Second = "second"

-- | How the game would end if the held move were confirmed (a goal, an own
-- goal or a stuck ball, #440), or @null@: the page names an own goal before
-- it is confirmed.
heldResultJson :: (Player -> Side) -> R.Position -> Value
heldResultJson side held = case R.ending held of
  Nothing -> Null
  Just e@(Goal p) -> result "goal" p e "R04"
  Just e@(OwnGoal p) -> result "own-goal" p e "R04"
  Just e@(Stuck p) -> result "stuck" p e "R07"
  where
    result :: Text -> Player -> Ending -> Text -> Value
    result kind p e rule = object ["kind" .= kind, "by" .= sideText (side p), "winner" .= sideText (side (winner e)), "rule" .= rule]

seatPassJson :: SeatPass -> Value
seatPassJson p =
  object $
    [ "from" .= pointJson (spFrom p)
    , "to" .= pointJson (spTo p)
    , "by" .= seatText (spBy p)
    , "move" .= spMove p
    , "bounce" .= spBounce p
    ]
      <> ["opening" .= True | spOpening p]

-- | The Match object (spec M1).
matchJson :: MatchRecord -> Value
matchJson m =
  object $
    [ "id" .= mrId m
    , "size" .= sizeJson (R.size pos)
    , "first" .= levelId (mrFirst m)
    , "second" .= levelId (mrSecond m)
    , "seed" .= mrSeed m
    , "ball" .= pointJson (R.ball pos)
    , "passes" .= map seatPassJson (reverse (mrPasses m))
    , "lastMove" .= map seatPassJson (mrLastMove m)
    , "turn" .= (if matchOver m then Null else String (seatText (R.toMove pos)))
    , "result" .= result
    ]
      <> seriesTag (mrSeries m)
      <> ["opening" .= mrOpening m | isJust (mrSeries m)]
  where
    pos = mrPosition m
    result = case R.ending pos of
      Nothing -> Null
      Just e@(Goal p) -> r "goal" p (winner e) "R04"
      Just e@(OwnGoal p) -> r "own-goal" p (winner e) "R04"
      Just e@(Stuck p) -> r "stuck" p (winner e) "R07"
    r :: Text -> Player -> Player -> Text -> Value
    r kind by win rule = object ["kind" .= kind, "by" .= seatText by, "winner" .= seatText win, "rule" .= rule]

errorJson :: ApiError -> Value
errorJson e = object ["error" .= object (["code" .= code, "message" .= message] <> reason <> extra)]
  where
    (code, reason, message) = case e of
      BadRequest m -> ("bad-request" :: Text, [], m)
      NotFound m -> ("not-found", [], m)
      NotANeighbour -> ("illegal-pass", ["reason" .= ("not-neighbour" :: Text)], "the ball can only pass to a neighbouring point (R02)")
      BotNoMove -> ("bot-no-move", [], "the bot found no move in a match that is not over")
      GameNotOver -> ("game-not-over", [], "the current game of the series is still on")
      SeriesOver -> ("series-over", [], "the series is decided (R14)")
      Unauthorized -> ("unauthorized", [], "this needs the admin token in X-Admin-Token")
      BadNickname -> ("bad-request", ["reason" .= ("nickname" :: Text)], "a nickname is 1 to 20 letters, digits, spaces (not two in a row), - _ . or '")
      NotYourSeat -> ("not-your-seat", [], "this needs the seat token of a player of this game in X-Seat-Token")
      NotStarted -> ("not-started", [], "the game starts when the other player joins")
      GameTaken -> ("game-taken", [], "this game already has two players, or is over")
      InviteExpiredError -> ("invite-expired", [], "the invite has expired: nobody joined within an hour")
      PvpNotOver -> ("game-not-over", [], "a rematch can be proposed only after the game is over")
      NoRematch -> ("no-rematch", [], "an expired invite has no rematch")
      NoProposal -> ("no-proposal", [], "no rematch proposal is pending")
      BadUsername -> ("bad-request", ["reason" .= ("username" :: Text)], "a username is 3 to 20 characters a-z, 0-9, _ - or ., starting with a letter or a digit")
      BadCodeFormat -> ("bad-request", ["reason" .= ("code" :: Text)], "a code is 6 digits")
      BadContentType -> ("bad-request", ["reason" .= ("content-type" :: Text)], "this needs Content-Type: application/json")
      BadCode -> ("bad-code", [], "wrong code")
      UsernameTaken -> ("username-taken", [], "this username is taken")
      TooManyAttempts _ -> ("too-many-attempts", [], "too many wrong codes; try again later")
      NotLoggedIn -> ("unauthorized", [], "this needs a login (the ps_session cookie)")
      BadStoreGames -> ("bad-request", ["reason" .= ("on" :: Text)], "expected {\"on\": true or false}")
      AccountUnreadable -> ("account-unreadable", [], "the account's file could not be read at start; it was not deleted (look at it by hand)")
      BadLinkBase -> ("bad-request", ["reason" .= ("linkBase" :: Text)], "linkBase is at most 200 characters, starts with http:// or https://, with no #, whitespace or control characters")
      NotTraining -> ("not-training", [], "only a training game takes moves back")
      NothingToTakeBack -> ("nothing-to-take-back", [], "there is no move of yours to take back")
      Busy -> ("busy", [], "a pass of this game is being processed; try again when it answers")
      ClaimNotOver -> ("game-not-over", [], "only a finished game can be saved to an account")
      NotYourGame -> ("not-your-game", [], "this browser did not play this game (X-Browser-Id or X-Seat-Token)")
      SeatTaken -> ("seat-taken", [], "this game is already in another account's games")
      TrainingNotSaved -> ("training-not-saved", [], "a training game is never saved")
      BadField r m -> ("bad-request", ["reason" .= r], m)
      NotCreator -> ("not-creator", [], "only the creator of the tournament can start it")
      NotYourMatch -> ("not-your-match", [], "only the two people of this match can play it")
      TooManyTournaments -> ("too-many-tournaments", [], "an account can have at most 5 tournaments it created that have not ended")
      SignUpClosed -> ("sign-up-closed", [], "the sign-up of this tournament is closed")
      TournamentFull -> ("tournament-full", [], "this tournament has 16 contestants, the most it can have")
      TooFewContestants -> ("too-few-contestants", [], "a tournament needs at least 2 contestants to start")
      MatchClosed -> ("match-closed", [], "this match cannot be played: it is decided, or the tournament is not running")
      AwaitingConfirmation -> ("move-not-confirmed", [], "the held passes end the move: confirm it or take a pass back first")
      MoveNotFinished -> ("move-not-finished", [], "the held passes do not end the move yet")
      NothingPending -> ("nothing-pending", [], "no pass is held")
      PendingChanged -> ("pending-changed", [], "the held passes changed since this request was made")
      Rejected GameOver -> ("game-over", [], describe GameOver)
      Rejected NotYourTurn -> ("not-your-turn", [], describe NotYourTurn)
      Rejected r -> ("illegal-pass", ["reason" .= reasonText r], describe r)
    extra = case e of
      TooManyAttempts secs -> ["retryAfter" .= secs]
      _ -> []
    describe = T.pack . describePassError
    reasonText :: PassError -> Text
    reasonText r = case r of
      OffBoard -> "off-board"
      AlongSide -> "along-side"
      SegmentUsed -> "segment-used"
      _ -> "illegal"

-- Parsing ------------------------------------------------------------------------

field :: Text -> Value -> Maybe Value
field k (Object o) = KeyMap.lookup (Key.fromText k) o
field _ _ = Nothing

-- | The NewGame body; every field is optional (@docs/api.md@). Only the
-- public levels are accepted, and the deprecated ones ('newGameLevel').
parseNewGame :: Maybe Value -> Either ApiError NewGame
parseNewGame = parseNewGameWith newGameLevel

-- | 'parseNewGame' with the given level resolver: 'levelById' with creator
-- mode off, @Ladder.catalogueLevel@ with it on (spec S3, C4).
parseNewGameWith :: (String -> Maybe Level) -> Maybe Value -> Either ApiError NewGame
parseNewGameWith _ Nothing = Right defaultNewGame
parseNewGameWith resolve (Just v@(Object _)) = NewGame <$> size <*> level <*> first <*> training
  where
    training = case field "training" v of
      Nothing -> Right False
      Just (Bool b) -> Right b
      Just _ -> Left (BadRequest "training must be true or false")
    size = parseSizeField v
    level = case field "level" v of
      Nothing -> Right (ngLevel defaultNewGame)
      Just (String t) | Just l <- resolve (T.unpack t) -> Right l
      Just other' -> Left (BadRequest ("unknown bot level " <> render other'))
    first = case field "first" v of
      Nothing -> Right (ngFirst defaultNewGame)
      Just (String "human") -> Right Human
      Just (String "bot") -> Right Bot
      Just other' -> Left (BadRequest ("first must be \"human\" or \"bot\", not " <> render other'))
parseNewGameWith _ (Just _) = Left (BadRequest "the body must be a JSON object")

render :: Value -> Text
render (String t) = "\"" <> t <> "\""
render _ = "a non-string value"

parseSizeField :: Value -> Either ApiError Size
parseSizeField v = case field "size" v of
  Nothing -> Right (ngSize defaultNewGame)
  Just (String t) | Just s <- parseSize (T.unpack t) -> Right s
  Just other' -> Left (BadRequest ("unknown board size " <> render other' <> "; use 10x8 or 8x8 (R05)"))

-- | The NewMatch body (spec M1-M3): @first@ and @second@ are required
-- catalogue ids, @size@ is optional, @seed@ an optional integer.
parseNewMatch :: (String -> Maybe Level) -> Maybe Value -> Either ApiError NewMatch
parseNewMatch resolve (Just v@(Object _)) = NewMatch <$> parseSizeField v <*> bot "first" <*> bot "second" <*> seed
  where
    bot k = case field k v of
      Just (String t) | Just l <- resolve (T.unpack t) -> Right l
      Nothing -> Left (BadRequest (k <> " is required: a catalogue id"))
      Just other' -> Left (BadRequest ("unknown bot " <> render other' <> " for " <> k))
    seed = case field "seed" v of
      Nothing -> Right Nothing
      Just Null -> Right Nothing
      Just (Number n) | Just i <- toBoundedInteger n -> Right (Just i)
      Just _ -> Left (BadRequest "seed must be an integer")
parseNewMatch _ Nothing = Left (BadRequest "expected {\"first\": id, \"second\": id}")
parseNewMatch _ (Just _) = Left (BadRequest "the body must be a JSON object")

-- | The @{"to": {"x": …, "y": …}}@ body of a pass.
parsePoint :: Maybe Value -> Either ApiError Point
parsePoint body = maybe (Left (BadRequest "expected {\"to\": {\"x\": int, \"y\": int}}")) Right $ do
  to <- body >>= field "to"
  x <- field "x" to >>= int
  y <- field "y" to >>= int
  pure (x, y)
  where
    int (Number n) = toBoundedInteger n
    int _ = Nothing

-- Series (E05) -----------------------------------------------------------------------

-- | The winner of a finished game (R13): a goal the scorer, an own goal or
-- being stuck the other side, a resignation the bot (D20).
gameWinner :: GameRecord -> Maybe Side
gameWinner g
  | grResigned g = Just Bot
  | otherwise = sideOf g . winner <$> R.ending (grPosition g)

-- | The seat that won a finished match.
matchWinner :: MatchRecord -> Maybe Player
matchWinner m = winner <$> R.ending (mrPosition m)

-- | A series of a player against one bot (spec H1-H4). Its games are
-- ordinary games in the game store.
data SeriesRecord = SeriesRecord
  { srId :: Text
  , srBestOf :: Int
  , srSize :: Size
  , srLevel :: Level
  , srHumanFirst :: Bool
  -- ^ whether the human started game 0 (R15)
  , srGames :: [Text]
  -- ^ the games' ids, oldest first
  }
  deriving (Show)

data NewSeries = NewSeries
  { nsBestOf :: Int
  , nsSize :: Size
  , nsLevel :: Level
  }
  deriving (Show)

-- | A series between two catalogue bots, creator mode only (spec B1-B5).
-- Its games are ordinary matches in the match store.
data MatchSeriesRecord = MatchSeriesRecord
  { msId :: Text
  , msBestOf :: Int
  , msSize :: Size
  , msBots :: (Level, Level)
  , msSeed :: Int
  , msFirstBot :: Int
  -- ^ the bot (0 or 1) in the first seat of game 0
  , msGames :: [Text]
  -- ^ the matches' ids, oldest first
  , msOpenings :: [[Direction]]
  -- ^ the random openings drawn so far, oldest first (O3)
  }
  deriving (Show)

data NewMatchSeries = NewMatchSeries
  { nmsBestOf :: Int
  , nmsSize :: Size
  , nmsBots :: (Level, Level)
  , nmsSeed :: Maybe Int
  }
  deriving (Show)

-- | Each game's winner as a series side: 0 the human, 1 the bot.
seriesWinners :: [GameRecord] -> [Maybe Int]
seriesWinners = map (fmap (\s -> if s == Human then 0 else 1) . gameWinner)

-- | Each match's winner as an index into the series' bots.
matchSeriesWinners :: MatchSeriesRecord -> [MatchRecord] -> [Maybe Int]
matchSeriesWinners ms ms' = zipWith win [0 ..] ms'
  where
    win i m = (\p -> if p == First then firstBot i else 1 - firstBot i) <$> matchWinner m
    firstBot :: Int -> Int
    firstBot i = if even i then msFirstBot ms else 1 - msFirstBot ms

seriesTag :: Maybe (Text, Int) -> [Pair]
seriesTag t = case t of
  Nothing -> []
  Just (sid, i) -> ["series" .= object ["id" .= sid, "index" .= i]]

sideOrNull :: Maybe Side -> Value
sideOrNull = maybe Null (String . sideText)

-- | The Series object: its games (oldest first, the current last) and the
-- current game in full, with this request's bot reply.
seriesJson :: SeriesRecord -> [GameRecord] -> [PassRecord] -> Value
seriesJson sr gs botMove =
  object
    [ "id" .= srId sr
    , "bestOf" .= srBestOf sr
    , "size" .= sizeJson (srSize sr)
    , "level" .= levelId (srLevel sr)
    , "score" .= object ["human" .= h, "bot" .= b]
    , "games" .= map gameEntry gs
    , "winner" .= sideOrNull (fmap (\i -> if i == 0 then Human else Bot) (seriesWinner (srBestOf sr) ws))
    , "game" .= maybe Null (`gameJson` botMove) (lastMaybe gs)
    ]
  where
    ws = seriesWinners gs
    (h, b) = tally ws
    gameEntry g =
      object
        [ "id" .= grId g
        , "human" .= (if grHuman g == First then "first" else "second" :: Text)
        , "winner" .= sideOrNull (gameWinner g)
        ]

-- | The MatchSeries object: scores and winners as indexes into @bots@.
matchSeriesJson :: MatchSeriesRecord -> [MatchRecord] -> Value
matchSeriesJson ms matches =
  object
    [ "id" .= msId ms
    , "bestOf" .= msBestOf ms
    , "size" .= sizeJson (msSize ms)
    , "bots" .= [levelId (fst (msBots ms)), levelId (snd (msBots ms))]
    , "seed" .= msSeed ms
    , "score" .= [a, b]
    , "games" .= zipWith entry [0 :: Int ..] (zip matches ws)
    , "winner" .= seriesWinner (msBestOf ms) ws
    , "match" .= maybe Null matchJson (lastMaybe matches)
    ]
  where
    ws = matchSeriesWinners ms matches
    (a, b) = tally ws
    entry i (m, w) =
      object
        [ "id" .= mrId m
        , "first" .= (if even i then msFirstBot ms else 1 - msFirstBot ms)
        , "winner" .= w
        ]

lastMaybe :: [a] -> Maybe a
lastMaybe [] = Nothing
lastMaybe xs = Just (last xs)

parseBestOf :: Value -> Either ApiError Int
parseBestOf v = case field "bestOf" v of
  Just (Number n) | Just i <- toBoundedInteger n, i == 3 || i == 5 -> Right i
  Nothing -> Left (BadRequest "bestOf is required: 3 or 5 (R14)")
  Just _ -> Left (BadRequest "bestOf must be 3 or 5 (R14)")

-- | The NewSeries body (spec H1): @bestOf@ is required, @size@ and @level@
-- follow NewGame's rules.
parseNewSeries :: (String -> Maybe Level) -> Maybe Value -> Either ApiError NewSeries
parseNewSeries resolve (Just v@(Object _)) = do
  bo <- parseBestOf v
  case field "first" v of
    Nothing -> Right ()
    Just _ -> Left (BadRequest "a series draws who starts; NewSeries has no first (R15)")
  noTrainingField "a series" v
  ng <- parseNewGameWith resolve (Just v)
  pure (NewSeries bo (ngSize ng) (ngLevel ng))
parseNewSeries _ Nothing = Left (BadRequest "expected {\"bestOf\": 3 or 5}")
parseNewSeries _ (Just _) = Left (BadRequest "the body must be a JSON object")

-- | The NewMatchSeries body (spec B1): @bestOf@ and @bots@ (two catalogue
-- ids) are required, @size@ and @seed@ as in NewMatch.
parseNewMatchSeries :: (String -> Maybe Level) -> Maybe Value -> Either ApiError NewMatchSeries
parseNewMatchSeries resolve (Just v@(Object _)) = do
  bo <- parseBestOf v
  s <- parseSizeField v
  bots <- case field "bots" v of
    Just (Array a) | [x, y] <- foldr (:) [] a -> (,) <$> bot x <*> bot y
    _ -> Left (BadRequest "bots must be two catalogue ids")
  seed <- case field "seed" v of
    Nothing -> Right Nothing
    Just Null -> Right Nothing
    Just (Number n) | Just i <- toBoundedInteger n -> Right (Just i)
    Just _ -> Left (BadRequest "seed must be an integer")
  pure (NewMatchSeries bo s bots seed)
  where
    bot (String t) | Just l <- resolve (T.unpack t) = Right l
    bot other' = Left (BadRequest ("unknown bot " <> render other'))
parseNewMatchSeries _ Nothing = Left (BadRequest "expected {\"bestOf\": 3 or 5, \"bots\": [id, id]}")
parseNewMatchSeries _ (Just _) = Left (BadRequest "the body must be a JSON object")
