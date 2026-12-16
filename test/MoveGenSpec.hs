-- | E48-S06 (issue #258): the move generator does its own work with less
-- allocation. Class 1: 'movesUntilCap' must give exactly what it gave
-- before, the moves in the same order with the same end positions, the
-- same expansion count and the same capped and win flags, for every cap and
-- stop predicate. 'referenceMovesUntilCap' below is the generator copied
-- from "PaperSoccer.Search" as it was before the change.
module MoveGenSpec (tests) where

import AccessSpec (botPositions, randomPositionGen)
import Control.Monad (forM_)
import Data.IntMap.Strict qualified as IM
import Data.IntSet qualified as IS
import Data.Maybe (isJust)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Search (Gen (..), moves, movesUntilCap, safetyCap)
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "the move generator with less allocation, in the same order (E48-S06)"
    [ testProperty "random positions (a random prefix of a random game, finished games included): every cap and stop predicate gives the reference's moves in its order, its count and its flags" $
        QC.withNumTests 1000 $ QC.forAll randomPositionGen $ \(s, ds) ->
          case B.replay s ds of
            Left e -> QC.counterexample ("replay failed: " <> show e) False
            Right p -> case mismatch allCases p of
              Nothing -> QC.property True
              Just why -> QC.counterexample (sizeName s <> " after " <> show ds <> ": " <> why) False
    , testCase "every position along the bot games (dense boards, long chains) equals the reference" $
        forM_ botPositions $ \(s, ds) -> case B.replay s ds of
          Left e -> assertFailure ("replay failed: " <> show e)
          Right p -> maybe (pure ()) (assertFailure . (\w -> sizeName s <> " after " <> show ds <> ": " <> w)) (mismatch botCases p)
    , testCase "the cases the comparison must reach occur: a win found, the cap hit, many moves" $ do
        let ps = [p | (s, ds) <- botPositions, Right p <- [B.replay s ds]]
            gs = map moves ps
        assertBool "a generation stopped at a win" (any genWins gs)
        assertBool "a generation with more than 50 moves" (any ((> 50) . length . genMoves) gs)
        assertBool "a capped generation" (any (\p -> genCapped (movesUntilCap 3 (const False) p)) ps)
    , testCase "kick-off of 10x8: the eight passes, in the reference's order, nothing expanded beyond the root" $ do
        let p = B.newGame Size10x8
            g = moves p
        map fst (genMoves g) @?= map fst (genMoves (referenceMovesUntilCap safetyCap (const False) p))
        length (genMoves g) @?= 8
        genExpanded g @?= 1
    ]

-- | The generator against the reference for each (cap, stop predicate)
-- case: the first difference in the expansion count, the flags or the move
-- list (passes, end hash, end state, order).
mismatch :: [(Int, String)] -> B.Position -> Maybe String
mismatch cases p = case [why | (cap, name) <- cases, Just stop <- [lookup name stops], Just why <- [differs cap name stop]] of
  [] -> Nothing
  why : _ -> Just why
  where
    me = B.toMove p
    stops =
      [ ("none", const False)
      , ("wins", \q -> fmap winner (B.ending q) == Just me)
      , ("any finished", const True)
      , ("loses", \q -> fmap winner (B.ending q) == Just (other me))
      ]
    differs cap name stop
      | summary new /= summary ref =
          Just ("cap " <> show cap <> ", stop " <> name <> ": " <> show (summary new) <> " vs reference " <> show (summary ref))
      | otherwise = Nothing
      where
        new = movesUntilCap cap stop p
        ref = referenceMovesUntilCap cap stop p
    summary g = (genExpanded g, genCapped g, genWins g, [(m, B.hash q, B.stateKey q) | (m, q) <- genMoves g])

-- | Every cap with every stop predicate: small caps that cut the search and
-- finish branches greedily, and 5000, which almost every position finishes
-- below (a random game can leave a position whose generation runs to the
-- safety cap, too slow to repeat 24 times; the bot games below use it).
allCases :: [(Int, String)]
allCases = [(cap, name) | cap <- [5000, 1, 2, 5, 17, 60], name <- ["none", "wins", "any finished", "loses"]]

-- | Along the bot games, where generations are long: the safety cap, a
-- small and a medium cap, the search's two predicates.
botCases :: [(Int, String)]
botCases = [(cap, name) | cap <- [safetyCap, 3, 40], name <- ["none", "wins"]]

-- | 'movesUntilCap' before E48-S06.
referenceMovesUntilCap :: Int -> (B.Position -> Bool) -> B.Position -> Gen
referenceMovesUntilCap cap wins root
  | isJust (B.ending root) = Gen [] 0 False False
  | otherwise = go 0 IS.empty [([], root)] []
  where
    me = B.toMove root
    finished q = isJust (B.ending q) || B.toMove q /= me
    key = fromIntegral . B.hash
    go n _ [] acc = Gen (dedupe acc) n False False
    go n seen stack@((path, p) : rest) acc
      | n >= cap = Gen (dedupe (map (uncurry greedy) stack ++ acc)) n True False
      | otherwise =
          let kids = [(d : path, B.passUnchecked d p) | d <- B.legalPasses p]
              done = [k | k@(_, q) <- kids, finished q]
              open = [k | k@(_, q) <- kids, not (finished q), not (IS.member (key q) seen)]
              seen' = foldl' (\s (_, q) -> IS.insert (key q) s) seen open
           in case [k | k@(_, q) <- done, wins q] of
                ((path', q) : _) -> Gen [(reverse path', q)] (n + 1) False True
                [] -> go (n + 1) seen' (open ++ rest) (done ++ acc)
    dedupe ms = IM.elems (IM.fromListWith (\_ old -> old) [(key q, (reverse path, q)) | (path, q) <- reverse ms])
    greedy path p
      | finished p = (path, p)
      | otherwise =
          let options = [(d, B.passUnchecked d p) | d <- B.legalPasses p]
              safeEnd q = finished q && maybe True ((== me) . winner) (B.ending q)
           in case [o | o@(_, q) <- options, safeEnd q] ++ [o | o@(_, q) <- options, not (finished q)] ++ options of
                ((d, q) : _) -> greedy (d : path) q
                [] -> (path, p)
