{-# LANGUAGE BangPatterns #-}

-- | Measuring bot strength (E06, spec @.ai/specs/2026-11-28-stronger-bot-level.md@,
-- phase 0): a tactical suite of trap positions, case mining from games, and a
-- seeded round robin with a win matrix and Elo estimates. Shared by the test
-- suite and the offline @bot-tune@ tool.
--
-- Everything here is pure except 'parMapIO', which only evaluates pure
-- results on several cores.
module PaperSoccer.Ladder
  ( -- * Exhaustive move generation
    exhaustiveMoves
    -- * Trap safety
  , trapHorizon
  , proofCap
  , forcedWin
  , safeMoves
    -- * Tactical cases
  , TacticCase (..)
  , casePosition
  , isSafeChoice
  , verifyCase
  , tacticalScore
  , parseCases
  , renderCase
  , parsePasses
  , renderPasses
  , mineGame
  , moveStarts
    -- * Games and the round robin
  , GameRecord (..)
  , playGame
  , playGameRecord
  , Matrix
  , roundRobin
  , eloEstimates
  , renderMatrix
  , parseLevel
  , catalogueLevel
    -- * Tuning the evaluation
  , selfPlayPositions
  , texelError
  , fitWeights
    -- * Running on several cores
  , parMapIO
  , parForIO
  ) where

import Control.Concurrent (forkIO, getNumCapabilities, modifyMVar, newEmptyMVar, newMVar, putMVar, takeMVar)
import Control.Exception qualified as X
import Data.Char (isDigit, isSpace)
import Data.List (intercalate, sortOn, stripPrefix)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust, isNothing, mapMaybe)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (AccessConfig (..), Algorithm (..), Level (..), Move, PhaseConfig (..), SearchConfig (..), SearchEval (..), catalogue, ceId, chooseMove, defaultAccess, defaultPhase, defaultSafeRows, evaluate, levelById, masterLevel, mctsLevel, strongLevel)
import PaperSoccer.Eval (Weights, featureList, features, fittedWeights, fromWeightList, handWeights, weightList)
import PaperSoccer.Learned.G3 qualified as G3
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.Learned.MlpG3 qualified as MlpG3
import PaperSoccer.Learned.Release (releaseModel)
import PaperSoccer.MoveFeatures (handMoveQWeights, handMovesWeights)
import Text.Printf (printf)
import Text.Read (readMaybe)

-- Exhaustive move generation -----------------------------------------------------

-- | Every complete move for the player to move, one per distinct end position,
-- with no cap on the list itself: the search spends at most @budget@ expanded
-- positions and gives 'Nothing' when it would need more. Returns the budget
-- left. When a finished move satisfies @stop@ it returns at once with just
-- that move (use @const False@ for the whole list).
exhaustiveMoves :: (B.Position -> Bool) -> Int -> B.Position -> Maybe ([(Move, B.Position)], Int)
exhaustiveMoves stop budget root
  | isJust (B.ending root) = Just ([], budget)
  | otherwise = go budget Set.empty [([], root)] []
  where
    me = B.toMove root
    finished q = isJust (B.ending q) || B.toMove q /= me
    go !n _ [] acc = Just (dedupe acc, n)
    go !n seen ((path, p) : rest) acc
      | n <= 0 = Nothing
      | otherwise =
          let kids = [(d : path, B.passUnchecked d p) | d <- B.legalPasses p]
              done = [k | k@(_, q) <- kids, finished q]
              open = [k | k@(_, q) <- kids, not (finished q), not (Set.member (B.stateKey q) seen)]
              seen' = foldl' (\s (_, q) -> Set.insert (B.stateKey q) s) seen open
           in case [k | k@(_, q) <- done, stop q] of
                ((path', q) : _) -> Just ([(reverse path', q)], n - 1)
                [] -> go (n - 1) seen' (open ++ rest) (done ++ acc)
    dedupe ms = Map.elems (Map.fromListWith (\_ old -> old) [(B.stateKey q, (reverse path, q)) | (path, q) <- reverse ms])

