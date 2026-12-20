{-# LANGUAGE OverloadedStrings #-}

-- | E29 and E31 (issues #133, #134, #143, #144, #146): the learned evaluation's features,
-- model file and search level, and the self-play data (spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, F1-F4, M1-M3, S1-S4, I1, I2,
-- I4). No strength assertions: the model is measured offline.
module LearnedSpec (tests) where

import AccessSpec (both, botPositions, randomPositionGen, refGraph)
import BotSpec (bb, checkComplete, pinnedGame, randomSamples)
import Control.Monad (forM, forM_)
import Control.Exception qualified as X
import Data.ByteString.Lazy qualified as BL
import Data.ByteString.Lazy.Char8 qualified as BLC
import Data.List (isInfixOf)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.Vector.Unboxed qualified as VU
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Eval qualified as E
import PaperSoccer.Features
import PaperSoccer.Ladder (catalogueLevel, parseLevel)
import PaperSoccer.Learned
import PaperSoccer.Learned.G3 qualified as G3
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.Learned.MlpG3 qualified as MlpG3
import PaperSoccer.Learned.Release (releaseFeatures, releaseModel)
import PaperSoccer.Readable qualified as R
import PaperSoccer.Search qualified as S
import PaperSoccer.SelfPlay
import System.Directory (createDirectoryIfMissing, getTemporaryDirectory, removePathForcibly)
import System.FilePath ((</>))
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))

tests :: TestTree
tests =
  testGroup
    "E29 learned evaluation and self-play"
    [ featureTests
    , modelTests
    , mlpTests
    , levelTests
    , selfPlayTests
    ]

-- Features (F1, F2) ------------------------------------------------------------------

