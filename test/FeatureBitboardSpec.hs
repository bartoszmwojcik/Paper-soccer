-- | E48-S05 (issue #257): the learned evaluation's features are computed on
-- the bitboards. Class 1: 'E.features', and with it the feature vector the
-- MLP reads ('featureVector'), must equal the point-by-point computation it
-- replaces exactly, on every position. 'referenceFeatures' below is that
-- computation, copied from "PaperSoccer.Eval" as it was before the change.
module FeatureBitboardSpec (tests) where

import AccessSpec (botPositions, randomPositionGen)
import Control.Monad (forM_)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Eval qualified as E
import PaperSoccer.Features (SealState (..), distanceCap, featureVector, spaceCap)
import PaperSoccer.Ladder (grPasses, parseLevel, playGameRecord)
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "the learned evaluation's features on bitboards (E48-S05)"
    [ testProperty "random positions, every position on the way (finished games included): features, end-point summary, densities and feature vector equal the reference" $
        QC.withMaxSuccess 1000 $ QC.forAll randomPositionGen $ \(s, ds) ->
          case firstMismatch s ds of
            Nothing -> QC.property True
            Just why -> QC.counterexample why False
    , testCase "every position along the bot games (dense boards, sealed goals) equals the reference" $
        forM_ botPositions $ \(s, ds) -> case B.replay s ds of
          Left e -> assertFailure ("replay failed: " <> show e)
          Right p -> maybe (pure ()) assertFailure (mismatch s p)
    , testCase "the finished bot games (goal, own goal or stuck): no end points, the same features" $
        forM_ finishedGames $ \(s, ds) -> do
          let p = either (error . show) id (B.replay s ds)
          assertBool "game over" (B.ending p /= Nothing)
          B.reachableEndRows id p @?= (0, 0, minBound)
          maybe (pure ()) assertFailure (mismatch s p)
    , testCase "the ball on the middle of a goal line, the goal open: goal points are never end points (negative)" $
        forM_ allSizes $ \s -> do
          let (cx, cy) = centre s
              p = either (error . show) id (B.replay s (replicate cy N))
              l = sizeLength s
          B.ball p @?= (cx, 0)
          B.ending p @?= Nothing
          assertBool "the pass into the goal is legal" (N `elem` B.legalPasses p)
          assertBool "no end point off the field" (all (\(_, y) -> y >= 0 && y <= l) (B.reachableEnds p))
          let (n, _, _) = B.reachableEndRows id p
          n @?= length (B.reachableEnds p)
          maybe (pure ()) assertFailure (mismatch s p)
    , testCase "kick-off of 10x8: the eight free neighbours are the end points, nothing near a goal line is occupied" $ do
        let p = B.newGame Size10x8
            f = E.features p
        f @?= referenceFeatures p
        E.fMobility f @?= 8
        E.fFewReplies f @?= 0
        E.fOwnGoalDensity f @?= 0
        E.fTheirGoalDensity f @?= 0
    ]

-- | The bot games played to the end, on both sizes.
finishedGames :: [(Size, [Direction])]
finishedGames =
  [ (s, grPasses (playGameRecord la lb s sd))
  | s <- allSizes
  , sd <- [1 .. 3 :: Int]
  , (a, b) <- [("ab2", "ab4"), ("ab4", "ab2")]
  , Just la <- [parseLevel a]
  , Just lb <- [parseLevel b]
  ]

-- | Replays the passes and checks every position on the way; the first
-- disagreement, with the passes that reach it.
firstMismatch :: Size -> [Direction] -> Maybe String
firstMismatch s ds = go [] (B.newGame s) ds
  where
    go done p rest
      | Just why <- mismatch s p = Just (sizeName s <> " after " <> show (reverse done) <> ": " <> why)
      | otherwise = case rest of
          [] -> Nothing
          d : more -> case B.pass d p of
            Left e -> Just (sizeName s <> " after " <> show (reverse done) <> ": pass " <> show d <> " rejected: " <> show e)
            Right p' -> go (d : done) p' more

mismatch :: Size -> B.Position -> Maybe String
mismatch s p
  | E.features p /= ref = Just ("features " <> show (E.features p) <> " vs reference " <> show ref)
  | not (null badSummaries) = Just ("end-point summaries differ: " <> show badSummaries)
  | not (null badDensity) = Just ("densities differ: " <> show badDensity)
  | featureVector p /= refVector = Just ("feature vector " <> show (featureVector p) <> " vs reference " <> show refVector)
  | otherwise = Nothing
  where
    ref = referenceFeatures p
    l = sizeLength s
    ends = map snd (B.reachableEnds p)
    refSummary f = let vs = map f ends in (length vs, sum vs, if null vs then minBound else maximum vs)
    badSummaries =
      [ (name, B.reachableEndRows f p, refSummary f)
      | (name, f) <- [("y" :: String, id), ("l - y", (l -)), ("2y + 1", \y -> 2 * y + 1)]
      , B.reachableEndRows f p /= refSummary f
      ]
    badDensity =
      [ (g, B.goalAreaDensity p g, referenceDensity p line)
      | (g, line) <- [(TopGoal, 0), (BottomGoal, l)]
      , B.goalAreaDensity p g /= referenceDensity p line
      ]
    refVector = referenceVector p

-- | 'E.features' before E48-S05: the reply features from the list of end
-- points, the mobility from the list of legal passes, each density point by
-- point.
referenceFeatures :: B.Position -> E.Features
referenceFeatures p =
  E.Features
    { E.fProgress = progress
    , E.fCentre = negate (abs (x - w `div` 2))
    , E.fMobility = length (B.legalPasses p)
    , E.fReplyBest = if null ends then 0 else maximum ends
    , E.fReplyAverage = if null ends then 0 else (4 * sum ends) `div` length ends
    , E.fFewReplies = max 0 (3 - length ends)
    , E.fAllOwnHalf = if not (null ends) && all (< half) ends then 1 else 0
    , E.fOwnGoalDensity = referenceDensity p ownLine
    , E.fTheirGoalDensity = referenceDensity p theirLine
    , E.fTempo = 1
    }
  where
    me = B.toMove p
    (x, y) = B.ball p
    l = sizeLength (B.size p)
    w = sizeWidth (B.size p)
    half = l `div` 2
    fromOwn yy = if attacks me == TopGoal then l - yy else yy
    progress = fromOwn y - (l - fromOwn y)
    ends = map (fromOwn . snd) (B.reachableEnds p)
    ownLine = if attacks me == TopGoal then l else 0
    theirLine = l - ownLine

referenceDensity :: B.Position -> Int -> Int
referenceDensity p line =
  length
    [ () | xx <- [0 .. w], yy <- [line - 2 .. line + 2], yy >= 0, yy <= l
    , onField (B.size p) (xx, yy), not (onSide (B.size p) (xx, yy)), B.isOccupied p (xx, yy) ]
  where
    l = sizeLength (B.size p)
    w = sizeWidth (B.size p)

-- | 'featureVector' with the reference E08 group.
referenceVector :: B.Position -> (SealState, [Int])
referenceVector p = (state, take 9 (E.featureList (referenceFeatures p)) <> access <> [space, space `mod` 2])
  where
    me = B.toMove p
    (kOwn, dOwn) = B.goalAccess 3 p (attacks (other me))
    (kAtt, dAtt) = B.goalAccess 3 p (attacks me)
    state = case (kOwn == 0, kAtt == 0) of
      (False, False) -> SealNeither
      (True, False) -> SealOwn
      (False, True) -> SealAttacked
      (True, True) -> SealBoth
    dist = maybe 0 (min distanceCap)
    access = [kOwn, kAtt, dist dOwn, dist dAtt]
    space = min spaceCap (B.freeSpace p)