-- Trap safety ----------------------------------------------------------------------

-- | How far the safety check looks, in the opponent's complete moves. At 1 a
-- move is unsafe when the opponent has a reply that scores, or after which
-- every move of ours loses at once (stuck or an own goal): R11c's "scores or
-- leaves the bot stuck".
trapHorizon :: Int
trapHorizon = 1

-- | The expanded-position budget for one case's proof (spec: about 10^7).
proofCap :: Int
proofCap = 10000000

-- | Can the player to move force a win within @k@ of their own complete
-- moves (k >= 1)? A move wins when it ends the game in the mover's favour,
-- or when every reply loses at once or (for k > 1) runs into a forced win
-- within @k - 1@. 'Nothing' when the budget runs out; otherwise the answer
-- and the budget left.
forcedWin :: Int -> Int -> B.Position -> Maybe (Bool, Int)
forcedWin k budget p = do
  (ms, n1) <- exhaustiveMoves (wonBy me) budget p
  -- refutations first: the moves that land nearest the goal it attacks
  anyM n1 (byScore me ms) $ \n (_, q) -> case B.ending q of
    Just e -> Just (winner e == me, n)
    Nothing -> defenceFails n q
  where
    me = B.toMove p
    -- the opponent to move at q: does every reply lose?
    defenceFails n q = do
      let holds q2 = B.ending q2 == Nothing
      (rs, n2) <- exhaustiveMoves (if k <= 1 then holds else wonBy (other me)) n q
      allM n2 (byScore (other me) rs) $ \n' (_, q2) -> case B.ending q2 of
        Just e -> Just (winner e == me, n')
        Nothing
          | k <= 1 -> Just (False, n')
          | otherwise -> forcedWin (k - 1) n' q2

wonBy :: Player -> B.Position -> Bool
wonBy pl q = fmap winner (B.ending q) == Just pl

byScore :: Player -> [(Move, B.Position)] -> [(Move, B.Position)]
byScore pl = map snd . sortOn fst . map (\x@(_, q) -> (negate (evaluate pl q), x))

anyM :: Int -> [a] -> (Int -> a -> Maybe (Bool, Int)) -> Maybe (Bool, Int)
anyM n [] _ = Just (False, n)
anyM n (x : xs) f = do
  (b, n') <- f n x
  if b then Just (True, n') else anyM n' xs f

allM :: Int -> [a] -> (Int -> a -> Maybe (Bool, Int)) -> Maybe (Bool, Int)
allM n [] _ = Just (True, n)
allM n (x : xs) f = do
  (b, n') <- f n x
  if b then allM n' xs f else Just (False, n')

-- | The safe moves of the player to move, and every move: a move is safe
-- when it wins, or when it does not lose at once and the opponent cannot
-- force a win within 'trapHorizon' moves after it (see 'forcedWin'). 'Nothing' when the
-- budget is not enough for a proof.
safeMoves :: Int -> B.Position -> Maybe ([(Move, B.Position)], [(Move, B.Position)])
safeMoves budget p = do
  (ms, n0) <- exhaustiveMoves (const False) budget p
  let check (n, acc) x@(_, q) = case B.ending q of
        Just e -> Just (n, if winner e == me then x : acc else acc)
        Nothing -> do
          (oppWins, n') <- forcedWin trapHorizon n q
          Just (n', if oppWins then acc else x : acc)
  (_, safe) <- foldlM check (n0, []) ms
  Just (reverse safe, ms)
  where
    me = B.toMove p
    foldlM f z xs = foldl (\acc x -> acc >>= \a -> f a x) (Just z) xs

-- Tactical cases ----------------------------------------------------------------

-- | A trap position: the passes that reach it and the moves that avoid every
-- trap within 'trapHorizon'. At least one other move is unsafe.
data TacticCase = TacticCase
  { tcName :: String
  , tcSize :: Size
  , tcHistory :: [Direction]
  , tcSafe :: [Move]
  , tcMoves :: Int
  -- ^ how many distinct complete moves the position has
  }
  deriving (Eq, Show)

casePosition :: TacticCase -> B.Position
casePosition c = either (error . (("case " <> tcName c <> ": ") <>) . show) id (B.replay (tcSize c) (tcHistory c))

endKeys :: B.Position -> [Move] -> Set.Set B.StateKey
endKeys p ms = Set.fromList [B.stateKey (foldl (flip B.passUnchecked) p m) | m <- ms]

-- | Does the move end on one of the case's safe end positions? Pass orders
-- that reach the same position count as the same move.
isSafeChoice :: TacticCase -> Move -> Bool
isSafeChoice c m = case B.replay (tcSize c) (tcHistory c <> m) of
  Left _ -> False
  Right q -> Set.member (B.stateKey q) (endKeys (casePosition c) (tcSafe c))

-- | Re-proves a case under 'proofCap': the safe set must come out the same,
-- and some move must be unsafe.
verifyCase :: TacticCase -> Either String ()
verifyCase c = case safeMoves proofCap p of
  Nothing -> Left (tcName c <> ": the proof needs more than the cap")
  Just (safe, all')
    | endKeys p (map fst safe) /= endKeys p (tcSafe c) ->
        Left (tcName c <> ": the safe set differs: proved " <> show (map (renderPasses . fst) safe))
    | null safe -> Left (tcName c <> ": no safe move")
    | length safe == length all' -> Left (tcName c <> ": every move is safe")
    | length all' /= tcMoves c -> Left (tcName c <> ": move count " <> show (length all') <> ", recorded " <> show (tcMoves c))
    | otherwise -> Right ()
  where
    p = casePosition c

-- | How many cases a level answers with a safe move, and the case count.
tacticalScore :: Level -> [TacticCase] -> (Int, Int)
tacticalScore lvl cs = (length (filter solved cs), length cs)
  where
    solved c = maybe False (isSafeChoice c) (chooseMove lvl 1 (casePosition c))

-- | One case per line: @name | size | history | safe move ; safe move | moves@,
-- passes separated by spaces. Blank lines and lines starting with @#@ are
-- skipped.
parseCases :: String -> Either String [TacticCase]
parseCases = traverse one . filter keep . zip [1 :: Int ..] . lines
  where
    keep (_, l) = let t = trim l in not (null t) && take 1 t /= "#"
    one (i, l) = case map trim (splitOn '|' l) of
      [name, sz, hist, safe, n]
        | Just s <- parseSize sz
        , Just h <- parsePasses hist
        , Just ms <- traverse parsePasses (filter (not . null) (map trim (splitOn ';' safe)))
        , Just k <- readMaybe n ->
            Right (TacticCase name s h ms k)
      _ -> Left ("line " <> show i <> ": not a case")

renderCase :: TacticCase -> String
renderCase c =
  intercalate " | " [tcName c, sizeName (tcSize c), renderPasses (tcHistory c), intercalate " ; " (map renderPasses (tcSafe c)), show (tcMoves c)]

parsePasses :: String -> Maybe [Direction]
parsePasses = traverse (\w -> lookup w [(show d, d) | d <- allDirections]) . words

renderPasses :: [Direction] -> String
renderPasses = unwords . map show

splitOn :: Char -> String -> [String]
splitOn c s = case break (== c) s of
  (a, []) -> [a]
  (a, _ : rest) -> a : splitOn c rest

trim :: String -> String
trim = f . f where f = reverse . dropWhile isSpace

-- | Trap cases from one game, given as its passes: the positions before the
-- loser's last few moves where the loser chose an unsafe move although a
-- safe one existed, and the proof fits the cap.
mineGame :: String -> Size -> [Direction] -> [TacticCase]
mineGame name s passes = case B.ending final of
  Nothing -> []
  Just e ->
    let loser = other (winner e)
        theirs = [st | st@(_, p, _) <- starts, B.toMove p == loser]
     in mapMaybe (candidate loser) (lastN 3 theirs)
  where
    final = either (error . show) id (B.replay s passes)
    -- (passes before, position, the move played) for each complete move
    starts = moveStarts (B.newGame s) [] passes
    candidate _ (hist, p, played) = do
      (safe, all') <- safeMoves proofCap p
      let unsafePlayed = not (Set.member (B.stateKey (foldl (flip B.passUnchecked) p played)) (endKeys p (map fst safe)))
      if unsafePlayed && not (null safe) && length safe < length all'
        then Just (TacticCase (name <> "-" <> show (length hist)) s hist (map fst safe) (length all'))
        else Nothing
    lastN k xs = drop (length xs - k) xs

-- | Splits a pass list into complete moves: for each, the passes before it,
-- the position it starts from, and its passes.
moveStarts :: B.Position -> [Direction] -> [Direction] -> [([Direction], B.Position, Move)]
moveStarts _ _ [] = []
moveStarts p before ds =
  let me = B.toMove p
      takeMove q acc (x : xs)
        | isJust (B.ending q) || B.toMove q /= me = (reverse acc, q, x : xs)
        | otherwise = takeMove (B.passUnchecked x q) (x : acc) xs
      takeMove q acc [] = (reverse acc, q, [])
      (m, q', rest) = takeMove (B.passUnchecked (headOr ds) p) [headOr ds] (drop 1 ds)
   in (before, p, m) : moveStarts q' (before <> m) rest
  where
    headOr (x : _) = x
    headOr [] = error "moveStarts: empty"

-- Games and the round robin ------------------------------------------------------------

-- | One finished game between two levels.
data GameRecord = GameRecord
  { grWinner :: Maybe Bool
  -- ^ @Just True@ when the first level won, @Nothing@ for a game cut off
  , grPasses :: [Direction]
  , grMoves :: Int
  }
  deriving (Eq, Show)

-- | Did the first level win? Seeded exactly like the series in
-- @test/BotSpec.hs@: the first level moves first on even seeds, and four
-- seeded random passes open the game.
playGame :: Level -> Level -> Size -> Int -> Bool
playGame a b s seed = grWinner (playGameRecord a b s seed) == Just True

playGameRecord :: Level -> Level -> Size -> Int -> GameRecord
playGameRecord a b s seed = GameRecord result (reverse passes) moves
  where
    aSeat = if even seed then First else Second
    (start, openPasses) = opening seed (4 :: Int) (B.newGame s) []
    (final, passes, moves) = play start openPasses (0 :: Int)
    result = case B.ending final of
      Just e -> Just (winner e == aSeat)
      Nothing -> Nothing
    play p acc n
      | isJust (B.ending p) || n > 300 = (p, acc, n)
      | otherwise =
          let lvl = if (B.toMove p == First) == even seed then a else b
           in case chooseMove lvl (seed * 1000 + n) p of
                Nothing -> (p, acc, n)
                Just m -> play (foldl (flip B.passUnchecked) p m) (reverse m <> acc) (n + 1)
    opening _ 0 p acc = (p, acc)
    opening sd k p acc = case B.legalPasses p of
      [] -> (p, acc)
      ds -> let d = ds !! (sd `mod` length ds) in opening (sd * 31 + 7) (k - 1) (B.passUnchecked d p) (d : acc)

-- | @m !! i !! j@: how many games the level in row @i@ won against the level
-- in column @j@ (the diagonal is 0).
type Matrix = [[Int]]

-- | Every level against every other, one game per seed for each ordered pair
-- of rows, so colours alternate within a pair. Each pair plays
-- @2 * length seeds@ games.
roundRobin :: [Level] -> Size -> [Int] -> Matrix
roundRobin ls s seeds = [[wins i j | j <- idx] | i <- idx]
  where
    idx = [0 .. length ls - 1]
    -- every ordered pair and seed is played once; the row level moves first on even seeds
    games' = [((i, j), grWinner (playGameRecord (ls !! i) (ls !! j) s sd)) | i <- idx, j <- idx, i /= j, sd <- seeds]
    wins i j
      | i == j = 0
      | otherwise =
          length [() | ((a, b), Just True) <- games', a == i, b == j]
            + length [() | ((a, b), Just False) <- games', a == j, b == i]

-- | Elo per level from a win matrix, the first level at 0. A Bradley-Terry
-- fit (minorization-maximization) with half a win added each way per pair,
-- so a clean sweep stays finite.
eloEstimates :: Matrix -> [Double]
eloEstimates m = map (\x -> 400 * logBase 10 (x / head' final)) final
  where
    k = length m
    w i j = fromIntegral (m !! i !! j) + 0.5 :: Double
    games i j = w i j + w j i
    totalWins i = sum [w i j | j <- [0 .. k - 1], j /= i]
    mm ps = normalise [totalWins i / sum [games i j / (ps !! i + ps !! j) | j <- [0 .. k - 1], j /= i] | i <- [0 .. k - 1]]
    normalise ps = let t = sum ps in map (/ t) ps
    final = iterate mm (replicate k 1) !! 500
    head' (x : _) = x
    head' [] = 1

renderMatrix :: [String] -> Matrix -> String
renderMatrix names m =
  unlines $
    [pad "" <> concatMap pad names <> "   Elo"]
      <> [pad n <> concatMap (pad . show) row <> printf "%6.0f" e | (n, row, e) <- zip3 names m (eloEstimates m)]
  where
    width = maximum (8 : map ((+ 2) . length) names)
    pad x = x <> replicate (width - length x) ' '

-- | A level by id (@ab2@, @strong@, …) or ad hoc: @ab:D@ for alpha-beta at
-- depth D with the progress evaluation (also @ab-progress:D@, the id of the
-- classic group, spec @.ai/specs/2026-11-30-tournament-and-search-access.md@
-- B4; @ab4@ is @ab-progress:4@), @mcts:N@ for MCTS with N iterations,
-- @search:N@ for the search at a budget of N nodes with the fitted
-- weights (@search-hand:N@ with the hand-picked ones, @search-old:N@ with
-- the old evaluation, @search-phase:N@ with the phase-aware one of
-- @ab-phase@ and @search-access:N@ with the goal-access one of @ab-access@,
-- spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@ B2), @master:N@ for
-- the search with the endgame solver at N nodes. The retreat experiment
-- (spec @.ai/specs/2026-11-28-retreat-evaluation-experiment.md@):
-- @ab-retreat:D@ and @mcts-retreat:N@ (the public @ab-retreat4@ is
-- 'levels'' copy of @ab-retreat:4@, issue #60). The candidates of spec
-- @.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md@ (E17, E18):
-- @ab-phase:D@ (and the variants @ab-phase-tT:D@, @ab-phase-tTe:D@),
-- @ab-retreat-safe:D@ (and @ab-retreat-safe-root:D@, @ab-retreat-safe-rR:D@).
-- The learned evaluation (spec @.ai/specs/2026-12-01-learned-eval-bot.md@,
-- I2): @search-learned:N@ (N >= 1) is the search at N nodes with the compiled
-- 'releaseModel'. The form with a model file, @search-learned:N@FILE@, is
-- @bot-tune@'s alone (@SelfPlay.resolveLevel@) and is refused here.
-- @search-learned-g3:N@ is the same with the model of the sanity check G3
-- (#139), kept as an experiment by the owner's decision of 2026-12-03.
-- The MLPs of E34 (#165): @search-learned-mlp:N@ plays variant (a), trained
-- from zero (@learn/runs/mlp-a/models/it08.json@), @search-learned-mlp-g3:N@
-- variant (b), started from G3's weights (@learn/runs/mlp-b/models/it02.json@).
parseLevel :: String -> Maybe Level
parseLevel str = case break (== ':') str of
  ("ab", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBeta n))
  -- the same algorithm under its classic-group name (spec B4): ab4 is ab-progress:4
  ("ab-progress", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBeta n))
  ("mcts", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (Mcts n))
  ("ab-retreat", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaRetreat n))
  ("mcts-retreat", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (MctsRetreat n))
  ("ab-trap", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaTrap n))
  ("ab-guard", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaGuard n))
  ("ab-phase", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaPhase defaultPhase n))
  (k, ':' : d) | Just v <- stripPrefix "ab-phase-t" k, Just cfg <- phaseVariant v, Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaPhase cfg n))
  ("ab-retreat-safe", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaRetreatSafe defaultSafeRows n))
  ("ab-retreat-safe-root", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaRetreatSafe (-1) n))
  (k, ':' : d) | Just v <- stripPrefix "ab-retreat-safe-r" k, Just r <- readMaybe v, r > 0, Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaRetreatSafe r n))
  ("ab-access", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaAccess defaultAccess n))
  -- the T4 variants: ab-access/S/G/T:D
  (name, ':' : d) | Just cfg <- accessVariant name, Just n <- readMaybe d -> Just (Level str 0 (AlphaBetaAccess cfg n))
  ("mcts", "") -> Just mctsLevel
  ("master", "") -> Just masterLevel
  ("strong", "") -> Just strongLevel
  ("search", ':' : d) | Just n <- readMaybe d -> Just (search n (TrapAware fittedWeights))
  ("search-hand", ':' : d) | Just n <- readMaybe d -> Just (search n (TrapAware handWeights))
  ("search-old", ':' : d) | Just n <- readMaybe d -> Just (search n OldEval)
  ("search-phase", ':' : d) | Just n <- readMaybe d -> Just (search n (PhaseEval defaultPhase))
  ("search-access", ':' : d) | Just n <- readMaybe d -> Just (search n (AccessEval defaultAccess))
  -- #206: the hand-made weights on the six move-distance features (research only)
  ("search-moves", ':' : d) | all isDigit d, Just n <- readMaybe d, n >= 1 -> Just (search n (MovesEval handMovesWeights))
  -- #209: the hand-made weights on NQ (k5, m, q = m / n, the ball's place; research only)
  ("search-moveq", ':' : d) | all isDigit d, Just n <- readMaybe d, n >= 1 -> Just (search n (MovesEval handMoveQWeights))
  ("search-learned", ':' : d) | all isDigit d, Just n <- readMaybe d, n >= 1 -> Just (search n (LearnedEval releaseModel))
  ("search-learned-g3", ':' : d) | all isDigit d, Just n <- readMaybe d, n >= 1 -> Just (search n (LearnedEval G3.releaseModel))
  ("search-learned-mlp", ':' : d) | all isDigit d, Just n <- readMaybe d, n >= 1 -> Just (search n (LearnedEval Mlp.releaseModel))
  ("search-learned-mlp-g3", ':' : d) | all isDigit d, Just n <- readMaybe d, n >= 1 -> Just (search n (LearnedEval MlpG3.releaseModel))
  ("master", ':' : d) | Just n <- readMaybe d -> Just (Level str 0 (Search (SearchConfig {scTimeMs = 5000, scNodes = n, scSolver = True, scEval = TrapAware fittedWeights, scReductions = True, scLeafOrder = False})))
  _ -> levelById str
  where
    search n e = Level str 0 (Search (SearchConfig {scTimeMs = 1000, scNodes = n, scSolver = False, scEval = e, scReductions = True, scLeafOrder = False}))
    -- the offline variants of @ab-phase@ (E17): @ab-phase-tT:D@ zero at T
    -- segments, @ab-phase-tTe:D@ the same with the escape terms
    phaseVariant v = case span (`elem` ['0' .. '9']) v of
      (t@(_ : _), "") -> fmap (\n -> PhaseConfig n False) (readMaybe t)
      (t@(_ : _), "e") -> fmap (\n -> PhaseConfig n True) (readMaybe t)
      _ -> Nothing

-- | @ab-access/S/G/T@: the goal-access level with other constants (spec
-- @.ai/specs/2026-11-29-goal-access-bot.md@, T4).
accessVariant :: String -> Maybe AccessConfig
accessVariant name = case splitOn '/' name of
  ["ab-access", a, b, c] | Just sv <- readMaybe a, Just gv <- readMaybe b, Just tv <- readMaybe c -> Just (AccessConfig sv gv tv)
  _ -> Nothing

-- | A catalogue id as a level (spec C2, C4): 'parseLevel', but only for the
-- ids 'catalogue' lists. An id 'parseLevel' knows but the catalogue does not
-- list gives 'Nothing'.
catalogueLevel :: String -> Maybe Level
catalogueLevel i
  | i `elem` map ceId catalogue = parseLevel i
  | otherwise = Nothing

-- Tuning the evaluation ---------------------------------------------------------------

-- | Training data from one self-play game: for each position where a move
-- starts, its features (from the side to move) and the result for the side
-- to move (1 a win, 0 a loss). A game cut off gives nothing.
selfPlayPositions :: Level -> Size -> Int -> [([Int], Double)]
selfPlayPositions lvl s seed = case grWinner g of
  Nothing -> []
  Just firstLevelWon ->
    let aSeat = if even seed then First else Second
        winnerSeat = if firstLevelWon then aSeat else other aSeat
     in [ (featureList (features p), if B.toMove p == winnerSeat then 1 else 0)
        | (_, p, _) <- moveStarts (B.newGame s) [] (grPasses g)
        , isNothing (B.ending p)
        ]
  where
    g = playGameRecord lvl lvl s seed

-- | The mean squared error of a logistic prediction of the result from the
-- score, @1 / (1 + 10^(-score / k))@, over the data.
texelError :: Double -> Weights -> [([Int], Double)] -> Double
texelError k w xs = sum [(r - predict f) ^ (2 :: Int) | (f, r) <- xs] / fromIntegral (max 1 (length xs))
  where
    ws = map fromIntegral (weightList w)
    predict f = 1 / (1 + 10 ** (negate (sum (zipWith (*) ws (map fromIntegral f))) / k))

-- | Texel-style fitting: coordinate descent on the weights, one weight at a
-- time up or down by a step that halves when no move improves, until the
-- step is below 1. Returns the weights and their error. The tempo weight
-- (the last) is a constant offset and is fitted like the others.
fitWeights :: Double -> Weights -> [([Int], Double)] -> (Weights, Double)
fitWeights k w0 xs = go (16 :: Int) w0 (err w0)
  where
    err w = texelError k w xs
    go stepSize w e
      | stepSize < 1 = (w, e)
      | otherwise =
          let (w', e', improved) = foldl tryOne (w, e, False) [0 .. length (weightList w) - 1]
           in if improved then go stepSize w' e' else go (stepSize `div` 2) w' e'
      where
        tryOne (cur, ce, imp) i =
          let candidates = [bump i d cur | d <- [stepSize, negate stepSize]]
              scored = [(c, err c) | Just c <- candidates]
           in case [(c, ec) | (c, ec) <- scored, ec < ce] of
                ((c, ec) : _) -> (c, ec, True)
                [] -> (cur, ce, imp)
    bump i d w = fromWeightList [if j == i then v + d else v | (j, v) <- zip [0 ..] (weightList w)]

-- Running on several cores ------------------------------------------------------------

-- | Evaluates each result to weak head normal form (only: force anything
-- deeper inside @f@, or return a strict value) on its own thread, at most
-- as many at once as there are capabilities. The results are pure, so the
-- answer is the same as 'map'.
parMapIO :: (a -> b) -> [a] -> IO [b]
parMapIO f xs = parForIO xs (X.evaluate . f)

-- | Runs one action per item on a pool of threads, one per capability, and
-- returns the results in order. An exception in any action is rethrown.
parForIO :: [a] -> (a -> IO b) -> IO [b]
parForIO xs f = do
  n <- getNumCapabilities
  vars <- mapM (const newEmptyMVar) xs
  queue <- newMVar (zip xs vars)
  let worker = do
        next <- modifyMVar queue (\q -> pure (drop 1 q, take 1 q))
        case next of
          [] -> pure ()
          (x, v) : _ -> do
            X.try (f x) >>= putMVar v
            worker
  mapM_ (const (forkIO worker)) [1 .. max 1 n]
  mapM (\v -> takeMVar v >>= either (\e -> X.throwIO (e :: X.SomeException)) pure) vars