-- | The reference space: the undrawn segments of the ball's part of the
-- goal-access graph, from the readable engine's segment set (goal points
-- are entered, never passed through).
refSpace :: R.Position -> Int
refSpace pos
  | R.ending pos /= Nothing = 0
  | otherwise = Set.size (Set.fromList [R.segment a b | a <- Set.toList reached, goalOf s a == Nothing, b <- Map.findWithDefault [] a gr])
  where
    gr = refGraph pos
    s = R.size pos
    reached = go (Set.singleton (R.ball pos)) [R.ball pos]
    go seen [] = seen
    go seen (p : rest)
      | goalOf s p /= Nothing = go seen rest
      | otherwise =
          let new = [q | q <- Map.findWithDefault [] p gr, not (Set.member q seen)]
           in go (foldl' (flip Set.insert) seen new) (new <> rest)

-- | A position with both goals sealed and the game still on: 140 passes of
-- @ab-access:2@ against itself on 8x8, seed 4 (both goals are rarely
-- sealed in the cheap bot games of 'botPositions').
bothSealed :: (Size, [Direction])
bothSealed =
  ( Size8x8
  , [ S, W, NE, NE, N, W, SE, NE, W, SW, E, E, S, NE, SE, SW, NW, E, N, E, SW, S, SW, SE, NE, NW, E, SW, N, W
    , SE, SE, SW, N, N, W, N, SW, NW, SW, N, SW, E, E, NW, W, N, SW, NW, NE, SE, E, S, NW, NE, NE, S, SW, SW, S
    , W, N, E, SW, NW, E, N, E, N, W, S, NW, E, NW, NE, N, SW, SE, SE, E, E, S, NW, S, NW, N, W, N, SE, E
    , SW, SW, SE, SE, SW, N, NW, SW, E, SE, SE, N, NE, NE, S, W, N, E, NE, S, NE, NW, NW, NW, NE, SE, N, SW, SE, N
    , SW, N, SW, N, SW, SE, SE, S, NW, E, NE, E, NE, NW, N, SE, W, W, SE, N ] )

featureTests :: TestTree
featureTests =
  testGroup
    "PaperSoccer.Features (F1, F2)"
    [ testCase "the feature names, in one fixed order: E08, goal access, space, parity" $ do
        featureNames
          @?= [ "progress", "centre", "mobility", "reply_best", "reply_average", "few_replies", "all_own_half", "own_goal_density", "their_goal_density"
              , "k_own", "k_attacked", "d_own", "d_attacked", "space", "space_parity" ]
        featureCount @?= 15
    , testCase "the vector on fixed positions matches the recorded values" $ do
        featureVector (bb Size10x8 []) @?= (SealNeither, [0, 0, 8, 6, 20, 0, 0, 0, 0, 3, 3, 6, 6, 255, 1])
        featureVector (bb Size8x8 (take 20 pinnedGame)) @?= (SealNeither, [-4, -2, 7, 3, 6, 0, 1, 3, 0, 3, 3, 3, 7, 238, 0])
    , testCase "the E08 group is Eval.features without tempo, the access group is goalAccess per goal" $
        forM_ (randomSamples <> take 200 botPositions) $ \(s, ds) -> do
          let p = bb s ds
              (_, xs) = featureVector p
              me = B.toMove p
              (kO, dO) = B.goalAccess 3 p (attacks (other me))
              (kA, dA) = B.goalAccess 3 p (attacks me)
              dist = maybe 0 (min 20)
          take 9 xs @?= take 9 (E.featureList (E.features p))
          take 4 (drop 9 xs) @?= [kO, kA, dist dO, dist dA]
    , testProperty "space is the reference count of reachable undrawn segments, capped at 255, and parity is space mod 2" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let (r, b) = both s ds
              (_, xs) = featureVector b
           in B.ending b == Nothing QC.==> (B.freeSpace b === refSpace r) QC..&&. (drop 13 xs === [min 255 (refSpace r), min 255 (refSpace r) `mod` 2])
    , testCase "freeSpace agrees with the reference along bot games" $
        forM_ botPositions $ \(s, ds) -> let (r, b) = both s ds in B.freeSpace b @?= refSpace r
    , testCase "both goals sealed: seal state both, space the flood fill's count, parity its remainder" $ do
        let (s, ds) = bothSealed
            (r, b) = both s ds
        assertBool "the game is on, both goals sealed" (B.ending b == Nothing && B.goalSealed b TopGoal && B.goalSealed b BottomGoal)
        refSpace r @?= 11
        featureVector b @?= (SealBoth, [6, -3, 3, 0, 0, 3, 0, 10, 12, 0, 0, 0, 0, 11, 1])
    , testCase "the seal state names the side to move's goals: own, attacked" $
        forM_ (take 400 botPositions) $ \(s, ds) -> do
          let p = bb s ds
              me = B.toMove p
              ownS = B.goalSealed p (attacks (other me))
              attS = B.goalSealed p (attacks me)
          if B.ending p /= Nothing
            then pure ()
            else sealState p @?= case (ownS, attS) of
              (False, False) -> SealNeither
              (True, False) -> SealOwn
              (False, True) -> SealAttacked
              (True, True) -> SealBoth
    ]

-- The model (M1-M3) -----------------------------------------------------------------

sample :: Model
sample =
  Model
    { mdNeither = WeightSet 0.25 [fromIntegral i / 8 | i <- [1 .. featureCount]]
    , mdOwn = WeightSet (-1.5) (replicate featureCount 0.001)
    , mdAttacked = WeightSet 3.0e-4 [if even i then 1 else -1 | i <- [1 .. featureCount :: Int]]
    , mdBoth = WeightSet 0 (replicate 13 0 <> [0.01, -0.75])
    , mdNet = Nothing
    , mdTraining = Training 7 "100000-100999" (Just 0.6123456789)
    }

-- | The zero model's file with one piece of its text replaced.
edited :: String -> String -> BL.ByteString
edited old new = BLC.pack (replace1 (BLC.unpack (encodeModel zeroModel)))
  where
    replace1 str
      | take (length old) str == old = new <> drop (length old) str
      | (c : cs) <- str = c : replace1 cs
      | otherwise = str

-- | The zero model's file with another feature list (the encoder writes
-- the list as 'show' does, without spaces).
withNames :: [String] -> BL.ByteString
withNames names = edited (show featureNames) (show names)

expectLeft :: String -> Either String Model -> Assertion
expectLeft needle r = case r of
  Left e -> assertBool ("error " <> show e <> " names " <> show needle) (needle `isInfixOf` e)
  Right _ -> assertFailure "the model was accepted"

linear :: Model -> B.Position -> Int
linear m p =
  let (st, xs) = featureVector p
      WeightSet b ws = weightSet m st
   in max (-100000) (min 100000 (round (1000 * (b + sum (zipWith (\w x -> w * fromIntegral x) ws xs)))))

