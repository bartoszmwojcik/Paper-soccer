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
  , reachableEndRows
  , goalAreaDensity
  , segmentCount
  , noStuckReply
    -- * Goal access (E20, spec @.ai/specs/2026-11-29-goal-access-bot.md@)
  , goalSealed
  , goalPaths
  , goalDistance
  , goalAccess
    -- * Space (E29, spec @.ai/specs/2026-12-01-learned-eval-bot.md@, F1)
  , freeSpace
    -- * The node matrix (research note @.ai/specs/research/2026-12-11-node-degree-matrix@)
  , nodeMatrix
    -- * Distance in moves (#206, research note @.ai/specs/research/2026-12-12-move-distance-features@)
  , goalMoves
  , freePoints
  , freeFieldPoints
    -- * Playing
  , pass
  , passAs
  , passUnchecked
    -- * The used-direction mask and its reference (E48-S03, for tests)
  , usedMask
  , usedMaskByDirection
  ) where

import Data.Array.Unboxed (UArray, listArray, (!))
import Data.Bits (clearBit, complement, countTrailingZeros, popCount, setBit, shiftL, shiftR, testBit, xor, (.&.), (.|.))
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
  , tEdges :: !EdgeSets
  -- ^ per forward plane: the segments the geometry allows (goal access)
  , tTopGoal :: !BB
  , tBottomGoal :: !BB
  , tTopArea :: !BB
  -- ^ field points within two rows of the top goal line, sides excluded
  -- ('goalAreaDensity')
  , tBottomArea :: !BB
  -- ^ the same for the bottom goal line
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
    , tEdges = EdgeSets (edgePlane 2) (edgePlane 3) (edgePlane 4) (edgePlane 5)
    , tTopGoal = foldl setBB emptyBB [i | i <- [0 .. n - 1], goalOf s (pointOf i) == Just TopGoal]
    , tBottomGoal = foldl setBB emptyBB [i | i <- [0 .. n - 1], goalOf s (pointOf i) == Just BottomGoal]
    , tTopArea = area 0
    , tBottomArea = area (sizeLength s)
    }
  where
    -- the points 'PaperSoccer.Eval' counts around a goal line before
    -- E48-S05: rows line - 2 .. line + 2 on the field, sides excluded
    area line =
      foldl setBB emptyBB
        [ i
        | i <- [0 .. n - 1]
        , let pt@(_, y) = pointOf i
        , y >= line - 2, y <= line + 2, onField s pt, not (onSide s pt)
        ]
    -- a segment of the forward direction fd from point i: the geometry
    -- allows it from either end (a goal point allows nothing itself)
    edgePlane fd =
      foldl setBB emptyBB
        [ i
        | i <- [0 .. n - 1]
        , let j = i + offset cols fd
        , allows (pointOf i) fd || (j >= 0 && j < n && allows (pointOf j) ((fd + 4) `mod` 8))
        ]
    allows p d = onField s p && geometryReason s p (directionFromIndex d) == Nothing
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

