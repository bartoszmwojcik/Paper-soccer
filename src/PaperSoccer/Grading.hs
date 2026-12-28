-- | Move grades for the training mode, step 1: the grading-stability
-- experiment (brief @.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md@,
-- research note @.ai/specs/research/2026-12-26-grading-stability/@). Offline
-- research only: nothing here is used by the server or by any level's play.
--
-- Every move of a stored game gets a verdict from the level-5 search of a
-- learned model at a fixed node budget (each position searched once, with an
-- empty transposition table), the endgame solver at a fifth of that budget
-- ('S.solve', the share the former level @master@ used) and, for the only
-- moves, a ladder of weaker bots. The win chance of the side to move is
-- @sigmoid(score / 1000)@, exactly 1 or 0 for a proven result. Under schemes
-- 1 and 1b a move's drop is the mover's win chance before the move minus its
-- win chance after it, one minus the opponent's win chance in the next
-- position; under scheme 2 (#400, the browser's grading) it is the mover's
-- win chance after the engine's own move minus the one after the played
-- move, never below 0 ('Scheme2'). Everything is
-- pure and depends only on the budget, so a run gives the same rows on any
-- host.
module PaperSoccer.Grading
  ( -- * Thresholds and verdicts
    Thresholds (..)
  , defaultThresholds
  , Verdict (..)
  , verdictName
  , graded
  , Fact (..)
  , factName
  , verdictOf
  , isOnlyMove
  , Scheme (..)
  , schemeName
  , parseScheme
    -- * Positions
  , PositionEval (..)
  , evalAt
  , alternativeChance
  , solverCap
    -- * One move
  , MoveVerdict (..)
  , verdictOf'
  , verdictWith
  , suggestedAfter
    -- * The ladder
  , Rung (..)
  , ladderSeed
  , foundBy
    -- * Games
  , GameRecord (..)
  , recordOf
  , recordOfJson
  , renderGameLine
  , parseGameLine
  , gameId
  , gamePositions
    -- * Grades
  , MoveGrade (..)
  , gradeGame
  , gradeGameEvals
  , gradeGameAll
  , gradeHeader
  , renderGrade
    -- * The browser engine's JSON (@docs/engine-protocol.md@)
  , renderEval
  , parseEval
  , renderVerdict
  , renderError
  , parsePasses
  , replayPasses
  , playMove
  , lineOfPoints
  ) where

import Data.Aeson (Value, eitherDecode, parseJSONList, withObject, (.:), (.:?))
import Data.Aeson.Key qualified as Key
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.List (intercalate)
import Data.Maybe (fromMaybe, isJust)
import Data.Text qualified as T
import Data.Word (Word64)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Book (parseMoveDigits, renderMoveDigits)
import PaperSoccer.Bot (Level, Move, SearchConfig (..), SearchEval (..), chooseMove, searchOptions)
import PaperSoccer.History (Body (..), Entry (..), GameDoc (..), MatchDoc (..), PvpDoc (..), decodeEntry)
import PaperSoccer.Learned (Model)
import PaperSoccer.Search qualified as S
import PaperSoccer.SelfPlay (SearchScore (..), scorePosition)
import PaperSoccer.Sha256 (sha256Hex)
import Numeric (readHex)
import Text.Printf (printf)
import Text.Read (readMaybe)

-- Thresholds and verdicts ------------------------------------------------------------

-- | The drops in the mover's win chance that separate the verdicts (the
-- brief's starting values, to be tuned later).
data Thresholds = Thresholds
  { thBest :: !Double
  -- ^ at most this is best (or the search's own move)
  , thGood :: !Double
  -- ^ below this is good
  , thInaccuracy :: !Double
  -- ^ below this is an inaccuracy
  , thMistake :: !Double
  -- ^ below this is a mistake, from here a blunder
  , thOnly :: !Double
  -- ^ an only move: every alternative drops at least this
  }
  deriving (Eq, Show)

-- | best <= 2%, good < 5%, inaccuracy 5-10%, mistake 10-20%, blunder >= 20%;
-- an only move when every alternative drops 20% or more.
defaultThresholds :: Thresholds
defaultThresholds = Thresholds {thBest = 0.02, thGood = 0.05, thInaccuracy = 0.10, thMistake = 0.20, thOnly = 0.20}

-- | A move's verdict. 'Lost' and 'Single' are not grades.
data Verdict
  = Best
  | Good
  | Inaccuracy
  | Mistake
  | Blunder
  | -- | a proven win was available and the move gives it up
    MissedWin
  | -- | both positions are proven losses: no grade
    Lost
  | -- | the mover had one complete move: no choice, no grade
    Single
  deriving (Eq, Ord, Show, Enum, Bounded)

verdictName :: Verdict -> String
verdictName v = case v of
  Best -> "best"
  Good -> "good"
  Inaccuracy -> "inaccuracy"
  Mistake -> "mistake"
  Blunder -> "blunder"
  MissedWin -> "missed-win"
  Lost -> "lost"
  Single -> "single"

-- | Does the verdict grade the move?
graded :: Verdict -> Bool
graded v = v /= Lost && v /= Single

-- | What is proven about a position for one side.
data Fact = FactWin | FactLoss | FactOpen
  deriving (Eq, Show)

factName :: Fact -> String
factName f = case f of
  FactWin -> "W"
  FactLoss -> "L"
  FactOpen -> "-"

flipFact :: Fact -> Fact
flipFact f = case f of
  FactWin -> FactLoss
  FactLoss -> FactWin
  FactOpen -> FactOpen

-- | The verdict of a move from the mover's win chance and proven result
-- before and after it, and whether it is the search's own move. The second
-- component is set when the verdict comes from a proof, not from the drop.
-- In this order: both proven losses, 'Lost'; a proven win given up,
-- 'MissedWin'; a position that is not lost turned into a proven loss, an
-- exact 'Blunder'; otherwise the drop.
verdictOf :: Thresholds -> Bool -> (Double, Fact) -> (Double, Fact) -> (Verdict, Bool)
verdictOf th top (wb, fb) (wa, fa)
  | fb == FactLoss && fa == FactLoss = (Lost, True)
  | fb == FactWin && fa /= FactWin = (MissedWin, True)
  | fa == FactLoss = (Blunder, True)
  | top || d <= thBest th + edge = (Best, False)
  | d < thGood th - edge = (Good, False)
  | d < thInaccuracy th - edge = (Inaccuracy, False)
  | d < thMistake th - edge = (Mistake, False)
  | otherwise = (Blunder, False)
  where
    d = wb - wa

-- | Scheme 2's verdict ('Scheme2') from the mover's proven result before the
-- move, its win chance and proven result after the engine's move, and after
-- the played move. For the engine's own move the two are the same position.
verdictOf2 :: Thresholds -> Fact -> (Double, Fact) -> (Double, Fact) -> (Verdict, Bool)
verdictOf2 th fb (ws, fs) (wa, fa)
  | fa == FactLoss && (fb == FactLoss || fs == FactLoss) = (Lost, True)
  | (fb == FactWin || fs == FactWin) && fa /= FactWin = (MissedWin, True)
  | fa == FactLoss = (Blunder, True)
  | otherwise = bandOf th (max 0 (ws - wa))

-- | The verdict of a drop that is not a proof.
bandOf :: Thresholds -> Double -> (Verdict, Bool)
bandOf th d
  | d <= thBest th + edge = (Best, False)
  | d < thGood th - edge = (Good, False)
  | d < thInaccuracy th - edge = (Inaccuracy, False)
  | d < thMistake th - edge = (Mistake, False)
  | otherwise = (Blunder, False)

-- | The tolerance at a band's edge, so that a drop of exactly 2% (0.6 to
-- 0.58, not exact in binary) is best and one of exactly 20% a blunder.
edge :: Double
edge = 1e-9

-- | Which grading a run uses. 'Scheme1' is step 1 as it was measured
-- (@.ai/specs/research/2026-12-26-grading-stability/@); 'Scheme1b' is the
-- redesign of step 1b (@.ai/specs/research/2026-12-26-grading-stability-1b/@):
--
-- * a missed win only when it is proven or clear: when the position after
--   the move is not proven, it is solved again at the full budget; a proven
--   win there makes the move best, a proven loss a missed win, and with no
--   proof the move is a missed win (not exact) only when it drops at least
--   'thMistake', otherwise it gets the drop's band;
-- * an only move compares the search's own chance before the move (not a
--   solver proof) with the search's best alternative;
-- * no only-move test when the list of alternatives was cut by the safety cap.
--
-- 'Scheme2' (#400) is scheme 1b with a drop that compares like with like:
-- the mover's win chance after the engine's own move (the search's move from
-- the position before, 'peTop') minus the chance after the played move, never
-- below 0, instead of the chance before the move minus the chance after it.
-- Those were two separate searches that could reach very different depths,
-- so the drop measured the deeper search's correction rather than the move;
-- and the search's own move was best without its result ever being seen. The
-- verdicts from proofs stay first: both positions proven lost, or both moves
-- (the played one and the engine's) proven lost, 'Lost'; a proven win before
-- the move or after the engine's move given up, 'MissedWin' (with 1b's
-- recheck); a move into a proven loss, an exact 'Blunder'. The only-move test
-- is 1b's: it compares the search's own chance before the move with the
-- search's best alternative, both root searches of the same position.
data Scheme = Scheme1 | Scheme1b | Scheme2
  deriving (Eq, Show, Enum, Bounded)

schemeName :: Scheme -> String
schemeName Scheme1 = "1"
schemeName Scheme1b = "1b"
schemeName Scheme2 = "2"

parseScheme :: String -> Maybe Scheme
parseScheme t = lookup t [(schemeName x, x) | x <- [minBound .. maxBound]]

-- | The best alternative drops at least 'thOnly' from the win chance before
-- the move.
isOnlyMove :: Thresholds -> Double -> Double -> Bool
isOnlyMove th wb alt = wb - alt >= thOnly th - edge

-- Positions --------------------------------------------------------------------------

-- | One position searched at a budget, from the side to move's view.
data PositionEval = PositionEval
  { peSingle :: !Bool
  -- ^ one complete move only
  , peScore :: !Int
  -- ^ the root score of the search (a mate score when forced)
  , peChance :: !Double
  -- ^ the win chance: 1 or 0 when proven, else @sigmoid(score / 1000)@
  , peFact :: !Fact
  -- ^ proven by the solver or by the search's mate score
  , peSolved :: !Bool
  -- ^ the solver proved it
  , peEnd :: !(Maybe Int)
  -- ^ when proven, the complete moves (both sides) until the game ends
  -- under best play: the solver's ('S.solvedPlies'), else the search's mate
  -- score; 1 for a move that scores at once; 'Nothing' when not proven or
  -- not known (a single move whose game goes on)
  , peTop :: !Word64
  -- ^ the hash of the position after the search's move
  , peNodes :: !Int
  -- ^ the search's and the solver's nodes
  , peDepth :: !Int
  -- ^ the depth of the last finished iteration
  , peLine :: ![Move]
  -- ^ the engine's line: its move and up to 4 replies
  -- ('S.iterationsWithLine'); the single move, or the move that scores,
  -- when there is no search; empty when there is no move
  }
  deriving (Eq, Show)

-- | The solver's node cap at a budget: a fifth ('PaperSoccer.Bot.solverShare').
solverCap :: Int -> Int
solverCap n = n `div` 5

config :: Model -> Int -> SearchConfig
config m n = SearchConfig {scTimeMs = 1000, scNodes = n, scSolver = False, scEval = LearnedEval m, scReductions = True, scLeafOrder = False}

chanceOf :: Int -> Double
chanceOf v = 1 / (1 + exp (negate (fromIntegral v / 1000)))

mateFact :: Int -> Fact
mateFact v
  | v > S.winScore - 10000 = FactWin
  | v < 10000 - S.winScore = FactLoss
  | otherwise = FactOpen

-- | The complete moves (both sides) until the game ends, from a mate score
-- of a search from the position (@winScore - k@ for a win at ply @k@).
matePlies :: Int -> Maybe Int
matePlies v
  | v > S.winScore - 10000 = Just (S.winScore - v)
  | v < 10000 - S.winScore = Just (v + S.winScore)
  | otherwise = Nothing

withFact :: Fact -> Double -> Double
withFact f w = case f of
  FactWin -> 1
  FactLoss -> 0
  FactOpen -> w

-- | The position searched at @n@ nodes with model @m@ (the options of
-- 'chooseMove' for @search-learned:N@), plus the solver at 'solverCap', and
-- the engine's line. A position with one complete move is not searched: its
-- value is that of the position after the move ('scorePosition'), and the
-- solver does not run. A move that scores at once is a proven win. The game
-- must be on. This is the evaluation the browser engine returns
-- (@docs/engine-protocol.md@), and 'gradeGame' evaluates every position
-- with it, once.
evalAt :: Model -> Int -> B.Position -> PositionEval
evalAt m n p = case S.genMoves g of
  [] -> PositionEval True (negate S.winScore) 0 FactLoss False Nothing 0 (S.genExpanded g) 0 []
  ms@((mv0, q0) : _)
    | S.genWins g -> PositionEval False S.winScore 1 FactWin False (Just 1) (B.hash q0) (S.genExpanded g) 0 [mv0]
    | [(mv, q)] <- ms ->
        let s = scorePosition m n p
            f = if ssForced s then (if ssProb s == 1 then FactWin else FactLoss) else FactOpen
         in PositionEval True (ssScore s) (ssProb s) f False (if isJust (B.ending q) then Just 1 else Nothing) (B.hash q) (ssNodes s) (ssDepth s) [mv]
    | otherwise -> case S.iterationsWithLine (searchOptions (config m n) n) p of
        [] -> PositionEval False 0 0.5 FactOpen False Nothing 0 (S.genExpanded g) 0 []
        its ->
          let (it, replies) = last its
              sv = S.solve (solverCap n) p
              (f, solved, end) = case S.solvedProof sv of
                S.ProvenWin _ _ -> (FactWin, True, Just (S.solvedPlies sv))
                S.ProvenLoss _ _ -> (FactLoss, True, Just (S.solvedPlies sv))
                S.Unknown -> (mateFact (S.itScore it), False, matePlies (S.itScore it))
              top = case [q | (mv, q) <- ms, mv == S.itMove it] of
                q : _ -> B.hash q
                [] -> B.hash (foldl (flip B.passUnchecked) p (S.itMove it))
           in PositionEval False (S.itScore it) (withFact f (chanceOf (S.itScore it))) f solved end top (S.itNodes it + S.solvedNodes sv) (S.itDepth it) (S.itMove it : replies)
  where
    g = S.moves p

-- | The search's own win chance for the position (1 or 0 only for a mate
-- score), whatever the solver proved.
searchChance :: PositionEval -> Double
searchChance e = withFact (mateFact (peScore e)) (chanceOf (peScore e))