modelTests :: TestTree
modelTests =
  testGroup
    "the model and its file (M1-M3)"
    [ testCase "a model written to JSON and read back equals the original" $ do
        decodeModel (encodeModel sample) @?= Right sample
        decodeModel (encodeModel zeroModel) @?= Right zeroModel
        decodeModel (encodeModel (weightsModel E.fittedWeights)) @?= Right (weightsModel E.fittedWeights)
    , testCase "a feature list that differs is rejected, naming the mismatch (negative)" $ do
        decodeModel (withNames featureNames) @?= Right zeroModel
        expectLeft "feature 13 is \"room\", expected \"space\"" (decodeModel (withNames (take 13 featureNames <> ["room", "space_parity"])))
        expectLeft "missing [\"space_parity\"]" (decodeModel (withNames (take 14 featureNames)))
        expectLeft "unexpected [\"extra\"]" (decodeModel (withNames (featureNames <> ["extra"])))
    , testCase "other broken files are rejected with a reason (negative)" $ do
        expectLeft "not a model file" (decodeModel "{")
        expectLeft "model format 3" (decodeModel (edited "\"format\":1" "\"format\":3"))
        expectLeft "\"layers\" is missing" (decodeModel (edited "\"format\":1" "\"format\":2"))
        expectLeft "hidden layers (MLP) but is format 1" (decodeModel (edited "{\"features\"" "{\"layers\":[],\"features\""))
        expectLeft "has 14 weights" (decodeModel (encodeModel zeroModel {mdBoth = WeightSet 0 (replicate 14 0)}))
        expectLeft "\"attacked\" is missing" (decodeModel (edited "\"attacked\"" "\"other\""))
    , testCase "zero weights score 0 on every position (S4)" $
        forM_ (randomSamples <> take 300 botPositions) $ \(s, ds) ->
          let p = bb s ds in if B.ending p == Nothing then modelScore zeroModel p @?= 0 else pure ()
    , testCase "a huge score is clamped, not wrapped; a non-finite weight is refused (negative)" $ do
        let huge b = zeroModel {mdNeither = WeightSet b (replicate featureCount 0)}
            p = bb Size10x8 []
        modelScore (huge 1.0e19) p @?= 100000
        modelScore (huge (-1.0e300)) p @?= -100000
        expectLeft "not a finite number" (decodeModel (edited "\"bias\":0" "\"bias\":1e400"))
    , testCase "any weights: round (1000 * (b + w . x)), clamped to +-100 000 (M2)" $
        forM_ (randomSamples <> take 300 botPositions) $ \(s, ds) -> do
          let p = bb s ds
          if B.ending p /= Nothing
            then pure ()
            else do
              modelScore sample p @?= linear sample p
              modelScore zeroModel {mdNeither = WeightSet 500 (replicate featureCount 0), mdOwn = WeightSet 500 (replicate featureCount 0), mdAttacked = WeightSet 500 (replicate featureCount 0), mdBoth = WeightSet 500 (replicate featureCount 0)} p @?= 100000
              modelScore zeroModel {mdNeither = WeightSet (-500) (replicate featureCount 0), mdOwn = WeightSet (-500) (replicate featureCount 0), mdAttacked = WeightSet (-500) (replicate featureCount 0), mdBoth = WeightSet (-500) (replicate featureCount 0)} p @?= -100000
    , testCase "the E08 weights mapped to the model score as Eval.score, up to rounding" $
        forM_ (randomSamples <> take 300 botPositions) $ \(s, ds) -> do
          let p = bb s ds
          if B.ending p /= Nothing then pure () else assertBool "within 1" (abs (modelScore (weightsModel E.fittedWeights) p - E.score E.fittedWeights p) <= 1)
    , testCase "learnedEval: a game over is +-winScore; otherwise the model's score, negated for the other player" $
        forM_ (randomSamples <> take 300 botPositions) $ \(s, ds) -> do
          let p = bb s ds
              me = B.toMove p
          case B.ending p of
            Just e -> do
              learnedEval sample (winner e) p @?= 1000000
              learnedEval sample (other (winner e)) p @?= -1000000
            Nothing -> do
              learnedEval sample me p @?= modelScore sample p
              learnedEval sample (other me) p @?= negate (modelScore sample p)
    ]

