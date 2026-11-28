-- | E08-S01 (issue #37): the trap-aware evaluation. Each feature is checked
-- on hand-built positions; the flood fill behind reply quality and stuck
-- risk covers every real end point.
module EvalSpec (tests) where

import Data.Maybe (isNothing)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (completeMoves)
import PaperSoccer.Eval
import SearchSpec (samplePositions)
import Test.Tasty
import Test.Tasty.HUnit

bb :: Size -> [Direction] -> B.Position
bb s ds = either (error . show) id (B.replay s ds)

tests :: TestTree
tests =
  testGroup
    "evaluation (E08-S01)"
    [ testCase "a fresh game: full mobility, eight replies, no density, the tempo bonus" $ do
        let f = features (B.newGame Size10x8)
        fMobility f @?= 8
        fFewReplies f @?= 0
        fAllOwnHalf f @?= 0
        fOwnGoalDensity f @?= 0
        fTheirGoalDensity f @?= 0
        fTempo f @?= 1
        fProgress f @?= 0
        -- First defends y = 10 from (4,5); the best reply ends on row 4, six rows out
        fReplyBest f @?= 6
    , testCase "mobility: a ball with fewer free directions scores lower" $ do
        -- N to (4,4), then E to (5,4): the first player at (5,4) cannot go back W
        let p = bb Size10x8 [N, E]
        B.toMove p @?= First
        fMobility (features p) @?= 7
    , testCase "progress: rows towards the goal attacked minus rows towards the own goal" $ do
        -- second to move at (4,4): one row nearer its own (top) goal
        fProgress (features (bb Size10x8 [N])) @?= negate 2
        -- first to move at (5,4): one row nearer the goal it attacks
        fProgress (features (bb Size10x8 [N, E])) @?= 2
    , testCase "goal-area density: touched points around each goal mouth, from the mover's view" $ do
        -- five passes south, each on a free point: second to move at (4,10),
        -- the goal line the second player attacks
        let p = bb Size10x8 [S, S, S, S, S]
        B.toMove p @?= Second
        B.ball p @?= (4, 10)
        fTheirGoalDensity (features p) @?= 3
        fOwnGoalDensity (features p) @?= 0
    , testCase "the score from either player's view is the same number, negated" $
        mapM_
          ( \(s, h) -> do
              let p = bb s h
              evaluateWith handWeights First p @?= negate (evaluateWith handWeights Second p)
              evaluateWith handWeights (B.toMove p) p @?= score handWeights p
          )
          =<< samples
    , testCase "reply quality and stuck risk cover every real end point (the flood fill over-approximates)" $
        mapM_
          ( \(s, h) -> do
              let p = bb s h
                  ends = B.reachableEnds p
                  real = [B.ball q | (_, q) <- completeMoves p, isNothing (B.ending q)]
              mapM_ (\pt -> assertBool ("end point " <> show pt <> " missed after " <> show h) (pt `elem` ends)) real
          )
          =<< samples
    , testCase "weights round-trip through the list form used by bot-tune" $ do
        fromWeightList (weightList handWeights) @?= Just handWeights
        fromWeightList (weightList fittedWeights) @?= Just fittedWeights
        fromWeightList [1, 2, 3] @?= Nothing
    ]
  where
    samples = concat <$> mapM (\s -> map ((,) s) <$> samplePositions s 61 30) allSizes
