-- | The move-distance features of issue #206 ("PaperSoccer.MoveFeatures",
-- research note @.ai/specs/research/2026-12-12-move-distance-features/@):
-- 'B.goalMoves' against a reference built from the readable engine, the
-- features, the weights file, the @search-moves@ levels and the move rows of
-- @bot-tune moverows@.
module MoveFeaturesSpec (tests, testsQ) where

import AccessSpec (botPositions, both, randomPositionGen, refGraph)
import BotSpec (bb)
import Control.Monad (forM_)
import Data.List (intercalate)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust, isNothing)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), SearchEval (..), chooseMove, movesEval)
import PaperSoccer.Features (SealState (..), featureVector)
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.Learned (zeroModel)
import PaperSoccer.MoveFeatures
import PaperSoccer.Readable qualified as R
import PaperSoccer.SelfPlay
import System.Directory (getTemporaryDirectory, removeFile)
import System.FilePath ((</>))
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))

tests :: TestTree
tests =
  testGroup
    "move-distance features (#206)"
    [ testProperty "goalMoves agrees with a 0-1 Dijkstra on the readable engine's graph" $
        QC.forAll randomPositionGen $ \(s, ds) -> agrees s ds
    , testCase "goalMoves agrees with the reference along bot games (sealed goals, bottlenecks)" $
        forM_ botPositions $ \(s, ds) -> assertBool (show (s, ds)) (agrees s ds)
    , testProperty "goalMoves: sealed exactly when goalDistance is; at most d - 1; 0 for the attacked goal exactly when goalMaybeReachable" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              me = B.toMove p
           in QC.conjoin
                [ isNothing (B.goalMoves p g) === isNothing (B.goalDistance p g)
                    QC..&&. QC.property (maybe True id ((\m d -> m <= d - 1) <$> B.goalMoves p g <*> B.goalDistance p g))
                | g <- [TopGoal, BottomGoal]
                ]
                QC..&&. (B.ending p == Nothing QC.==> (B.goalMoves p (attacks me) == Just 0) === B.goalMaybeReachable p)
    , testCase "the empty board: d 6, m 4 (the last stop before the goal is a post, a bounce), r 4/6; k5 5; 65 free points" $ do
        let p = B.newGame Size10x8
        forM_ [TopGoal, BottomGoal] $ \g -> do
          B.goalMoves p g @?= Just 4
          B.goalDistance p g @?= Just 6
        moveFeatures p @?= (SealNeither, [5, 5, 4, 4, 4 / 6, 4 / 6])
        -- 7 x 9 inner points and the middle of each goal line
        B.freePoints p @?= 7 * 9 + 2
        moveRow p @?= [5, 5, 4, 4, 6, 6, 65, 65]
    , testProperty "the features: the seal state of Features; k5 capped at 5 and min 3 k5 is today's k; r in [0, 1); 0 for a sealed goal" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              (st, xs) = moveFeatures p
              (st15, f15) = featureVector p
              (kO, kA, mO, mA, rO, rA) = case xs of
                [a, b, c, d, e, f] -> (a, b, c, d, e, f)
                _ -> error "six features"
           in B.ending p == Nothing QC.==>
                st === st15
                  QC..&&. (min 3 (round kO), min 3 (round kA)) === (f15 !! 9, f15 !! 10)
                  QC..&&. QC.property (all (\k -> k >= 0 && k <= 5) [kO, kA])
                  QC..&&. QC.property (all (\r -> r >= 0 && r < 1) [rO, rA])
                  QC..&&. QC.property (all (\m -> m >= 0 && m <= 20) [mO, mA])
                  QC..&&. QC.property (st `notElem` [SealOwn, SealBoth] || (kO, mO, rO) == (0, 0, 0))
                  QC..&&. QC.property (st `notElem` [SealAttacked, SealBoth] || (kA, mA, rA) == (0, 0, 0))
    , testCase "the weights file: the hand weights round-trip; a missing state and a short line are refused" $ do
        let MovesWeights _ ws = handMovesWeights
            render = unlines ["# comment", ""] <> unlines [unwords (n : map show (b : w)) | (n, (b, w)) <- zip ["neither", "own", "attacked", "both"] ws]
        parseMovesWeights SetN render @?= Right handMovesWeights
        assertBool "a missing state" (isLeft (parseMovesWeights SetN (unlines (init (lines render)))))
        assertBool "a short line" (isLeft (parseMovesWeights SetN "neither 0 1 2\n"))
        assertBool "six weights are refused for NQ" (isLeft (parseMovesWeights SetNQ render))
    , testCase "search-moves:N parses to the hand weights and plays a move" $ do
        lv <- maybe (assertFailure "search-moves:300 does not parse") pure (parseLevel "search-moves:300")
        let p = bb Size10x8 [N, E]
        assertBool "a move" (isJust (chooseMove lv 0 p))
        case levelAlgorithm lv of
          Search c -> scEval c @?= MovesEval handMovesWeights
          _ -> assertFailure "not a search level"
        movesScore handMovesWeights (B.newGame Size10x8) @?= 0
    , testProperty "movesEval: the side to move gets movesScore, the other player its negation; a finished game is +-winScore" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              me = B.toMove p
           in case B.ending p of
                Nothing ->
                  movesEval handMovesWeights me p === movesScore handMovesWeights p
                    QC..&&. movesEval handMovesWeights (other me) p === negate (movesScore handMovesWeights p)
                Just e ->
                  movesEval handMovesWeights (winner e) p === negate (movesEval handMovesWeights (other (winner e)) p)
                    QC..&&. QC.property (movesEval handMovesWeights (winner e) p > 100000)
    , testCase "search-moves:N@FILE reads the weights file; a missing or malformed file is refused" $ do
        r <- resolveLevel "search-moves:200@/nonexistent/weights.txt"
        assertBool "a missing file is refused" (isLeft r)
        tmp <- getTemporaryDirectory
        let file = tmp </> "paper-soccer-movefeatures-weights.txt"
            ws = MovesWeights SetN [(0.5, [1, 2, 3, 4, 5, 6]), (1, replicate 6 0), (-1, replicate 6 0.25), (0, replicate 6 0)]
            MovesWeights _ rows = ws
        writeFile file (unlines [unwords (n : map show (b : w)) | (n, (b, w)) <- zip ["neither", "own", "attacked", "both"] rows])
        ok <- resolveLevel ("search-moves:200@" <> file)
        case ok of
          Right lv -> case levelAlgorithm lv of
            Search c -> do
              scEval c @?= MovesEval ws
              scNodes c @?= 200
            _ -> assertFailure "not a search level"
          Left e -> assertFailure e
        writeFile file "neither 0 1\n"
        bad <- resolveLevel ("search-moves:200@" <> file)
        assertBool "a malformed file is refused" (isLeft bad)
        removeFile file
    , testProperty "freePoints agrees with a flood fill on the readable engine's graph" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let (r, b) = both s ds
           in B.freePoints b === refFreePoints r
    , testCase "move rows: the leading columns are the rows of selfplay, then the seven move columns" $
        forM_ [100000 .. 100002] $ \sd -> do
          let (g, txt) = moveGame lvl 2 Size10x8 sd
              ls = lines txt
          g @?= selfPlayGame lvl 2 Size10x8 sd
          length ls @?= length (spRows g)
          forM_ (zip ls (spRows g)) $ \(l, r) -> do
            let cols = splitComma l
            intercalate "," (take 20 cols) @?= renderRow r
            length cols @?= 28
          length (splitComma moveHeader) @?= 28
          last (splitComma moveHeader) @?= "free_field"
    ]
  where
    lvl = learnedLevel "z" 200 zeroModel
    isLeft = either (const True) (const False)

