-- | Board geometry and the vocabulary both engines share.
--
-- Coordinates: @x@ runs across the board, @0 .. width@; @y@ runs along it,
-- goal to goal, @0 .. length@. @y = 0@ is the top goal line and @y = length@
-- the bottom one. The goal points lie just outside the field: @x@ from
-- @width/2 - 1@ to @width/2 + 1@ at @y = -1@ (top) and @y = length + 1@
-- (bottom). The first player attacks the top goal.
--
-- Everything here depends only on the board size, never on the segments
-- already drawn, so it is safe for both engines to share it. What happens
-- during play (used segments, occupied points, turns, endings) lives in each
-- engine separately and is what the agreement tests compare (R10).
module PaperSoccer.Board
  ( -- * Board sizes (R05)
    Size (..)
  , allSizes
  , sizeLength
  , sizeWidth
  , sizeName
  , parseSize
  , mkSize
    -- * Points and players
  , Point
  , Player (..)
  , other
  , Goal (..)
  , attacks
    -- * Directions of a pass (R02)
  , Direction (..)
  , allDirections
  , directionIndex
  , directionFromIndex
  , step
  , opposite
  , directionTo
    -- * Geometry
  , centre
  , goalLow
  , goalHigh
  , onField
  , goalOf
  , onSide
  , isGoalLineMiddle
  , isSideSegment
  , geometryReason
    -- * Endings and errors
  , Ending (..)
  , winner
  , endingPlayer
  , PassError (..)
  , describePassError
  ) where

-- | The two board sizes the house rules allow (R05): length × width in
-- squares, the length running goal to goal.
data Size = Size8x8 | Size10x8
  deriving (Eq, Ord, Show, Enum, Bounded)

allSizes :: [Size]
allSizes = [minBound .. maxBound]

-- | Squares goal to goal.
sizeLength :: Size -> Int
sizeLength Size8x8 = 8
sizeLength Size10x8 = 10

-- | Squares across.
sizeWidth :: Size -> Int
sizeWidth _ = 8

-- | @"10x8"@ or @"8x8"@ (length × width).
sizeName :: Size -> String
sizeName s = show (sizeLength s) <> "x" <> show (sizeWidth s)

parseSize :: String -> Maybe Size
parseSize str = lookup str [(sizeName s, s) | s <- allSizes]

-- | A board from its length and width; any other size is rejected (R05).
mkSize :: Int -> Int -> Either String Size
mkSize l w = case [s | s <- allSizes, sizeLength s == l, sizeWidth s == w] of
  (s : _) -> Right s
  [] -> Left ("board " <> show l <> "x" <> show w <> " is not allowed; use 8x8 or 10x8 (R05)")

-- | @(x, y)@, see the module header.
type Point = (Int, Int)

-- | 'First' moves first and attacks the top goal; 'Second' attacks the bottom.
data Player = First | Second
  deriving (Eq, Ord, Show, Enum, Bounded)

other :: Player -> Player
other First = Second
other Second = First

data Goal = TopGoal | BottomGoal
  deriving (Eq, Ord, Show)

-- | The goal a player scores in (R04).
attacks :: Player -> Goal
attacks First = TopGoal
attacks Second = BottomGoal

-- | The eight neighbours of a grid point, clockwise from north (towards the
-- top goal).
data Direction = N | NE | E | SE | S | SW | W | NW
  deriving (Eq, Ord, Show, Enum, Bounded)

allDirections :: [Direction]
allDirections = [minBound .. maxBound]

directionIndex :: Direction -> Int
directionIndex = fromEnum

directionFromIndex :: Int -> Direction
directionFromIndex = toEnum

delta :: Direction -> (Int, Int)
delta d = case d of
  N -> (0, -1)
  NE -> (1, -1)
  E -> (1, 0)
  SE -> (1, 1)
  S -> (0, 1)
  SW -> (-1, 1)
  W -> (-1, 0)
  NW -> (-1, -1)

step :: Direction -> Point -> Point
step d (x, y) = let (dx, dy) = delta d in (x + dx, y + dy)

opposite :: Direction -> Direction
opposite d = directionFromIndex ((directionIndex d + 4) `mod` 8)

-- | The direction from one point to a neighbouring one, if they are
-- neighbours.
directionTo :: Point -> Point -> Maybe Direction
directionTo from to = case [d | d <- allDirections, step d from == to] of
  (d : _) -> Just d
  [] -> Nothing

