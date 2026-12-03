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
  , PassRecord (..)
  , Side (..)
  , NewGame (..)
  , defaultNewGame
  , startGame
  , humanPass
  , resign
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
  ) where

import Data.Aeson (Value (..), object, (.=))
import Data.Aeson.Types (Pair)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Maybe (isJust)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), CatalogueEntry (..), Level (..), SearchConfig (..), SearchEval (..), catalogue, chooseMove, defaultLevel, groupName, levelById, levels)
import PaperSoccer.Readable qualified as R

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
  }
  deriving (Show)

data NewGame = NewGame
  { ngSize :: Size
  , ngLevel :: Level
  , ngFirst :: Side
  }
  deriving (Show)

defaultNewGame :: NewGame
defaultNewGame = NewGame Size10x8 defaultLevel Human

data ApiError
  = BadRequest Text
  | NotFound Text
  | Rejected PassError
  | NotANeighbour
  | BotNoMove
  -- ^ the bot played no pass on a live match position (#89)
  deriving (Eq, Show)

errorStatus :: ApiError -> Int
errorStatus e = case e of
  BadRequest _ -> 400
  NotFound _ -> 404
  Rejected _ -> 409
  NotANeighbour -> 409
  BotNoMove -> 500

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
humanPassOnly to g
  | grResigned g = Left (Rejected GameOver)
  | otherwise = do
      let pos = grPosition g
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
  | otherwise = Right g {grResigned = True}

-- Bot against bot (creator mode, E16) --------------------------------------------

-- | One pass of a match, by seat.
data SeatPass = SeatPass
  { spFrom :: Point
  , spTo :: Point
  , spBy :: Player
  , spMove :: Int
  , spBounce :: Bool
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
    }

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
            , mrPasses = SeatPass (R.ball pos) (R.ball p') (R.toMove pos) (mrMove m0) bounce : mrPasses acc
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
  -- creator mode only: @search-learned-g3:N@. @search-learned:N@ is not in the
  -- catalogue yet (E33), so 'PaperSoccer.Ladder.catalogueLevel' refuses it
  LearnedEval _ -> ["evaluation" .= ("learned" :: Text)]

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
  object
    [ "id" .= grId g
    , "size" .= sizeJson (R.size pos)
    , "level" .= levelId (grLevel g)
    , "human" .= (if grHuman g == First then "first" else "second" :: Text)
    , "turn" .= (if isOver g then Null else String (sideText (sideOf g (R.toMove pos))))
    , "inMove" .= (not (isOver g) && inMove)
    , "ball" .= pointJson (R.ball pos)
    , "legal" .= (if humansTurn then map (pointJson . (`step` R.ball pos)) (R.legalPasses pos) else [])
    , "passes" .= map passJson (reverse (grPasses g))
    , "botMove" .= map passJson botMove
    , "result" .= resultJson g
    ]
  where
    pos = grPosition g
    humansTurn = not (isOver g) && R.toMove pos == grHuman g
    inMove = case grPasses g of
      (p : _) -> prBounce p
      [] -> False

seatText :: Player -> Text
seatText First = "first"
seatText Second = "second"

seatPassJson :: SeatPass -> Value
seatPassJson p =
  object
    [ "from" .= pointJson (spFrom p)
    , "to" .= pointJson (spTo p)
    , "by" .= seatText (spBy p)
    , "move" .= spMove p
    , "bounce" .= spBounce p
    ]

-- | The Match object (spec M1).
matchJson :: MatchRecord -> Value
matchJson m =
  object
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
errorJson e = object ["error" .= object (["code" .= code, "message" .= message] <> reason)]
  where
    (code, reason, message) = case e of
      BadRequest m -> ("bad-request" :: Text, [], m)
      NotFound m -> ("not-found", [], m)
      NotANeighbour -> ("illegal-pass", ["reason" .= ("not-neighbour" :: Text)], "the ball can only pass to a neighbouring point (R02)")
      BotNoMove -> ("bot-no-move", [], "the bot found no move in a match that is not over")
      Rejected GameOver -> ("game-over", [], describe GameOver)
      Rejected NotYourTurn -> ("not-your-turn", [], describe NotYourTurn)
      Rejected r -> ("illegal-pass", ["reason" .= reasonText r], describe r)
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
-- public levels are accepted.
parseNewGame :: Maybe Value -> Either ApiError NewGame
parseNewGame = parseNewGameWith levelById

-- | 'parseNewGame' with the given level resolver: 'levelById' with creator
-- mode off, @Ladder.catalogueLevel@ with it on (spec S3, C4).
parseNewGameWith :: (String -> Maybe Level) -> Maybe Value -> Either ApiError NewGame
parseNewGameWith _ Nothing = Right defaultNewGame
parseNewGameWith resolve (Just v@(Object _)) = NewGame <$> size <*> level <*> first
  where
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
