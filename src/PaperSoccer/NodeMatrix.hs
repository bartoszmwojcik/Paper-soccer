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
  ) where

import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board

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