-- | The centre point, where the ball starts (R01).
centre :: Size -> Point
centre s = (sizeWidth s `div` 2, sizeLength s `div` 2)

-- | The two goal posts are at @x = goalLow@ and @x = goalHigh@: each goal is
-- two segments wide (R05).
goalLow, goalHigh :: Size -> Int
goalLow s = sizeWidth s `div` 2 - 1
goalHigh s = sizeWidth s `div` 2 + 1

onField :: Size -> Point -> Bool
onField s (x, y) = x >= 0 && x <= sizeWidth s && y >= 0 && y <= sizeLength s

-- | Which goal a point lies in, if any.
goalOf :: Size -> Point -> Maybe Goal
goalOf s (x, y)
  | x < goalLow s || x > goalHigh s = Nothing
  | y == -1 = Just TopGoal
  | y == sizeLength s + 1 = Just BottomGoal
  | otherwise = Nothing

-- | The middle point of either goal line (R12).
isGoalLineMiddle :: Size -> Point -> Bool
isGoalLineMiddle s (x, y) = x == sizeWidth s `div` 2 && (y == 0 || y == sizeLength s)

-- | A point on a board side, which counts as occupied (R03). The middle point
-- of each goal line is the exception (R12); the goal posts stay occupied.
onSide :: Size -> Point -> Bool
onSide s p@(x, y) =
  onField s p
    && (x == 0 || x == sizeWidth s || y == 0 || y == sizeLength s)
    && not (isGoalLineMiddle s p)

-- | A segment along a board side, which counts as used (R02). The goal line
-- between the posts is the exception: a pass may run along it (R12).
isSideSegment :: Size -> Point -> Point -> Bool
isSideSegment s (x1, y1) (x2, y2)
  | x1 == x2 && (x1 == 0 || x1 == w) = True
  | y1 == y2 && (y1 == 0 || y1 == l) = not (inMouth x1 && inMouth x2)
  | otherwise = False
  where
    w = sizeWidth s
    l = sizeLength s
    inMouth x = x >= goalLow s && x <= goalHigh s

-- | Why a pass is impossible on an empty board, whatever was drawn before:
-- the target is off the board (a goal is reached only from its goal line),
-- or the pass runs along a side. 'Nothing' when the geometry allows it.
geometryReason :: Size -> Point -> Direction -> Maybe PassError
geometryReason s from d
  | not (onField s from) = Just OffBoard
  | onField s to = if isSideSegment s from to then Just AlongSide else Nothing
  | otherwise = case goalOf s to of
      Just TopGoal | inMouth && snd from == 0 -> Nothing
      Just BottomGoal | inMouth && snd from == sizeLength s -> Nothing
      _ -> Just OffBoard
  where
    to = step d from
    inMouth = fst from >= goalLow s && fst from <= goalHigh s

-- | How a game ended (R04, R06, R07). Each names the player who did it.
data Ending
  = -- | the player passed into the opponent's goal and wins (R04)
    Goal Player
  | -- | the player passed into their own goal and loses (R04)
    OwnGoal Player
  | -- | the player to move had no legal pass and loses (R07)
    Stuck Player
  deriving (Eq, Ord, Show)

winner :: Ending -> Player
winner (Goal p) = p
winner (OwnGoal p) = other p
winner (Stuck p) = other p

endingPlayer :: Ending -> Player
endingPlayer (Goal p) = p
endingPlayer (OwnGoal p) = p
endingPlayer (Stuck p) = p

-- | Why a pass was rejected. A rejected pass leaves the position unchanged.
data PassError
  = -- | the game is already over (R06)
    GameOver
  | -- | the other player is to move, or is in the middle of a move (R03)
    NotYourTurn
  | -- | the target is not on the board, or is a goal not reachable from here
    OffBoard
  | -- | the pass would run along a board side (R02)
    AlongSide
  | -- | the segment was used before (R02)
    SegmentUsed
  deriving (Eq, Ord, Show, Enum, Bounded)

describePassError :: PassError -> String
describePassError e = case e of
  GameOver -> "the game is over (R06)"
  NotYourTurn -> "it is not this player's turn (R03)"
  OffBoard -> "the ball cannot go there (R02)"
  AlongSide -> "a pass cannot run along a board side (R02)"
  SegmentUsed -> "that segment is already used (R02)"
