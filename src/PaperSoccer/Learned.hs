-- | The learned evaluation's model (E29, spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, M1-M3, I2): four linear weight
-- sets over 'PaperSoccer.Features', one per seal state, each with a bias,
-- and the JSON model file the Python trainer writes.
--
-- The leaf score is @round (1000 * (b_s + w_s . x))@ for the side to move,
-- clamped to +-'leafCap' (M2), far from the search's win score (10^6), so
-- mate scores keep their meaning. Zero weights score 0 everywhere (S4).
--
-- E34 (#161, the spec's E34 addendum N1-N6): a model may also carry an MLP,
-- @mdNet@. Its logit is the linear part of the seal state plus the network's
-- output (N2); the file is format 2 with a @layers@ field (N4). The forward
-- pass is written here by hand, pure, over unboxed vectors (M4), and checked
-- against the numpy reference of @learn/mlp.py@ on committed fixtures.
--
-- The search level @search-learned:N@ plays the model compiled in from
-- "PaperSoccer.Learned.Release" (@Ladder.parseLevel@). The form with a model
-- file, @search-learned:N@FILE@, exists only in @bot-tune@
-- ('parseLearnedId'); @parseLevel@ never sees a file.
{-# OPTIONS_GHC -O2 #-}
{-# LANGUAGE BangPatterns #-}
{-# LANGUAGE OverloadedStrings #-}

module PaperSoccer.Learned
  ( Model (..)
  , WeightSet (..)
  , Training (..)
  , Net (..)
  , Layer (..)
  , formatVersion
  , mlpFormatVersion
  , netInputCount
  , mkLayer
  , layerRows
  , layerDot
  , modelLogit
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
    -- * For tests
  , netOutput
  , netOutputReference
  ) where

import Control.Exception qualified as X
import Control.Monad (forM, forM_, unless, when)
import Data.Aeson (Value (..), object, (.=))
import Data.Aeson qualified as A
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString.Lazy qualified as BL
import Data.List (stripPrefix)
import Data.Scientific (toBoundedInteger, toRealFloat)
import Data.Text qualified as T
import Data.Vector qualified as V
import Data.Vector.Unboxed qualified as VU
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

-- | A model: the four linear weight sets by seal state (F2), and for an MLP
-- (E34) the network added to them.
data Model = Model
  { mdNeither :: !WeightSet
  , mdOwn :: !WeightSet
  , mdAttacked :: !WeightSet
  , mdBoth :: !WeightSet
  , mdNet :: !(Maybe Net)
  -- ^ 'Nothing' for a linear model (format 1), which plays exactly as before
  , mdTraining :: !Training
  }
  deriving (Eq, Show)

-- | One dense layer: @out_i = bias_i + sum_j w_ij * in_j@.
data Layer = Layer
  { lyInputs :: !Int
  , lyWeights :: !(VU.Vector Double)
  -- ^ row-major: one row of 'lyInputs' weights per output
  , lyBias :: !(VU.Vector Double)
  -- ^ one per output
  }
  deriving (Eq, Show)

-- | The MLP (N2, N4): the hidden layers, each followed by ReLU, then the
-- output layer with one output and no activation. Built only through
-- 'decodeModel' or 'mkLayer', which check the shapes.
newtype Net = Net [Layer]
  deriving (Eq, Show)

-- | The version of the linear file format (M3).
formatVersion :: Int
formatVersion = 1

-- | The version of the file format with @layers@ (N4).
mlpFormatVersion :: Int
mlpFormatVersion = 2

-- | The first layer's inputs: the raw features, then the seal state one hot
-- (N1).
netInputCount :: Int
netInputCount = featureCount + length sealStates

-- | A layer from its rows (one per output) and biases; 'Left' when the rows
-- are not all of one length or the biases do not match them.
mkLayer :: [[Double]] -> [Double] -> Either String Layer
mkLayer rows bias = case rows of
  [] -> Left "a layer without outputs"
  r : _
    | any ((/= length r) . length) rows -> Left "the rows of a layer differ in length"
    | length bias /= length rows -> Left ("a layer has " <> show (length bias) <> " biases for " <> show (length rows) <> " outputs")
    | null r -> Left "a layer without inputs"
    | otherwise -> Right (Layer (length r) (VU.fromList (concat rows)) (VU.fromList bias))

-- | A layer's weights as rows, one per output.
layerRows :: Layer -> [[Double]]
layerRows (Layer n w _) = [VU.toList (VU.slice (i * n) n w) | i <- [0 .. VU.length w `div` n - 1]]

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
zeroModel = Model z z z z Nothing (Training 0 "" Nothing)
  where
    z = WeightSet 0 (replicate featureCount 0)

-- | Hand-designed E08 weights mapped to the model: each shared feature's
-- weight divided by 1000 in every seal state, tempo as every set's bias,
-- the goal-access and space weights 0. Its leaf score equals
-- 'E.score' (up to the clamp). For measuring (M1) and for the pipeline's
-- sanity check (G3) only; the loop starts from 'zeroModel' (D2).
weightsModel :: E.Weights -> Model
weightsModel w = Model s s s s Nothing (Training 0 "E08" Nothing)
  where
    ws = map ((/ 1000) . fromIntegral) (E.weightList w)
    -- the last E08 weight is tempo
    s = WeightSet (last ws) (take 9 ws <> replicate (featureCount - 9) 0)

-- | The leaf score for the side to move (M1, M2). Meant for a position
-- whose game is not over.
modelScore :: Model -> B.Position -> Int
modelScore m p = round (max (negate cap) (min cap (1000 * uncurry (modelLogit m) (featureVector p))))
  where
    -- clamped before rounding, so a huge score cannot overflow 'Int'
    cap = fromIntegral leafCap :: Double

-- | The logit for the side to move, from the seal state and the feature
-- vector: the linear part (M1), plus the network's output for an MLP (N2).
modelLogit :: Model -> SealState -> [Int] -> Double
modelLogit m s xs = case mdNet m of
  Nothing -> v
  Just net -> v + netOutput net s xs
  where
    WeightSet b ws = weightSet m s
    v = b + sum (zipWith (\w x -> w * fromIntegral x) ws xs)

-- | The forward pass (N2, M4; E48-S04, #256). The network's output on the
-- seal state and the features, bit for bit the value of
-- 'netOutputReference', without building the one-hot input: the features
-- are read once into an unboxed vector, and a first-layer unit adds its
-- seal state's weight instead of the four one-hot products. The last hidden
-- layer is fused with the output layer, so a net with one hidden layer
-- (it08: 19-64-1) stores no hidden vector. Every sum keeps its order.
--
-- Why the seal weight alone is exact: a unit sums its bias, the feature
-- products, then the one-hot products in order, three @w_k * 0@ and one
-- @w_s * 1 = w_s@. For finite weights @w_k * 0@ is a signed zero, and a
-- signed zero added to a non-zero sum leaves it unchanged; a zero sum
-- before @w_s@ is absorbed when @w_s /= 0@, and a sum that cancels to
-- zero at @w_s@ is @+0@, which the later zeros keep. So when @w_s /= 0@
-- the unit is @acc + w_s@ exactly. When @w_s@ is a zero only the sign of a
-- zero could differ, so that unit takes the old path. The weights are
-- finite: 'decodeModel' refuses anything else, and the generated modules
-- are written from such files ('mkLayer' does not check it; a net with an
-- infinite weight may differ from the reference). Input of another shape (a
-- feature list of another length, a first layer not of 'netInputCount'
-- inputs, more than two hidden layers) takes the old path too.
netOutput :: Net -> SealState -> [Int] -> Double
netOutput net@(Net layers) s xs = case layers of
  l1 : rest
    | lyInputs l1 == netInputCount && VU.length x == featureCount -> case rest of
        [] -> unit l1 0
        -- one hidden layer (it08): no hidden vector
        [lo] -> fusedOut lo (\i -> relu (unit l1 i))
        -- two hidden layers: the first stored, the second fused
        [l2, lo] ->
          let h1 = VU.generate (VU.length (lyBias l1)) (\i -> relu (unit l1 i))
           in fusedOut lo (\i -> relu (dot l2 i h1))
        _ -> netOutputReference net s xs
  _ -> netOutputReference net s xs
  where
    -- at most one more than the features, so a longer list is noticed
    x = VU.fromListN (featureCount + 1) (map fromIntegral xs) :: VU.Vector Double
    seal = sealIndex s
    -- built only when a unit takes the old path
    ref = referenceInput s xs
    unit l = firstUnit l x seal (\j -> dot l j ref)
    -- the argument order of the reference: for zeros of opposite signs the
    -- result of 'max' depends on it
    relu v = max 0 v

-- | Output 0 of a layer whose input @j@ is computed on demand: its bias plus
-- the products in input order, as 'dot' sums them.
fusedOut :: Layer -> (Int -> Double) -> Double
fusedOut (Layer n w b) h = loop 0 (VU.unsafeIndex b 0)
  where
    loop !j !acc
      | j >= n = acc
      | otherwise = loop (j + 1) (acc + VU.unsafeIndex w j * h j)
{-# INLINE fusedOut #-}

-- | Unit @i@ of the first layer, before ReLU: its bias plus the feature
-- products in order, plus the seal state's weight (see 'netOutput'); a
-- unit whose seal weight is zero is computed by @old@, the reference.
firstUnit :: Layer -> VU.Vector Double -> Int -> (Int -> Double) -> Int -> Double
firstUnit (Layer n w b) x seal old i
  | ws /= 0 = loop 0 (VU.unsafeIndex b i) + ws
  | otherwise = old i
  where
    base = i * n
    ws = VU.unsafeIndex w (base + featureCount + seal)
    loop !j !acc
      | j >= featureCount = acc
      | otherwise = loop (j + 1) (acc + VU.unsafeIndex w (base + j) * VU.unsafeIndex x j)
{-# INLINE firstUnit #-}

-- | The forward pass as written before E48-S04: the one-hot input built
-- from a list and set with '//', one vector per layer. The reference of
-- 'netOutput' (the property test), and its path for a zero seal weight.
netOutputReference :: Net -> SealState -> [Int] -> Double
netOutputReference (Net layers) s xs = go layers (referenceInput s xs)
  where
    go [l] h = dot l 0 h
    go (l : ls) h = go ls (VU.generate (VU.length (lyBias l)) (\i -> max 0 (dot l i h)))
    go [] _ = 0 -- never: 'decodeModel' requires an output layer

-- | The first layer's input as the reference builds it: the features, then
-- the seal state one hot (N1). Always 'netInputCount' long: a short feature
-- list is padded with zeros (before, it gave a shorter vector, and 'dot'
-- read past its end with 'VU.unsafeIndex'); a long one is cut, as before.
referenceInput :: SealState -> [Int] -> VU.Vector Double
referenceInput s xs = VU.fromListN netInputCount (map fromIntegral xs <> replicate netInputCount 0) VU.// [(featureCount + sealIndex s, 1)]

-- | Output i of a layer: its bias plus row i of the weights times the input.
dot :: Layer -> Int -> VU.Vector Double -> Double
dot (Layer n w b) i h = loop 0 (VU.unsafeIndex b i)
  where
    base = i * n
    loop !j !acc
      | j >= n = acc
      | otherwise = loop (j + 1) (acc + VU.unsafeIndex w (base + j) * VU.unsafeIndex h j)
{-# INLINE dot #-}

-- | 'dot' for code outside this module: output i of a layer on an input
-- vector (@bot-tune matrixcost@ times a first layer with it).
layerDot :: Layer -> Int -> VU.Vector Double -> Double
layerDot = dot
{-# INLINE layerDot #-}

-- The file ---------------------------------------------------------------------------

-- | The model as JSON (M3):
--
-- > {"format": 1, "features": [...], "sets": {"neither": {"bias": b,
-- >  "weights": [...]}, "own": ..., "attacked": ..., "both": ...},
-- >  "training": {"iteration": i, "seeds": "...", "log_loss": l}}
encodeModel :: Model -> BL.ByteString
encodeModel m =
  A.encode $
    object $
      [ "format" .= maybe formatVersion (const mlpFormatVersion) (mdNet m)
      , "features" .= featureNames
      , "sets" .= object [Key.fromString (sealName s) .= setJson (weightSet m s) | s <- sealStates]
      ]
        <> [ "layers" .= [object ["weights" .= layerRows l, "bias" .= VU.toList (lyBias l)] | l <- ls]
           | Just (Net ls) <- [mdNet m]
           ]
        <> [ "training"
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
-- for a 'Double'. Format 1 is linear and refuses @layers@; format 2 needs
-- them, with the shapes of N4 (N5).
decodeModel :: BL.ByteString -> Either String Model
decodeModel bytes = do
  v <- either (Left . ("not a model file: " <>)) Right (A.eitherDecode bytes)
  top <- asObject "the model" v
  fmt <- field top "format" >>= asInt "format"
  unless (fmt == formatVersion || fmt == mlpFormatVersion) (Left ("model format " <> show fmt <> ", this build reads formats " <> show formatVersion <> " and " <> show mlpFormatVersion))
  when (fmt == formatVersion && KeyMap.member "layers" top) (Left "the model has hidden layers (MLP) but is format 1; an MLP is format 2")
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
  net <-
    if fmt == formatVersion
      then pure Nothing
      else Just <$> (field top "layers" >>= asArray "layers" >>= decodeNet)
  case ws4 of
    [n, o, a, b] -> pure (Model n o a b net tr)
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
    decodeNet raw = do
      let hidden = length raw - 1
      unless (hidden >= 1 && hidden <= 2) (Left ("the model has " <> show hidden <> " hidden layers, expected 1 or 2"))
      ls <- forM (zip [0 :: Int ..] raw) $ \(k, lv) -> do
        let what = "layer " <> show k
        lo <- asObject what lv
        rows <- field lo "weights" >>= asArray (what <> ".weights") >>= mapM (\r -> asArray (what <> ".weights") r >>= mapM (asDouble (what <> ".weights")))
        bias <- field lo "bias" >>= asArray (what <> ".bias") >>= mapM (asDouble (what <> ".bias"))
        either (Left . ((what <> ": ") <>)) Right (mkLayer rows bias)
      let outs = [VU.length (lyBias l) | l <- ls]
          ins = [lyInputs l | l <- ls]
      forM_ (zip3 [0 :: Int ..] ins (netInputCount : outs)) $ \(k, i, want) ->
        unless (i == want) (Left ("layer " <> show k <> " takes " <> show i <> " inputs, expected " <> show want))
      forM_ (zip [0 :: Int ..] (init outs)) $ \(k, o) ->
        unless (o <= 256) (Left ("layer " <> show k <> " has " <> show o <> " units, at most 256"))
      unless (last outs == 1) (Left ("the last layer has " <> show (last outs) <> " outputs, expected 1"))
      pure (Net ls)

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
