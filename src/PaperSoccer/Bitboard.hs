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
  , hash
  , hashFromScratch
  , goalMaybeReachable
  , hasQuietPass
  , reachableEnds
  , segmentCount
  , noStuckReply
    -- * Playing
  , pass
  , passAs
  , passUnchecked
  ) where

import Data.Array.Unboxed (UArray, listArray, (!))
import Data.Bits (complement, popCount, setBit, testBit, xor, (.&.))
import Data.Word (Word64, Word8)
import PaperSoccer.Board
import System.Random.SplitMix (mkSMGen, nextWord64)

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
  , pHash :: !Word64
  -- ^ Zobrist hash of the ball, the drawn segments and the side to move,
  -- kept up to date by 'passUnchecked' (E07)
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

-- Zobrist keys ----------------------------------------------------------------

-- | Fixed keys from a fixed seed, so the hash is the same on every run: one
-- per segment bit (four planes of 128 points), one per ball point, one for
-- the second player to move.
zobrist :: UArray Int Word64
zobrist = listArray (0, 4 * 128 + 128) (take (4 * 128 + 128 + 1) (keys (mkSMGen 20261128)))
  where
    keys g = let (w, g') = nextWord64 g in w : keys g'

-- | Plane 0 is E, 1 SE, 2 S, 3 SW.
segmentKey :: Int -> Int -> Word64
segmentKey plane i = zobrist ! (plane * 128 + i)
{-# INLINE segmentKey #-}

ballKey :: Int -> Word64
ballKey i = zobrist ! (512 + i)
{-# INLINE ballKey #-}

sideKey :: Player -> Word64
sideKey First = 0
sideKey Second = zobrist ! 640
{-# INLINE sideKey #-}

-- | The Zobrist hash: ball, drawn segments and side to move. Equal positions
-- have equal hashes; the bot uses it to merge pass orders and as the
-- transposition-table key. The ending is not hashed: it follows from the
-- rest.
hash :: Position -> Word64
hash = pHash

-- | The same hash computed from the whole position, for checking the
-- incremental one.
hashFromScratch :: Position -> Word64
hashFromScratch p =
  foldl' xor (ballKey (pBall p) `xor` sideKey (pToMove p))
    [segmentKey plane i | (plane, bb) <- zip [0 ..] [pE p, pSE p, pS p, pSW p], i <- [0 .. 127], testBB bb i]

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
    , pHash = ballKey (indexOf t (centre s))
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

-- | Could the player to move reach the goal they attack in this move? A
-- flood fill over the points a chain can bounce on (points occupied now:
-- a chain ends on the first free point it lands on) along segments not yet
-- drawn. Segments only get used up during a move, so this over-approximates:
-- 'False' means no complete move scores.
goalMaybeReachable :: Position -> Bool
goalMaybeReachable p
  | pEnding p /= Nothing = False
  | otherwise = go (setBB emptyBB (pBall p)) [pBall p]
  where
    t = pTables p
    target = if attacks (pToMove p) == TopGoal then 1 else 2
    go _ [] = False
    go seen (i : rest) =
      let geomAt = tGeom t ! i
          free = geomAt .&. complement (usedMaskAt p i geomAt)
          next = [i + offset (tCols t) d | d <- [0 .. 7], testBit free d]
       in if any (\j -> tGoal t ! j == target) next
            then True
            else
              let bounces = [j | j <- next, tGoal t ! j == 0, occupiedAt p j, not (testBB seen j)]
               in go (foldl setBB seen bounces) (bounces ++ rest)

-- | How many segments are drawn.
segmentCount :: Position -> Int
segmentCount p = sum [popCount lo + popCount hi | BB lo hi <- [pE p, pSE p, pS p, pSW p]]

-- | The free field points the player to move can end the move on, by the
-- same flood fill as 'goalMaybeReachable' (bounces on points occupied now,
-- along segments not yet drawn). An over-approximation of the real end
-- points, but cheap: one visit per point.
reachableEnds :: Position -> [Point]
reachableEnds p
  | pEnding p /= Nothing = []
  | otherwise = go (setBB emptyBB (pBall p)) emptyBB [pBall p] []
  where
    t = pTables p
    go _ _ [] acc = map (pointAt t) acc
    go seen ends (i : rest) acc =
      let geomAt = tGeom t ! i
          free = geomAt .&. complement (usedMaskAt p i geomAt)
          next = [i + offset (tCols t) d | d <- [0 .. 7], testBit free d]
          onField' j = tGoal t ! j == 0
          newEnds = [j | j <- next, onField' j, not (occupiedAt p j), not (testBB ends j)]
          bounces = [j | j <- next, onField' j, occupiedAt p j, not (testBB seen j)]
       in go (foldl setBB seen bounces) (foldl setBB ends newEnds) (bounces ++ rest) (newEnds ++ acc)

-- | A cheap proof that no move of the player to move can leave the
-- opponent without a quiet pass: every free point the move could end on
-- (by the flood fill of 'reachableEnds') has at least two free field
-- neighbours the geometry allows. A chain touches no free point but its
-- last, so those neighbours stay free and at most one of their segments
-- (the arrival) is used.
noStuckReply :: Position -> Bool
noStuckReply p = all roomy (indexEnds p)
  where
    t = pTables p
    roomy i =
      let geomAt = tGeom t ! i
          free j = tGoal t ! j == 0 && not (occupiedAt p j) && tGeom t ! j /= 0
       in length [() | d <- [0 .. 7], testBit geomAt d, free (i + offset (tCols t) d)] >= 2

indexEnds :: Position -> [Int]
indexEnds p = map (indexOf (pTables p)) (reachableEnds p)

-- | Does the player to move have a pass that lands on a free point of the
-- field? That pass ends the move without losing, so the player is not
-- stuck and not forced into an own goal.
hasQuietPass :: Position -> Bool
hasQuietPass p = any quiet [d | d <- [0 .. 7], testBit (legalMask p) d]
  where
    t = pTables p
    quiet d = let j = pBall p + offset (tCols t) d in tGoal t ! j == 0 && not (occupiedAt p j)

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
    h0 = pHash p `xor` ballKey i `xor` ballKey j
    drawn = case d of
      2 -> p {pE = setBB (pE p) i, pHash = h0 `xor` segmentKey 0 i}
      3 -> p {pSE = setBB (pSE p) i, pHash = h0 `xor` segmentKey 1 i}
      4 -> p {pS = setBB (pS p) i, pHash = h0 `xor` segmentKey 2 i}
      5 -> p {pSW = setBB (pSW p) i, pHash = h0 `xor` segmentKey 3 i}
      6 -> p {pE = setBB (pE p) j, pHash = h0 `xor` segmentKey 0 j}
      7 -> p {pSE = setBB (pSE p) j, pHash = h0 `xor` segmentKey 1 j}
      0 -> p {pS = setBB (pS p) j, pHash = h0 `xor` segmentKey 2 j}
      _ -> p {pSW = setBB (pSW p) j, pHash = h0 `xor` segmentKey 3 j}
    moved = drawn {pBall = j, pTouched = setBB (setBB (pTouched p) i) j}
    mover = pToMove p
    afterPass = case tGoal t ! j of
      0
        | bounce -> moved
        | otherwise -> moved {pToMove = other mover, pHash = pHash moved `xor` sideKey First `xor` sideKey Second}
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
