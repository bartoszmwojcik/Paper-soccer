-- | E48-S04 (issue #256): the learned evaluation's network output is
-- computed without lists or array copies per leaf. Class 1: 'L.netOutput'
-- must equal the pass it replaces ('L.netOutputReference') bit for bit, not
-- only within a tolerance, signed zeros included: on random nets with finite
-- weights (as 'L.decodeModel' guarantees) and on the shipped models.
module NetOutputSpec (tests) where

import AccessSpec (botPositions, randomPositionGen)
import Control.Monad (forM_, replicateM)
import GHC.Float (castDoubleToWord64)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board (Direction, Size)
import PaperSoccer.Features (SealState (..), featureCount, featureVector)
import PaperSoccer.Learned (Layer (..), Model (..), Net (..), mkLayer, netInputCount, netOutput, netOutputReference)
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.Learned.MlpG3 qualified as MlpG3
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "the MLP forward pass without lists (E48-S04)"
    [ testProperty "random nets and inputs (zero and negative-zero weights, cancelling sums): bit-identical to the reference" $
        QC.withMaxSuccess 5000 $ QC.forAll netGen $ \n ->
          QC.forAll inputGen $ \(s, xs) -> sameBits n s xs
    , testProperty "nets built so that sums are signed zeros (all features 0, mostly negative weights): bit-identical, the sign of zero included" $
        QC.withMaxSuccess 5000 $ QC.forAll zeroNetGen $ \n ->
          QC.forAll (QC.elements [minBound .. maxBound]) $ \s -> sameBits n s (replicate featureCount 0)
    , testProperty "the shipped MLPs (it08, mlp-g3) on random positions: bit-identical to the reference" $
        QC.withMaxSuccess 500 $ QC.forAll randomPositionGen $ \sp ->
          QC.conjoin [sameBits n s xs | n <- shipped, Just (s, xs) <- [features sp]]
    , testCase "the shipped MLPs along the bot games, every seal state that occurs: bit-identical" $
        forM_ shipped $ \n -> forM_ botPositions $ \sp -> forM_ (features sp) $ \(s, xs) ->
          assertBool (show (s, xs)) (bits (netOutput n s xs) == bits (netOutputReference n s xs))
    , testCase "a zero seal weight after a negative-zero sum: +0 as the one-hot products give, not the -0 of adding the weight alone (negative)" $ do
        -- bias -0, every feature weight negative and every feature 0: the
        -- feature sum is -0. The seal weight is -0 and another one-hot
        -- weight positive, so the old pass adds a +0 product and gets +0;
        -- @acc + w_s@ alone would be -0. The output layer (bias -0,
        -- weight 1) keeps the sign: -0 + 1 * (+0) is +0, -0 + 1 * (-0) is -0.
        let row = replicate featureCount (-1) <> [1, -0.0, 1, 1]
            n = Net [layer [row] [-0.0], layer [[1]] [-0.0]]
            xs = replicate featureCount 0
        bits (netOutputReference n SealOwn xs) @?= bits 0
        bits (netOutput n SealOwn xs) @?= bits 0
    , testCase "another input shape (a feature list one too long or short) takes the reference path" $ do
        forM_ (take 1 shipped) $ \n -> forM_ [replicate (featureCount + 1) 1, replicate (featureCount - 1) 1] $ \xs ->
          bits (netOutput n SealNeither xs) @?= bits (netOutputReference n SealNeither xs)
    ]

bits :: Double -> Word
bits = fromIntegral . castDoubleToWord64

sameBits :: Net -> SealState -> [Int] -> QC.Property
sameBits n s xs =
  let new = netOutput n s xs
      old = netOutputReference n s xs
   in QC.counterexample (show (s, xs, new, old)) (bits new == bits old)

layer :: [[Double]] -> [Double] -> Layer
layer rows b = either error id (mkLayer rows b)

shipped :: [Net]
shipped = [n | m <- [Mlp.releaseModel, MlpG3.releaseModel], Just n <- [mdNet m]]

features :: (Size, [Direction]) -> Maybe (SealState, [Int])
features (s, ds) = case B.replay s ds of
  Right p | B.ending p == Nothing -> Just (featureVector p)
  _ -> Nothing

-- | A weight: often a small integer or a signed zero, so sums cancel to
-- exact zeros and the sign of a zero matters; otherwise any magnitude.
weightGen :: QC.Gen Double
weightGen =
  QC.frequency
    [ (3, pure 0)
    , (3, pure (-0.0))
    , (6, fromIntegral <$> QC.chooseInt (-3, 3))
    , (6, QC.choose (-1, 1))
    , (2, (* 1.0e-300) <$> QC.choose (-1, 1))
    , (2, (* 1.0e6) <$> QC.choose (-1, 1))
    ]

-- | One or two hidden layers of 1-8 units, then one output. A layer of one
-- unit is frequent: there the sign of a zero reaches the output.
netGen :: QC.Gen Net
netGen = do
  hidden <- QC.chooseInt (1, 2)
  sizes <- replicateM hidden (QC.frequency [(1, pure 1), (2, QC.chooseInt (1, 8))])
  ls <- mapM dense (zip (netInputCount : sizes) (sizes <> [1]))
  pure (Net ls)
  where
    dense (ins, outs) = layer <$> replicateM outs (replicateM ins weightGen) <*> replicateM outs weightGen

-- | A seal state and 'featureCount' features, often zero, sometimes all
-- zero (then a unit's feature sum is a signed zero).
inputGen :: QC.Gen (SealState, [Int])
inputGen = do
  s <- QC.elements [minBound .. maxBound]
  xs <-
    QC.frequency
      [ (1, pure (replicate featureCount 0))
      , (3, replicateM featureCount (QC.frequency [(3, pure 0), (5, QC.chooseInt (-5, 5)), (1, QC.chooseInt (-300, 300))]))
      ]
  pure (s, xs)

-- | A net whose sums are often signed zeros on all-zero features: biases and
-- output weights of 0, -0 or +-1, feature weights mostly negative (so each
-- product is -0), seal weights of 0, -0 or +-1. A first-layer unit's
-- feature sum is then -0 about one time in ten, and one or two units let
-- the sign reach the output.
zeroNetGen :: QC.Gen Net
zeroNetGen = do
  units <- QC.chooseInt (1, 2)
  rows <- replicateM units ((<>) <$> replicateM featureCount featureW <*> replicateM (netInputCount - featureCount) small)
  b1 <- replicateM units signedZero
  out <- replicateM units small
  b2 <- small
  pure (Net [layer rows b1, layer [out] [b2]])
  where
    signedZero = QC.elements [0, -0.0]
    small = QC.elements [0, -0.0, 1, -1]
    featureW = QC.frequency [(9, QC.elements [-1, -0.0]), (1, QC.elements [0, 1])]
