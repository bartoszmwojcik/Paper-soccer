{-# LANGUAGE BangPatterns #-}

-- | The bot (E03, R11). It searches with the bitboard engine, which agrees
-- with the readable one (R10) and is faster.
--
-- A bot answer is always a /complete move/: the passes of one turn, ending
-- when the ball lands on a free point, in a goal, or with the bot stuck
-- (R03, R04, R07).
--
-- Search depth counts complete moves, not passes (Q03 is open; this is the
-- implementer's default, recorded in @docs/engine.md@). There is no time
-- limit yet (Q03); each level is bounded by fixed node and iteration counts,
-- so a level always gives the same answer for the same position and seed.
module PaperSoccer.Bot
  ( Move
  , Level (..)
  , Algorithm (..)
  , levels
  , levelById
  , defaultLevel
  , SearchConfig (..)
  , SearchEval (..)
  , completeMoves
  , chooseMove
  , chooseMoveTimed
  , searchOptions
  , evaluate
  ) where

import Control.Exception qualified as X
import Data.IORef (newIORef, readIORef, writeIORef)
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Eval qualified as E
import PaperSoccer.Search qualified as S
import System.IO (hPutStrLn, stderr)
import System.Timeout (timeout)

import Data.List (sortOn)
import Data.Map.Strict qualified as Map
import Data.Ord (Down (..))
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import System.Random.SplitMix (SMGen, mkSMGen, nextDouble, nextInt)

-- | The passes of one turn, in order.
type Move = [Direction]

data Algorithm
  = -- | alpha-beta search to a depth counted in complete moves
    AlphaBeta Int
  | -- | Monte Carlo tree search with a fixed number of iterations
    Mcts Int
  | -- | the budget-bounded search of "PaperSoccer.Search" (E07)
    Search SearchConfig
  deriving (Eq, Show)

-- | How long the search may think. The server applies 'scTimeMs'
-- ('chooseMoveTimed'); the pure 'chooseMove' uses 'scNodes' instead, so
-- tests stay deterministic. Under a time limit the node budget is only a
-- ceiling ('timedNodeCeiling').
data SearchConfig = SearchConfig
  { scTimeMs :: Int
  , scNodes :: Int
  -- ^ node budget for the pure 'chooseMove' (tests, the ladder)
  , scSolver :: Bool
  -- ^ try the exact endgame proof first (E09)
  , scEval :: SearchEval
  }
  deriving (Eq, Show)

-- | Which static score the search uses at its leaves.
data SearchEval
  = -- | 'evaluate', the score of the older levels
    OldEval
  | -- | the trap-aware evaluation of "PaperSoccer.Eval" (E08)
    TrapAware E.Weights
  deriving (Eq, Show)

data Level = Level
  { levelId :: String
  -- ^ stable id, used on the wire
  , levelRank :: Int
  -- ^ 1 is the weakest
  , levelAlgorithm :: Algorithm
  }
  deriving (Eq, Show)

-- | Every level, weakest first (R11). The order was measured with seeded
-- series on 10x8 (@test/BotSpec.hs@): each level beats the one before it.
levels :: [Level]
levels =
  [ Level "ab2" 1 (AlphaBeta 2)
  , Level "ab4" 2 (AlphaBeta 4)
  , Level "mcts" 3 (Mcts 3000)
  , Level "strong" 4 (Search (SearchConfig {scTimeMs = 1000, scNodes = strongTestNodes, scSolver = False, scEval = TrapAware E.fittedWeights}))
  , Level "master" 5 (Search (SearchConfig {scTimeMs = 5000, scNodes = masterTestNodes, scSolver = True, scEval = TrapAware E.fittedWeights}))
  ]

-- | The node budget that stands in for @strong@'s second in tests and in
-- the ladder.
strongTestNodes :: Int
strongTestNodes = 200000

-- | @master@'s test budget: five times @strong@'s, plus the solver (R11).
masterTestNodes :: Int
masterTestNodes = 5 * strongTestNodes

-- | Is the position dense enough to try the exact endgame proof first? Late
-- in a game (many drawn segments) or with few complete moves at the root.
-- Measured with @bot-tune solve@: proofs start to appear from about 40
-- drawn segments, at any root move count (@docs/engine.md@).
denseEnough :: B.Position -> Bool
denseEnough p = B.segmentCount p >= 40 || length (S.genMoves (S.moves p)) <= 30

-- | The share of a level's budget the solver may spend: one fifth.
solverShare :: Int -> Int
solverShare n = n `div` 5

-- | The solver's answer, when it proves one: the fastest win or the slowest
-- loss.
provenMove :: S.Proof -> Maybe Move
provenMove (S.ProvenWin m _) = Just m
provenMove (S.ProvenLoss m _) = Just m
provenMove S.Unknown = Nothing

levelById :: String -> Maybe Level
levelById i = lookup i [(levelId l, l) | l <- levels]

defaultLevel :: Level
defaultLevel = head' levels
  where
    head' (l : _) = l
    head' [] = error "no bot levels"

-- Complete moves -------------------------------------------------------------

-- | How many intermediate positions one move generation may expand. Long
-- bounce chains can branch a lot late in a game; the cap keeps an answer
-- bounded. Pass orders that reach the same position are merged first, and
-- when the cap is hit every branch still open is finished greedily, so the
-- list still covers every direction the move could take.
moveBudget :: Int
moveBudget = 1500

-- | Every complete move for the player to move, each with the position it
-- reaches, one per distinct resulting position. Empty when the game is over.
completeMoves :: B.Position -> [(Move, B.Position)]
completeMoves root
  | B.ending root /= Nothing = []
  | otherwise = dedupe (explore moveBudget Set.empty [([], root)] [])
  where
    me = B.toMove root
    finished q = B.ending q /= Nothing || B.toMove q /= me
    explore :: Int -> Set.Set B.StateKey -> [(Move, B.Position)] -> [(Move, B.Position)] -> [(Move, B.Position)]
    explore _ _ [] acc = acc
    explore !n seen stack@((path, p) : rest) acc
      | n <= 0 = map (uncurry greedy) stack ++ acc
      | otherwise =
          let kids = [(d : path, B.passUnchecked d p) | d <- B.legalPasses p]
              done = [k | k@(_, q) <- kids, finished q]
              open = [k | k@(_, q) <- kids, not (finished q), not (Set.member (B.stateKey q) seen)]
              seen' = foldl' (\s (_, q) -> Set.insert (B.stateKey q) s) seen open
           in explore (n - 1) seen' (open ++ rest) (done ++ acc)
    dedupe ms =
      Map.elems (Map.fromListWith (\_ old -> old) [(B.stateKey q, (reverse path, q)) | (path, q) <- reverse ms])
    -- Finishes a move quickly: a pass to a free point if there is one.
    greedy path p
      | finished p = (path, p)
      | otherwise =
          let options = [(d, B.passUnchecked d p) | d <- B.legalPasses p]
           in case [o | o@(_, q) <- options, finished q] ++ options of
                ((d, q) : _) -> greedy (d : path) q
                [] -> (path, p)

-- Evaluation -----------------------------------------------------------------

winScore :: Int
winScore = 1000000

-- | A static score from one player's point of view: a won game is
-- 'winScore', a lost one its negative; otherwise the ball's distance to the
-- player's own goal minus its distance to the goal they attack, with a small
-- pull towards the middle of the board.
evaluate :: Player -> B.Position -> Int
evaluate pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing ->
    let (x, y) = B.ball p
        l = sizeLength (B.size p)
        w = sizeWidth (B.size p)
        towardsTop = (l + 1 - y) - (y + 1)
        progress = if attacks pl == TopGoal then towardsTop else negate towardsTop
     in progress * 100 - abs (x - w `div` 2) * 8

-- Alpha-beta -------------------------------------------------------------------

orderedMoves :: Player -> B.Position -> [(Move, B.Position)]
orderedMoves pl p = sortOn (Down . evaluate pl . snd) (completeMoves p)

-- | How many moves alpha-beta looks at per node: the best by static score.
-- A winning move, when there is one, is all that is needed; a losing move is
-- kept only when nothing else is left.
beamWidth :: Int
beamWidth = 12

searchMoves :: Player -> B.Position -> [(Move, B.Position)]
searchMoves pl p =
  let ms = orderedMoves pl p
      me = B.toMove p
      wins = [x | x@(_, q) <- ms, fmap winner (B.ending q) == Just me]
      open = [x | x@(_, q) <- ms, B.ending q == Nothing]
   in case (wins, open) of
        (w : _, _) -> [w]
        ([], []) -> take 1 ms
        ([], _) -> take beamWidth open

-- | Minimax with alpha-beta pruning, valued from the root player's view.
-- Faster wins and slower losses score better.
alphaBeta :: Player -> Int -> Int -> Int -> Int -> B.Position -> Int
alphaBeta root depth ply alpha beta p
  | Just e <- B.ending p = if winner e == root then winScore - ply else ply - winScore
  | depth == 0 = evaluate root p
  | B.toMove p == root = maxLoop alpha (map snd (searchMoves root p)) (negate winScore - 1)
  | otherwise = minLoop beta (map snd (searchMoves (B.toMove p) p)) (winScore + 1)
  where
    child a b = alphaBeta root (depth - 1) (ply + 1) a b
    maxLoop _ [] best = best
    maxLoop a (q : qs) best =
      let v = child a beta q
          best' = max best v
          a' = max a v
       in if a' >= beta then best' else maxLoop a' qs best'
    minLoop _ [] best = best
    minLoop b (q : qs) best =
      let v = child alpha b q
          best' = min best v
          b' = min b v
       in if alpha >= b' then best' else minLoop b' qs best'

chooseAlphaBeta :: Int -> SMGen -> B.Position -> Maybe Move
chooseAlphaBeta depth g p = case searchMoves me p of
  [] -> Nothing
  ms ->
    let scored = go (negate winScore - 1) ms []
        best = maximum (map fst scored)
        top = [m | (v, m) <- scored, v == best]
        (i, _) = nextInt g
     in Just (top !! (i `mod` length top))
  where
    me = B.toMove p
    -- Root search with a running alpha; ties stay exact because a move is
    -- searched with alpha one below the best so far.
    go _ [] acc = reverse acc
    go a ((m, q) : rest) acc =
      let v = alphaBeta me (depth - 1) 1 (a - 1) (winScore + 1) q
       in go (max a v) rest ((v, m) : acc)

-- MCTS -------------------------------------------------------------------------

-- | A search tree node. 'firstWins' sums the results from the first
-- player's view (1 win, 0 loss), so each parent reads it for its own mover.
data Tree = Tree
  { visits :: !Int
  , firstWins :: !Double
  , position :: B.Position
  , children :: Maybe [(Move, Tree)]
  }

-- | At most this many moves per node, the best by static score; winning
-- moves are always kept.
mctsWidth :: Int
mctsWidth = 10

leaf :: B.Position -> Tree
leaf p = Tree 0 0 p Nothing

chooseMcts :: Int -> SMGen -> B.Position -> Maybe Move
chooseMcts iterations g0 p0
  | null (completeMoves p0) = Nothing
  | otherwise =
      case children (loop iterations g0 (leaf p0)) of
        Just kids@(_ : _) -> Just (fst (pick kids))
        _ -> Nothing
  where
    loop 0 _ t = t
    loop n g t = let (t', _, g') = iterateTree g t in loop (n - 1 :: Int) g' t'
    pick = maximumOn (\(_, t) -> (visits t, winsFor (B.toMove p0) t))
    winsFor pl t = if pl == First then firstWins t else fromIntegral (visits t) - firstWins t

maximumOn :: Ord b => (a -> b) -> [a] -> a
maximumOn f (x : xs) = foldl' (\best y -> if f y > f best then y else best) x xs
maximumOn _ [] = error "maximumOn: empty list"

-- One selection, expansion, playout and backup. Returns the result from the
-- first player's view.
iterateTree :: SMGen -> Tree -> (Tree, Double, SMGen)
iterateTree g t
  | Just e <- B.ending (position t) =
      let r = if winner e == First then 1 else 0
       in (record r t, r, g)
  | otherwise = case children t of
      Nothing ->
        let kids = [(m, leaf q) | (m, q) <- expand (position t)]
         in iterateTree g t {children = Just kids}
      Just [] ->
        let (r, g') = playout g (position t) in (record r t, r, g')
      Just kids ->
        let mover = B.toMove (position t)
            parentN = fromIntegral (max 1 (visits t)) :: Double
            score (_, k)
              | visits k == 0 = 1 / 0
              | otherwise =
                  let n = fromIntegral (visits k)
                      w = if mover == First then firstWins k else n - firstWins k
                   in w / n + 0.7 * sqrt (log parentN / n)
            (i, _) = foldl' (\(bi, bs) (j, k) -> let s = score k in if s > bs then (j, s) else (bi, bs)) (0 :: Int, -1 / 0) (zip [0 ..] kids)
            (m, c) = kids !! i
            (c', r, g') =
              if visits c == 0 && B.ending (position c) == Nothing
                then let (r0, g1) = playout g (position c) in (record r0 c, r0, g1)
                else iterateTree g c
            kids' = take i kids ++ [(m, c')] ++ drop (i + 1) kids
         in (record r t {children = Just kids'}, r, g')
  where
    record r node = node {visits = visits node + 1, firstWins = firstWins node + r}

expand :: B.Position -> [(Move, B.Position)]
expand p =
  let me = B.toMove p
      ms = orderedMoves me p
      wins = [x | x@(_, q) <- ms, fmap winner (B.ending q) == Just me]
   in if null wins then take mctsWidth ms else take 1 wins

-- | A quick game to the end, pass by pass: take a goal when one is there,
-- avoid an own goal when possible, otherwise mostly the pass that gains most
-- ground. Cut off after a fixed number of passes and scored statically.
playout :: SMGen -> B.Position -> (Double, SMGen)
playout = go (300 :: Int)
  where
    go 0 g p = (static p, g)
    go n g p = case B.ending p of
      Just e -> (if winner e == First then 1 else 0, g)
      Nothing ->
        let me = B.toMove p
            options = [(d, B.passUnchecked d p) | d <- B.legalPasses p]
            goals = [o | o@(_, q) <- options, fmap winner (B.ending q) == Just me]
            safe = [o | o@(_, q) <- options, fmap winner (B.ending q) /= Just (other me)]
            pool = if null safe then options else safe
            (u, g1) = nextDouble g
            (k, g2) = nextInt g1
            next
              | (o : _) <- goals = snd o
              | u < 0.7 =
                  let best = maximum (map (evaluate me . snd) pool)
                      top = [q | (_, q) <- pool, evaluate me q == best]
                   in top !! (k `mod` length top)
              | otherwise = snd (pool !! (k `mod` length pool))
         in go (n - 1) g2 next
    static p = 1 / (1 + exp (negate (fromIntegral (evaluate First p) / 300)))

-- Entry point --------------------------------------------------------------------

-- | The bot's move at a level, for the player to move. 'Nothing' when the game
-- is over, which includes the bot being stuck (R07). The seed only breaks
-- ties (alpha-beta) or drives the playouts (MCTS); the search ignores it.
-- Pure: a search level uses its node budget, never the clock.
chooseMove :: Level -> Int -> B.Position -> Maybe Move
chooseMove lvl seed p
  | B.ending p /= Nothing = Nothing
  | otherwise = case levelAlgorithm lvl of
      AlphaBeta d -> chooseAlphaBeta (max 1 d) g p
      Mcts n -> chooseMcts (max 1 n) g p
      Search c
        | scSolver c && denseEnough p
        , r <- S.solve (solverShare (scNodes c)) p ->
            case provenMove (S.solvedProof r) of
              Just m -> Just m
              Nothing -> fmap S.itMove (S.bestAtBudget (searchOptions c (max 1 (scNodes c - S.solvedNodes r))) p)
        | otherwise -> fmap S.itMove (S.bestAtBudget (searchOptions c (scNodes c)) p)
  where
    g = mkSMGen (fromIntegral seed)

-- | The search options a level uses at a node budget.
searchOptions :: SearchConfig -> Int -> S.SearchOptions
searchOptions c n = (S.defaultOptions atLeaves n) {S.soOrder = evaluate}
  where
    -- moves are ordered by the cheap old score; the leaves get the chosen one
    atLeaves = case scEval c of
      OldEval -> evaluate
      TrapAware w -> E.evaluateWith w

-- | Under a time limit, the node budget is only a ceiling.
timedNodeCeiling :: Int
timedNodeCeiling = 2000000000

-- | 'chooseMove' for the server: a search level thinks for up to its time
-- limit and plays the move of the last iteration finished in time. The
-- first iteration always completes, so a move always comes back, late if
-- the position is huge. A move over twice the limit, and a move generation
-- that hit the safety cap, are logged. Other levels are 'chooseMove'.
chooseMoveTimed :: Level -> Int -> B.Position -> IO (Maybe Move)
chooseMoveTimed lvl seed p = case levelAlgorithm lvl of
  Search c | B.ending p == Nothing -> do
    t0 <- getMonotonicTime
    -- the solver first, for at most a fifth of the time; a proof is played at once
    proof <-
      if scSolver c && denseEnough p
        then timeout (solverShare (scTimeMs c) * 1000) (X.evaluate (S.solvedProof (S.solve timedNodeCeiling p)))
        else pure Nothing
    case proof >>= provenMove of
      Just m -> pure (Just m)
      Nothing -> timedSearch c t0
  _ -> X.evaluate (forceMove (chooseMove lvl seed p))
  where
    forceMove mm = case mm of
      Just m -> length m `seq` Just m
      Nothing -> Nothing
    timedSearch c t0 =
     case S.iterations (searchOptions c timedNodeCeiling) p of
      [] -> pure Nothing
      first : rest -> do
        _ <- X.evaluate first
        ref <- newIORef first
        -- the limit counts from the request: the first iteration's time is
        -- part of it, and when it used the limit up no deeper one starts
        tFirst <- getMonotonicTime
        let leftUs = scTimeMs c * 1000 - round ((tFirst - t0) * 1000000)
        if leftUs > 0
          then () <$ timeout leftUs (mapM_ (\it -> X.evaluate it >>= writeIORef ref) rest)
          else pure ()
        it <- readIORef ref
        t1 <- getMonotonicTime
        let ms = round ((t1 - t0) * 1000) :: Int
        if ms > 2 * scTimeMs c || S.itCapped it > 0
          then hPutStrLn stderr (levelId lvl <> ": " <> show ms <> " ms, depth " <> show (S.itDepth it) <> ", " <> show (S.itNodes it) <> " nodes, " <> show (S.itCapped it) <> " capped move generations")
          else pure ()
        pure (Just (S.itMove it))
