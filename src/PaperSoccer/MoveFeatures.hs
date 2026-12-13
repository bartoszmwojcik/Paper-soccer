-- | The six features of issue #206, for the side to move (research note
-- @.ai/specs/research/2026-12-12-move-distance-features/@). Offline research
-- and the @search-moves@ levels of @bot-tune@ only: no public level reads
-- them, and the learned models keep the 15 features of
-- "PaperSoccer.Features".
--
-- Per goal (the own one and the one attacked):
--
-- * @k5@: edge-disjoint paths to the goal, capped at 5 (today's @k@ is
--   capped at 3; the empty 10x8 board has 7: the seven passes into a goal
--   are the cut);
-- * @m@: the distance in moves ('B.goalMoves'), capped at 20, 0 when sealed;
-- * @r@: the relative distance @m / d@, @d@ the distance in passes
--   ('B.goalAccess'). It lies in [0, 1): near 1 every pass of the shortest
--   path ends a move (room), near 0 the path is mostly bounces (room gone).
--   0 when sealed.
--
-- The seal state is that of "PaperSoccer.Features": it comes from @k == 0@,
-- whatever the cap.
--
-- The set NQ of issue #209 (research note
-- @.ai/specs/research/2026-12-13-relative-distance-m-over-n/@) reads the
-- relative distance as @q = m / n@, @n@ the free points left on the whole
-- field ('B.freeFieldPoints'), and adds the ball's place: @k5@, @m@ and @q@
-- per goal, then @progress@ and @centre@ as in "PaperSoccer.Features".
module PaperSoccer.MoveFeatures
  ( MoveAccess (..)
  , moveAccess
  , MoveSet (..)
  , moveSetName
  , moveSetFeatureNames
  , moveSetFeatures
  , moveFeatureNames
  , moveFeatures
  , moveQFeatureNames
  , moveQFeatures
  , ballPlace
  , moveRowNames
  , moveRow
  , kCap
  , movesCap
    -- * The evaluation of @search-moves@ and @search-moveq@
  , MovesWeights (..)
  , handMovesWeights
  , handMoveQWeights
  , movesScore
  , parseMovesWeights
  ) where

import Data.Char (isSpace)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Features (SealState (..), distanceCap, sealName, sealStates)
import Text.Read (readMaybe)

