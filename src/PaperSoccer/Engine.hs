-- | One interface over both engines, so the same rule tests run against each
-- of them and the agreement suite can compare them (R10).
module PaperSoccer.Engine
  ( Engine (..)
  , readable
  , bitboard
  , replayWith
  , Snapshot (..)
  , snapshot
  ) where

import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Readable qualified as R

data Engine p = Engine
  { engineName :: String
  , newGame :: Size -> p
  , passAs :: Player -> Direction -> p -> Either PassError p
  , legalPasses :: p -> [Direction]
  , toMove :: p -> Player
  , ending :: p -> Maybe Ending
  , ballAt :: p -> Point
  , isOccupied :: p -> Point -> Bool
  }

readable :: Engine R.Position
readable =
  Engine
    { engineName = "readable"
    , newGame = R.newGame
    , passAs = R.passAs
    , legalPasses = R.legalPasses
    , toMove = R.toMove
    , ending = R.ending
    , ballAt = R.ball
    , isOccupied = R.isOccupied
    }

bitboard :: Engine B.Position
bitboard =
  Engine
    { engineName = "bitboard"
    , newGame = B.newGame
    , passAs = B.passAs
    , legalPasses = B.legalPasses
    , toMove = B.toMove
    , ending = B.ending
    , ballAt = B.ball
    , isOccupied = B.isOccupied
    }

-- | Plays passes for whoever is to move, from the start position.
replayWith :: Engine p -> Size -> [Direction] -> Either (Int, PassError) p
replayWith e s = go 0 (newGame e s)
  where
    go _ p [] = Right p
    go i p (d : ds) = case passAs e (toMove e p) d p of
      Left err -> Left (i, err)
      Right p' -> go (i + 1) p' ds

-- | What R10 compares: the ball, the legal passes, whose turn it is and the
-- result.
data Snapshot = Snapshot
  { snapBall :: Point
  , snapLegal :: [Direction]
  , snapToMove :: Player
  , snapEnding :: Maybe Ending
  }
  deriving (Eq, Show)

snapshot :: Engine p -> p -> Snapshot
snapshot e p = Snapshot (ballAt e p) (legalPasses e p) (toMove e p) (ending e p)
