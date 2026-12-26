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
-- @sigmoid(score / 1000)@, exactly 1 or 0 for a proven result. A move's drop
-- is the mover's win chance before the move minus its win chance after it,
-- one minus the opponent's win chance in the next position. Everything is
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
  , evalPosition
  , alternativeChance
  , solverCap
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
  , gradeHeader
  , renderGrade
  ) where

import Data.Aeson (Value, eitherDecode, withObject, (.:), (.:?))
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
data Scheme = Scheme1 | Scheme1b
  deriving (Eq, Show, Enum, Bounded)

schemeName :: Scheme -> String
schemeName Scheme1 = "1"
schemeName Scheme1b = "1b"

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
  , peTop :: !Word64
  -- ^ the hash of the position after the search's move
  , peNodes :: !Int
  -- ^ the search's and the solver's nodes
  , peDepth :: !Int
  -- ^ the depth of the last finished iteration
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

withFact :: Fact -> Double -> Double
withFact f w = case f of
  FactWin -> 1
  FactLoss -> 0
  FactOpen -> w

-- | The position searched at @n@ nodes with model @m@ (the options of
-- 'chooseMove' for @search-learned:N@), plus the solver at 'solverCap'. A
-- position with one complete move is not searched: its value is that of the
-- position after the move ('scorePosition'), and the solver does not run. A
-- move that scores at once is a proven win. The game must be on.
evalPosition :: Model -> Int -> B.Position -> PositionEval
evalPosition m n p = case S.genMoves g of
  [] -> PositionEval True (negate S.winScore) 0 FactLoss False 0 (S.genExpanded g) 0
  ms@((_, q0) : _)
    | S.genWins g -> PositionEval False S.winScore 1 FactWin False (B.hash q0) (S.genExpanded g) 0
    | [(_, q)] <- ms ->
        let s = scorePosition m n p
            f = if ssForced s then (if ssProb s == 1 then FactWin else FactLoss) else FactOpen
         in PositionEval True (ssScore s) (ssProb s) f False (B.hash q) (ssNodes s) (ssDepth s)
    | otherwise -> case S.bestAtBudget (searchOptions (config m n) n) p of
        Nothing -> PositionEval False 0 0.5 FactOpen False 0 (S.genExpanded g) 0
        Just it ->
          let sv = S.solve (solverCap n) p
              (f, solved) = case S.solvedProof sv of
                S.ProvenWin _ _ -> (FactWin, True)
                S.ProvenLoss _ _ -> (FactLoss, True)
                S.Unknown -> (mateFact (S.itScore it), False)
              top = case [q | (mv, q) <- ms, mv == S.itMove it] of
                q : _ -> B.hash q
                [] -> B.hash (foldl (flip B.passUnchecked) p (S.itMove it))
           in PositionEval False (S.itScore it) (withFact f (chanceOf (S.itScore it))) f solved top (S.itNodes it + S.solvedNodes sv) (S.itDepth it)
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
  -- ^ the search's and the solver's nodes behind this row
  , mgDepth :: !Int
  }
  deriving (Eq, Show)

-- | Every complete move of the game from 'grStart' on, at budget @n@. The
-- position after a move is the next move's position before it, so each
-- position is searched once; its nodes count on the move made from it (the
-- last position's on the last move). A best move that does not end the
-- game, from a position not proven lost, gets the alternative search; an
-- only move is asked of every rung.
gradeGame :: Scheme -> Thresholds -> Model -> Int -> [Rung] -> GameRecord -> Either String [MoveGrade]
gradeGame scheme th m n rungs g = do
  ps <- gamePositions g
  let evs = [if isJust (B.ending p) then Nothing else Just (evalPosition m n p) | p <- ps]
      steps = drop (grStart g) (zip3 [0 :: Int ..] (zip ps (drop 1 ps)) (zip evs (drop 1 evs)))
      lastK = length ps - 2
  pure [grade k p q e e' (k == lastK) | (k, (p, q), (Just e, e')) <- steps]
  where
    gid = gameId g
    who side
      | grHuman g == "both" = "human"
      | grHuman g == "first" = if side == First then "human" else grDetail g
      | grHuman g == "second" = if side == Second then "human" else grDetail g
      | otherwise = case break (== '|') (grDetail g) of
          (a, '|' : b) -> if side == First then a else b
          _ -> grDetail g
    grade k p q e e' isLast =
      let me = B.toMove p
          (wa, fa, nextNodes) = case (B.ending q, e') of
            (Just end, _) -> if winner end == me then (1, FactWin, 0) else (0, FactLoss, 0)
            (Nothing, Just x)
              | B.toMove q /= me -> (1 - peChance x, flipFact (peFact x), peNodes x)
              | otherwise -> (peChance x, peFact x, peNodes x)
            (Nothing, Nothing) -> (0.5, FactOpen, 0)
          played = B.hash q
          top = peTop e == played
          base
            | peSingle e = (Single, False)
            | otherwise = verdictOf th top (peChance e, peFact e) (wa, fa)
          -- scheme 1b: a missed win must be proven or clear
          ((v, exact), recheckNodes) = case (scheme, base) of
            (Scheme1b, (MissedWin, _))
              | fa == FactOpen, B.ending q == Nothing ->
                  let sv = S.solve n q
                      mine = B.toMove q == me
                      fact' = case S.solvedProof sv of
                        S.ProvenWin _ _ -> if mine then FactWin else FactLoss
                        S.ProvenLoss _ _ -> if mine then FactLoss else FactWin
                        S.Unknown -> FactOpen
                      verdict' = case fact' of
                        FactWin -> verdictOf th top (peChance e, peFact e) (1, FactWin)
                        FactLoss -> (MissedWin, True)
                        FactOpen
                          | peChance e - wa >= thMistake th - edge -> (MissedWin, False)
                          | otherwise -> verdictOf th top (peChance e, FactOpen) (wa, FactOpen)
                   in (verdict', S.solvedNodes sv)
            _ -> (base, 0)
          tryAlt = v == Best && B.ending q == Nothing && peFact e /= FactLoss
          alt = if tryAlt then alternativeChanceWith (scheme == Scheme1b) m n p played else Nothing
          beforeForOnly = if scheme == Scheme1b then searchChance e else peChance e
          only = maybe False (isOnlyMove th beforeForOnly . fst) alt
          found = if only then [foundBy r p played | r <- rungs] else []
          brilliant = only && and [not f | (r, f) <- zip rungs found, rungDecides r]
       in MoveGrade
            { mgGame = gid
            , mgK = k
            , mgSide = me
            , mgWho = who me
            , mgBefore = peChance e
            , mgAfter = wa
            , mgFactBefore = peFact e
            , mgFactAfter = fa
            , mgTop = top
            , mgVerdict = v
            , mgExact = exact
            , mgAlt = fmap fst alt
            , mgOnly = only
            , mgRungs = found
            , mgBrilliant = brilliant
            , mgNodes = peNodes e + maybe 0 snd alt + recheckNodes + (if isLast then nextNodes else 0)
            , mgDepth = peDepth e
            }

gradeHeader :: String
gradeHeader = "game,k,side,who,before,after,fact_before,fact_after,top,verdict,exact,alt,only,rungs,brilliant,nodes,depth"

-- | One CSV row; chances with 6 decimals, the rungs as one digit each.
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
    ]
  where
    bit b = if b then "1" else "0"
