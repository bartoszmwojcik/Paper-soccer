{-# OPTIONS_GHC -O2 #-}

-- | The node matrix as an input of an evaluation, for the offline comparison
-- of @.ai/specs/research/2026-12-11-node-matrix-offline-comparison/@ (brief
-- @.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md@). Offline
-- research only: no level reads it.
--
-- The matrix is 'B.nodeMatrix' seen from the side to move, as the features
-- of "PaperSoccer.Features" are: when the second player is to move, the
-- board is rotated by 180 degrees, so the side to move always attacks the
-- goal at @y = -1@. On a row-major grid that rotation reverses the list.
module PaperSoccer.NodeMatrix
  ( matrixPoints
  , orientedMatrix
  , orientedBall
    -- * The leaf a matrix model would need (@bot-tune matrixcost@)
  , matrixInputCount
  , matrixInputs
  , denseLeaf
  ) where

import Control.Monad (forM_, when)
import Data.Vector.Unboxed qualified as VU
import Data.Vector.Unboxed.Mutable qualified as VUM
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Learned (Layer (..), layerDot)

-- | The points of the matrix: @(width + 1) * (length + 1)@, 99 on 10x8.
matrixPoints :: Size -> Int
matrixPoints s = (sizeWidth s + 1) * (sizeLength s + 1)

-- | The node matrix from the side to move's view.
orientedMatrix :: B.Position -> [Int]
orientedMatrix p
  | B.toMove p == First = m
  | otherwise = reverse m
  where
    m = B.nodeMatrix p

-- | The ball's index in 'orientedMatrix' (@y * (width + 1) + x@ after the
-- rotation). Meant for a position whose game is not over: the ball is then
-- on the field.
orientedBall :: B.Position -> Int
orientedBall p
  | B.toMove p == First = i
  | otherwise = matrixPoints s - 1 - i
  where
    s = B.size p
    (x, y) = B.ball p
    i = y * (sizeWidth s + 1) + x

-- The leaf of a matrix model ------------------------------------------------------------

-- | The first layer's inputs of model B (@False@) or C (@True@) of the
-- offline comparison: the matrix values, the bounce flags (value under 8),
-- the ball one hot, @k@ for the own goal and the goal attacked (and for C
-- @d@ for both, capped at 20, 0 when sealed, as in "PaperSoccer.Features"),
-- then the seal state one hot. 3 x 99 + 2 + 4 = 303 on 10x8 for B, 305 for C.
matrixInputCount :: Size -> Bool -> Int
matrixInputCount s withD = 3 * matrixPoints s + (if withD then 4 else 2) + 4

-- | The inputs of 'matrixInputCount' for a position whose game is not over:
-- the matrix and the two goal-access searches that today's features also
-- make.
matrixInputs :: Bool -> B.Position -> VU.Vector Double
matrixInputs withD p = VU.create $ do
  v <- VUM.replicate (matrixInputCount s withD) 0
  forM_ (zip [0 ..] (orientedMatrix p)) $ \(i, x) -> do
    VUM.unsafeWrite v i (fromIntegral x)
    when (x < 8) (VUM.unsafeWrite v (n + i) 1)
  VUM.unsafeWrite v (2 * n + orientedBall p) 1
  let acc = [kOwn, kAtt] <> (if withD then [cap dOwn, cap dAtt] else [])
  forM_ (zip [3 * n ..] acc) $ \(i, x) -> VUM.unsafeWrite v i (fromIntegral x)
  VUM.unsafeWrite v (3 * n + length acc + fromEnum (kOwn == 0) + 2 * fromEnum (kAtt == 0)) 1
  pure v
  where
    s = B.size p
    n = matrixPoints s
    me = B.toMove p
    (kOwn, dOwn) = B.goalAccess 3 p (attacks (other me))
    (kAtt, dAtt) = B.goalAccess 3 p (attacks me)
    cap = maybe 0 (min 20)

-- | A one-hidden-layer network on such inputs: ReLU after the first layer,
-- one output. A plain dense product, as "PaperSoccer.Learned" computes
-- today's network.
denseLeaf :: Layer -> Layer -> VU.Vector Double -> Double
denseLeaf l1 l2 x = layerDot l2 0 (VU.generate (VU.length (lyBias l1)) (\i -> max 0 (layerDot l1 i x)))