-- The MLP (E34 addendum N1-N7, #161) -------------------------------------------------

-- | A net from its layers' (rows, bias); the test's shapes are valid.
net :: [([[Double]], [Double])] -> Net
net = Net . map (\(rows, b) -> either error id (mkLayer rows b))

-- | 'sample' with a 19 -> 3 -> 1 network.
sampleMlp :: Model
sampleMlp =
  sample
    { mdNet =
        Just
          ( net
              [ ([[fromIntegral ((i * 7 + j) `mod` 11 - 5) / 50 | j <- [1 .. netInputCount]] | i <- [1 .. 3 :: Int]], [0.1, -0.2, 0.3])
              , ([[0.5, -0.25, 1.5]], [-0.125])
              ]
          )
    }

-- | An MLP file's JSON with its layers replaced.
withLayers :: String -> BL.ByteString
withLayers ls = edited "\"format\":1" ("\"format\":2,\"layers\":" <> ls)

-- | A dense layer as JSON: @rows@ rows of @cols@ zeros, @rows@ biases.
zeros :: Int -> Int -> String
zeros rows cols = "{\"weights\":" <> show (replicate rows (replicate cols (0 :: Int))) <> ",\"bias\":" <> show (replicate rows (0 :: Int)) <> "}"

-- | The committed fixtures: model files and the logits numpy computed for
-- them (@python3 learn/mlp.py fixture@).
fixtures :: [(FilePath, FilePath)]
fixtures = [("test/fixtures/mlp-1x64.json", "test/fixtures/mlp-1x64-logits.csv"), ("test/fixtures/mlp-2x32.json", "test/fixtures/mlp-2x32-logits.csv")]

readFixture :: FilePath -> IO [(SealState, [Int], Double)]
readFixture f = do
  ls <- lines <$> readFile f
  pure [row (splitOn ',' l) | l <- drop 1 ls, not (null l)]
  where
    row cells = case (map read (init cells), read (last cells)) of
      (s : xs, z) -> (toEnum s, xs, z)
      _ -> error ("bad fixture row in " <> f)
    splitOn c str = case break (== c) str of
      (a, []) -> [a]
      (a, _ : rest) -> a : splitOn c rest

mlpTests :: TestTree
mlpTests =
  testGroup
    "the MLP: format 2, the forward pass, the level (E34 addendum N1-N6)"
    [ testCase "the forward pass agrees with numpy (learn/mlp.py) within 1e-9, one and two hidden layers" $
        forM_ fixtures $ \(mf, cf) -> do
          m <- readModel mf >>= either assertFailure' pure
          rows <- readFixture cf
          length rows @?= 200
          forM_ rows $ \(s, xs, z) -> do
            let h = modelLogit m s xs
            assertBool (mf <> ": " <> show (s, xs) <> " Haskell " <> show h <> ", numpy " <> show z) (abs (h - z) <= 1.0e-9 * max 1 (abs z))
    , testCase "a format 2 model written to JSON and read back equals the original" $ do
        decodeModel (encodeModel sampleMlp) @?= Right sampleMlp
        m <- readModel "test/fixtures/mlp-2x32.json" >>= either assertFailure' pure
        decodeModel (encodeModel m) @?= Right m
        fmap (fmap (length . (\(Net ls) -> ls)) . mdNet) (decodeModel (encodeModel m)) @?= Right (Just 3)
    , testCase "an output layer of zeros adds nothing: the model plays as its linear part (V1, V2)" $ do
        let g3 = G3.releaseModel
            flat = g3 {mdNet = Just (net [([[fromIntegral (i + j) / 10 | j <- [1 .. netInputCount]] | i <- [1 .. 4 :: Int]], [1, 2, 3, 4]), ([[0, 0, 0, 0]], [0])])}
        forM_ (randomSamples <> take 300 botPositions) $ \(s, ds) -> do
          let p = bb s ds
          if B.ending p == Nothing then modelScore flat p @?= modelScore g3 p else pure ()
    , testCase "any MLP: the leaf is round (1000 * (linear + net)), clamped (N2, M2)" $
        case mdNet sampleMlp of
          Just (Net [Layer _ w1 b1, Layer _ w2 b2]) ->
            forM_ (randomSamples <> take 300 botPositions) $ \(s, ds) -> do
              let p = bb s ds
                  (st, xs) = featureVector p
                  x = map fromIntegral xs <> [if i == sealIndex st then 1 else 0 | i <- [0 .. 3]]
                  hidden = [max 0 (b + sum (zipWith (*) (take netInputCount (drop (k * netInputCount) (VU.toList w1))) x)) | (k, b) <- zip [0 ..] (VU.toList b1)]
                  out = sum (VU.toList b2) + sum (zipWith (*) (VU.toList w2) hidden)
                  want = linear sampleMlp {mdNet = Nothing} p
              if B.ending p /= Nothing
                then pure ()
                else assertBool "within 1" (abs (modelScore sampleMlp p - max (-100000) (min 100000 (want + round (1000 * out)))) <= 1)
          _ -> assertFailure "sampleMlp has two layers"
    , testCase "a mismatched MLP file is rejected, naming the mismatch (N5, negative)" $ do
        let hidden1 = zeros 4 netInputCount
            out4 = zeros 1 4
        Right _ <- pure (decodeModel (withLayers ("[" <> hidden1 <> "," <> out4 <> "]")))
        Right _ <- pure (decodeModel (withLayers ("[" <> hidden1 <> "," <> zeros 4 4 <> "," <> out4 <> "]")))
        expectLeft "layer 0 takes 18 inputs, expected 19" (decodeModel (withLayers ("[" <> zeros 4 18 <> "," <> out4 <> "]")))
        expectLeft "layer 1 takes 5 inputs, expected 4" (decodeModel (withLayers ("[" <> hidden1 <> "," <> zeros 1 5 <> "]")))
        expectLeft "the last layer has 2 outputs, expected 1" (decodeModel (withLayers ("[" <> hidden1 <> "," <> zeros 2 4 <> "]")))
        expectLeft "0 hidden layers, expected 1 or 2" (decodeModel (withLayers ("[" <> zeros 1 netInputCount <> "]")))
        expectLeft "expected 1 or 2" (decodeModel (withLayers "[]"))
        expectLeft "3 hidden layers, expected 1 or 2" (decodeModel (withLayers ("[" <> hidden1 <> "," <> zeros 4 4 <> "," <> zeros 4 4 <> "," <> out4 <> "]")))
        expectLeft "layer 0: the rows of a layer differ in length" (decodeModel (withLayers ("[{\"weights\":[[1,2],[1]],\"bias\":[0,0]}," <> out4 <> "]")))
        expectLeft "layer 0: a layer has 3 biases for 4 outputs" (decodeModel (withLayers ("[{\"weights\":" <> show (replicate 4 (replicate netInputCount (0 :: Int))) <> ",\"bias\":[0,0,0]}," <> out4 <> "]")))
        expectLeft "at most 256" (decodeModel (withLayers ("[" <> zeros 257 netInputCount <> "," <> zeros 1 257 <> "]")))
        expectLeft "not a finite number" (decodeModel (withLayers ("[{\"weights\":" <> show (replicate 4 (replicate netInputCount (0 :: Int))) <> ",\"bias\":[0,0,0,1e400]}," <> out4 <> "]")))
        expectLeft "\"layers\" is missing" (decodeModel (edited "\"format\":1" "\"format\":2"))
    , testCase "an MLP file whose features differ is rejected (M3, negative)" $ do
        txt <- BL.readFile "test/fixtures/mlp-1x64.json"
        expectLeft "features differ" (decodeModel (BLC.pack (swap (BLC.unpack txt))))
    , testCase "search-learned-mlp(-g3):N play the compiled models of the E34 final tournament (#165)" $ do
        Mlp.releaseFeatures @?= featureNames
        MlpG3.releaseFeatures @?= featureNames
        readModel "learn/runs/mlp-a/models/it08.json" >>= (@?= Right Mlp.releaseModel)
        readModel "learn/runs/mlp-b/models/it02.json" >>= (@?= Right MlpG3.releaseModel)
        fmap levelAlgorithm (parseLevel "search-learned-mlp:200000")
          @?= Just (Search SearchConfig {scTimeMs = 1000, scNodes = 200000, scSolver = False, scEval = LearnedEval Mlp.releaseModel, scReductions = True, scLeafOrder = False})
        fmap levelAlgorithm (catalogueLevel "search-learned-mlp-g3:200000")
          @?= Just (Search SearchConfig {scTimeMs = 1000, scNodes = 200000, scSolver = False, scEval = LearnedEval MlpG3.releaseModel, scReductions = True, scLeafOrder = False})
        forM_ ["", "0", "x", "2000@model.json"] $ \n -> parseLevel ("search-learned-mlp:" <> n) @?= Nothing
    , testCase "search-learned:N@FILE with an MLP: the same legal complete move twice at a fixed budget (I4)" $ do
        Right l <- resolveLevel "search-learned:3000@test/fixtures/mlp-1x64.json"
        forM_ randomSamples $ \(s, ds) -> do
          let p = bb s ds
              mv = chooseMove l 1 p
          chooseMove l 2 p @?= mv
          case mv of
            Nothing -> assertBool "only when the game is over" (B.ending p /= Nothing)
            Just m -> either assertFailure (const (pure ())) (checkComplete s ds m)
    ]
  where
    assertFailure' e = assertFailure e >> error "unreachable"
    swap str = case str of
      ('"' : 'c' : 'e' : 'n' : 't' : 'r' : 'e' : '"' : rest) -> "\"middle\"" <> rest
      c : cs -> c : swap cs
      [] -> []

-- The level (I1, I2) ------------------------------------------------------------------

withTemp :: String -> (FilePath -> IO a) -> IO a
withTemp name act = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> ("paper-soccer-learned-" <> name)
  removePathForcibly dir
  createDirectoryIfMissing True dir
  r <- act dir
  removePathForcibly dir
  pure r

levelTests :: TestTree
levelTests =
  testGroup
    "search-learned:N and search-learned:N@FILE (I1, I2)"
    [ testCase "bot-tune resolves search-learned:N@FILE to the search with the model at its leaves" $
        withTemp "resolve" $ \dir -> do
          let f = dir </> "m.json"
          writeModel f sample
          Right l <- resolveLevel ("search-learned:3000@" <> f)
          levelId l @?= "search-learned:3000@" <> f
          levelAlgorithm l @?= Search SearchConfig {scTimeMs = 1000, scNodes = 3000, scSolver = False, scEval = LearnedEval sample, scReductions = True, scLeafOrder = False}
          fmap levelId <$> resolveLevel "search-access:2000" >>= (@?= Right "search-access:2000")
    , testCase "a missing or mismatched model file stops the level (negative)" $
        withTemp "reject" $ \dir -> do
          let f = dir </> "bad.json"
          BL.writeFile f (withNames (reverse featureNames))
          r <- resolveLevel ("search-learned:3000@" <> f)
          either (\e -> assertBool e ("features differ" `isInfixOf` e)) (const (assertFailure "accepted")) r
          r2 <- resolveLevel ("search-learned:3000@" <> (dir </> "none.json"))
          either (const (pure ())) (const (assertFailure "accepted")) r2
          forM_ ["search-learned:x@m.json", "search-learned:0@m.json", "search-learned:2000@", "search-learned:0", "search-learned:"] $ \i ->
            resolveLevel i >>= either (\e -> assertBool e ("expected search-learned:N" `isInfixOf` e)) (const (assertFailure ("accepted " <> i)))
    , testCase "the release model was exported for this build's features" $ do
        releaseFeatures @?= featureNames
        -- and passes the loader's checks (weight counts, finite numbers)
        decodeModel (encodeModel releaseModel) @?= Right releaseModel
    , testCase "the release model is the champion of the loop from zero weights, it24 (E33)" $
        readModel "learn/runs/linear/models/it24.json" >>= (@?= Right releaseModel)
    , testCase "search-learned:N is search:N with the release model at its leaves, in parseLevel and bot-tune" $ do
        let i = "search-learned:3000"
            withEval e l = case levelAlgorithm l of
              Search c -> Just (Search c {scEval = e})
              _ -> Nothing
        fmap levelId (parseLevel i) @?= Just i
        fmap levelRank (parseLevel i) @?= Just 0
        fmap levelAlgorithm (parseLevel i) @?= (parseLevel "search:3000" >>= withEval (LearnedEval releaseModel))
        resolveLevel i >>= (@?= parseLevel i) . either (const Nothing) Just
    , testCase "search-learned:N plays as search-learned:N@FILE with the release model's file" $
        withTemp "release" $ \dir -> do
          let f = dir </> "release.json"
          writeModel f releaseModel
          Right fromFile <- resolveLevel ("search-learned:3000@" <> f)
          Right compiled <- resolveLevel "search-learned:3000"
          levelAlgorithm compiled @?= levelAlgorithm fromFile
          forM_ randomSamples $ \(s, ds) -> chooseMove compiled 1 (bb s ds) @?= chooseMove fromFile 1 (bb s ds)
    , testCase "search-learned-g3:N plays the committed model of the sanity check G3, from the catalogue too" $ do
        G3.releaseFeatures @?= featureNames
        readModel "learn/runs/g3-sanity/models/it02.json" >>= (@?= Right G3.releaseModel)
        fmap levelAlgorithm (catalogueLevel "search-learned-g3:200000")
          @?= Just (Search SearchConfig {scTimeMs = 1000, scNodes = 200000, scSolver = False, scEval = LearnedEval G3.releaseModel, scReductions = True, scLeafOrder = False})
        forM_ ["", "0", "x", "2000@model.json"] $ \n -> parseLevel ("search-learned-g3:" <> n) @?= Nothing
        case parseLevel "search-learned-g3:3000" of
          Nothing -> assertFailure "no level"
          Just l -> forM_ randomSamples $ \(s, ds) ->
            let p = bb s ds in assertBool "not a complete move" (maybe False (`elem` map fst (completeMoves p)) (chooseMove l 1 p))
    , testCase "the catalogue lists search-learned at 200000 nodes only, with the release model (I3, E33)" $ do
        fmap levelAlgorithm (catalogueLevel "search-learned:200000")
          @?= Just (Search SearchConfig {scTimeMs = 1000, scNodes = 200000, scSolver = False, scEval = LearnedEval releaseModel, scReductions = True, scLeafOrder = False})
        forM_ ["search-learned:3000", "search-learned", "search-learned:200000@model.json"] $ \i -> catalogueLevel i @?= Nothing
    , testCase "parseLevel refuses the @FILE form, N = 0 and junk (negative)" $ do
        forM_ ["2000@model.json", "2000@", "@model.json", "0", "-5", "", "x", " 2000", "2000 ", "2000x", "(2000)", "0x10", "1e3", "2000:1"] $ \n ->
          parseLevel ("search-learned:" <> n) @?= Nothing
        parseLevel "search-learned" @?= Nothing
        parseLearnedId "search-learned:2000@model.json" @?= Just (2000, "model.json")
        parseLearnedId "search-learned:0@model.json" @?= Nothing
        parseLearnedId "search-learned:2000@" @?= Nothing
        parseLearnedId "search-learned:2000" @?= Nothing
    , testCase "at a fixed budget it returns the same legal complete move twice" $
        forM_ randomSamples $ \(s, ds) -> do
          let lvl = learnedLevel "t" 3000 sample
              p = bb s ds
              m1 = chooseMove lvl 1 p
              m2 = chooseMove lvl 2 p
          m1 @?= m2
          case m1 of
            Nothing -> assertBool "only when the game is over" (B.ending p /= Nothing)
            Just m -> either assertFailure (const (pure ())) (checkComplete s ds m)
    , testCase "the search really uses the model at its leaves, with the old score for move order (I1)" $
        forM_ randomSamples $ \(s, ds) -> do
          let p = bb s ds
          chooseMove (learnedLevel "t" 3000 sample) 1 p @?= fmap S.itMove (S.bestAtBudget ((S.defaultOptions (learnedEval sample) 3000) {S.soOrder = evaluate}) p)
    , testCase "past soFirst the first iteration checks no leaf for threats, and still gives a legal move (E32)" $ do
        spent <- forM randomSamples $ \(s, ds) -> do
          let p = bb s ds
              o = (S.defaultOptions (learnedEval sample) 3000) {S.soOrder = evaluate}
              first x = take 1 (S.iterations x p)
              nodes x = sum (map S.itNodes (first x))
          forM_ (first o {S.soFirst = 0}) $ \i -> either assertFailure (const (pure ())) (checkComplete s ds (S.itMove i))
          assertBool "never more nodes" (nodes o {S.soFirst = 0} <= nodes o)
          length (first o {S.soFirst = 0}) @?= length (first o)
          pure (nodes o {S.soFirst = 0}, nodes o)
        assertBool "fewer in total" (sum (map fst spent) < sum (map snd spent))
    ]

-- Self-play (S1-S4) -------------------------------------------------------------------

zeroLevelModel :: Model
zeroLevelModel = zeroModel

zeroLevel :: Level
zeroLevel = learnedLevel "z" 200 zeroLevelModel

-- | The configuration the self-play tests write with.
cfg :: String
cfg = selfPlayConfig 200 zeroLevelModel 2 Size10x8

selfPlayTests :: TestTree
selfPlayTests =
  testGroup
    "bot-tune selfplay (S1-S4)"
    [ testCase "a game: R random moves, then one row per searched move, the result for the side to move" $
        forM_ [100000 .. 100005] $ \sd -> do
          let g = selfPlayGame zeroLevel 2 Size10x8 sd
          spSeed g @?= sd
          case spStatus g of
            Kept -> do
              map rowPly (spRows g) @?= [2 .. spMoves g - 1]
              forM_ (spRows g) $ \r -> do
                rowSeed r @?= sd
                length (rowFeatures r) @?= featureCount
                rowResult r @?= case spWinner g of
                  Nothing -> 0.5
                  Just w -> if (rowSide r == 1) == (w == First) then 1 else 0
              -- every complete move hands the turn over
              assertBool "sides alternate" (and (zipWith (/=) (map rowSide (spRows g)) (drop 1 (map rowSide (spRows g)))))
            _ -> spRows g @?= []
    , testCase "the same seed gives the same game; the random moves differ by seed" $ do
        selfPlayGame zeroLevel 2 Size10x8 100003 @?= selfPlayGame zeroLevel 2 Size10x8 100003
        assertBool "different seeds, different games" (selfPlayGame zeroLevel 2 Size10x8 100003 /= selfPlayGame zeroLevel 2 Size10x8 100004)
    , testCase "a game decided in its first move is dropped and writes no rows (negative)" $ do
        -- seed 1001: the side to move scores at once (the degenerate opening
        -- of the tournament of 2026-11-30)
        let g = selfPlayGame zeroLevel 0 Size10x8 1001
        spStatus g @?= Degenerate
        spMoves g @?= 1
        spRows g @?= []
    , testCase "a row renders to the CSV header's columns and parses back" $
        forM_ (spRows (selfPlayGame zeroLevel 2 Size10x8 100000)) $ \r -> do
          parseRow (renderRow r) @?= Just r
          length (filter (== ',') (renderRow r)) @?= length (filter (== ',') csvHeader)
    , testCase "the same arguments twice give the same bytes; a resumed run equals an uninterrupted one" $
        withTemp "selfplay" $ \dir -> do
          let run f sds = runSelfPlay cfg (selfPlayGame zeroLevel 2 Size10x8) f sds (const (pure ()))
              a = dir </> "a.csv.gz"
              b = dir </> "b.csv.gz"
              c = dir </> "c.csv.gz"
              seeds = [100000 .. 100005]
          _ <- run a seeds
          _ <- run b seeds
          ba <- BL.readFile a
          bbytes <- BL.readFile b
          ba @?= bbytes
          -- run again: nothing to play, nothing written
          (n0, _) <- run a seeds
          n0 @?= 0
          BL.readFile a >>= (@?= ba)
          -- an interrupted run: three games, then half a game's bytes and a
          -- cut index line; the resume plays the rest and duplicates nothing
          _ <- run c (take 3 seeds)
          BL.appendFile c "\US\139\b\NULgarbage"
          appendFile (indexPath c) "100003,12,1"
          (n1, _) <- run c seeds
          n1 @?= 3
          BL.readFile c >>= (@?= ba)
          readFile (indexPath c) >>= \t -> readFile (indexPath a) >>= (@?= t)
          Right rows <- readRows c
          length rows @?= length (Set.fromList [(rowSeed r, rowPly r) | r <- rows])
          Set.fromList (map rowSeed rows) @?= Set.fromList [sd | sd <- seeds, spStatus (selfPlayGame zeroLevel 2 Size10x8 sd) == Kept]
    , testCase "a data file without its index is refused, not extended (negative)" $
        withTemp "orphan" $ \dir -> do
          let f = dir </> "x.csv.gz"
          BL.writeFile f "not ours"
          r <- tryIO (runSelfPlay cfg (selfPlayGame zeroLevel 2 Size10x8) f [100000] (const (pure ())))
          either (const (pure ())) (const (assertFailure "extended")) r
          BL.readFile f >>= (@?= "not ours")
    , testCase "a run killed while writing its headers starts over, whatever was left" $
        withTemp "headers" $ \dir -> do
          let run o = runSelfPlay cfg (selfPlayGame zeroLevel 2 Size10x8) o [100000, 100001] (const (pure ()))
              a = dir </> "a.csv.gz"
              f = dir </> "f.csv.gz"
          _ <- run a
          want <- BL.readFile a
          _ <- X.evaluate (BL.length want)
          wantIdx <- readFile (indexPath a)
          _ <- X.evaluate (length wantIdx)
          let headers = unlines (take 2 (lines wantIdx))
              check = do
                (n, _) <- run f
                n @?= 2
                BL.readFile f >>= (@?= want)
                readFile (indexPath f) >>= (@?= wantIdx)
              clean = removePathForcibly f >> removePathForcibly (indexPath f)
          -- the index cut inside its header lines, the data missing or empty
          forM_ [0, 10, length headers - 1, length headers] $ \k -> do
            clean >> writeFile (indexPath f) (take k headers) >> check
            clean >> writeFile (indexPath f) (take k headers) >> writeFile f "" >> check
          -- both index headers written, the data header cut short
          clean >> writeFile (indexPath f) headers >> BL.writeFile f (BL.take 5 want) >> check
    , testCase "an index that lost its games, or data that went missing, is refused (negative)" $
        withTemp "lost" $ \dir -> do
          let f = dir </> "x.csv.gz"
              run = tryIO (runSelfPlay cfg (selfPlayGame zeroLevel 2 Size10x8) f [100000] (const (pure ())))
              refused what = run >>= either (\e -> assertBool (show e) (what `isInfixOf` show e)) (const (assertFailure "extended"))
          _ <- run
          before <- BL.readFile f
          _ <- X.evaluate (BL.length before)
          index <- readFile (indexPath f)
          _ <- X.evaluate (length index)
          writeFile (indexPath f) ""
          refused "no header"
          BL.readFile f >>= (@?= before)
          writeFile (indexPath f) index
          removePathForcibly f
          refused "shorter than its index"
    , testCase "a resume with another model, budget or R is refused, not mixed in (negative)" $
        withTemp "config" $ \dir -> do
          let f = dir </> "x.csv.gz"
              otherLevel = learnedLevel "z" 300 zeroLevelModel
          _ <- runSelfPlay cfg (selfPlayGame zeroLevel 2 Size10x8) f [100000] (const (pure ()))
          before <- BL.readFile f
          forM_ [selfPlayConfig 200 zeroLevelModel 3 Size10x8, selfPlayConfig 300 zeroLevelModel 2 Size10x8, selfPlayConfig 200 sample 2 Size10x8] $ \c -> do
            r <- tryIO (runSelfPlay c (selfPlayGame otherLevel 2 Size10x8) f [100000, 100001] (const (pure ())))
            either (\e -> assertBool (show e) ("another configuration" `isInfixOf` show e)) (const (assertFailure "mixed in")) r
          BL.readFile f >>= (@?= before)
    , testCase "the seed helpers: training 100000 + 10000 i + j, gates 500000 + 1000 i + j" $ do
        trainingSeed 0 0 @?= 100000
        trainingSeed 3 17 @?= 130017
        gateSeed 0 0 @?= 500000
        gateSeed 2 5 @?= 502005
        controlSeeds @?= [3001 .. 3030]
        trainingSeed 39 9999 @?= 499999
        r <- X.try (X.evaluate (trainingSeed 40 0))
        either (\e -> assertBool "names the range" ("gate seeds" `isInfixOf` show (e :: X.ErrorCall))) (\v -> assertFailure ("iteration 40 gave " <> show v)) r
    , testProperty "training and gate seeds never reach the control seeds 3001-3030, nor each other (negative)" $
        QC.forAll ((,,) <$> QC.choose (0, 39) <*> QC.choose (0, 9999) <*> QC.choose (0, 999)) $ \(i, j, k) ->
          let t = trainingSeed i j
              g = gateSeed i k
           in not (isControlSeed t) && not (isControlSeed g) && t < 500000 && g >= 500000 && t >= 100000
    ]
  where
    tryIO :: IO a -> IO (Either IOError a)
    tryIO act = X.try act
