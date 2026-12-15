-- | The trap-aware evaluation of the search levels (E08, spec
-- @.ai/specs/2026-11-28-stronger-bot-level.md@, phase 2). A linear sum of
-- features from the view of the side to move:
--
-- * progress: the ball's distance to the own goal minus its distance to the
--   goal attacked, and a pull to the middle (the old evaluation);
-- * ball mobility: free directions at the ball;
-- * reply quality: over the free points the side to move can end its move
--   on (a flood fill over bounce points), the best and the average progress;
-- * stuck risk: how few such end points there are, and whether all of them
--   lie in the own half;
-- * goal-area density: touched points around each goal mouth (density near
--   your own goal gives the opponent bounces, so chains);
-- * tempo: a fixed bonus for the side to move.
--
-- The weights are constants here; @bot-tune fit@ sets them.
module PaperSoccer.Eval
  ( Weights (..)
  , Features (..)
  , handWeights
  , fittedWeights
  , features
  , score
  , evaluateWith
  , weightList
  , fromWeightList
  , featureList
  , escapeFeatures
  ) where

import Data.Bits (popCount)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board

-- | One weight per feature, in 'Features' order.
data Weights = Weights
  { wProgress :: !Int
  , wCentre :: !Int
  , wMobility :: !Int
  , wReplyBest :: !Int
  , wReplyAverage :: !Int
  , wFewReplies :: !Int
  , wAllOwnHalf :: !Int
  , wOwnGoalDensity :: !Int
  , wTheirGoalDensity :: !Int
  , wTempo :: !Int
  }
  deriving (Eq, Show)

-- | The raw features of a position, for the side to move.
data Features = Features
  { fProgress :: !Int
  -- ^ rows towards the goal attacked minus rows towards the own goal
  , fCentre :: !Int
  -- ^ minus the distance from the middle column
  , fMobility :: !Int
  -- ^ free directions at the ball, 0..8
  , fReplyBest :: !Int
  -- ^ the best progress among the reachable end points (rows from the own
  -- goal line), 0 when there are none
  , fReplyAverage :: !Int
  -- ^ their average, times 4
  , fFewReplies :: !Int
  -- ^ 3 minus the number of reachable end points, at least 0
  , fAllOwnHalf :: !Int
  -- ^ 1 when every reachable end point lies in the own half
  , fOwnGoalDensity :: !Int
  -- ^ touched points within two rows of the own goal line
  , fTheirGoalDensity :: !Int
  -- ^ touched points within two rows of the goal line attacked
  , fTempo :: !Int
  -- ^ always 1
  }
  deriving (Eq, Show)

weightList :: Weights -> [Int]
weightList w =
  [ wProgress w, wCentre w, wMobility w, wReplyBest w, wReplyAverage w
  , wFewReplies w, wAllOwnHalf w, wOwnGoalDensity w, wTheirGoalDensity w, wTempo w ]

fromWeightList :: [Int] -> Maybe Weights
fromWeightList [a, b, c, d, e, f, g, h, i, j] = Just (Weights a b c d e f g h i j)
fromWeightList _ = Nothing

featureList :: Features -> [Int]
featureList f =
  [ fProgress f, fCentre f, fMobility f, fReplyBest f, fReplyAverage f
  , fFewReplies f, fAllOwnHalf f, fOwnGoalDensity f, fTheirGoalDensity f, fTempo f ]

-- | Hand-picked starting values (phase 2, step 1).
handWeights :: Weights
handWeights =
  Weights
    { wProgress = 100
    , wCentre = 8
    , wMobility = 10
    , wReplyBest = 40
    , wReplyAverage = 6
    , wFewReplies = -60
    , wAllOwnHalf = -80
    , wOwnGoalDensity = -12
    , wTheirGoalDensity = 12
    , wTempo = 20
    }

-- | The weights fitted by @bot-tune fit --seeds 240@ (phase 2, step 2):
-- 11 956 positions from self-play of @search-hand:20000@ on 10x8, logistic
-- scale 6000, error 0.2456 (hand-picked) down to 0.2415. Progress mostly
-- hands over to the best reachable end point, and the tempo weight came out
-- negative. Measured in play: see @docs/engine.md@.
fittedWeights :: Weights
fittedWeights = maybe handWeights id (fromWeightList [-3, 139, -114, 393, -18, 337, -395, 78, -53, -953])

-- | Computed on the bitboards (E48-S05): the mobility is the population
-- count of the legal mask, the reply features come from one summary of
-- the reachable end points ('B.reachableEndRows', no point list), and each
-- goal-area density is one masked population count
-- ('B.goalAreaDensity'). Equal, feature by feature, to the point-by-point
-- computation it replaced (@test/FeatureBitboardSpec.hs@ keeps that one as
-- its reference): every reply feature depends only on the set of end
-- points, and all of them lie in the own half exactly when the best does.
features :: B.Position -> Features
features p =
  Features
    { fProgress = progress
    , fCentre = negate (abs (x - w `div` 2))
    , fMobility = popCount (B.legalMask p)
    , fReplyBest = if n == 0 then 0 else best
    , fReplyAverage = if n == 0 then 0 else (4 * total) `div` n
    , fFewReplies = max 0 (3 - n)
    , fAllOwnHalf = if n /= 0 && best < half then 1 else 0
    , fOwnGoalDensity = B.goalAreaDensity p (other' (attacks me))
    , fTheirGoalDensity = B.goalAreaDensity p (attacks me)
    , fTempo = 1
    }
  where
    me = B.toMove p
    (x, y) = B.ball p
    l = sizeLength (B.size p)
    w = sizeWidth (B.size p)
    half = l `div` 2
    -- rows from the own goal line: the first player defends y = l
    fromOwn yy = if attacks me == TopGoal then l - yy else yy
    progress = fromOwn y - (l - fromOwn y)
    (n, total, best) = B.reachableEndRows fromOwn p
    other' TopGoal = BottomGoal
    other' BottomGoal = TopGoal

-- | The score of a position for the side to move.
score :: Weights -> B.Position -> Int
score wts p = sum (zipWith (*) (weightList wts) (featureList (features p)))

-- | The score from a given player's view (the 'Evaluator' shape the search
-- takes): the side to move's score, negated for the other player.
evaluateWith :: Weights -> Player -> B.Position -> Int
evaluateWith wts pl p = let v = score wts p in if pl == B.toMove p then v else negate v

-- | 'fFewReplies' and 'fAllOwnHalf' alone, without the other features (the
-- escape terms of @ab-phase@, E17): one flood fill, nothing else.
escapeFeatures :: B.Position -> (Int, Int)
escapeFeatures p = (max 0 (3 - length ends), if not (null ends) && all (< half) ends then 1 else 0)
  where
    me = B.toMove p
    l = sizeLength (B.size p)
    half = l `div` 2
    fromOwn yy = if attacks me == TopGoal then l - yy else yy
    ends = map (fromOwn . snd) (B.reachableEnds p)