-- | #209: the free points of the whole field, the set NQ (q = m / n and the
-- ball's place) and the @search-moveq@ levels.
testsQ :: TestTree
testsQ =
  testGroup
    "relative distance m / n (#209)"
    [ testCase "the empty 10x8 board: n 65 (7 x 9 inner points and the two goal-line middles); q 4/65; the ball in the middle" $ do
        let p = B.newGame Size10x8
        B.freeFieldPoints p @?= 65
        moveQFeatures p @?= (SealNeither, [5, 5, 4, 4, 4 / 65, 4 / 65, 0, 0])
        forM_ allSizes $ \s -> B.freeFieldPoints (B.newGame s) @?= refFreeField (either (error . show) id (R.replay s []))
    , testProperty "freeFieldPoints agrees with the count on the readable engine" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let (r, b) = both s ds
           in B.freeFieldPoints b === refFreeField r
    , testCase "freeFieldPoints agrees with the reference along bot games" $
        forM_ botPositions $ \(s, ds) ->
          let (r, b) = both s ds
           in assertEqual (show (s, length ds)) (refFreeField r) (B.freeFieldPoints b)
    , testProperty "a pass occupies its start if it was free (the kick-off) and its end if it was free (the move ends): n falls by that much" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
           in QC.conjoin
                [ B.freeFieldPoints p' === B.freeFieldPoints p - fromEnum (free (B.ball p)) - fromEnum (onField s to && free to)
                | d <- B.legalPasses p
                , Right p' <- [B.pass d p]
                , let to = B.ball p'
                      free pt = not (B.isOccupied p pt)
                ]
    , testCase "along self-play games n + ply is one constant per game, 60 to 63 (the four opening passes occupy 1 to 4 points, the kick-off point too, then one per complete move)" $
        forM_ [100000 .. 100009] $ \sd -> do
          let (g, ps) = selfPlayTrace lvl 2 Size10x8 sd
              cs = [B.freeFieldPoints p + rowPly r | (r, p) <- zip (spRows g) ps]
          case cs of
            [] -> assertFailure "no rows"
            c : _ -> assertBool (show cs) (all (== c) cs && c >= 60 && c <= 63)
    , testProperty "NQ: k5 and m as N; q = m / n from the row (uncapped m), 0 when sealed; the ball's place is features 1-2 of the 15" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              (st, xs) = moveQFeatures p
              (stN, n6) = moveFeatures p
              (_, f15) = featureVector p
              row = moveRow p
              n = row !! 7
              q m = if n > 0 then fromIntegral m / fromIntegral n else 0
           in B.ending p == Nothing QC.==>
                st === stN
                  QC..&&. take 4 xs === take 4 n6
                  QC..&&. take 2 (drop 4 xs) === [q (row !! 2), q (row !! 3)]
                  QC..&&. drop 6 xs === map fromIntegral (take 2 f15)
                  QC..&&. QC.property (all (\v -> v >= 0 && v <= 1) (take 2 (drop 4 xs)))
                  QC..&&. QC.property (st `notElem` [SealOwn, SealBoth] || xs !! 4 == 0)
                  QC..&&. QC.property (st `notElem` [SealAttacked, SealBoth] || xs !! 5 == 0)
    , testCase "search-moveq:N parses to the hand weights on NQ and plays a move; search-moveq:N@FILE reads eight weights" $ do
        lv <- maybe (assertFailure "search-moveq:300 does not parse") pure (parseLevel "search-moveq:300")
        assertBool "a move" (isJust (chooseMove lv 0 (bb Size10x8 [N, E])))
        case levelAlgorithm lv of
          Search c -> scEval c @?= MovesEval handMoveQWeights
          _ -> assertFailure "not a search level"
        movesScore handMoveQWeights (B.newGame Size10x8) @?= 0
        tmp <- getTemporaryDirectory
        let file = tmp </> "paper-soccer-moveq-weights.txt"
            rows = [(0.5, [1 .. 8]), (1, replicate 8 0), (-1, replicate 8 0.25), (0, replicate 8 0)]
        writeFile file (unlines [unwords (n : map show (b : w)) | (n, (b, w)) <- zip ["neither", "own", "attacked", "both"] rows])
        ok <- resolveLevel ("search-moveq:200@" <> file)
        case ok of
          Right l -> case levelAlgorithm l of
            Search c -> scEval c @?= MovesEval (MovesWeights SetNQ rows)
            _ -> assertFailure "not a search level"
          Left e -> assertFailure e
        sixer <- resolveLevel ("search-moves:200@" <> file)
        assertBool "eight weights are refused for N" (isLeft sixer)
        removeFile file
    , testProperty "movesEval on NQ: the side to move gets movesScore, the other player its negation" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              me = B.toMove p
           in B.ending p == Nothing QC.==>
                movesEval handMoveQWeights me p === movesScore handMoveQWeights p
                  QC..&&. movesEval handMoveQWeights (other me) p === negate (movesScore handMoveQWeights p)
    ]
  where
    lvl = learnedLevel "z" 200 zeroModel
    isLeft = either (const True) (const False)

