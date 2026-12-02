-- | The learned evaluation's model (E29, spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, M1-M3, I2): four linear weight
-- sets over 'PaperSoccer.Features', one per seal state, each with a bias,
-- and the JSON model file the Python trainer writes.
--
-- The leaf score is @round (1000 * (b_s + w_s . x))@ for the side to move,
-- clamped to +-'leafCap' (M2), far from the search's win score (10^6), so
-- mate scores keep their meaning. Zero weights score 0 everywhere (S4).
--
-- The search level @search-learned:N@ plays the model compiled in from
-- "PaperSoccer.Learned.Release" (@Ladder.parseLevel@). The form with a model
-- file, @search-learned:N@FILE@, exists only in @bot-tune@
-- ('parseLearnedId'); @parseLevel@ never sees a file.
{-# LANGUAGE OverloadedStrings #-}

module PaperSoccer.Learned
  ( Model (..)
  , WeightSet (..)
  , Training (..)
  , formatVersion
  , leafCap
  , zeroModel
  , weightsModel
  , weightSet
  , modelScore
  , encodeModel
  , decodeModel
  , readModel
  , writeModel
  , parseLearnedId
  ) where

import Control.Exception qualified as X
import Control.Monad (forM, unless, when)
import Data.Aeson (Value (..), object, (.=))
import Data.Aeson qualified as A
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString.Lazy qualified as BL
import Data.List (stripPrefix)
import Data.Scientific (toBoundedInteger, toRealFloat)
import Data.Text qualified as T
import Data.Vector qualified as V
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Eval qualified as E
import PaperSoccer.Features
import Text.Read (readMaybe)

-- | One linear weight set: the bias and one weight per feature, in
-- 'featureNames' order.
data WeightSet = WeightSet
  { wsBias :: !Double
  , wsWeights :: ![Double]
  }
  deriving (Eq, Show)

-- | The training summary the file carries (M3). The trainer fills it; the
-- engine only keeps it for the record.
data Training = Training
  { trIteration :: !Int
  , trSeeds :: !String
  -- ^ the data seeds, as the trainer describes them (e.g. @100000-100999@)
  , trLogLoss :: !(Maybe Double)
  -- ^ the held-out log-loss, when there was a fit
  }
  deriving (Eq, Show)

-- | A linear model: the four weight sets by seal state (F2).
data Model = Model
  { mdNeither :: !WeightSet
  , mdOwn :: !WeightSet
  , mdAttacked :: !WeightSet
  , mdBoth :: !WeightSet
  , mdTraining :: !Training
  }
  deriving (Eq, Show)

-- | The version of the file format this build reads and writes.
formatVersion :: Int
formatVersion = 1

-- | The bound of a leaf score (M2).
leafCap :: Int
leafCap = 100000

-- | The weight set of a seal state.
weightSet :: Model -> SealState -> WeightSet
weightSet m s = case s of
  SealNeither -> mdNeither m
  SealOwn -> mdOwn m
  SealAttacked -> mdAttacked m
  SealBoth -> mdBoth m

-- | Every weight zero: the first iteration's model (S4, D2).
zeroModel :: Model
zeroModel = Model z z z z (Training 0 "" Nothing)
  where
    z = WeightSet 0 (replicate featureCount 0)

-- | Hand-designed E08 weights mapped to the model: each shared feature's
-- weight divided by 1000 in every seal state, tempo as every set's bias,
-- the goal-access and space weights 0. Its leaf score equals
-- 'E.score' (up to the clamp). For measuring (M1) and for the pipeline's
-- sanity check (G3) only; the loop starts from 'zeroModel' (D2).
weightsModel :: E.Weights -> Model
weightsModel w = Model s s s s (Training 0 "E08" Nothing)
  where
    ws = map ((/ 1000) . fromIntegral) (E.weightList w)
    -- the last E08 weight is tempo
    s = WeightSet (last ws) (take 9 ws <> replicate (featureCount - 9) 0)

-- | The leaf score for the side to move (M1, M2). Meant for a position
-- whose game is not over.
modelScore :: Model -> B.Position -> Int
modelScore m p = round (max (negate cap) (min cap (1000 * v)))
  where
    (s, xs) = featureVector p
    WeightSet b ws = weightSet m s
    v = b + sum (zipWith (\w x -> w * fromIntegral x) ws xs)
    -- clamped before rounding, so a huge score cannot overflow 'Int'
    cap = fromIntegral leafCap :: Double

-- The file ---------------------------------------------------------------------------

-- | The model as JSON (M3):
--
-- > {"format": 1, "features": [...], "sets": {"neither": {"bias": b,
-- >  "weights": [...]}, "own": ..., "attacked": ..., "both": ...},
-- >  "training": {"iteration": i, "seeds": "...", "log_loss": l}}
encodeModel :: Model -> BL.ByteString
encodeModel m =
  A.encode $
    object
      [ "format" .= formatVersion
      , "features" .= featureNames
      , "sets" .= object [Key.fromString (sealName s) .= setJson (weightSet m s) | s <- sealStates]
      , "training"
          .= object
            [ "iteration" .= trIteration t
            , "seeds" .= trSeeds t
            , "log_loss" .= trLogLoss t
            ]
      ]
  where
    t = mdTraining m
    setJson (WeightSet b ws) = object ["bias" .= b, "weights" .= ws]

-- | Reads a model file's bytes. Refused, with the reason: not JSON, another
-- format version, a feature list that differs from 'featureNames' (M3), a
-- missing seal state, a weight list of the wrong length, a number too large
-- for a 'Double', or an MLP's
-- @layers@ (M4 is not in this build).
decodeModel :: BL.ByteString -> Either String Model
decodeModel bytes = do
  v <- either (Left . ("not a model file: " <>)) Right (A.eitherDecode bytes)
  top <- asObject "the model" v
  fmt <- field top "format" >>= asInt "format"
  unless (fmt == formatVersion) (Left ("model format " <> show fmt <> ", this build reads format " <> show formatVersion))
  when (KeyMap.member "layers" top) (Left "the model has hidden layers (MLP); this build reads linear models only")
  names <- field top "features" >>= asArray "features" >>= mapM (asString "a feature name")
  checkNames names
  sets <- field top "sets" >>= asObject "sets"
  ws4 <- forM sealStates $ \s -> do
    let name = sealName s
    so <- maybe (Left ("the weight set " <> show name <> " is missing")) Right (KeyMap.lookup (Key.fromString name) sets) >>= asObject name
    bias <- field so "bias" >>= asDouble (name <> ".bias")
    ws <- field so "weights" >>= asArray (name <> ".weights") >>= mapM (asDouble (name <> ".weights"))
    unless (length ws == featureCount) (Left ("the weight set " <> show name <> " has " <> show (length ws) <> " weights, the features are " <> show featureCount))
    pure (WeightSet bias ws)
  tr <- case KeyMap.lookup "training" top of
    Nothing -> pure (Training 0 "" Nothing)
    Just tv -> do
      to <- asObject "training" tv
      i <- maybe (pure 0) (asInt "training.iteration") (KeyMap.lookup "iteration" to)
      sd <- maybe (pure "") (asString "training.seeds") (KeyMap.lookup "seeds" to)
      ll <- case KeyMap.lookup "log_loss" to of
        Nothing -> pure Nothing
        Just Null -> pure Nothing
        Just x -> Just <$> asDouble "training.log_loss" x
      pure (Training i sd ll)
  case ws4 of
    [n, o, a, b] -> pure (Model n o a b tr)
    _ -> Left "four weight sets expected"
  where
    field o k = maybe (Left ("the field " <> show (Key.toString k) <> " is missing")) Right (KeyMap.lookup k o)
    asObject _ (Object o) = Right o
    asObject what _ = Left (what <> " is not an object")
    asArray _ (Array xs) = Right (V.toList xs)
    asArray what _ = Left (what <> " is not a list")
    asString _ (String s) = Right (T.unpack s)
    asString what _ = Left (what <> " is not a string")
    asDouble what (Number x)
      | isInfinite d || isNaN d = Left (what <> " is not a finite number")
      | otherwise = Right d
      where
        d = toRealFloat x
    asDouble what _ = Left (what <> " is not a number")
    asInt _ (Number x) | Just i <- toBoundedInteger x = Right i
    asInt what _ = Left (what <> " is not an integer")

-- | The feature list must be 'featureNames' exactly (M3); the error names
-- the first difference.
checkNames :: [String] -> Either String ()
checkNames names
  | names == featureNames = Right ()
  | otherwise = Left ("the model's features differ from this build's: " <> diff)
  where
    diff = case [(i, x, y) | (i, x, y) <- zip3 [0 :: Int ..] names featureNames, x /= y] of
      (i, x, y) : _ -> "feature " <> show i <> " is " <> show x <> ", expected " <> show y
      []
        | length names < featureCount -> "missing " <> show (drop (length names) featureNames)
        | otherwise -> "unexpected " <> show (drop featureCount names)

-- | 'decodeModel' on a file; a file that cannot be read is an error too.
readModel :: FilePath -> IO (Either String Model)
readModel f = do
  r <- X.try (BL.readFile f >>= \b -> BL.length b `seq` pure b)
  pure $ case r of
    Left e -> Left (f <> ": " <> show (e :: X.IOException))
    Right b -> either (Left . ((f <> ": ") <>)) Right (decodeModel b)

writeModel :: FilePath -> Model -> IO ()
writeModel f m = BL.writeFile f (encodeModel m <> "\n")

-- | @search-learned:N@FILE@: the node budget and the model file (I2). Only
-- @bot-tune@ resolves this form; @parseLevel@ (the server) does not.
parseLearnedId :: String -> Maybe (Int, FilePath)
parseLearnedId str = do
  rest <- stripPrefix "search-learned:" str
  let (n, at) = break (== '@') rest
  file <- stripPrefix "@" at
  budget <- readMaybe n
  if budget >= 1 && not (null file) then Just (budget, file) else Nothing