-- | The used directions at point @i@ among those the geometry allows, in
-- one step (E48-S03): the forward directions are the point's own bits in the
-- four planes; a backward direction is the forward bit of the neighbour it
-- leads to (W: E of @i - 1@, NW: SE of @i - cols - 1@, N: S of @i - cols@,
-- NE: SW of @i - cols + 1@). A neighbour index below 0 arises only for a
-- direction the geometry of @i@ forbids (NW at the corner (0, 0)); it reads
-- as unused. The result is masked with the geometry of @i@, so it equals the
-- direction-by-direction reference 'usedMaskByDirectionAt' bit for bit.
usedMaskAt :: Position -> Int -> Word8 -> Word8
usedMaskAt p !i !geomAt = geomAt .&. (fwd .|. bwd)
  where
    c = tCols (pTables p)
    bitOf :: BB -> Int -> Int -> Word8
    bitOf bb k d
      | k >= 0 && testBB bb k = setBit 0 d
      | otherwise = 0
    {-# INLINE bitOf #-}
    fwd = bitOf (pE p) i 2 .|. bitOf (pSE p) i 3 .|. bitOf (pS p) i 4 .|. bitOf (pSW p) i 5
    bwd = bitOf (pS p) (i - c) 0 .|. bitOf (pSW p) (i - c + 1) 1 .|. bitOf (pE p) (i - 1) 6 .|. bitOf (pSE p) (i - c - 1) 7
{-# INLINE usedMaskAt #-}

-- | Is the segment from point @i@ in direction @d@ drawn? Only the
-- direction-by-direction reference below uses it.
segmentUsed :: Position -> Int -> Int -> Bool
segmentUsed p i d = case d of
  2 -> testBB (pE p) i
  3 -> testBB (pSE p) i
  4 -> testBB (pS p) i
  5 -> testBB (pSW p) i
  _ -> let j = i + offset (tCols (pTables p)) d in segmentUsed p j ((d + 4) `mod` 8)

-- | The used directions among those the geometry allows, looked up one
-- direction at a time (others are never looked up, so no index ever leaves
-- the grid). The implementation before E48-S03, kept as the reference the
-- property test compares 'usedMaskAt' with.
usedMaskByDirectionAt :: Position -> Int -> Word8 -> Word8
usedMaskByDirectionAt p i geomAt = go 0 0
  where
    go !d !m
      | d > 7 = m
      | testBit geomAt d && segmentUsed p i d = go (d + 1) (setBit m d)
      | otherwise = go (d + 1) m

-- | The used directions at a field point among those the geometry allows,
-- as a bit mask over 'directionIndex' (0 off the field). For tests.
usedMask :: Position -> Point -> Word8
usedMask = usedMaskVia usedMaskAt

-- | 'usedMask' by the direction-by-direction reference. For tests.
usedMaskByDirection :: Position -> Point -> Word8
usedMaskByDirection = usedMaskVia usedMaskByDirectionAt

usedMaskVia :: (Position -> Int -> Word8 -> Word8) -> Position -> Point -> Word8
usedMaskVia f p pt
  | i < 0 || i >= 128 || not (onField (tSize t) pt) = 0
  | otherwise = f p i (tGeom t ! i)
  where
    t = pTables p
    i = indexOf t pt

-- | The legal passes as a bit mask over 'directionIndex'.
legalMask :: Position -> Word8
legalMask p
  | pEnding p /= Nothing = 0
  | otherwise = geomAt .&. complement (usedMaskAt p i geomAt)
  where
    i = pBall p
    geomAt = tGeom (pTables p) ! i

-- | The legal passes, in 'directionIndex' order: one step per set bit of
-- 'legalMask'.
legalPasses :: Position -> [Direction]
legalPasses p = go (legalMask p)
  where
    go 0 = []
    go m = directionFromIndex (countTrailingZeros m) : go (m .&. (m - 1))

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

-- | 'reachableEnds' summarised without building the list (E48-S05): the
-- number of end points, and the sum and the maximum of @f y@ over their
-- rows @y@ (the maximum is 'minBound' when there are none). The same set of
-- end points, found by the same flood fill done on bitboards: from the
-- points reached so far, one step along undrawn segments the geometry
-- allows ('openEdges', which for two field points is the same in both
-- directions); goal points neither end nor continue a move; occupied points
-- not seen before are bounced on, free ones are end points.
reachableEndRows :: (Int -> Int) -> Position -> (Int, Int, Int)
reachableEndRows f p
  | pEnding p /= Nothing = (0, 0, minBound)
  | otherwise = summarise (flood start start emptyBB) 0 0 minBound
  where
    t = pTables p
    cols = tCols t
    es = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    occupied = orBB (pTouched p) (tSide t)
    start = setBB emptyBB (pBall p)
    flood !seen frontier !ends =
      let next = minusBB (stepArcs cols es es frontier) goals
          ends' = orBB ends (minusBB next occupied)
          bounces = minusBB (andBB next occupied) seen
       in if nullBB bounces then ends' else flood (orBB seen bounces) bounces ends'
    summarise !bb !n !total !best
      | nullBB bb = (n, total, best)
      | otherwise =
          let i = lowestBB bb
              v = f (i `quot` cols - 1)
           in summarise (clearBB bb i) (n + 1) (total + v) (max best v)
{-# INLINE reachableEndRows #-}

-- | The occupied points within two rows of a goal's line (rows @line - 2@ to
-- @line + 2@ on the field), the side points not counted: one population
-- count over a mask fixed per board size (E48-S05).
goalAreaDensity :: Position -> Goal -> Int
goalAreaDensity p g = popCount lo + popCount hi
  where
    t = pTables p
    area = if g == TopGoal then tTopArea t else tBottomArea t
    BB lo hi = andBB area (orBB (pTouched p) (tSide t))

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

-- Goal access (E20) -----------------------------------------------------------------

-- | Four boards, one per forward plane (E, SE, S, SW): bit @i@ stands for
-- the segment from point @i@ in that direction.
data EdgeSets = EdgeSets {-# UNPACK #-} !BB {-# UNPACK #-} !BB {-# UNPACK #-} !BB {-# UNPACK #-} !BB

andBB, orBB :: BB -> BB -> BB
andBB (BB a b) (BB c d) = BB (a .&. c) (b .&. d)
orBB (BB a b) (BB c d) = BB (a .|. c) (b .|. d)
{-# INLINE andBB #-}
{-# INLINE orBB #-}

-- | @a@ without @b@.
minusBB :: BB -> BB -> BB
minusBB (BB a b) (BB c d) = BB (a .&. complement c) (b .&. complement d)
{-# INLINE minusBB #-}

nullBB :: BB -> Bool
nullBB (BB a b) = a == 0 && b == 0
{-# INLINE nullBB #-}

clearBB :: BB -> Int -> BB
clearBB (BB lo hi) i
  | i < 64 = BB (clearBit lo i) hi
  | otherwise = BB lo (clearBit hi (i - 64))
{-# INLINE clearBB #-}

-- | The lowest set bit (the board must not be empty).
lowestBB :: BB -> Int
lowestBB (BB lo hi)
  | lo /= 0 = countTrailingZeros lo
  | otherwise = 64 + countTrailingZeros hi
{-# INLINE lowestBB #-}

-- | Moves every bit @i@ to @i + k@, for @|k| < 64@; bits leaving the 128 are
-- dropped.
shiftBB :: BB -> Int -> BB
shiftBB (BB lo hi) k
  | k > 0 = BB (lo `shiftL` k) ((hi `shiftL` k) .|. (lo `shiftR` (64 - k)))
  | k < 0 = let m = negate k in BB ((lo `shiftR` m) .|. (hi `shiftL` (64 - m))) (hi `shiftR` m)
  | otherwise = BB lo hi
{-# INLINE shiftBB #-}

-- | The undrawn segments the geometry allows: the edges of the goal-access
-- graph, per forward plane.
openEdges :: Position -> EdgeSets
openEdges p = EdgeSets (minusBB e0 (pE p)) (minusBB e1 (pSE p)) (minusBB e2 (pS p)) (minusBB e3 (pSW p))
  where
    EdgeSets e0 e1 e2 e3 = tEdges (pTables p)

-- | Offsets of the four forward planes.
planeOffsets :: Int -> (Int, Int, Int, Int)
planeOffsets cols = (1, cols + 1, cols, cols - 1)
{-# INLINE planeOffsets #-}

goalBB :: Tables -> Goal -> BB
goalBB t TopGoal = tTopGoal t
goalBB t BottomGoal = tBottomGoal t

-- | Every point one edge away from a point of @f@, along arcs: @fw@ holds
-- the arcs from @i@ forward (to @i + offset@), @bw@ the arcs from
-- @i + offset@ back to @i@, both indexed by @i@.
stepArcs :: Int -> EdgeSets -> EdgeSets -> BB -> BB
stepArcs cols (EdgeSets f0 f1 f2 f3) (EdgeSets b0 b1 b2 b3) f =
  one f0 b0 o0 `orBB` one f1 b1 o1 `orBB` one f2 b2 o2 `orBB` one f3 b3 o3
  where
    (o0, o1, o2, o3) = planeOffsets cols
    one fw bw o = shiftBB (andBB f fw) o `orBB` andBB (shiftBB f (negate o)) bw
{-# INLINE stepArcs #-}

-- | dOwn and the like: the shortest path, in passes along undrawn
-- segments, from the ball to any point of the goal; 'Nothing' when the
-- goal is sealed (no path at all). Goal points are never passed through.
-- One breadth-first search on 128-bit sets (P3). Once the game is over
-- every goal counts as sealed.
goalDistance :: Position -> Goal -> Maybe Int
goalDistance p g
  | pEnding p /= Nothing = Nothing
  | otherwise = go 1 start start
  where
    t = pTables p
    cols = tCols t
    es = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    target = goalBB t g
    start = setBB emptyBB (pBall p)
    go !k visited frontier =
      let next = minusBB (stepArcs cols es es (minusBB frontier goals)) visited
       in if not (nullBB (andBB next target))
            then Just k
            else if nullBB next then Nothing else go (k + 1) (orBB visited next) next

-- | Is the goal sealed: no path along undrawn segments leads from the ball
-- into it? Segments only disappear, so a sealed goal stays sealed for the
-- rest of the game; nobody can score there, own goals included (P1).
goalSealed :: Position -> Goal -> Bool
goalSealed p g = goalDistance p g == Nothing

-- | The flow on the edges, per forward plane: along the plane's direction
-- (from @i@ to @i + offset@) and against it.
data Flow = Flow {-# UNPACK #-} !EdgeSets {-# UNPACK #-} !EdgeSets

-- | k(goal): the number of edge-disjoint paths from the ball to the goal,
-- capped at @cap@ (P2). It equals the smallest edge cut between them
-- (Menger), so a point of degree d is passed at most d/2 times and a
-- degree-1 point not at all. Unit-capacity max flow by at most @cap@
-- breadth-first augmenting-path searches on bitboards. 0 once the game is
-- over.
goalPaths :: Int -> Position -> Goal -> Int
goalPaths cap p g = fst (goalAccess cap p g)

-- | 'goalPaths' and 'goalDistance' at once: the first augmenting path is a
-- shortest one, so one set of searches gives both. The distance is
-- 'Nothing' when the goal is sealed; with a cap of 0 it is not computed
-- ('Nothing' too).
--
-- Total: a search that reaches the goal but cannot walk back through its
-- layers (a broken layer, which the breadth-first construction rules out)
-- still counts its path, since one exists, and ends the count there. The
-- result is then a lower bound, never more than the true number (#89).
goalAccess :: Int -> Position -> Goal -> (Int, Maybe Int)
goalAccess cap p g
  | pEnding p /= Nothing = (0, Nothing)
  | cap <= 0 = (0, Nothing)
  | otherwise = case search noFlow of
      Nothing -> (0, Nothing)
      -- the flow of the last path counted is never traced (it is lazy)
      Just (mfl, d) -> (if cap <= 1 then 1 else maybe 1 (augment 1) mfl, Just d)
  where
    t = pTables p
    cols = tCols t
    EdgeSets e0 e1 e2 e3 = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    target = goalBB t g
    src = pBall p
    noFlow = Flow emptyES emptyES
    emptyES = EdgeSets emptyBB emptyBB emptyBB emptyBB
    (o0, o1, o2, o3) = planeOffsets cols
    augment !k fl
      | k >= cap = k
      | otherwise = case search fl of
          Nothing -> k
          Just (mfl, _)
            | k + 1 >= cap -> k + 1
            | otherwise -> maybe (k + 1) (augment (k + 1)) mfl
    -- one augmenting-path search: breadth-first layers from the source over
    -- the residual arcs (an edge is usable unless it already carries flow
    -- in that direction), then the walk back from the goal. Gives the new
    -- flow ('Nothing' on a broken layer) and the path's length.
    search fl@(Flow (EdgeSets f0 f1 f2 f3) (EdgeSets b0 b1 b2 b3)) = go start start [start]
      where
        fwArcs = EdgeSets (minusBB e0 f0) (minusBB e1 f1) (minusBB e2 f2) (minusBB e3 f3)
        bwArcs = EdgeSets (minusBB e0 b0) (minusBB e1 b1) (minusBB e2 b2) (minusBB e3 b3)
        start = setBB emptyBB src
        -- acc: the earlier layers, newest first, goal points removed
        go visited frontier acc =
          let next = minusBB (stepArcs cols fwArcs bwArcs frontier) visited
              hit = andBB next target
           in if not (nullBB hit)
                then Just (trace fwArcs bwArcs (lowestBB hit) acc fl, length acc)
                else
                  let next' = minusBB next goals
                   in if nullBB next' then Nothing else go (orBB visited next) next' (next' : acc)
    -- walks back from the goal point v through the layers, flipping the
    -- flow on each arc used; 'Nothing' when no arc leads back into the
    -- previous layer
    trace _ _ _ [] fl = Just fl
    trace fwArcs@(EdgeSets a0 a1 a2 a3) bwArcs@(EdgeSets c0 c1 c2 c3) v (l : ls) fl
      | fwd o0 a0 = next (v - o0) 0 True (v - o0)
      | fwd o1 a1 = next (v - o1) 1 True (v - o1)
      | fwd o2 a2 = next (v - o2) 2 True (v - o2)
      | fwd o3 a3 = next (v - o3) 3 True (v - o3)
      | bwd o0 c0 = next (v + o0) 0 False v
      | bwd o1 c1 = next (v + o1) 1 False v
      | bwd o2 c2 = next (v + o2) 2 False v
      | bwd o3 c3 = next (v + o3) 3 False v
      | otherwise = Nothing
      where
        -- an arc from u = v - o along the plane, or from u = v + o against it
        fwd o a = let u = v - o in inRange u && testBB l u && testBB a u
        bwd o c = let u = v + o in inRange u && testBB l u && testBB c v
        next u plane forward i = trace fwArcs bwArcs u ls (push plane forward i fl)
    inRange u = u >= 0 && u < 128
    -- one unit along an arc: cancel the opposite flow, or add this one
    push :: Int -> Bool -> Int -> Flow -> Flow
    push plane forward i (Flow fwd bwd)
      | forward = if testES bwd plane i then Flow fwd (modES bwd plane (`clearBB` i)) else Flow (modES fwd plane (`setBB` i)) bwd
      | otherwise = if testES fwd plane i then Flow (modES fwd plane (`clearBB` i)) bwd else Flow fwd (modES bwd plane (`setBB` i))
    testES (EdgeSets x0 x1 x2 x3) plane i = testBB (case plane of 0 -> x0; 1 -> x1; 2 -> x2; _ -> x3) i
    modES (EdgeSets x0 x1 x2 x3) plane h = case plane of
      0 -> EdgeSets (h x0) x1 x2 x3
      1 -> EdgeSets x0 (h x1) x2 x3
      2 -> EdgeSets x0 x1 (h x2) x3
      _ -> EdgeSets x0 x1 x2 (h x3)

-- Space (E29) -----------------------------------------------------------------------

-- | The space of a position (spec @.ai/specs/2026-12-01-learned-eval-bot.md@,
-- F1): how many undrawn segments the ball can still reach. A flood fill
-- from the ball over the goal-access graph ('openEdges'; goal points are
-- entered but never passed through), then every undrawn segment with an end
-- on a reached field point is counted. Every such segment leads to a reached
-- point, so this is the number of segments in the ball's part of the graph.
-- When both goals are sealed the game ends when a side is stuck, and this is
-- what is left to play. 0 once the game is over. Pure, one breadth-first
-- search on 128-bit sets, like 'goalDistance'.
freeSpace :: Position -> Int
freeSpace p
  | pEnding p /= Nothing = 0
  | otherwise = count e0 o0 + count e1 o1 + count e2 o2 + count e3 o3
  where
    t = pTables p
    cols = tCols t
    es@(EdgeSets e0 e1 e2 e3) = openEdges p
    (o0, o1, o2, o3) = planeOffsets cols
    goals = orBB (tTopGoal t) (tBottomGoal t)
    start = setBB emptyBB (pBall p)
    flood !visited frontier =
      let next = minusBB (stepArcs cols es es (minusBB frontier goals)) visited
       in if nullBB next then visited else flood (orBB visited next) next
    field = minusBB (flood start start) goals
    -- a segment of the plane is indexed by its first end i; its second end
    -- i + o is reached when bit i + o of 'field' is set
    count e o = popBB (andBB e (orBB field (shiftBB field (negate o))))
    popBB (BB lo hi) = popCount lo + popCount hi

-- The node matrix -------------------------------------------------------------------

-- | The node matrix (research note
-- @.ai/specs/research/2026-12-11-node-degree-matrix/README.md@): for every
-- field point, row by row from @y = 0@ and from @x = 0@ within a row, the
-- directions the geometry allows that no drawn segment uses yet (0-8). On
-- the empty 10x8 board a corner has 1, a side point 3, a goal post 6 and
-- the middle of a goal line 8. Offline research only; no level reads it.
nodeMatrix :: Position -> [Int]
nodeMatrix p =
  [ popCount (g .&. complement (usedMaskAt p i g))
  | y <- [0 .. sizeLength s]
  , x <- [0 .. sizeWidth s]
  , let i = indexOf t (x, y)
        g = tGeom t ! i
  ]
  where
    t = pTables p
    s = tSize t

-- Distance in moves (#206) ----------------------------------------------------------

-- | The distance to the goal in moves, not passes (#206, research note
-- @.ai/specs/research/2026-12-12-move-distance-features/@): the fewest free
-- points a path from the ball along undrawn segments must stop on before it
-- enters any point of the goal. A pass onto an occupied point (a side point
-- or one a drawn segment touches) bounces and costs nothing; a pass onto a
-- free point ends a move there and costs 1. So 0 means the goal may be
-- reached within the move now being played. Goal points are never passed
-- through. 'Nothing' when the goal is sealed (exactly when 'goalDistance'
-- is). Like 'goalDistance' it ignores that a path uses up its own segments
-- and that a chain may get stuck, so it is a lower bound on the moves
-- needed. A 0-1 breadth-first search on 128-bit sets: each layer is closed
-- under bounces (cost 0) before the free points it reaches (cost 1) start
-- the next one.
goalMoves :: Position -> Goal -> Maybe Int
goalMoves p g
  | pEnding p /= Nothing = Nothing
  | otherwise = layer 0 start start
  where
    t = pTables p
    cols = tCols t
    es = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    target = goalBB t g
    occupied = orBB (pTouched p) (tSide t)
    start = setBB emptyBB (pBall p)
    -- layer c: @frontier@ holds the points reached at cost c (the ball,
    -- then free points), all already in @visited@
    layer !c visited frontier = close visited frontier emptyBB
      where
        -- spread over bounces at cost c, collecting the free points found
        close vis fr free =
          let next = minusBB (stepArcs cols es es (minusBB fr goals)) vis
           in if not (nullBB (andBB next target))
                then Just c
                else
                  let bounce = minusBB (andBB next occupied) goals
                      free' = orBB free (minusBB (minusBB next occupied) goals)
                      vis' = orBB vis (minusBB next goals)
                   in if nullBB bounce
                        then if nullBB free' then Nothing else layer (c + 1) vis' free'
                        else close vis' bounce free'

-- | The free field points the ball can still reach: a flood fill from the
-- ball along undrawn segments (goal points neither counted nor passed
-- through), counting the reached points no drawn segment touches. The ball's
-- own point counts when it is free (only at the kick-off). 0 once the game
-- is over. Research only (#206).
freePoints :: Position -> Int
freePoints p
  | pEnding p /= Nothing = 0
  | otherwise = popBB (minusBB (minusBB (flood start start) goals) occupied)
  where
    t = pTables p
    cols = tCols t
    es = openEdges p
    goals = orBB (tTopGoal t) (tBottomGoal t)
    occupied = orBB (pTouched p) (tSide t)
    start = setBB emptyBB (pBall p)
    flood !visited frontier =
      let next = minusBB (stepArcs cols es es (minusBB frontier goals)) visited
       in if nullBB next then visited else flood (orBB visited next) next
    popBB (BB lo hi) = popCount lo + popCount hi

-- | The free points left on the whole field (#209, @n@ of the relative
-- distance @m / n@): the field points no drawn segment touches and that are
-- not on a side line, reachable or not. These are exactly the points a move
-- can end on. On the empty 10x8 board: the 7 x 9 inner points and the middle
-- of each goal line, 65. A complete move ends on one free point and occupies
-- it (bounces land on occupied points only), so the count falls by one per
-- move, and by two on the first (the kick-off point is free until the ball
-- leaves it). Goal points are not field points. Unlike 'freePoints' it does
-- not depend on the ball and is not 0 when the game is over. Research only.
freeFieldPoints :: Position -> Int
freeFieldPoints p =
  length
    [ ()
    | y <- [0 .. sizeLength (tSize t)]
    , x <- [0 .. sizeWidth (tSize t)]
    , not (occupiedAt p (indexOf t (x, y)))
    ]
  where
    t = pTables p