-- | The reference of 'B.freeFieldPoints': the field points the readable
-- engine counts as not occupied (no segment touches them, not a side point).
refFreeField :: R.Position -> Int
refFreeField pos = length [() | x <- [0 .. sizeWidth s], y <- [0 .. sizeLength s], onField s (x, y), not (R.isOccupied pos (x, y))]
  where
    s = R.size pos

agrees :: Size -> [Direction] -> Bool
agrees s ds =
  let (r, b) = both s ds
   in and [B.goalMoves b g == refMoves r g | g <- [TopGoal, BottomGoal]]

-- | The reference: Dijkstra with costs 0 and 1 over the readable engine's
-- goal-access graph. Entering a goal point ends the search; entering an
-- occupied field point costs 0 (a bounce), a free one 1 (the move ends).
refMoves :: R.Position -> Goal -> Maybe Int
refMoves pos g
  | R.ending pos /= Nothing = Nothing
  | otherwise = go (Set.singleton (0, R.ball pos)) (Map.singleton (R.ball pos) 0)
  where
    gr = refGraph pos
    s = R.size pos
    go queue best = case Set.minView queue of
      Nothing -> Nothing
      Just ((c, v), rest)
        | goalOf s v == Just g -> Just c
        | goalOf s v /= Nothing -> go rest best
        | otherwise ->
            let relax (q, bm) w =
                  let c' = c + (if goalOf s w /= Nothing || R.isOccupied pos w then 0 else 1)
                   in if maybe True (c' <) (Map.lookup w bm) then (Set.insert (c', w) q, Map.insert w c' bm) else (q, bm)
                (q', b') = foldl relax (rest, best) (Map.findWithDefault [] v gr)
             in go q' b'

-- | The reference of 'B.freePoints': the field points reachable from the
-- ball over the goal-access graph (goal points neither counted nor passed
-- through), counted when no segment touches them (and not a side point).
refFreePoints :: R.Position -> Int
refFreePoints pos
  | R.ending pos /= Nothing = 0
  | otherwise = length [v | v <- Set.toList (go (Set.singleton (R.ball pos)) [R.ball pos]), goalOf s v == Nothing, not (R.isOccupied pos v)]
  where
    gr = refGraph pos
    s = R.size pos
    go seen [] = seen
    go seen (v : rest)
      | goalOf s v /= Nothing = go seen rest
      | otherwise =
          let new = [w | w <- Map.findWithDefault [] v gr, not (Set.member w seen)]
           in go (foldr Set.insert seen new) (new <> rest)

splitComma :: String -> [String]
splitComma str = case break (== ',') str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitComma t
