-- | The release model: the learned model compiled into the app, which
-- @search-learned:N@ plays (spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, I2).
--
-- GENERATED, do not edit. Written from a model file by
--
-- > python3 learn/export.py MODEL.json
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
          0.7299888633
          [ (-0.1115825538), 0.04051897555, 0.0, 0.09674592319, (-0.00100967011)
          , (-0.09513819109), 0.06276223958, 0.01354729613, (-0.01296114862), (-0.4585685562)
          , 0.1749400553, 0.09537432598, (-0.1093034093), (-0.001321548649), 0.02644012843
          ]
    , mdOwn =
        WeightSet
          5.694773455
          [ (-0.08254178641), (-0.01151276735), 0.0, (-0.1700248419), 0.03826020181
          , 0.6093058261, (-0.7560224486), (-0.008431823058), (-0.04920471647), 0.0
          , 0.3720638984, 0.0, (-0.1592430096), (-0.01493642983), (-0.06662736513)
          ]
    , mdAttacked =
        WeightSet
          (-4.450182287)
          [ (-0.05725083303), 0.09912306312, 0.0, 0.3289104746, 0.01468523337
          , (-0.2364321414), 0.2202915463, 0.07532194847, 0.01154964848, (-0.5337215275)
          , 0.0, (-0.130086244), 0.0, 0.01075559553, 0.2396539716
          ]
    , mdBoth =
        WeightSet
          (-6.166466658)
          [ (-0.1421399973), (-0.165569037), 0.0, 0.346307397, 0.1346104855
          , 0.3759214943, 3.305304872, (-0.04235508053), 0.05842833949, 0.0
          , 0.0, 0.0, 0.0, 0.008039691109, (-0.675313497)
          ]
    , mdNet = Nothing
    , mdTraining = Training 24 "320000-324999 330000-334999 340000-344999" (Just 0.6233650344)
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