-- | The cap on k (#206: 5, not 3).
kCap :: Int
kCap = 5

-- | The cap on the distance in moves, as on the distance in passes.
movesCap :: Int
movesCap = distanceCap

-- | The raw access of one goal: k (capped at 'kCap'), the distance in
-- passes and in moves (both uncapped, 'Nothing' when sealed).
data MoveAccess = MoveAccess
  { maK :: !Int
  , maPasses :: !(Maybe Int)
  , maMoves :: !(Maybe Int)
  }
  deriving (Eq, Show)

moveAccess :: B.Position -> Goal -> MoveAccess
moveAccess p g = MoveAccess k d (if k == 0 then Nothing else B.goalMoves p g)
  where
    (k, d) = B.goalAccess kCap p g

-- | The feature names, in vector order.
moveFeatureNames :: [String]
moveFeatureNames = ["k5_own", "k5_attacked", "m_own", "m_attacked", "r_own", "r_attacked"]

-- | The seal state and the six features of a position, for the side to move.
moveFeatures :: B.Position -> (SealState, [Double])
moveFeatures p = let (state, _, _, xs) = sixFeatures p in (state, xs)

-- | The seal state, the access of the own and of the attacked goal, and the
-- six features: one 'moveAccess' per goal, shared by N and NQ.
sixFeatures :: B.Position -> (SealState, MoveAccess, MoveAccess, [Double])
sixFeatures p = (state, own, att, [fromIntegral kOwn, fromIntegral kAtt, mOf own, mOf att, rOf own, rOf att])
  where
    me = B.toMove p
    own = moveAccess p (attacks (other me))
    att = moveAccess p (attacks me)
    kOwn = maK own
    kAtt = maK att
    state = case (kOwn == 0, kAtt == 0) of
      (False, False) -> SealNeither
      (True, False) -> SealOwn
      (False, True) -> SealAttacked
      (True, True) -> SealBoth
    mOf a = maybe 0 (fromIntegral . min movesCap) (maMoves a)
    rOf a = case (maMoves a, maPasses a) of
      (Just m, Just d) | d > 0 -> fromIntegral m / fromIntegral d
      _ -> 0

-- | The feature names of the set NQ (#209), in vector order.
moveQFeatureNames :: [String]
moveQFeatureNames = ["k5_own", "k5_attacked", "m_own", "m_attacked", "q_own", "q_attacked", "progress", "centre"]

-- | The seal state and the eight features of NQ (#209), for the side to move:
-- @k5@ and @m@ as 'moveFeatures', @q = m / n@ with @m@ uncapped (as @r@) and
-- @n@ = 'B.freeFieldPoints' (0 when the goal is sealed or @n@ is 0), then
-- the ball's place ('ballPlace').
moveQFeatures :: B.Position -> (SealState, [Double])
moveQFeatures p = (state, take 4 xs <> [qOf own, qOf att, fromIntegral prog, fromIntegral cen])
  where
    (state, own, att, xs) = sixFeatures p
    n = B.freeFieldPoints p
    qOf a = case maMoves a of
      Just m | n > 0 -> fromIntegral m / fromIntegral n
      _ -> 0
    (prog, cen) = ballPlace p

-- | The ball's place for the side to move, features 1 and 2 of
-- "PaperSoccer.Features" (E08's @progress@ and @centre@): the ball's rows
-- from the own goal line minus its rows from the attacked one, and minus its
-- distance from the middle column. Computed here without the rest of E08's
-- features (no flood fill).
ballPlace :: B.Position -> (Int, Int)
ballPlace p = (fromOwn y - (l - fromOwn y), negate (abs (x - w `div` 2)))
  where
    me = B.toMove p
    (x, y) = B.ball p
    l = sizeLength (B.size p)
    w = sizeWidth (B.size p)
    fromOwn yy = if attacks me == TopGoal then l - yy else yy

-- | A feature set a linear evaluation of this module reads: N (#206, six
-- features, @search-moves@) or NQ (#209, eight, @search-moveq@).
data MoveSet = SetN | SetNQ
  deriving (Eq, Show, Enum, Bounded)

-- | The set's name, as in @learn/move_features.py@.
moveSetName :: MoveSet -> String
moveSetName SetN = "N"
moveSetName SetNQ = "NQ"

moveSetFeatureNames :: MoveSet -> [String]
moveSetFeatureNames SetN = moveFeatureNames
moveSetFeatureNames SetNQ = moveQFeatureNames

moveSetFeatures :: MoveSet -> B.Position -> (SealState, [Double])
moveSetFeatures SetN = moveFeatures
moveSetFeatures SetNQ = moveQFeatures

-- | The extra columns @bot-tune moverows@ writes after a self-play row: the
-- integer inputs of 'moveFeatures' (r is computed by the reader as m / d,
-- from the uncapped distances), the reachable free points, for another
-- reading of "room" (#206), and the free points of the whole field, @n@ of
-- @q = m / n@ (#209, 'B.freeFieldPoints'; the last column, so the leading
-- ones stay those of #206).
moveRowNames :: [String]
moveRowNames = ["k5_own", "k5_attacked", "m_own", "m_attacked", "dp_own", "dp_attacked", "free_points", "free_field"]

-- | The values of 'moveRowNames'; a sealed goal has 0 everywhere. The
-- distances are not capped.
moveRow :: B.Position -> [Int]
moveRow p = [maK own, maK att, m own, m att, d own, d att, B.freePoints p, B.freeFieldPoints p]
  where
    me = B.toMove p
    own = moveAccess p (attacks (other me))
    att = moveAccess p (attacks me)
    m = maybe 0 id . maMoves
    d = maybe 0 id . maPasses

-- The evaluation -----------------------------------------------------------------------

-- | A linear evaluation on a feature set ('MoveSet'), one bias and one
-- weight per feature for each seal state (in 'sealStates' order), on the
-- logit scale, as the learned models: the score is @round (1000 * z)@ for
-- the side to move.
data MovesWeights = MovesWeights !MoveSet [(Double, [Double])]
  deriving (Eq, Show)

-- | The hand-made weights of @search-moves:N@ (#206: a bot that uses the
-- features directly). Chosen by reasoning, not fitted; the research note
-- gives the reasons. With both goals open:
--
-- * every path into the own goal costs, every path into the attacked one
--   helps (k5);
-- * a goal fewer moves away is a threat: the own one costs, the attacked one
--   helps (m);
-- * a path that is mostly bounces (low r) means the room is gone: bad at the
--   own goal, good at the attacked one.
--
-- A sealed own goal is worth much, a sealed attacked one costs much, and
-- with both sealed the side to move is a little worse off (as @accessEval@).
handMovesWeights :: MovesWeights
handMovesWeights =
  MovesWeights
    SetN
    [ (0, open)
    , (4, open)
    , (-4, open)
    , (-2, open)
    ]
  where
    open = [-0.3, 0.3, 0.25, -0.25, 1.0, -1.0]

-- | The hand-made weights of @search-moveq:N@ (#209), on NQ. Chosen by
-- reasoning before any data was seen (the research note gives the reasons).
-- With both goals open, @k5@ and @m@ as 'handMovesWeights', and:
--
-- * @q@: a goal many moves away for the room left on the field is far in
--   the game that remains: safe for the own goal (+3), out of reach for the
--   attacked one (-3). On the empty board @q@ is about 0.06, so a step of
--   0.05 weighs a little more than half a move of @m@;
-- * @progress@ (-10 to 10): the ball nearer the attacked goal helps (+0.05
--   per unit, as from the own goal line to the attacked one is 1.0);
-- * @centre@ (-4 to 0): the middle is a little better (+0.05 per column).
--
-- The state biases are those of 'handMovesWeights'.
handMoveQWeights :: MovesWeights
handMoveQWeights =
  MovesWeights
    SetNQ
    [ (0, open)
    , (4, open)
    , (-4, open)
    , (-2, open)
    ]
  where
    open = [-0.3, 0.3, 0.25, -0.25, 3.0, -3.0, 0.05, 0.05]

-- | The score for the side to move, @round (1000 * z)@, clamped to ±100 000
-- (a game in progress; the search scores a finished one).
movesScore :: MovesWeights -> B.Position -> Int
movesScore (MovesWeights set ws) p = max (-100000) (min 100000 (round (1000 * z)))
  where
    (st, xs) = moveSetFeatures set p
    (b, w) = ws !! fromEnum st
    z = b + sum (zipWith (*) w xs)

-- | A weights file for a set: one line per seal state, @STATE bias w1 .. wK@
-- (K the set's feature count: 6 for N, 8 for NQ), the states in any order
-- but all four present; blank lines and lines starting with @#@ are skipped.
-- Written by @learn/move_features.py weights@.
parseMovesWeights :: MoveSet -> String -> Either String MovesWeights
parseMovesWeights set txt = do
  entries <- mapM entry [l | l <- lines txt, let s = dropWhile isSpace l, not (null s), take 1 s /= "#"]
  ws <- mapM (\st -> maybe (Left ("no line for the seal state " <> sealName st)) Right (lookup (sealName st) entries)) sealStates
  pure (MovesWeights set ws)
  where
    entry l = case words l of
      (name : vals)
        | length vals == 1 + length (moveSetFeatureNames set)
        , Just (b : w) <- mapM readMaybe vals ->
            Right (name, (b, w))
      _ -> Left ("malformed weights line: " <> l)