-- | The mover's best win chance without the move that leads to the position
-- with hash @played@: the search at @n@ nodes over every other complete move
-- ('S.iterationsAmong'), or, when one other move is left, the position
-- after it searched on its own. With the nodes spent. 'Nothing' when there
-- is no other move.
alternativeChance :: Model -> Int -> B.Position -> Word64 -> Maybe (Double, Int)
alternativeChance = alternativeChanceWith False

-- | 'alternativeChance'; with @strict@, 'Nothing' also when the move list
-- was cut by the safety cap (scheme 1b).
alternativeChanceWith :: Bool -> Model -> Int -> B.Position -> Word64 -> Maybe (Double, Int)
alternativeChanceWith strict m n p played = case rest of
  _ | strict && S.genCapped full -> Nothing
  [] -> Nothing
  [(_, q)] -> Just (after q)
  _ -> case S.iterationsAmong (searchOptions (config m n) n) (S.genExpanded full) rest p of
    [] -> Nothing
    its -> let it = last its in Just (withFact (mateFact (S.itScore it)) (chanceOf (S.itScore it)), S.itNodes it)
  where
    me = B.toMove p
    full = S.movesUntilCap S.safetyCap (const False) p
    rest = [x | x@(_, q) <- S.genMoves full, B.hash q /= played]
    after q = case B.ending q of
      Just e -> (if winner e == me then 1 else 0, S.genExpanded full)
      Nothing ->
        let s = scorePosition m n q
         in (if B.toMove q == me then ssProb s else 1 - ssProb s, S.genExpanded full + ssNodes s)

