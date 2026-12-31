-- | The passes of a move that the player has made but not yet confirmed
-- (issue #440, spec @.ai/specs/2026-12-31-confirm-and-take-back-a-pass.md@).
--
-- A client that asks for it (@"hold": true@ on a pass) gets each pass checked
-- by the readable engine, as always, but held here instead of entering the
-- game: the player can take back the newest one, and confirms the pass that
-- ends the move before the opponent may move. Only a confirmed move enters
-- the game, its history and its saved record.
--
-- Pure. The games that hold passes ("PaperSoccer.Api" against a bot,
-- "PaperSoccer.Pvp" between two people) keep one 'Pending' each.
module PaperSoccer.Pending
  ( Pending (..)
  , noPending
  , pendingCount
  , pendingPosition
  , pendingDirections
  , pendingEnds
  , holdStep
  , undoStep
  , pendingSteps
  , confirmSeconds
  , confirmDeadline
  ) where

import Data.Maybe (isJust)
import Data.Time (NominalDiffTime, UTCTime, addUTCTime)
import PaperSoccer.Board
import PaperSoccer.Readable qualified as R

-- | The held passes of the move in progress.
data Pending = Pending
  { pnSteps :: [(Direction, R.Position)]
  -- ^ newest first: each pass and the position after it
  , pnEndedAt :: Maybe UTCTime
  -- ^ when the held passes came to end the move (a pass to another
  -- player's turn, a goal, an own goal or a stuck ball); 'Nothing' while
  -- the move is unfinished. The confirmation minute counts from here.
  , pnReach :: Int
  -- ^ the most passes held at once in this turn: only a held bounce beyond
  -- it restarts a person-vs-person turn's clock, so taking a pass back and
  -- making it again gives no extra time (#440)
  }
  deriving (Eq, Show)

noPending :: Pending
noPending = Pending [] Nothing 0

pendingCount :: Pending -> Int
pendingCount = length . pnSteps

-- | The position after the held passes, from the confirmed one.
pendingPosition :: R.Position -> Pending -> R.Position
pendingPosition base p = case pnSteps p of
  (_, pos) : _ -> pos
  [] -> base

-- | The held passes as directions, oldest first.
pendingDirections :: Pending -> [Direction]
pendingDirections = map fst . reverse . pnSteps

-- | Whether the held passes end the move of @mover@: what is left is to
-- confirm it or take a pass back.
pendingEnds :: Player -> Pending -> Bool
pendingEnds mover p = case pnSteps p of
  (_, pos) : _ -> isJust (R.ending pos) || R.toMove pos /= mover
  [] -> False

-- | Holds one more pass of @mover@ at @now@, checked by the readable engine
-- from the position after the held passes. 'Nothing' as the error when the
-- held passes already end the move (confirm it or take a pass back first).
holdStep :: UTCTime -> Player -> R.Position -> Direction -> Pending -> Either (Maybe PassError) Pending
holdStep now mover base d p
  | pendingEnds mover p = Left Nothing
  | otherwise = case R.passAs mover d (pendingPosition base p) of
      Left e -> Left (Just e)
      Right pos' ->
        let steps = (d, pos') : pnSteps p
            p' = p {pnSteps = steps, pnReach = max (pnReach p) (length steps)}
         in Right p' {pnEndedAt = if pendingEnds mover p' then Just now else Nothing}

-- | Takes back the newest held pass; 'Nothing' when none is held.
undoStep :: Pending -> Maybe Pending
undoStep p = case pnSteps p of
  [] -> Nothing
  _ : rest -> Just p {pnSteps = rest, pnEndedAt = Nothing}

-- | Every held pass, oldest first, as (from, to, bounce): what the JSON of
-- both kinds of game shows.
pendingSteps :: Player -> R.Position -> Pending -> [(Point, Point, Bool)]
pendingSteps mover base p = go (R.ball base) (reverse (pnSteps p))
  where
    go _ [] = []
    go from ((_, pos) : rest) =
      (from, R.ball pos, not (isJust (R.ending pos)) && R.toMove pos == mover) : go (R.ball pos) rest

-- | Once held passes end the move, a game with a time limit confirms it by
-- itself this long after (#440: one minute).
confirmSeconds :: NominalDiffTime
confirmSeconds = 60

-- | When a game with a time limit confirms the held move by itself: one
-- minute after the move was finished, and never after the turn's own
-- deadline. 'Nothing' while the move is unfinished.
confirmDeadline :: UTCTime -> Pending -> Maybe UTCTime
confirmDeadline turnEnd p = (\t -> min turnEnd (addUTCTime confirmSeconds t)) <$> pnEndedAt p
