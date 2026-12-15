-- | E48-S03 (issue #255): the used-direction mask of a point is read in one
-- step instead of direction by direction. Class 1: the new mask, and with it
-- 'B.legalMask', 'B.legalPasses' and the stuck check of 'B.passUnchecked',
-- must agree with the direction-by-direction implementation it replaces
-- ('B.usedMaskByDirection') on every position.
module LegalMaskSpec (tests) where

import AccessSpec (botPositions, randomPositionGen)
import Data.Bits (complement, setBit, testBit, (.&.))
import Data.Word (Word8)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "legal mask in one step (E48-S03)"
    [ testProperty "random positions: every point's used mask, the legal mask, the legal passes and the stuck check match the reference" $
        QC.withMaxSuccess 500 $ QC.forAll randomPositionGen $ \(s, ds) ->
          case firstMismatch s ds of
            Nothing -> QC.property True
            Just why -> QC.counterexample why False
    , testCase "every position along the bot games (dense boards, sealed goals) matches the reference" $
        mapM_ (\(s, ds) -> maybe (pure ()) assertFailure (firstMismatch s ds)) botPositions
    , testCase "after N from the centre of 10x8: N used at the centre, S used at the ball, nothing else" $ do
        let s = Size10x8
            (cx, cy) = centre s
            p = either (error . show) id (B.replay s [N])
        B.usedMask p (cx, cy) @?= bit0 N
        B.usedMask p (cx, cy - 1) @?= bit0 S
        B.usedMask p (cx + 1, cy) @?= 0
        B.legalPasses p @?= [d | d <- allDirections, d /= S]
    , testCase "the first column and the first two rows: the backward lookups below index 0 read as unused, no error (negative)" $ do
        let p = B.newGame Size8x8
        mapM_ (\pt -> B.usedMask p pt @?= 0) [(x, y) | x <- [0 .. sizeWidth Size8x8], y <- [0, 1]]
        mapM_ (\pt -> B.usedMask p pt @?= 0) [(0, y) | y <- [0 .. sizeLength Size8x8]]
    ]
  where
    bit0 d = setBit 0 (directionIndex d) :: Word8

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
  | not (null badPoints) = Just ("used masks differ at " <> show (take 3 badPoints))
  | B.legalMask p /= refLegal = Just ("legal mask " <> show (B.legalMask p) <> " vs reference " <> show refLegal)
  | B.legalPasses p /= refPasses = Just ("legal passes " <> show (B.legalPasses p) <> " vs reference " <> show refPasses)
  | stuck /= refStuck = Just ("stuck " <> show stuck <> " vs reference " <> show refStuck)
  | otherwise = Nothing
  where
    points = [(x, y) | x <- [0 .. sizeWidth s], y <- [0 .. sizeLength s]]
    badPoints = [(pt, B.usedMask p pt, B.usedMaskByDirection p pt) | pt <- points, B.usedMask p pt /= B.usedMaskByDirection p pt]
    pt0 = B.ball p
    -- the legal passes before the ending is looked at, by the reference
    refFree = geometryMask s pt0 .&. complement (B.usedMaskByDirection p pt0)
    refLegal = if B.ending p == Nothing then refFree else 0
    refPasses = [d | d <- allDirections, testBit refLegal (directionIndex d)]
    stuck = case B.ending p of
      Just (Stuck _) -> True
      _ -> False
    -- the stuck check of 'B.passUnchecked': a position not ended by a goal
    -- whose ball has no free direction left
    refStuck = case B.ending p of
      Just (Goal _) -> False
      Just (OwnGoal _) -> False
      _ -> onField s pt0 && refFree == 0

-- | The directions the geometry allows from a field point.
geometryMask :: Size -> Point -> Word8
geometryMask s pt
  | onField s pt = foldl setBit 0 [directionIndex d | d <- allDirections, geometryReason s pt d == Nothing]
  | otherwise = 0
