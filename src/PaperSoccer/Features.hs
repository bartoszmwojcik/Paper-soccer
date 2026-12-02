-- | The feature vector of the learned evaluation (E29, spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, F1-F4). One vector per
-- position, for the side to move. It is the only implementation of the
-- features: @bot-tune selfplay@ writes it, 'PaperSoccer.Learned' reads it,
-- and the Python trainer never recomputes it.
--
-- The groups, in this fixed order ('featureNames'):
--
-- * E08: the features of "PaperSoccer.Eval" without tempo, which becomes the
--   bias of each weight set (F3);
-- * goal access: k (edge-disjoint paths, 0-3) and d (the pass distance,
--   capped at 20, 0 when sealed) for the own goal and the goal attacked,
--   from one 'B.goalAccess' per goal, as @accessAfter@ in "PaperSoccer.Bot";
-- * endgame: space ('B.freeSpace', capped at 255) and its parity.
--
-- The seal state picks one of four weight sets (F2). Pure, like the engines.
module PaperSoccer.Features
  ( SealState (..)
  , sealStates
  , sealName
  , sealIndex
  , featureNames
  , featureCount
  , featureVector
  , sealState
  , distanceCap
  , spaceCap
  ) where

import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Eval qualified as E

-- | Which goals are sealed, from the side to move's view (F2).
data SealState
  = -- | both goals still open
    SealNeither
  | -- | the goal the side to move defends is sealed, the attacked one open
    SealOwn
  | -- | the goal the side to move attacks is sealed, its own open
    SealAttacked
  | -- | both sealed: nobody can score, the game ends when a side is stuck
    SealBoth
  deriving (Eq, Ord, Show, Enum, Bounded)

-- | Every seal state, in the order of the model file and the CSV column.
sealStates :: [SealState]
sealStates = [minBound .. maxBound]

-- | The name in the model file.
sealName :: SealState -> String
sealName SealNeither = "neither"
sealName SealOwn = "own"
sealName SealAttacked = "attacked"
sealName SealBoth = "both"

-- | The number in the self-play CSV: 0 neither, 1 own, 2 attacked, 3 both.
sealIndex :: SealState -> Int
sealIndex = fromEnum

-- | The pass distance cap (F1).
distanceCap :: Int
distanceCap = 20

-- | The space cap (F1).
spaceCap :: Int
spaceCap = 255

-- | The feature names, in vector order. A model file must list exactly
-- these (M3).
featureNames :: [String]
featureNames =
  [ "progress"
  , "centre"
  , "mobility"
  , "reply_best"
  , "reply_average"
  , "few_replies"
  , "all_own_half"
  , "own_goal_density"
  , "their_goal_density"
  , "k_own"
  , "k_attacked"
  , "d_own"
  , "d_attacked"
  , "space"
  , "space_parity"
  ]

featureCount :: Int
featureCount = length featureNames

-- | The seal state and the feature vector of a position, for the side to
-- move. Meant for a position whose game is not over (a finished game is
-- scored by the search, not by the model); there every goal counts as
-- sealed and space is 0.
featureVector :: B.Position -> (SealState, [Int])
featureVector p = (state, e08 <> access <> [space, space `mod` 2])
  where
    me = B.toMove p
    own = attacks (other me)
    att = attacks me
    (kOwn, dOwn) = B.goalAccess 3 p own
    (kAtt, dAtt) = B.goalAccess 3 p att
    state = sealOf (kOwn == 0) (kAtt == 0)
    -- the E08 features without tempo (always 1, the bias instead)
    e08 = take 9 (E.featureList (E.features p))
    dist = maybe 0 (min distanceCap)
    access = [kOwn, kAtt, dist dOwn, dist dAtt]
    space = min spaceCap (B.freeSpace p)

-- | The seal state alone. It costs the same goal-access searches as
-- 'featureVector'.
sealState :: B.Position -> SealState
sealState = fst . featureVector

sealOf :: Bool -> Bool -> SealState
sealOf False False = SealNeither
sealOf True False = SealOwn
sealOf False True = SealAttacked
sealOf True True = SealBoth