-- The ladder -------------------------------------------------------------------------

-- | A weaker bot asked whether it finds an only move. A brilliant move is an
-- only move that no deciding rung finds.
data Rung = Rung
  { rungName :: String
  , rungLevel :: Level
  , rungDecides :: Bool
  }

-- | The seed every rung plays with (it only breaks ties; the search ignores it).
ladderSeed :: Int
ladderSeed = 20261226

-- | Does the rung's move at @p@ lead to the position with hash @played@?
foundBy :: Rung -> B.Position -> Word64 -> Bool
foundBy r p played = case chooseMove (rungLevel r) ladderSeed p of
  Just mv -> B.hash (foldl (flip B.passUnchecked) p mv) == played
  Nothing -> False

-- Games ------------------------------------------------------------------------------

-- | One stored game, as a line of the games file.
data GameRecord = GameRecord
  { grSource :: String
  -- ^ @human-bot@, @human-human@ or @bot-bot@
  , grDetail :: String
  -- ^ the bot's level, @pvp@, or the two levels as @first|second@
  , grHuman :: String
  -- ^ the person's seat: @first@, @second@, @both@ or @none@
  , grSize :: Size
  , grStart :: Int
  -- ^ the first complete move chosen by a player (a match's seeded opening
  -- passes come before it)
  , grMoves :: [Move]
  }
  deriving (Eq, Show)

