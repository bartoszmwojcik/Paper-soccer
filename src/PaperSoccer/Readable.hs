-- | The readable reference engine (D04). It is written to be read: a position
-- is the ball, the set of segments drawn so far and whose turn it is, and
-- every rule is one small function with its rule id from the product brief.
--
-- The bitboard engine ("PaperSoccer.Bitboard") must agree with this one on
-- every position (R10). When the two disagree, this one is right.
--
-- Pure: no IO anywhere.
module PaperSoccer.Readable
  ( Position
  , Segment
  , segment
    -- * Building positions
  , newGame
  , replay
    -- * Reading a position
  , size
  , ball
  , toMove
  , ending
  , usedSegments
  , isOccupied
  , legalPasses
  , passError
    -- * Playing
  , pass
  , passAs
  ) where

import Data.Set (Set)
import Data.Set qualified as Set
import PaperSoccer.Board

-- | A drawn segment between two neighbouring points, stored with its smaller
-- end first so that both directions name the same segment.
type Segment = (Point, Point)

segment :: Point -> Point -> Segment
segment a b = (min a b, max a b)

data Position = Position
  { size :: Size
  -- ^ the board (R05)
  , ball :: Point
  -- ^ where the ball is
  , usedSegments :: Set Segment
  -- ^ every segment drawn so far (R02)
  , touched :: Set Point
  -- ^ every point a drawn segment touches (R03)
  , toMove :: Player
  -- ^ who passes next; while a move goes on, the same player (R03)
  , ending :: Maybe Ending
  -- ^ set once the game is over (R06, R07)
  }
  deriving (Eq, Show)

-- | The start position: the ball on the centre point, nothing drawn, the
-- first player to move (R01).
newGame :: Size -> Position
newGame s =
  Position
    { size = s
    , ball = centre s
    , usedSegments = Set.empty
    , touched = Set.empty
    , toMove = First
    , ending = Nothing
    }

-- | A point is occupied when a drawn segment touches it or it lies on a board
-- side (R03). The middle of each goal line is not a side point (R12).
isOccupied :: Position -> Point -> Bool
isOccupied pos p = onSide (size pos) p || Set.member p (touched pos)

-- | Why the player to move cannot pass in this direction, or 'Nothing' when
-- the pass is legal (R02, R06, R12).
passError :: Position -> Direction -> Maybe PassError
passError pos d
  | ending pos /= Nothing = Just GameOver
  | Just e <- geometryReason (size pos) from d = Just e
  | Set.member (segment from to) (usedSegments pos) = Just SegmentUsed
  | otherwise = Nothing
  where
    from = ball pos
    to = step d from

-- | Every legal pass for the player to move, in 'Direction' order. Empty once
-- the game is over.
legalPasses :: Position -> [Direction]
legalPasses pos = [d | d <- allDirections, passError pos d == Nothing]

-- | The player to move passes once.
pass :: Direction -> Position -> Either PassError Position
pass d pos = passAs (toMove pos) d pos

-- | A pass submitted for a given player. It is rejected when that player is
-- not the one to move (R03), and otherwise played by the rules:
--
-- * into the opponent's goal: the passer wins at once (R04, R06);
-- * into the passer's own goal: the passer loses at once (R04, R06);
-- * onto an occupied point: the same player passes again (R03);
-- * onto a free point: the move ends and the opponent is to move (R03);
-- * then, whoever is to move with no legal pass is stuck (R07).
passAs :: Player -> Direction -> Position -> Either PassError Position
passAs player d pos
  | ending pos /= Nothing = Left GameOver
  | player /= toMove pos = Left NotYourTurn
  | Just e <- passError pos d = Left e
  | otherwise = Right (checkStuck (afterPass (draw pos)))
  where
    from = ball pos
    to = step d from
    bounce = isOccupied pos to
    draw p =
      p
        { ball = to
        , usedSegments = Set.insert (segment from to) (usedSegments p)
        , touched = Set.insert from (Set.insert to (touched p))
        }
    afterPass p = case goalOf (size p) to of
      Just g
        | g == attacks player -> p {ending = Just (Goal player)}
        | otherwise -> p {ending = Just (OwnGoal player)}
      Nothing
        | bounce -> p
        | otherwise -> p {toMove = other player}

-- | R07: if the game is still on and the player to move has no legal pass,
-- that player is stuck and the game ends.
checkStuck :: Position -> Position
checkStuck p
  | ending p == Nothing && null (legalPasses p) = p {ending = Just (Stuck (toMove p))}
  | otherwise = p

-- | Plays a list of passes from the start position. On a rejected pass,
-- returns its index (from 0) and the reason.
replay :: Size -> [Direction] -> Either (Int, PassError) Position
replay s = go 0 (newGame s)
  where
    go _ pos [] = Right pos
    go i pos (d : ds) = case pass d pos of
      Left e -> Left (i, e)
      Right pos' -> go (i + 1) pos' ds
