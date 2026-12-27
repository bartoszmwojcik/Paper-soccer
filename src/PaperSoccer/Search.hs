{-# LANGUAGE BangPatterns #-}
{-# LANGUAGE CPP #-}

-- | The budget-bounded search behind the @strong@ and @master@ levels (E07,
-- spec @.ai/specs/2026-11-28-stronger-bot-level.md@). Negamax with
-- principal-variation search over complete moves, deepened one move at a
-- time, with a transposition table, move ordering (table move, killers,
-- static score) and late-move reductions. There is no static beam: every
-- move is searched, the late ones first at reduced depth.
--
-- Pure: each iteration of the deepening is a value in a lazy list. The
-- server keeps the last iteration finished in time ("PaperSoccer.Bot"
-- @chooseMoveTimed@); tests read the result at a node budget. Inside, the
-- transposition table is mutable ("PaperSoccer.Search.Table", E48-S07): the
-- search runs in 'ST', and the deepening in lazy 'ST', one iteration each
-- time the list is forced further.
module PaperSoccer.Search
  ( -- * Move generation
    Gen (..)
  , moves
  , movesUntilCap
  , safetyCap
  , scoresWithin
  , stuckTrap
    -- * Search
  , SearchOptions (..)
  , defaultOptions
  , Iteration (..)
  , iterations
  , iterationsWithLine
  , iterationsAmong
  , bestAtBudget
  , quickMove
  , searchValue
  , minimaxValue
  , winScore
  , Evaluator
  , staticOrder
  , reducedFrom
    -- * Endgame solver
  , Proof (..)
  , Solved (..)
  , solve
  ) where

import Control.Monad (foldM, forM_, void, when)
import Control.Monad.ST (ST, runST)
import Control.Monad.ST.Lazy qualified as L
import Data.Bits (countTrailingZeros, (.&.))
import Data.Int (Int64)
import Data.IntMap.Strict qualified as IM
#include "MachDeps.h"
#if WORD_SIZE_IN_BITS < 64
import Data.Map.Strict qualified as KM
#else
import Data.IntMap.Strict qualified as KM
#endif
import Data.List (sortOn)
import Data.Maybe (isJust)
import Data.Vector.Unboxed.Mutable qualified as VUM
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Search.Table (Bound (..), Entry (..))
import PaperSoccer.Search.Table qualified as T

type Move = [Direction]

-- | A position's key: its full 64-bit Zobrist hash as a signed number. Not
-- 'Int', which has 32 bits on a 32-bit target (the wasm build of step 2 of
-- the training mode): there the keys would be cut, and the generator's move
-- order, which follows the keys, would differ from a 64-bit host's.
type Key = Int64

-- | The generator's map from the end position's key, in ascending signed
-- order: an 'IM.IntMap' where 'Int' has 64 bits (as before), otherwise a
-- 'Data.Map.Map' over 'Int64' with the same order.
#if WORD_SIZE_IN_BITS < 64
type KeyMap = KM.Map Int64

kmKey :: Key -> Int64
kmKey = id
#else
type KeyMap = KM.IntMap

kmKey :: Key -> Int
kmKey = fromIntegral
#endif

-- Move generation ------------------------------------------------------------------

-- | The complete moves of the player to move, one per distinct end position.
data Gen = Gen
  { genMoves :: [(Move, B.Position)]
  , genExpanded :: !Int
  -- ^ intermediate positions expanded
  , genCapped :: !Bool
  -- ^ the safety cap was hit and open branches were finished greedily
  , genWins :: !Bool
  -- ^ the list is a single move that wins (generation stopped there)
  }

-- | A safety cap on expanded positions, far above anything seen in play.
safetyCap :: Int
safetyCap = 200000

-- | Every complete move: a depth-first search over passes on bitboards with
-- no fixed cap below 'safetyCap'. Pass orders that reach the same position
-- are merged by the Zobrist hash. It stops as soon as a chain reaches the
-- opponent's goal: that move wins, and nothing else matters.
moves :: B.Position -> Gen
moves root = movesUntil (\q -> fmap winner (B.ending q) == Just (B.toMove root)) root

-- | 'moves' that stops at the first finished move satisfying the predicate
-- (then 'genWins' is set and the list is that move alone).
movesUntil :: (B.Position -> Bool) -> B.Position -> Gen
movesUntil = movesUntilCap safetyCap

-- | Can the player to move score with a complete move? 'movesUntil' with its
-- own cap on expanded positions: @Just True@ at the first scoring chain,
-- @Just False@ when the whole generation finished without one, 'Nothing'
-- when the cap was hit first (the retreat guard of "PaperSoccer.Bot", spec
-- @.ai/specs/2026-11-28-retreat-evaluation-experiment.md@, Q8).
scoresWithin :: Int -> B.Position -> Maybe Bool
scoresWithin cap root
  | genWins g = Just True
  | genCapped g = Nothing
  | otherwise = Just False
  where
    g = movesUntilCap cap (\q -> fmap winner (B.ending q) == Just (B.toMove root)) root

-- | 'movesUntil' with the cap on expanded positions as an argument.
--
-- A depth-first search over the legal-pass bits of each intermediate
-- position (E48-S06). The open positions sit on a strict stack, first legal
-- pass on top; the hashes of positions already queued sit in an unboxed
-- open-addressing table ('Seen'), checked before the expansion's open kids
-- are added; the finished moves go straight into an 'IM.IntMap' keyed by
-- the hash of their end position. The list is that map's elements: the
-- moves in ascending order of the end position's hash as an 'Int'. For an
-- end hash reached more than once the move kept is the old generator's:
-- the earliest expansion's; within one expansion the later pass (siblings
-- differ in the ball, so this only matters for a hash collision); at the
-- cap, the moves found before the open branches finished greedily, the
-- bottom of the stack first.
movesUntilCap :: Int -> (B.Position -> Bool) -> B.Position -> Gen
movesUntilCap cap wins root
  | isJust (B.ending root) = Gen [] 0 False False
  | otherwise = runST $ do
      t0 <- VUM.replicate 64 0
      go (Seen t0 0 False) 0 (Open [] root Done) KM.empty
  where
    me = B.toMove root
    finished q = isJust (B.ending q) || B.toMove q /= me
    key = hashKey
    found m (path, q)
      | KM.member k m = m
      | otherwise = KM.insert k (reverse path, q) m
      where
        k = kmKey (key q)
    go :: Seen s -> Int -> Stack -> KeyMap (Move, B.Position) -> ST s Gen
    go _ !n Done !acc = pure (Gen (KM.elems acc) n False False)
    go !seen !n stack@(Open path p rest) !acc
      | n >= cap = pure (Gen (KM.elems (foldl' found acc (map (uncurry greedy) (reverse (openList stack))))) n True False)
      | otherwise = expand (B.legalMask p) [] []
      where
        expand 0 done open = do
          seen' <- foldM (\sn (_, q) -> seenInsert sn (key q)) seen open
          let stack' = foldl' (\st (path', q) -> Open path' q st) rest open
          go seen' (n + 1) stack' (foldl' found acc done)
        expand m done open
          | finished q =
              if wins q
                then pure (Gen [(reverse path', q)] (n + 1) False True)
                else expand m' ((path', q) : done) open
          | otherwise = do
              hit <- seenMember seen (key q)
              if hit then expand m' done open else expand m' done ((path', q) : open)
          where
            d = directionFromIndex (countTrailingZeros m)
            q = B.passUnchecked d p
            path' = d : path
            m' = m .&. (m - 1)
    greedy path p
      | finished p = (path, p)
      | otherwise =
          let options = [(d, B.passUnchecked d p) | d <- B.legalPasses p]
              -- finish on a free point or a goal; a losing ending only last
              safeEnd q = finished q && maybe True ((== me) . winner) (B.ending q)
           in case [o | o@(_, q) <- options, safeEnd q] ++ [o | o@(_, q) <- options, not (finished q)] ++ options of
                ((d, q) : _) -> greedy (d : path) q
                [] -> (path, p)

-- | The generator's stack of open positions, each with its passes so far in
-- reverse.
data Stack = Done | Open Move !B.Position Stack

-- | The generator's set of queued hashes: an unboxed table of a power-of-two
-- size, 0 for an empty slot (the hash 0 has its own flag), the slot from the
-- low bits of the hash (Zobrist hashes are uniform), linear probing, doubled
-- before it is half full. Replaces an 'Data.IntSet.IntSet', whose inserts
-- allocated a path of tree nodes each.
data Seen s = Seen !(VUM.MVector s Key) !Int !Bool

seenMember :: Seen s -> Key -> ST s Bool
seenMember (Seen t _ z) k
  | k == 0 = pure z
  | otherwise = probe (fromIntegral k .&. mask)
  where
    mask = VUM.length t - 1
    probe i = do
      x <- VUM.unsafeRead t i
      if x == k then pure True else if x == 0 then pure False else probe ((i + 1) .&. mask)

seenInsert :: Seen s -> Key -> ST s (Seen s)
seenInsert (Seen t c z) k
  | k == 0 = pure (Seen t c True)
  | 2 * (c + 1) > VUM.length t = do
      t' <- VUM.replicate (2 * VUM.length t) 0
      forM_ [0 .. VUM.length t - 1] $ \i -> do
        x <- VUM.unsafeRead t i
        when (x /= 0) (void (place t' x))
      new <- place t' k
      pure (Seen t' (if new then c + 1 else c) z)
  | otherwise = do
      new <- place t k
      pure (Seen t (if new then c + 1 else c) z)

-- | Puts a nonzero key in the table; False when it was there already.
place :: VUM.MVector s Key -> Key -> ST s Bool
place t k = probe (fromIntegral k .&. mask)
  where
    mask = VUM.length t - 1
    probe i = do
      x <- VUM.unsafeRead t i
      if x == k
        then pure False
        else
          if x == 0
            then VUM.unsafeWrite t i k >> pure True
            else probe ((i + 1) .&. mask)

openList :: Stack -> [(Move, B.Position)]
openList Done = []
openList (Open path p rest) = (path, p) : openList rest

-- Search -----------------------------------------------------------------------------

winScore :: Int
winScore = 1000000

-- | Scores beyond this are wins or losses at a known distance.
isMate :: Int -> Bool
isMate v = abs v > winScore - 10000

-- | A static score from the view of the given player, for a position where
-- the game is on.
type Evaluator = Player -> B.Position -> Int

data SearchOptions = SearchOptions
  { soNodes :: !Int
  -- ^ node budget, counted from the root over all iterations; the first
  -- iteration always completes, even past it
  , soFirst :: !Int
  -- ^ nodes after which the leaves of the first iteration get their static
  -- score without the threat check, so that it ends soon. Late in a game a
  -- position can have thousands of moves, and checking every one costs
  -- millions of nodes whatever the budget. No limit by default.
  , soMaxDepth :: !Int
  , soReductions :: !Bool
  -- ^ late-move reductions
  , soTable :: !Bool
  -- ^ the transposition table
  , soEval :: Evaluator
  -- ^ the score at the leaves
  , soOrder :: Evaluator
  -- ^ a cheap score for move ordering
  }

defaultOptions :: Evaluator -> Int -> SearchOptions
defaultOptions ev n = SearchOptions {soNodes = n, soFirst = maxBound, soMaxDepth = 64, soReductions = True, soTable = True, soEval = ev, soOrder = ev}

-- | One finished iteration of the deepening.
data Iteration = Iteration
  { itDepth :: !Int
  , itMove :: !Move
  , itScore :: !Int
  -- ^ from the view of the player to move at the root
  , itNodes :: !Int
  -- ^ nodes spent so far, all iterations
  , itCapped :: !Int
  -- ^ move generations that hit 'safetyCap' so far
  }
  deriving (Eq, Show)

data St s = St
  { stTable :: !(T.Table s)
  -- ^ the transposition table, mutable ("PaperSoccer.Search.Table")
  , stKillers :: !(IM.IntMap [Key])
  , stNodes :: !Int
  , stCapped :: !Int
  , stLimit :: !Int
  }

-- | A state monad over 'ST' (for the table) that can abort when the node
-- budget runs out. An aborted search is never resumed: the table it leaves
-- behind is not read again.
newtype M s a = M {runM :: St s -> ST s (Maybe (a, St s))}

instance Functor (M s) where
  fmap f (M g) = M (\s -> fmap (fmap (\(a, s') -> (f a, s'))) (g s))
  {-# INLINE fmap #-}

instance Applicative (M s) where
  pure a = M (\s -> pure (Just (a, s)))
  {-# INLINE pure #-}
  M f <*> M g = M $ \s -> do
    r <- f s
    case r of
      Nothing -> pure Nothing
      Just (h, s') -> fmap (fmap (\(a, s'') -> (h a, s''))) (g s')
  {-# INLINE (<*>) #-}

instance Monad (M s) where
  M g >>= k = M $ \s -> do
    r <- g s
    case r of
      Nothing -> pure Nothing
      Just (a, s') -> runM (k a) s'
  {-# INLINE (>>=) #-}

getsS :: (St s -> a) -> M s a
getsS f = M (\s -> pure (Just (f s, s)))
{-# INLINE getsS #-}

modifyS :: (St s -> St s) -> M s ()
modifyS f = M (\s -> pure (Just ((), f s)))
{-# INLINE modifyS #-}

-- | Generates moves and charges the nodes; aborts past the limit.
genS :: B.Position -> M s Gen
genS p = M $ \s ->
  let g = moves p
      n = stNodes s + 1 + genExpanded g
      s' = s {stNodes = n, stCapped = stCapped s + (if genCapped g then 1 else 0)}
   in pure (if n > stLimit s then Nothing else Just (g, s'))

-- | The table's entry under the key.
lookupS :: Key -> M s (Maybe Entry)
lookupS key = M (\s -> fmap (\e -> Just (e, s)) (T.lookup (stTable s) key))
{-# INLINE lookupS #-}

-- | The result without the final state.
evalM :: M s a -> St s -> ST s (Maybe a)
evalM m s = fmap (fmap fst) (runM m s)

-- | A new state with an empty table: the node count, the capped count and
-- the limit.
newSt :: Int -> Int -> Int -> ST s (St s)
newSt n c limit = do
  t <- T.new tableCap
  pure (St t IM.empty n c limit)

tableCap :: Int
tableCap = 2 ^ (20 :: Int)

hashKey :: B.Position -> Key
hashKey = fromIntegral . B.hash

-- Mate scores are stored relative to the node, so a transposition at another
-- ply reads the right distance.
toTable, fromTable :: Int -> Int -> Int
toTable ply v
  | v > winScore - 10000 = v + ply
  | v < 10000 - winScore = v - ply
  | otherwise = v
fromTable ply v
  | v > winScore - 10000 = v - ply
  | v < 10000 - winScore = v + ply
  | otherwise = v

-- | Keeps the deeper entry and fills the table until 'tableCap' keys
-- ('T.store').
store :: SearchOptions -> Key -> Int -> Int -> Bound -> Int -> Key -> M s ()
store o key ply depth bound v best
  | not (soTable o) = pure ()
  | otherwise = M $ \s -> do
      t <- T.store (stTable s) key (Entry depth bound (toTable ply v) best)
      pure (Just ((), s {stTable = t}))

-- | The value of a leaf for the player to move there, with the threat check:
-- a scoring complete move is a win, and having no complete move that avoids
-- losing at once is a loss (R07). Otherwise the static score.
leafValue :: SearchOptions -> Player -> Int -> B.Position -> M s Int
leafValue o pl ply p
  -- cheap first: no reachable goal and a quiet pass means no threat either way
  | not (B.goalMaybeReachable p) && B.hasQuietPass p = pure (soEval o pl p)
  | otherwise = do
      spent <- getsS stNodes
      if spent > soFirst o then pure (soEval o pl p) else checked
  where
    checked = do
      g <- genS p
      pure $
        if genWins g
          then winScore - (ply + 1)
          else
            if all (\(_, q) -> isJust (B.ending q)) (genMoves g)
              then ply + 1 - winScore
              else soEval o pl p

-- | The value of a game that has ended, for the given player.
endValue :: Player -> Int -> Ending -> Int
endValue pl ply e = if winner e == pl then winScore - ply else ply - winScore

-- | Negamax with alpha-beta, PVS and late-move reductions. @pl@ is the
-- player to move at @p@ (at an ended position, the player whose turn it
-- would be). Returns the value and the hash of the best child.
negamax :: SearchOptions -> Player -> Int -> Int -> Int -> Int -> B.Position -> M s (Int, Key)
negamax o pl depth ply alpha0 beta p
  | Just e <- B.ending p = pure (endValue pl ply e, 0)
  | depth <= 0 = fmap (\v -> (v, 0)) (leafValue o pl ply p)
  | otherwise = do
      let key = hashKey p
      entry <- if soTable o then lookupS key else pure Nothing
      let cut = case entry of
            Just en | eDepth en >= depth ->
              let v = fromTable ply (eScore en)
               in case eBound en of
                    Exact -> Just v
                    Lower | v >= beta -> Just v
                    Upper | v <= alpha0 -> Just v
                    _ -> Nothing
            _ -> Nothing
      case cut of
        Just v -> pure (v, maybe 0 eBest entry)
        Nothing -> do
          g <- genS p
          if genWins g
            then do
              let v = winScore - (ply + 1)
                  best = case genMoves g of ((_, q) : _) -> hashKey q; [] -> 0
              store o key ply depth Exact v best
              pure (v, best)
            else do
              killers <- getsS (IM.findWithDefault [] ply . stKillers)
              let ttBest = maybe 0 eBest entry
                  ordered = orderMoves o pl ttBest killers (genMoves g)
              (v, best) <- loop key killers ordered (0 :: Int) alpha0 (negate winScore - 1) 0
              let bound
                    | v <= alpha0 = Upper
                    | v >= beta = Lower
                    | otherwise = Exact
              store o key ply depth bound v best
              pure (v, best)
  where
    child d a b q = fmap (negate . fst) (negamax o (other pl) d (ply + 1) (negate b) (negate a) q)
    loop _ _ [] _ _ best bestKey = pure (best, bestKey)
    loop key killers ((_, q) : rest) i alpha best bestKey = do
      v <-
        if i == 0
          then child (depth - 1) alpha beta q
          else do
            let r = if soReductions o && i >= reducedFrom && depth >= 3 then 1 else 0
            v1 <- child (depth - 1 - r) alpha (alpha + 1) q
            v2 <- if v1 > alpha && r > 0 then child (depth - 1) alpha (alpha + 1) q else pure v1
            if v2 > alpha && v2 < beta then child (depth - 1) alpha beta q else pure v2
      let qk = hashKey q
          (best', bestKey') = if v > best then (v, qk) else (best, bestKey)
          alpha' = max alpha v
      if alpha' >= beta
        then do
          modifyS (\s -> s {stKillers = IM.insert ply (take 2 (qk : filter (/= qk) killers)) (stKillers s)})
          pure (best', bestKey')
        else loop key killers rest (i + 1) alpha' best' bestKey'

-- | The first index (from 0) in a node's move order whose move gets the
-- late-move reduction, at a remaining depth of at least 3 (the root has none).
reducedFrom :: Int
reducedFrom = 3

-- | A node's move order without the table move and the killers: the static
-- score 'soOrder' alone, best first, ties in the generator's order. The
-- order an interior node uses when neither applies (E49-S02's diagnostic).
staticOrder :: SearchOptions -> Player -> [(Move, B.Position)] -> [(Move, B.Position)]
staticOrder o pl = orderMoves o pl 0 []

-- | Table move first, then killers, then the static score (best first).
orderMoves :: SearchOptions -> Player -> Key -> [Key] -> [(Move, B.Position)] -> [(Move, B.Position)]
orderMoves o pl ttBest killers ms = map snd (sortOn fst (map rank ms))
  where
    rank x@(_, q) =
      let k = hashKey q
          cls
            | k == ttBest && ttBest /= 0 = 0 :: Int
            | k `elem` killers = 1
            | otherwise = 2
          static = case B.ending q of
            Just e -> negate (endValue pl 0 e)
            Nothing -> negate (soOrder o pl q)
       in ((cls, static), x)

-- | The root: every move searched, the best move and its value.
rootSearch :: SearchOptions -> Int -> [(Move, B.Position)] -> Key -> B.Position -> M s (Int, Move)
rootSearch o depth ms prevBest p = do
  let pl = B.toMove p
      ordered = case break (\(_, q) -> hashKey q == prevBest) ms of
        (before, x : after) -> x : before ++ after
        _ -> ms
      go [] _ best = pure best
      go ((m, q) : rest) i (bv, bm) = do
        v <-
          if i == (0 :: Int)
            then fmap (negate . fst) (negamax o (other pl) (depth - 1) 1 (negate winScore - 1) (negate (negate winScore - 1)) q)
            else do
              v1 <- fmap (negate . fst) (negamax o (other pl) (depth - 1) 1 (negate (bv + 1)) (negate bv) q)
              if v1 > bv then fmap (negate . fst) (negamax o (other pl) (depth - 1) 1 (negate winScore - 1) (negate bv) q) else pure v1
        go rest (i + 1) (if i == 0 || v > bv then (v, m) else (bv, bm))
  case ordered of
    [] -> pure (negate winScore, [])
    _ -> go ordered 0 (negate winScore - 1, [])

-- | The deepening, one finished iteration per depth, until the budget runs
-- out, the depth limit is reached, or the result is a proven win or loss.
-- The first iteration ignores the budget, so a move always comes back.
-- Empty when the game is over or the player to move has no complete move.
iterations :: SearchOptions -> B.Position -> [Iteration]
iterations o p = map fst (iterationsWith False o p)

-- | 'iterations', each with the engine's line after it (training mode,
-- spec @.ai/specs/2026-12-26-training-mode.md@): up to 4 replies to
-- 'itMove', read from the transposition table once the iteration has
-- finished and before the next one starts ('lineAfter'). The iterations
-- are exactly those of 'iterations': the line costs no node. Empty replies
-- when there is no search (a single move, or one that scores at once).
iterationsWithLine :: SearchOptions -> B.Position -> [(Iteration, [Move])]
iterationsWithLine = iterationsWith True

iterationsWith :: Bool -> SearchOptions -> B.Position -> [(Iteration, [Move])]
iterationsWith withLine o p
  | isJust (B.ending p) = []
  | otherwise = case genMoves rootGen of
      [] -> []
      ms | genWins rootGen -> [(Iteration 1 (fst (headOr ms)) (winScore - 1) (genExpanded rootGen) 0, [])]
      [(m, _)] -> [(Iteration 1 m 0 (genExpanded rootGen) 0, [])]
      ms -> iterationsAmongWith withLine o (genExpanded rootGen) ms p
  where
    rootGen = moves p
    headOr (x : _) = x
    headOr [] = error "iterations: no move"

-- | The deepening of 'iterations' over a given list of root moves (complete
-- moves of the player to move in @p@, with their end positions), having
-- already spent @spent@ nodes: the root trap filter, then one finished
-- iteration per depth. 'iterations' is this over every complete move once
-- there are at least two. The training-mode grader
-- ("PaperSoccer.Grading") searches the root without the played move to
-- find the best alternative. Empty for an empty list.
iterationsAmong :: SearchOptions -> Int -> [(Move, B.Position)] -> B.Position -> [Iteration]
iterationsAmong o spent rootMoves p = map fst (iterationsAmongWith False o spent rootMoves p)

iterationsAmongWith :: Bool -> SearchOptions -> Int -> [(Move, B.Position)] -> B.Position -> [(Iteration, [Move])]
iterationsAmongWith _ _ _ [] _ = []
iterationsAmongWith withLine o spent rootMoves p =
  let (safe, cost) = safeRootMoves (min filterCap (soNodes o `div` 4)) (B.toMove p) rootMoves
      searched = if null safe then rootMoves else safe
   in L.runST (L.strictToLazyST (newSt (spent + cost) 0 maxBound) >>= deepen searched 1 0)
  where
    -- lazy 'ST': each iteration runs when the list is forced that far,
    -- after the one before it, on the table it left
    deepen :: [(Move, B.Position)] -> Int -> Key -> St s -> L.ST s [(Iteration, [Move])]
    deepen ms d prevBest st
      | d > soMaxDepth o = pure []
      | otherwise = do
          r <- L.strictToLazyST (runM (rootSearch o d ms prevBest p) st)
          case r of
            Nothing -> pure []
            Just ((v, m), st') -> do
              let it = Iteration d m v (stNodes st') (stCapped st')
                  child = [q | (m', q) <- ms, m' == m]
                  best = case child of
                    (q : _) -> hashKey q
                    [] -> 0
              -- the line is read here, in strict 'ST', after this iteration
              -- and before the next one writes to the table
              line <- case child of
                (q : _) | withLine -> L.strictToLazyST (lineAfter (stTable st') p q)
                _ -> pure []
              next <- if isMate v then pure [] else deepen ms (d + 1) best st' {stLimit = soNodes o, stKillers = IM.empty}
              pure (length m `seq` ((it, line) : next))

-- | The replies after the root move to @q@ (the position after it): from
-- @q@, the table's best child, as long as the entry is 'Exact' and that
-- child is one of the position's complete moves, up to 4 replies. It stops
-- at a missing or non-exact entry, a best child that is none of the moves
-- (an overwritten entry), a position already on the line, or the end of
-- the game: the line can end early, never be wrong. The move generation it
-- needs is not charged to the node count. Read strictly: each entry is
-- looked up, and its move found, before the next lookup.
lineAfter :: T.Table s -> B.Position -> B.Position -> ST s [Move]
lineAfter t root q0 = go (4 :: Int) [hashKey root] q0
  where
    go 0 _ _ = pure []
    go n seen q
      | isJust (B.ending q) = pure []
      | k `elem` seen = pure []
      | otherwise = do
          entry <- T.lookup t k
          case entry of
            Just en
              | eBound en == Exact
              , eBest en /= 0
              , (mv, r) : _ <- [x | x@(_, r') <- genMoves (moves q), hashKey r' == eBest en] ->
                  length mv `seq` fmap (mv :) (go (n - 1) (k : seen) r)
            _ -> pure []
      where
        k = hashKey q

-- | The root trap filter (R11c): the root moves after which the opponent has
-- no reply that scores and no reply after which every move of ours loses at
-- once (stuck or an own goal), with the nodes the check cost. A move that
-- wins at once is safe. The search keeps to these moves when there are any;
-- the leaf threat check alone sees the second kind of trap only at depth 2.
safeRootMoves :: Int -> Player -> [(Move, B.Position)] -> ([(Move, B.Position)], Int)
safeRootMoves cap me ms = go ms [] 0
  where
    holds r = fmap winner (B.ending r) /= Just (other me)
    -- past the cap the check gives up and the search sees every move
    giveUp n = ([], n)
    go [] acc n = (reverse acc, n)
    go (x@(_, q) : rest) acc n
      | n > cap = giveUp n
      | otherwise = case B.ending q of
          Just e
            | winner e == me -> go rest (x : acc) n
            | otherwise -> go rest acc n
          Nothing
            -- cheap first: no reachable goal and no reply that can leave us stuck
            | not (B.goalMaybeReachable q) && B.noStuckReply q -> go rest (x : acc) (n + 1)
            | otherwise ->
                let g = moves q
                    n1 = n + 1 + genExpanded g
                 in if genWins g
                      then go rest acc n1
                      else case trappedBy (genMoves g) n1 of
                        Nothing -> giveUp cap
                        Just (True, n2) -> go rest acc n2
                        Just (False, n2) -> go rest (x : acc) n2
    -- does some reply leave every move of ours losing at once? 'Nothing'
    -- when the cap runs out on the way
    trappedBy [] n = Just (False, n)
    trappedBy ((_, r) : rs) n
      | n > cap = Nothing
      | isJust (B.ending r) || B.hasQuietPass r = trappedBy rs n
      | otherwise =
          let h = movesUntil holds r
              n' = n + 1 + genExpanded h
           in -- a capped generation proves nothing: not a trap
              if genWins h || genCapped h then trappedBy rs n' else Just (True, n')

-- | The stuck-trap half of 'safeRootMoves' for one position (E18, spec
-- @.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md@, B2): after
-- our move (@q@, the opponent to move), does the opponent have a reply after
-- which every move of ours loses at once (stuck or an own goal, R07)?
-- @Just True@ yes, @Just False@ no, 'Nothing' when the check expanded more
-- than @cap@ positions (B4). The cheap proof first (B5): when no reachable
-- end point of the opponent can leave us stuck ('B.noStuckReply'), there is
-- no such reply. A reply that scores is the guard's business, not this one.
stuckTrap :: Int -> Player -> B.Position -> Maybe Bool
stuckTrap cap me q
  | isJust (B.ending q) = Just False
  | B.noStuckReply q = Just False
  | otherwise =
      let g = movesUntilCap (cap + 1) (const False) q
       in if genCapped g then Nothing else go (genMoves g) (1 + genExpanded g)
  where
    holds r = fmap winner (B.ending r) /= Just (other me)
    go [] _ = Just False
    go ((_, r) : rs) n
      | n > cap = Nothing
      | isJust (B.ending r) || B.hasQuietPass r = go rs n
      | otherwise =
          let h = movesUntilCap (max 1 (cap - n)) holds r
              n' = n + 1 + genExpanded h
           in if genWins h then go rs n' else if genCapped h then Nothing else Just True

-- | The most nodes the root trap filter may spend before it gives up; it
-- also never spends more than a quarter of the node budget.
filterCap :: Int
filterCap = 300000

-- | A move in a few milliseconds, whatever the position: the last resort of
-- the clock's hard cap (issue #154, "PaperSoccer.Bot" @chooseMoveTimedWith@)
-- when even the first iteration without the threat check did not finish.
-- The move generation stops after 'quickCap' expanded positions (open
-- branches are finished greedily, so every move is still complete). A move
-- that scores comes first, then one after which the opponent cannot reach
-- our goal ('B.goalMaybeReachable'), then any other move that keeps the game
-- on, and a move that loses at once last; within each group the best by
-- 'soOrder'. 'Nothing' when the game is over or the mover has no move.
quickMove :: SearchOptions -> B.Position -> Maybe Move
quickMove o p
  | isJust (B.ending p) = Nothing
  | otherwise = case sortOn fst [(rank q, m) | (m, q) <- genMoves g] of
      ((_, m) : _) -> Just m
      [] -> Nothing
  where
    me = B.toMove p
    g = movesUntilCap quickCap (\q -> fmap winner (B.ending q) == Just me) p
    rank q = case B.ending q of
      Just e
        | winner e == me -> (0 :: Int, 0)
        | otherwise -> (3, 0)
      Nothing
        | not (B.goalMaybeReachable q) -> (1, negate (soOrder o me q))
        | otherwise -> (2, negate (soOrder o me q))

-- | How many positions 'quickMove' expands at most.
quickCap :: Int
quickCap = 2000

-- | The move of the last iteration finished within the node budget.
bestAtBudget :: SearchOptions -> B.Position -> Maybe Iteration
bestAtBudget o p = case iterations o p of
  [] -> Nothing
  its -> Just (last its)

-- | The root value at a fixed depth, no budget (for tests).
searchValue :: SearchOptions -> Int -> B.Position -> Int
searchValue o d p = case runST (newSt 0 0 maxBound >>= evalM (negamax o (B.toMove p) d 0 (negate winScore - 1) (winScore + 1) p)) of
  Just (v, _) -> v
  Nothing -> error "searchValue: no budget"

-- | Plain minimax over the same moves and leaves: no pruning, no table, no
-- reductions (for tests).
minimaxValue :: Evaluator -> Int -> B.Position -> Int
minimaxValue ev depth p0 = go (B.toMove p0) 0 depth p0
  where
    o = (defaultOptions ev maxBound) {soTable = False, soReductions = False}
    go pl ply d p
      | Just e <- B.ending p = endValue pl ply e
      | d <= 0 = maybe (error "minimaxValue") id (runST (newSt 0 0 maxBound >>= evalM (leafValue o pl ply p)))
      | otherwise = maximum [negate (go (other pl) (ply + 1) (d - 1) q) | (_, q) <- genMoves (moves p)]

-- Endgame solver ---------------------------------------------------------------------

-- | The outcome of an exact proof attempt.
data Proof
  = -- | the player to move wins by force; the move, and how many of its own
    -- moves the win takes at most
    ProvenWin Move Int
  | -- | the player to move loses whatever it does; the move that holds out
    -- longest, and in how many complete moves (both sides) the game ends
    ProvenLoss Move Int
  | -- | no proof within the node cap
    Unknown
  deriving (Eq, Show)

-- | A proof attempt and the nodes it spent; with a proof, the complete moves
-- (both sides) until the game ends under best play (0 when unknown).
data Solved = Solved {solvedProof :: Proof, solvedNodes :: !Int, solvedPlies :: !Int}
  deriving (Eq, Show)

-- | Tries to prove the result of the position exactly: a search that scores
-- every position it cannot resolve as 0 and has no reductions, deepened one
-- complete move at a time until a depth gives a win or a loss score, or the
-- node cap runs out. A win or loss score can only come from real endings
-- and from the leaf threat check (both exact), so a proof is never wrong;
-- running out of nodes, or any move generation hitting the safety cap
-- (its list may be incomplete), gives 'Unknown'. The first win found is the
-- fastest.
solve :: Int -> B.Position -> Solved
solve cap p
  | isJust (B.ending p) = Solved Unknown 0 0
  | otherwise = case genMoves rootGen of
      [] -> Solved Unknown (genExpanded rootGen) 0
      ms
        | genWins rootGen -> Solved (ProvenWin (fst (headOr ms)) 1) (genExpanded rootGen) 1
        -- an incomplete root list proves nothing
        | genCapped rootGen -> Solved Unknown (genExpanded rootGen) 0
        | otherwise -> runST (newSt (genExpanded rootGen) 0 cap >>= go ms 1)
  where
    o = (defaultOptions (\_ _ -> 0) cap) {soReductions = False}
    rootGen = moves p
    headOr (x : _) = x
    headOr [] = error "solve: no move"
    go :: [(Move, B.Position)] -> Int -> St s -> ST s Solved
    go ms d st
      | d > 64 = pure (Solved Unknown (stNodes st) 0)
      | otherwise = do
          r <- runM (rootSearch o d ms 0 p) st
          case r of
            Nothing -> pure (Solved Unknown cap 0)
            Just ((v, m), st')
              -- a generation past the safety cap was finished greedily, so its
              -- move list may be incomplete: no proof from such a search
              | stCapped st' > 0 -> pure (Solved Unknown (stNodes st') 0)
              -- a win at ply k takes (k + 1) `div` 2 of our own moves
              | v > winScore - 10000 -> pure (Solved (ProvenWin m ((winScore - v + 1) `div` 2)) (stNodes st') (winScore - v))
              | v < 10000 - winScore -> pure (Solved (ProvenLoss m (v + winScore)) (stNodes st') (v + winScore))
              | otherwise -> go ms (d + 1) st' {stKillers = IM.empty}