-- | A saved record as a game: @Right Nothing@ for a series or a record with
-- fewer than two complete moves, @Left@ for one that does not read. A move
-- still in progress at the end (left mid-bounce) is dropped.
recordOf :: Entry -> Either String (Maybe GameRecord)
recordOf e = case eBody e of
  BGame d -> build "human-bot" (T.unpack (gdLevel d)) (seatName (gdHuman d)) (gdSize d) (gdPasses d)
  BPvp d -> build "human-human" "pvp" "both" (pdSize d) (pdPasses d)
  BMatch d -> build "bot-bot" (T.unpack (mdFirst d) <> "|" <> T.unpack (mdSecond d)) "none" (mdSize d) (mdPasses d)
  _ -> Right Nothing
  where
    seatName s = if s == First then "first" else "second"
    build src detail human sz vs = do
      steps <- mapM (parseEither passStep) vs
      ds <- mapM direction steps
      ms <- splitFlagged sz ds
      let start = length (takeWhile (any snd) ms)
      if length ms < 2 then Right Nothing else Right (Just (GameRecord src detail human sz start (map (map fst) ms)))
    passStep :: Value -> Parser (((Int, Int), (Int, Int)), Bool)
    passStep = withObject "pass" $ \o -> do
      f <- o .: Key.fromString "from"
      t <- o .: Key.fromString "to"
      op <- o .:? Key.fromString "opening"
      a <- point f
      b <- point t
      pure ((a, b), fromMaybe False op)
    point = withObject "point" $ \o -> (,) <$> o .: Key.fromString "x" <*> o .: Key.fromString "y"
    direction (((x0, y0), (x1, y1)), op) = case [d | d <- allDirections, step d (x0, y0) == (x1, y1)] of
      d : _ -> Right (d, op)
      [] -> Left ("a pass from " <> show (x0, y0) <> " to " <> show (x1, y1) <> " is not one step")

-- | 'recordOf' of a saved record's bytes (a file of the server's
-- @entries/@ directory).
recordOfJson :: BL.ByteString -> Either String (Maybe GameRecord)
recordOfJson raw = eitherDecode raw >>= decodeEntry >>= recordOf

-- | Passes (with their opening flag) as complete moves from the empty board.
splitFlagged :: Size -> [(Direction, Bool)] -> Either String [[(Direction, Bool)]]
splitFlagged s = go (B.newGame s) []
  where
    go _ _ [] = Right []
    go p cur (x@(d, _) : xs) = case B.pass d p of
      Left err -> Left ("an illegal pass in the record: " <> show err)
      Right q
        | isJust (B.ending q) || B.toMove q /= B.toMove p -> (reverse (x : cur) :) <$> go q [] xs
        | otherwise -> go q (x : cur) xs

-- | @source,detail,human,size,start,moves@, the moves as direction digits
-- separated by spaces.
renderGameLine :: GameRecord -> String
renderGameLine g = intercalate "," [grSource g, grDetail g, grHuman g, sizeName (grSize g), show (grStart g), unwords (map renderMoveDigits (grMoves g))]

parseGameLine :: String -> Either String GameRecord
parseGameLine l = case splitComma l of
  [src, detail, human, sz, st, ms]
    | src `elem` ["human-bot", "human-human", "bot-bot"]
    , human `elem` ["first", "second", "both", "none"]
    , Just s <- parseSize sz
    , Just start <- readMaybe st
    , start >= 0
    , Just mvs <- traverse parseMoveDigits (words ms) ->
        Right (GameRecord src detail human s start mvs)
  _ -> Left ("expected source,detail,human,size,start,moves, got " <> show (take 80 l))
  where
    splitComma t = case break (== ',') t of
      (a, ',' : r) -> a : splitComma r
      (a, _) -> [a]

-- | The game's id in the grades: the first 12 hex digits of the sha256 of
-- its line.
gameId :: GameRecord -> String
gameId = take 12 . sha256Hex . BC.pack . renderGameLine

-- | Every position of the game, before each complete move and after the
-- last; each move must be complete and legal.
gamePositions :: GameRecord -> Either String [B.Position]
gamePositions g = go (B.newGame (grSize g)) (zip [0 :: Int ..] (grMoves g))
  where
    go p [] = Right [p]
    go p ((k, mv) : rest) = do
      q <- walk p mv
      if B.toMove q == B.toMove p && B.ending q == Nothing
        then Left ("move " <> show k <> " is not complete")
        else (p :) <$> go q rest
      where
        walk x [] = Right x
        walk x (d : ds)
          | B.ending x /= Nothing = Left ("move " <> show k <> " goes on after the game ended")
          | B.toMove x /= B.toMove p = Left ("move " <> show k <> " goes on after the turn passed")
          | otherwise = either (\e -> Left ("move " <> show k <> ": " <> show e)) (`walk` ds) (B.pass d x)

