{-# LANGUAGE BangPatterns #-}

-- | The bitboard engine (D04, D10). Same rules as "PaperSoccer.Readable",
-- stored for speed: every grid point, the goal points included, gets one bit
-- in a 128-bit board, and the drawn segments are four such boards, one per
-- forward direction (E, SE, S, SW). A segment in a backward direction is the
-- forward segment of the neighbour, so each segment has exactly one bit.
--
-- The legal passes from a point are an 8-bit mask: the geometry mask
-- (precomputed per board size from "PaperSoccer.Board") with the used
-- directions cleared.
--
-- It must agree with the readable engine on every position (R10); the
-- agreement suite in @test/AgreementSpec.hs@ checks it.
module PaperSoccer.Bitboard
  ( Position
    -- * Building positions
  , newGame
  , replay
    -- * Reading a position
  , size
  , ball
  , toMove
  , ending
  , isOccupied
  , legalPasses
  , legalMask
  , StateKey
  , stateKey
    -- * Playing
  , pass
  , passAs
  , passUnchecked
  ) where

import Data.Array.Unboxed (UArray, listArray, (!))
import Data.Bits (complement, setBit, testBit, (.&.))
import Data.Word (Word64, Word8)
import PaperSoccer.Board

-- | 128 bits, as two words.
data BB = BB !Word64 !Word64
  deriving (Eq, Ord, Show)

emptyBB :: BB
emptyBB = BB 0 0

testBB :: BB -> Int -> Bool
testBB (BB lo hi) i
  | i < 64 = testBit lo i
  | otherwise = testBit hi (i - 64)
{-# INLINE testBB #-}

setBB :: BB -> Int -> BB
setBB (BB lo hi) i
  | i < 64 = BB (setBit lo i) hi
  | otherwise = BB lo (setBit hi (i - 64))
{-# INLINE setBB #-}

-- | The fixed facts about one board size, computed once.
data Tables = Tables
  { tSize :: !Size
  , tCols :: !Int
  , tGeom :: !(UArray Int Word8)
  -- ^ per point index: directions the geometry allows
  , tGoal :: !(UArray Int Int)
  -- ^ per point index: 0 none, 1 top goal, 2 bottom goal
  , tSide :: !BB
  -- ^ points on a board side (occupied from the start, R03, R12)
  }

-- Grid: columns x = 0 .. width, rows y = -1 .. length + 1.
mkTables :: Size -> Tables
mkTables s =
  Tables
    { tSize = s
    , tCols = cols
    , tGeom = listArray (0, n - 1) [geom (pointOf i) | i <- [0 .. n - 1]]
    , tGoal = listArray (0, n - 1) [goalCode (goalOf s (pointOf i)) | i <- [0 .. n - 1]]
    , tSide = foldl setBB emptyBB [i | i <- [0 .. n - 1], onSide s (pointOf i)]
    }
  where
    cols = sizeWidth s + 1
    rows = sizeLength s + 3
    n = cols * rows
    pointOf i = (i `mod` cols, i `div` cols - 1)
    geom p
      | onField s p = foldl setBit 0 [directionIndex d | d <- allDirections, geometryReason s p d == Nothing]
      | otherwise = 0
    goalCode Nothing = 0
    goalCode (Just TopGoal) = 1
    goalCode (Just BottomGoal) = 2

tables8x8, tables10x8 :: Tables
tables8x8 = mkTables Size8x8
tables10x8 = mkTables Size10x8

tablesFor :: Size -> Tables
tablesFor Size8x8 = tables8x8
tablesFor Size10x8 = tables10x8

indexOf :: Tables -> Point -> Int
indexOf t (x, y) = (y + 1) * tCols t + x

pointAt :: Tables -> Int -> Point
pointAt t i = (i `mod` tCols t, i `div` tCols t - 1)

-- | Index offset of a direction on the grid.
offset :: Int -> Int -> Int
offset cols d = case d of
  0 -> -cols -- N
  1 -> 1 - cols -- NE
  2 -> 1 -- E
  3 -> cols + 1 -- SE
  4 -> cols -- S
  5 -> cols - 1 -- SW
  6 -> -1 -- W
  _ -> -cols - 1 -- NW
{-# INLINE offset #-}

data Position = Position
  { pTables :: !Tables
  , pBall :: !Int
  , pE :: !BB
  , pSE :: !BB
  , pS :: !BB
  , pSW :: !BB
  , pTouched :: !BB
  , pToMove :: !Player
  , pEnding :: !(Maybe Ending)
  }

instance Eq Position where
  a == b = stateKey a == stateKey b

instance Show Position where
  show p =
    "Bitboard.Position {size = " <> show (size p) <> ", ball = " <> show (ball p)
      <> ", toMove = " <> show (toMove p) <> ", ending = " <> show (ending p) <> "}"

-- | Everything that decides the future of a position; equal keys mean the same
-- position. The bot uses it to merge pass orders that reach the same state.
type StateKey = (Size, Int, BB, BB, BB, BB, Player, Maybe Ending)

stateKey :: Position -> StateKey
stateKey p = (size p, pBall p, pE p, pSE p, pS p, pSW p, pToMove p, pEnding p)

newGame :: Size -> Position
newGame s =
  Position
    { pTables = t
    , pBall = indexOf t (centre s)
    , pE = emptyBB
    , pSE = emptyBB
    , pS = emptyBB
    , pSW = emptyBB
    , pTouched = emptyBB
    , pToMove = First
    , pEnding = Nothing
    }
  where
    t = tablesFor s

size :: Position -> Size
size = tSize . pTables

ball :: Position -> Point
ball p = pointAt (pTables p) (pBall p)

toMove :: Position -> Player
toMove = pToMove

ending :: Position -> Maybe Ending
ending = pEnding

isOccupied :: Position -> Point -> Bool
isOccupied p pt
  | i < 0 || i >= 128 = False
  | otherwise = occupiedAt p i
  where
    i = indexOf (pTables p) pt

occupiedAt :: Position -> Int -> Bool
occupiedAt p i = testBB (pTouched p) i || testBB (tSide (pTables p)) i
{-# INLINE occupiedAt #-}

-- | Is the segment from point @i@ in direction @d@ drawn?
segmentUsed :: Position -> Int -> Int -> Bool
segmentUsed p i d = case d of
  2 -> testBB (pE p) i
  3 -> testBB (pSE p) i
  4 -> testBB (pS p) i
  5 -> testBB (pSW p) i
  _ -> let j = i + offset (tCols (pTables p)) d in segmentUsed p j ((d + 4) `mod` 8)

-- | The used directions among those the geometry allows (others are never
-- looked up, so no index ever leaves the grid).
usedMaskAt :: Position -> Int -> Word8 -> Word8
usedMaskAt p i geomAt = go 0 0
  where
    go !d !m
      | d > 7 = m
      | testBit geomAt d && segmentUsed p i d = go (d + 1) (setBit m d)
      | otherwise = go (d + 1) m

-- | The legal passes as a bit mask over 'directionIndex'.
legalMask :: Position -> Word8
legalMask p
  | pEnding p /= Nothing = 0
  | otherwise = geomAt .&. complement (usedMaskAt p i geomAt)
  where
    i = pBall p
    geomAt = tGeom (pTables p) ! i

legalPasses :: Position -> [Direction]
legalPasses p = [directionFromIndex d | d <- [0 .. 7], testBit m d]
  where
    m = legalMask p

-- | The player to move passes once.
pass :: Direction -> Position -> Either PassError Position
pass d p = passAs (pToMove p) d p

passAs :: Player -> Direction -> Position -> Either PassError Position
passAs player d p
  | pEnding p /= Nothing = Left GameOver
  | player /= pToMove p = Left NotYourTurn
  | testBit (legalMask p) di = Right (passUnchecked d p)
  | testBit (tGeom (pTables p) ! pBall p) di = Left SegmentUsed
  | otherwise = Left (maybe OffBoard id (geometryReason (size p) (ball p) d))
  where
    di = directionIndex d

-- | A pass already known to be legal (from 'legalPasses' or 'legalMask').
passUnchecked :: Direction -> Position -> Position
passUnchecked dir p = checkStuck afterPass
  where
    t = pTables p
    d = directionIndex dir
    i = pBall p
    j = i + offset (tCols t) d
    bounce = occupiedAt p j
    drawn = case d of
      2 -> p {pE = setBB (pE p) i}
      3 -> p {pSE = setBB (pSE p) i}
      4 -> p {pS = setBB (pS p) i}
      5 -> p {pSW = setBB (pSW p) i}
      6 -> p {pE = setBB (pE p) j}
      7 -> p {pSE = setBB (pSE p) j}
      0 -> p {pS = setBB (pS p) j}
      _ -> p {pSW = setBB (pSW p) j}
    moved = drawn {pBall = j, pTouched = setBB (setBB (pTouched p) i) j}
    mover = pToMove p
    afterPass = case tGoal t ! j of
      0
        | bounce -> moved
        | otherwise -> moved {pToMove = other mover}
      1 -> moved {pEnding = Just (if attacks mover == TopGoal then Goal mover else OwnGoal mover)}
      _ -> moved {pEnding = Just (if attacks mover == BottomGoal then Goal mover else OwnGoal mover)}

checkStuck :: Position -> Position
checkStuck p
  | pEnding p == Nothing && legalMask p == 0 = p {pEnding = Just (Stuck (pToMove p))}
  | otherwise = p

replay :: Size -> [Direction] -> Either (Int, PassError) Position
replay s = go 0 (newGame s)
  where
    go _ pos [] = Right pos
    go k pos (d : ds) = case pass d pos of
      Left e -> Left (k, e)
      Right pos' -> go (k + 1) pos' ds
