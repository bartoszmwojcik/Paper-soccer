-- | The release model: the learned model compiled into the app, which
-- @search-learned:N@ plays (spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, I2).
--
-- GENERATED, do not edit. Written from a model file by
--
-- > python3 learn/export.py MODEL.json
--
-- A placeholder: every weight is zero, so every position scores 0. It stands
-- here until the loop from zero weights (epic E32) has a champion.
module PaperSoccer.Learned.Release
  ( releaseModel
  , releaseFeatures
  ) where

import PaperSoccer.Learned (Model (..), Training (..), WeightSet (..))

-- | The weights, with the training summary of the model file.
releaseModel :: Model
releaseModel =
  Model
    { mdNeither =
        WeightSet
          0.0
          [ 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          ]
    , mdOwn =
        WeightSet
          0.0
          [ 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          ]
    , mdAttacked =
        WeightSet
          0.0
          [ 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          ]
    , mdBoth =
        WeightSet
          0.0
          [ 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          , 0.0, 0.0, 0.0, 0.0, 0.0
          ]
    , mdTraining = Training 0 "" Nothing
    }

-- | The feature names of the model file. The tests require them to be
-- 'PaperSoccer.Features.featureNames': otherwise the weights belong to
-- another feature vector, and the model must be trained and exported again.
releaseFeatures :: [String]
releaseFeatures =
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