-- Grades -----------------------------------------------------------------------------

-- | One move's grade at one budget.
data MoveGrade = MoveGrade
  { mgGame :: String
  , mgK :: !Int
  -- ^ the complete move's number in the game, from 0
  , mgSide :: !Player
  , mgWho :: String
  -- ^ @human@, or the level that moved
  , mgBefore :: !Double
  , mgAfter :: !Double
  , mgFactBefore :: !Fact
  , mgFactAfter :: !Fact
  , mgSuggested :: !(Maybe Double)
  -- ^ scheme 2: the mover's win chance after the engine's move
  , mgFactSuggested :: !(Maybe Fact)
  , mgTop :: !Bool
  -- ^ the search's own move
  , mgVerdict :: !Verdict
  , mgExact :: !Bool
  -- ^ the verdict comes from a proof
  , mgAlt :: !(Maybe Double)
  -- ^ the best alternative's win chance, for a best move
  , mgOnly :: !Bool
  , mgRungs :: ![Bool]
  -- ^ which rungs find the move, for an only move
  , mgBrilliant :: !Bool
  , mgNodes :: !Int
  -- ^ the search's and the solver's nodes behind this row (under scheme 2
  -- also those of the evaluation after the engine's move)
  , mgDepth :: !Int
  }
  deriving (Eq, Show)

-- | One complete move's grade at one budget, with no game context: what
-- 'verdictOf'' returns, and what the browser engine's @verdict@ answers
-- (@docs/engine-protocol.md@).
data MoveVerdict = MoveVerdict
  { mvSide :: !Player
  -- ^ the mover
  , mvBefore :: !Double
  -- ^ the mover's win chance before the move
  , mvAfter :: !Double
  -- ^ the mover's win chance after it
  , mvFactBefore :: !Fact
  , mvFactAfter :: !Fact
  , mvSuggested :: !(Maybe Double)
  -- ^ scheme 2: the mover's win chance after the engine's move ('mvAfter'
  -- for the engine's own move); 'Nothing' under schemes 1 and 1b
  , mvFactSuggested :: !(Maybe Fact)
  , mvTop :: !Bool
  -- ^ the search's own move
  , mvVerdict :: !Verdict
  , mvExact :: !Bool
  -- ^ the verdict comes from a proof
  , mvAlt :: !(Maybe Double)
  -- ^ the best alternative's win chance, for a best move
  , mvOnly :: !Bool
  , mvNodes :: !Int
  -- ^ the nodes of the evaluation before the move, the alternatives search
  -- and the missed-win recheck (not those of the evaluation after it, nor
  -- of the one after the engine's move)
  , mvDepth :: !Int
  -- ^ the depth of the evaluation before the move
  }
  deriving (Eq, Show)

-- | The verdict of one complete move from the position before it and its
-- evaluation ('evalAt' at @n@) to the position after it and its evaluation
-- ('Nothing' when the move ended the game; otherwise 'evalAt' at @n@ of
-- that position, from its own side to move's view). The move is the one
-- from the first position to the second (it is identified by the second
-- position's hash). It combines the two evaluations ('verdictOf'), and runs
-- what only a move needs: under 'Scheme1b' the missed-win recheck (the
-- solver at the full budget on the position after the move), and, for a
-- best move that does not end the game from a position not proven lost, the
-- alternatives search ('alternativeChanceWith') and the only-move test. No
-- ladder: 'gradeGame' asks the rungs about an only move itself.
verdictOf' :: Scheme -> Thresholds -> Model -> Int -> (B.Position, PositionEval) -> (B.Position, Maybe PositionEval) -> MoveVerdict
verdictOf' scheme th m n before after = verdictWith scheme th m n before after Nothing

-- | The position after the engine's move from @p@: the complete move whose
-- position has the hash 'peTop' of @p@'s evaluation. 'Nothing' when there is
-- none (no move).
suggestedAfter :: B.Position -> PositionEval -> Maybe B.Position
suggestedAfter p e = case [q | (_, q) <- S.genMoves (S.moves p), B.hash q == peTop e] of
  q : _ -> Just q
  [] -> Nothing

-- | 'verdictOf'', with the position after the engine's move
-- ('suggestedAfter') and its evaluation ('Nothing' when that move ends the
-- game; otherwise 'evalAt' at @n@, from its own side to move's view), which
-- scheme 2 compares the played move with (#400). It is not read for the
-- engine's own move, nor under schemes 1 and 1b; under scheme 2 a move that
-- is not the engine's and comes without it is graded against the chance
-- before the move, as under 1b. Under scheme 2 the alternatives search (and
-- so the only-move test) runs for the engine's own move only: another best
-- move is as good as the engine's, which is among its alternatives.
verdictWith :: Scheme -> Thresholds -> Model -> Int -> (B.Position, PositionEval) -> (B.Position, Maybe PositionEval) -> Maybe (B.Position, Maybe PositionEval) -> MoveVerdict
verdictWith scheme th m n (p, e) (q, e') suggested =
  MoveVerdict
    { mvSide = me
    , mvBefore = peChance e
    , mvAfter = wa
    , mvFactBefore = peFact e
    , mvFactAfter = fa
    , mvSuggested = if scheme == Scheme2 then Just ws else Nothing
    , mvFactSuggested = if scheme == Scheme2 then Just fs else Nothing
    , mvTop = top
    , mvVerdict = v
    , mvExact = exact
    , mvAlt = fmap fst alt
    , mvOnly = only
    , mvNodes = peNodes e + maybe 0 snd alt + recheckNodes
    , mvDepth = peDepth e
    }
  where
    me = B.toMove p
    -- the mover's chance and proven result in a position after one of its moves
    mine (x, ex) = case (B.ending x, ex) of
      (Just end, _) -> if winner end == me then (1, FactWin) else (0, FactLoss)
      (Nothing, Just y)
        | B.toMove x /= me -> (1 - peChance y, flipFact (peFact y))
        | otherwise -> (peChance y, peFact y)
      (Nothing, Nothing) -> (0.5, FactOpen)
    (wa, fa) = mine (q, e')
    played = B.hash q
    top = peTop e == played
    -- scheme 2: the result of the engine's move
    (ws, fs)
      | top = (wa, fa)
      | otherwise = maybe (peChance e, peFact e) mine suggested
    strict = scheme /= Scheme1
    base
      | peSingle e = (Single, False)
      | scheme == Scheme2 = verdictOf2 th (peFact e) (ws, fs) (wa, fa)
      | otherwise = verdictOf th top (peChance e, peFact e) (wa, fa)
    -- schemes 1b and 2: a missed win must be proven or clear
    ((v, exact), recheckNodes) = case base of
      (MissedWin, _)
        | strict, fa == FactOpen, B.ending q == Nothing ->
            let sv = S.solve n q
                turn = B.toMove q == me
                fact' = case S.solvedProof sv of
                  S.ProvenWin _ _ -> if turn then FactWin else FactLoss
                  S.ProvenLoss _ _ -> if turn then FactLoss else FactWin
                  S.Unknown -> FactOpen
                again (w, f)
                  | scheme == Scheme2 = verdictOf2 th (peFact e) (ws, fs) (w, f)
                  | otherwise = verdictOf th top (peChance e, peFact e) (w, f)
                verdict' = case fact' of
                  FactWin -> again (1, FactWin)
                  FactLoss -> (MissedWin, True)
                  FactOpen
                    -- the win given up is proven: the reference is 1
                    | (if scheme == Scheme2 then 1 else peChance e) - wa >= thMistake th - edge -> (MissedWin, False)
                    | scheme == Scheme2 -> bandOf th (1 - wa)
                    | otherwise -> verdictOf th top (peChance e, FactOpen) (wa, FactOpen)
             in (verdict', S.solvedNodes sv)
      _ -> (base, 0)
    tryAlt = v == Best && B.ending q == Nothing && peFact e /= FactLoss && (scheme /= Scheme2 || top)
    alt = if tryAlt then alternativeChanceWith strict m n p played else Nothing
    beforeForOnly = if strict then searchChance e else peChance e
    only = maybe False (isOnlyMove th beforeForOnly . fst) alt

-- | Every complete move of the game from 'grStart' on, at budget @n@: each
-- position evaluated once ('evalAt'), each move graded from the evaluations
-- before and after it ('verdictOf''). The position after a move is the next
-- move's position before it; its nodes count on the move made from it (the
-- last position's on the last move). An only move is asked of every rung;
-- with no rungs (@bot-tune grade --no-ladder@, the browser's grading) no
-- weaker bot runs and nothing is brilliant.
gradeGame :: Scheme -> Thresholds -> Model -> Int -> [Rung] -> GameRecord -> Either String [MoveGrade]
gradeGame scheme th m n rungs g = fst <$> gradeGameEvals scheme th m n rungs g

-- | 'gradeGame', with the evaluations of the positions it graded from: the
-- position before each graded move and the one after the last, with the
-- position's number (the complete moves before it) and 'Nothing' for a
-- position where the game is over.
gradeGameEvals :: Scheme -> Thresholds -> Model -> Int -> [Rung] -> GameRecord -> Either String ([MoveGrade], [(Int, B.Position, Maybe PositionEval)])
gradeGameEvals scheme th m n rungs g = (\(rows, evs, _) -> (rows, evs)) <$> gradeGameAll scheme th m n rungs g

-- | 'gradeGameEvals', with (scheme 2) the evaluations after the engine's
-- move: for each graded move that is not the engine's, its number, the
-- position after the engine's move from the position before it, and its
-- evaluation ('Nothing' when that move ends the game). The engine's move is
-- the first move of the evaluation's line, so the position is the one
-- 'suggestedAfter' finds. Empty under schemes 1 and 1b.
gradeGameAll :: Scheme -> Thresholds -> Model -> Int -> [Rung] -> GameRecord -> Either String ([MoveGrade], [(Int, B.Position, Maybe PositionEval)], [(Int, B.Position, Maybe PositionEval)])
gradeGameAll scheme th m n rungs g = do
  ps <- gamePositions g
  let evs = [if isJust (B.ending p) then Nothing else Just (evalAt m n p) | p <- ps]
      steps = drop (grStart g) (zip3 [0 :: Int ..] (zip ps (drop 1 ps)) (zip evs (drop 1 evs)))
      lastK = length ps - 2
      sugg = [(k, s, if isJust (B.ending s) then Nothing else Just (evalAt m n s)) | scheme == Scheme2, (k, (p, q), (Just e, _)) <- steps, peTop e /= B.hash q, mv : _ <- [peLine e], let s = foldl (flip B.passUnchecked) p mv]
      suggOf k = case [(s, x) | (k', s, x) <- sugg, k' == k] of
        y : _ -> Just y
        [] -> Nothing
  pure ([grade k p q e e' (suggOf k) (k == lastK) | (k, (p, q), (Just e, e')) <- steps], drop (grStart g) (zip3 [0 ..] ps evs), sugg)
  where
    gid = gameId g
    who side
      | grHuman g == "both" = "human"
      | grHuman g == "first" = if side == First then "human" else grDetail g
      | grHuman g == "second" = if side == Second then "human" else grDetail g
      | otherwise = case break (== '|') (grDetail g) of
          (a, '|' : b) -> if side == First then a else b
          _ -> grDetail g
    grade k p q e e' sg isLast =
      let r = verdictWith scheme th m n (p, e) (q, e') sg
          suggNodes = maybe 0 (maybe 0 peNodes . snd) sg
          nextNodes = case (B.ending q, e') of
            (Nothing, Just x) -> peNodes x
            _ -> 0
          played = B.hash q
          found = if mvOnly r then [foundBy rung p played | rung <- rungs] else []
          brilliant = mvOnly r && not (null rungs) && and [not f | (rung, f) <- zip rungs found, rungDecides rung]
       in MoveGrade
            { mgGame = gid
            , mgK = k
            , mgSide = mvSide r
            , mgWho = who (mvSide r)
            , mgBefore = mvBefore r
            , mgAfter = mvAfter r
            , mgFactBefore = mvFactBefore r
            , mgFactAfter = mvFactAfter r
            , mgSuggested = mvSuggested r
            , mgFactSuggested = mvFactSuggested r
            , mgTop = mvTop r
            , mgVerdict = mvVerdict r
            , mgExact = mvExact r
            , mgAlt = mvAlt r
            , mgOnly = mvOnly r
            , mgRungs = found
            , mgBrilliant = brilliant
            , mgNodes = mvNodes r + suggNodes + (if isLast then nextNodes else 0)
            , mgDepth = mvDepth r
            }

gradeHeader :: String
gradeHeader = "game,k,side,who,before,after,fact_before,fact_after,top,verdict,exact,alt,only,rungs,brilliant,nodes,depth,suggested,fact_suggested"

-- | One CSV row; chances with 6 decimals, the rungs as one digit each; the
-- last two columns empty under schemes 1 and 1b.
renderGrade :: MoveGrade -> String
renderGrade r =
  intercalate
    ","
    [ mgGame r
    , show (mgK r)
    , if mgSide r == First then "1" else "2"
    , mgWho r
    , printf "%.6f" (mgBefore r)
    , printf "%.6f" (mgAfter r)
    , factName (mgFactBefore r)
    , factName (mgFactAfter r)
    , bit (mgTop r)
    , verdictName (mgVerdict r)
    , bit (mgExact r)
    , maybe "" (printf "%.6f") (mgAlt r)
    , bit (mgOnly r)
    , map (\b -> if b then '1' else '0') (mgRungs r)
    , bit (mgBrilliant r)
    , show (mgNodes r)
    , show (mgDepth r)
    , maybe "" (printf "%.6f") (mgSuggested r)
    , maybe "" factName (mgFactSuggested r)
    ]
  where
    bit b = if b then "1" else "0"

-- The browser engine's JSON ---------------------------------------------------------

-- | The line as the points the ball visits: each move as the @to@ of each of
-- its passes in order, the first move from the ball's point in @p@.
lineOfPoints :: B.Position -> [Move] -> [[Point]]
lineOfPoints p = go (B.ball p)
  where
    go _ [] = []
    go pt (mv : rest) =
      let pts = drop 1 (scanl (flip step) pt mv)
       in pts : go (if null pts then pt else last pts) rest

-- | The Eval of @docs/engine-protocol.md@ for position @p@: the evaluation
-- ('evalAt') from the side to move's view, or @{"ok":true,"ended":true,...}@
-- when the game is over (then the evaluation is not read).
renderEval :: B.Position -> Maybe PositionEval -> String
renderEval p me = case (B.ending p, me) of
  (Just e, _) -> jsonObject [("ok", "true"), ("ended", "true"), ("winner", jsonString (playerName (winner e)))]
  (Nothing, Nothing) -> renderError "no evaluation"
  (Nothing, Just e) ->
    jsonObject
      [ ("ok", "true")
      , ("ended", "false")
      , ("toMove", jsonString (playerName (B.toMove p)))
      , ("single", jsonBool (peSingle e))
      , ("score", show (peScore e))
      , ("chance", printf "%.6f" (peChance e))
      , ("fact", jsonString (factName (peFact e)))
      , ("solved", jsonBool (peSolved e))
      , ("endIn", maybe "null" show (peEnd e))
      , ("top", jsonString (printf "%016x" (peTop e)))
      , ("nodes", show (peNodes e))
      , ("depth", show (peDepth e))
      , ("line", "[" <> intercalate "," ["[" <> intercalate "," (map jsonPoint mv) <> "]" | mv <- lineOfPoints p (peLine e)] <> "]")
      ]
  where
    jsonPoint (x, y) = "{\"x\":" <> show x <> ",\"y\":" <> show y <> "}"

-- | An Eval back from its JSON (as 'renderEval' wrote it): 'Nothing' for a
-- position where the game is over. The chance is not read but computed
-- again from the score and the fact, exactly as 'evalAt' computes it, so a
-- verdict from parsed evaluations equals one from the evaluations
-- themselves. The line is not read (empty).
parseEval :: BL.ByteString -> Either String (Maybe PositionEval)
parseEval raw = eitherDecode raw >>= parseEither (withObject "Eval" body)
  where
    body o = do
      ok <- o .: Key.fromString "ok"
      if not ok
        then fail "the evaluation is an error"
        else do
          ended <- o .: Key.fromString "ended"
          if ended
            then pure Nothing
            else do
              single <- o .: Key.fromString "single"
              score <- o .: Key.fromString "score"
              fact <- o .: Key.fromString "fact" >>= factOf
              solved <- o .: Key.fromString "solved"
              end <- o .:? Key.fromString "endIn"
              top <- o .: Key.fromString "top" >>= hexOf
              nodes <- o .: Key.fromString "nodes"
              depth <- o .: Key.fromString "depth"
              pure (Just (PositionEval single score (withFact fact (chanceOf score)) fact solved end top nodes depth []))
    factOf :: String -> Parser Fact
    factOf t = maybe (fail ("fact " <> show t)) pure (lookup t [(factName f, f) | f <- [FactWin, FactLoss, FactOpen]])
    hexOf :: String -> Parser Word64
    hexOf t
      | length t == 16, [(w, "")] <- readHex t = pure w
      | otherwise = fail ("top " <> show t <> " is not 16 hex digits")

-- | The Verdict of @docs/engine-protocol.md@: move number @k@ (the complete
-- moves before it) and its 'MoveVerdict'.
renderVerdict :: Int -> MoveVerdict -> String
renderVerdict k r =
  jsonObject
    [ ("ok", "true")
    , ("k", show k)
    , ("side", jsonString (playerName (mvSide r)))
    , ("verdict", jsonString (verdictName (mvVerdict r)))
    , ("exact", jsonBool (mvExact r))
    , ("before", printf "%.6f" (mvBefore r))
    , ("after", printf "%.6f" (mvAfter r))
    , ("suggested", maybe "null" (printf "%.6f") (mvSuggested r))
    , ("factBefore", jsonString (factName (mvFactBefore r)))
    , ("factAfter", jsonString (factName (mvFactAfter r)))
    , ("factSuggested", maybe "null" (jsonString . factName) (mvFactSuggested r))
    , ("top", jsonBool (mvTop r))
    , ("alt", maybe "null" (printf "%.6f") (mvAlt r))
    , ("only", jsonBool (mvOnly r))
    , ("nodes", show (mvNodes r))
    , ("depth", show (mvDepth r))
    ]

-- | @{"ok":false,"error":...}@.
renderError :: String -> String
renderError e = jsonObject [("ok", "false"), ("error", jsonString e)]

-- | A JSON array of passes (the Game's pass objects): the @from@ and @to@ of
-- each, other fields ignored.
parsePasses :: BL.ByteString -> Either String [(Point, Point)]
parsePasses raw = eitherDecode raw >>= parseEither (\v -> parseJSONList v >>= mapM passPoints)
  where
    passPoints = withObject "pass" $ \o -> (,) <$> (o .: Key.fromString "from" >>= point) <*> (o .: Key.fromString "to" >>= point)
    point = withObject "point" $ \o -> (,) <$> o .: Key.fromString "x" <*> o .: Key.fromString "y"

-- | The position after the passes from the empty board of size @s@: each
-- pass must start at the ball and be one legal step. With the number of
-- complete moves played, and whether the passes end at the start of a move
-- (no pass yet of the player to move, or the game over).
replayPasses :: Size -> [(Point, Point)] -> Either String (B.Position, Int, Bool)
replayPasses s = go (B.newGame s) 0 True (0 :: Int)
  where
    go p k atStart _ [] = Right (p, k, atStart)
    go p k _ i ((a, b) : rest) = do
      q <- passFrom i p a b
      let turned = isJust (B.ending q) || B.toMove q /= B.toMove p
      go q (if turned then k + 1 else k) turned (i + 1) rest

-- | The position after one complete move from @p@, given as its passes'
-- points: every pass starts at the ball and is legal, the move goes on
-- until the turn passes or the game ends, and stops there.
playMove :: B.Position -> [(Point, Point)] -> Either String B.Position
playMove p0 [] = if isJust (B.ending p0) then Left "the game is over" else Left "the move has no pass"
playMove p0 xs = go p0 (0 :: Int) xs
  where
    go p _ []
      | isJust (B.ending p) || B.toMove p /= B.toMove p0 = Right p
      | otherwise = Left "the move is not complete"
    go p i ((a, b) : rest)
      | isJust (B.ending p) = Left "the move goes on after the game ended"
      | B.toMove p /= B.toMove p0 = Left "the move goes on after the turn passed"
      | otherwise = passFrom i p a b >>= \q -> go q (i + 1) rest

passFrom :: Int -> B.Position -> Point -> Point -> Either String B.Position
passFrom i p a b
  | a /= B.ball p = Left ("pass " <> show i <> " starts at " <> show a <> ", not at the ball " <> show (B.ball p))
  | otherwise = case [d | d <- allDirections, step d a == b] of
      d : _ -> either (\e -> Left ("pass " <> show i <> ": " <> show e)) Right (B.pass d p)
      [] -> Left ("pass " <> show i <> " from " <> show a <> " to " <> show b <> " is not one step")

playerName :: Player -> String
playerName pl = if pl == First then "first" else "second"

jsonBool :: Bool -> String
jsonBool b = if b then "true" else "false"

jsonObject :: [(String, String)] -> String
jsonObject kvs = "{" <> intercalate "," [jsonString k <> ":" <> v | (k, v) <- kvs] <> "}"

jsonString :: String -> String
jsonString t = "\"" <> concatMap esc t <> "\""
  where
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc ch
      | ch < ' ' = printf "\\u%04x" (fromEnum ch)
      | otherwise = [ch]
