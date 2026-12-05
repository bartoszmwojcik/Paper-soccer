-- | A learned model kept as a bot of its own, next to the release model
-- ("PaperSoccer.Learned.Release"); @PaperSoccer.Ladder.parseLevel@ names it.
--
-- GENERATED, do not edit. Written from a model file by
--
-- > python3 learn/export.py MODEL.json src/PaperSoccer/Learned/G3.hs
module PaperSoccer.Learned.G3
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
          0.4598115567
          [ (-0.09236892562), 0.04331431162, 0.0, 0.07282369545, 0.005277578234
          , (-0.1557855374), 0.02073652199, 0.02330272764, (-0.02192410861), (-0.3974046803)
          , 0.2485962435, 0.07145085079, (-0.09578285171), (-0.001387049096), 0.02302826204
          ]
    , mdOwn =
        WeightSet
          4.942151893
          [ (-0.1542692928), (-0.1106672271), 0.0, (-0.1963050232), 0.03405501151
          , 0.5993571001, 0.5071046051, (-0.007571162678), 0.0518206318, 0.0
          , 0.3456575731, 0.0, (-0.4005482239), (-0.0004961248065), (-0.338853032)
          ]
    , mdAttacked =
        WeightSet
          (-1.205516466)
          [ (-0.06502204021), 0.2059783938, 0.0, 0.352065617, (-0.02733739495)
          , (-0.665898467), (-0.0394666742), (-0.00878004842), (-0.02033276701), (-0.6499231513)
          , 0.0, (-0.05101669083), 0.0, (-0.002183141164), 0.01430468796
          ]
    , mdBoth =
        WeightSet
          (-7.042660984)
          [ (-0.06670667564), (-0.07730436752), 0.0, 0.2988520647, 0.1396823018
          , 0.3415559736, 3.392874596, (-0.1012717089), 0.1608598735, 0.0
          , 0.0, 0.0, 0.0, 0.008962760323, 0.6686672627
          ]
    , mdNet = Nothing
    , mdTraining = Training 2 "100000-104999 110000-114999 120000-124998" (Just 0.6390959252)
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
