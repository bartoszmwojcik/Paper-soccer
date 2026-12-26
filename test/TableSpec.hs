-- | E48-S07 (issue #259): the transposition table is a mutable table in
-- 'ST' with the rule of the persistent map it replaces. Class 1: the
-- search must give exactly what it gave before, the same iterations (depth,
-- move, score, nodes, capped count), the same fixed-depth values and the
-- same proofs. "SearchReference" is the search copied from
-- "PaperSoccer.Search" as it was before the change; the table itself is
-- checked against a 'IM.IntMap' with the old store rule, its capacity
-- included.
module TableSpec (tests) where

import AccessSpec (botPositions, randomPositionGen)
import Control.Monad (foldM, forM_)
import Control.Monad.ST (ST, runST)
import Data.Bits (shiftL, xor)
import Data.Int (Int64)
import Data.IntMap.Strict qualified as IM
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), evaluate, levelById, searchOptions, strongLevel)
import PaperSoccer.Search (Iteration (..), Proof (..), SearchOptions (..), Solved (..), bestAtBudget, defaultOptions, iterations, searchValue, solve)
import PaperSoccer.Search.Table (Bound (..), Entry (..))
import PaperSoccer.Search.Table qualified as T
import SearchReference qualified as Ref
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "the transposition table in ST with the same replacement rule (E48-S07)"
    [ testProperty "random stores against the old rule on an IntMap: every lookup and the size agree after each store, at small capacities" $
        QC.withNumTests 2000 $ QC.forAll opsGen $ \(cap, ops) ->
          case tableAgainstModel cap ops of
            Nothing -> QC.property True
            Just why -> QC.counterexample why False
    , testCase "a full table at the search's capacity (2^20 keys): new keys are refused, keys in it still take deeper entries" $ do
        let cap = 2 ^ (20 :: Int)
            key :: Int -> Int64
            key i = fromIntegral ((i * 0x9E3779B97F4A7C15) `xor` (i `shiftL` 7))
            (n, hits, refused, deeper, kept) = runST $ do
              t0 <- T.new cap
              t1 <- foldM (\t i -> T.store t (key i) (Entry 3 Exact i 0)) t0 [1 .. cap + 1000]
              -- the first cap keys are in (every 97th checked, and the last),
              -- the 1000 after them are not
              hs <- mapM (\i -> fmap (== Just (Entry 3 Exact i 0)) (T.lookup t1 (key i))) ([1, 98 .. cap] ++ [cap])
              rs <- mapM (\i -> fmap (== Nothing) (T.lookup t1 (key i))) [cap + 1, cap + 1000]
              -- a deeper entry replaces, a shallower one does not
              t2 <- T.store t1 (key 5) (Entry 4 Lower (-7) 9)
              t3 <- T.store t2 (key 6) (Entry 2 Upper (-8) 9)
              d <- T.lookup t3 (key 5)
              k <- T.lookup t3 (key 6)
              pure (T.size t3, and hs, and rs, d, k)
        n @?= cap
        assertBool "a stored key is missing" hits
        assertBool "a key past the capacity was added" refused
        deeper @?= Just (Entry 4 Lower (-7) 9)
        kept @?= Just (Entry 3 Exact 6 0)
    , testProperty "random positions (a random prefix of a random game): every iteration of the search equals the reference's, for four evaluations and three budgets" $
        QC.withNumTests 50 $ QC.forAll randomPositionGen $ \(s, ds) ->
          case B.replay s ds of
            Left e -> QC.counterexample ("replay failed: " <> show e) False
            Right p -> case searchMismatch p of
              Nothing -> QC.property True
              Just why -> QC.counterexample (sizeName s <> " after " <> show ds <> ": " <> why) False
    , testCase "positions along the bot games (dense boards): the search, the fixed-depth value and the solver equal the reference's" $
        forM_ (every 20 botPositions) $ \(s, ds) -> case B.replay s ds of
          Left e -> assertFailure ("replay failed: " <> show e)
          Right p -> do
            let at = sizeName s <> " after " <> show ds <> ": "
            maybe (pure ()) (assertFailure . (at <>)) (searchMismatch p)
            forM_ [1, 2] $ \d ->
              assertEqual (at <> "searchValue at depth " <> show d) (Ref.searchValue fixed d p) (searchValue fixed d p)
            forM_ [50, 3000] $ \c ->
              assertEqual (at <> "solve " <> show c) (Ref.solve c p) (solve c p)
    , testCase "the cases the comparison must reach occur: several iterations, a search the budget stopped, a solver proof" $ do
        let ps = [p | (s, ds) <- every 20 botPositions, Right p <- [B.replay s ds]]
            o = defaultOptions evaluate 20000
        assertBool "a search with three iterations or more" (any ((>= 3) . length . iterations o) ps)
        assertBool "a search the budget stopped before its depth limit" (any (\p -> maybe False ((< soMaxDepth o) . itDepth) (bestAtBudget o p)) ps)
        assertBool "a solver proof" (any (\p -> solvedProof (solve 3000 p) /= Unknown) ps)
    ]
  where
    fixed = (defaultOptions evaluate maxBound) {soReductions = False}

-- | The search options of four evaluations at a node budget: the old score
-- (strong), the access score, the learned MLP (level 5) and the old score
-- without reductions.
allOptions :: [Int -> SearchOptions]
allOptions =
  [searchOptions (configOf strongLevel), searchOptions (configOf (level "search-access")), searchOptions (configOf (level "search-learned-mlp")), \n -> (defaultOptions evaluate n) {soReductions = False}]
  where
    level i = maybe (error ("no level " <> i)) id (levelById i)
    configOf l = case levelAlgorithm l of
      Search c -> c
      _ -> error ("not a search level: " <> levelId l)

-- | The first difference between the search and the reference: the whole
-- list of iterations, at three budgets for every evaluation.
searchMismatch :: B.Position -> Maybe String
searchMismatch p = case [why | (i, mk) <- zip [0 :: Int ..] allOptions, n <- [300, 3000, 20000], Just why <- [differs i (bounded (mk n)) n]] of
  [] -> Nothing
  why : _ -> Just why
  where
    -- late in a game the first iteration alone can cost millions of nodes;
    -- the threat check stops at the budget, as in the learned levels
    bounded o = o {soFirst = min (soFirst o) (soNodes o)}
    differs i o n =
      let new = iterations o p
          old = Ref.iterations o p
       in if new == old then Nothing else Just ("options " <> show i <> " at " <> show n <> " nodes: " <> show new <> ", the reference " <> show old)

every :: Int -> [a] -> [a]
every k xs = [x | (i, x) <- zip [0 :: Int ..] xs, i `mod` k == 0]

-- Table against the model ----------------------------------------------------------

-- | A store: the key, the depth, the bound, the score, the best child.
type Op = (Int, Int, Bound, Int, Int64)

opsGen :: QC.Gen (Int, [Op])
opsGen = do
  cap <- QC.elements [1, 2, 3, 7, 40, 600, 5000]
  poolSize <- QC.elements [5, 60, 2500]
  -- keys over the whole Int range, small ones (0 included), and chains
  -- that share their low 13 bits, so they collide at every table size up
  -- to 8192 slots, some starting at the last slots so the probe wraps
  pool <- QC.vectorOf poolSize $
    QC.frequency
      [ (1, QC.choose (-3, 3))
      , (6, QC.chooseAny)
      , (3, (\c j -> c + j * 8192) <$> QC.elements [0, 5, 1021, 1023, 4095, -1] <*> QC.choose (-40, 40))
      ]
  n <- QC.choose (0, 3000)
  ops <- QC.vectorOf n $ do
    k <- QC.elements pool
    d <- QC.choose (-1, 8)
    b <- QC.elements [Exact, Lower, Upper]
    v <- QC.arbitrary
    best <- QC.arbitrary
    pure (k, d, b, v, best)
  pure (cap, ops)

-- | The old store rule on a map: the entry under the key stays when it is
-- deeper, and a new key is added only while the map has fewer than @cap@.
modelStore :: Int -> IM.IntMap Entry -> Op -> IM.IntMap Entry
modelStore cap m (k, d, b, v, best) =
  let keep = case IM.lookup k m of
        Just old -> eDepth old > d
        Nothing -> IM.size m >= cap
   in if keep then m else IM.insert k (Entry d b v best) m

-- | The first store after which the table and the model differ: the size,
-- the stored key, or (every 100 stores and at the end) any key stored so far.
tableAgainstModel :: Int -> [Op] -> Maybe String
tableAgainstModel cap ops = runST $ do
  t0 <- T.new cap
  go t0 IM.empty (0 :: Int) ops
  where
    allKeys = IM.keys (IM.fromList [(k, ()) | (k, _, _, _, _) <- ops])
    go :: T.Table s -> IM.IntMap Entry -> Int -> [Op] -> ST s (Maybe String)
    go t m _ [] = firstBad t m allKeys
    go t m i (op@(k, _, _, _, _) : rest) = do
      t' <- T.store t (fromIntegral k) (entryOf op)
      let m' = modelStore cap m op
      bad <- firstBad t' m' (if i `mod` 100 == 99 then allKeys else [k])
      case bad of
        Just why -> pure (Just ("after store " <> show i <> " " <> show op <> ": " <> why))
        Nothing
          | T.size t' /= IM.size m' -> pure (Just ("size " <> show (T.size t') <> ", the model " <> show (IM.size m')))
          | otherwise -> go t' m' (i + 1) rest
    entryOf (_, d, b, v, best) = Entry d b v best
    firstBad _ _ [] = pure Nothing
    firstBad t m (k : ks) = do
      e <- T.lookup t (fromIntegral k)
      if e == IM.lookup k m then firstBad t m ks else pure (Just ("key " <> show k <> ": " <> show e <> ", the model " <> show (IM.lookup k m)))
