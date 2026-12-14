-- | @bot-tune from-positions@ (measurement 2b of
-- @.ai/specs/research/2026-12-14-where-it08-loses/@): a lost game replays
-- exactly from its row, the jittered node budget is deterministic and stays
-- within its bounds, jitter 0 plays the replay's own continuation, and a
-- resumed run plays only the points not yet in its file.
module FromPositionsSpec (tests) where

import Control.Exception (bracket, try)
import Data.IORef (atomicModifyIORef', newIORef, readIORef)
import Data.List (isInfixOf, nub)
import Data.Set qualified as Set
import GHC.Clock (getMonotonicTimeNSec)
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..))
import PaperSoccer.FromPositions
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.SelfPlay (Replayed (..), checkReplay, replayTournament)
import PaperSoccer.Tournament (Row (..), gameRow, parseRows, playTimedR)
import System.Directory (createDirectoryIfMissing, doesFileExist, getTemporaryDirectory, removeDirectoryRecursive)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (==>))
import Test.Tasty.QuickCheck qualified as QC

tests :: TestTree
tests =
  testGroup
    "bot-tune from-positions (measurement 2b)"
    [ replayTests
    , jitterTests
    , continuationTests
    , selectionTests
    , resumeTests
    ]

level :: String -> IO Level
level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)

-- | Two small search levels, so the games are quick.
smallPair :: IO (Level, Level)
smallPair = (,) <$> level "search:300" <*> level "search:600"

-- | Recorded rows of the small pair, as @bot-tune tournament@ writes them,
-- for games that run at least @minMoves@ moves.
recorded :: Int -> Int -> IO [Row]
recorded minMoves n = do
  (a, b) <- smallPair
  let go acc sd
        | length acc == n = pure (reverse acc)
        | sd > 12 = assertFailure' ("not enough games of " <> show minMoves <> " moves")
        | otherwise = do
            r <- gameRow ("search:300", "search:600", sd) <$> playTimedR 0 a b Size10x8 sd
            go (if rowMoves r >= minMoves && rowWinner r /= "none" then r : acc else acc) (sd + 1)
  go [] (1 :: Int)

replayOf :: Level -> Level -> Row -> Replayed
replayOf a b r = replayTournament 0 a b Size10x8 (rowSeed r)

replayTests :: TestTree
replayTests =
  testGroup
    "the replay"
    [ testCase "a recorded game replays to its winner and length" $ do
        (a, b) <- smallPair
        rows <- recorded 3 3
        mapM_ (\r -> checkReplay r (replayOf a b r) @?= Right ()) rows
    , testCase "a committed tournament game replays exactly (check.csv, ab-phase:4 against ab-trap:4, seed 1002)" $ do
        rows <- either assertFailure' pure . parseRows =<< readFile ".ai/specs/research/2026-11-30-bot-tournament/check.csv"
        r <- case [r | r <- rows, (rowA r, rowB r, rowSeed r) == ("ab-phase:4", "ab-trap:4", 1002)] of
          [r] -> pure r
          rs -> assertFailure' ("expected one row, got " <> show (length rs))
        a <- level (rowA r)
        b <- level (rowB r)
        checkReplay r (replayTournament 0 a b Size10x8 1002) @?= Right ()
    , testCase "a row whose winner differs from its replay is refused (negative)" $ do
        (a, b) <- smallPair
        r : _ <- recorded 3 1
        let flipped = r {rowWinner = if rowWinner r == rowA r then rowB r else rowA r}
        assertBool "a changed winner passes" (either (const True) (const False) (checkReplay flipped (replayOf a b r)))
    ]

jitterTests :: TestTree
jitterTests =
  testGroup
    "the jittered budget"
    [ testProperty "deterministic for the same seed, and within +-jitter of the nominal budget" $
        \(QC.NonNegative s) (QC.Positive nominal) (QC.Small (jPct :: Int)) ->
          let j = fromIntegral (abs jPct `mod` 50) / 100 :: Double
              x = jitterNodes j (fromIntegral (s :: Int)) nominal
              lo = floor (fromIntegral nominal * (1 - j)) :: Int
              hi = ceiling (fromIntegral nominal * (1 + j)) :: Int
           in nominal < 100000000 ==>
                x == jitterNodes j (fromIntegral s) nominal && x >= max 1 lo && x <= hi
    , testCase "0.15 around 250 000: spreads over most of the range, and jitter 0 is the nominal budget" $ do
        let xs = [jitterNodes 0.15 (jitterSeed 7201 k i n) 250000 | k <- [0, 10], i <- [0 .. 15], n <- [k .. k + 30]]
        assertBool "below 215 000" (minimum xs < 215000)
        assertBool "above 285 000" (maximum xs > 285000)
        assertBool "within 212 500 .. 287 500" (all (\x -> x >= 212500 && x <= 287500) xs)
        assertBool "differs from move to move" (length (nub xs) > length xs `div` 2)
        [jitterNodes 0 (jitterSeed 7201 0 i n) 250000 | i <- [0 .. 3], n <- [0 .. 3]] @?= replicate 16 250000
    , testCase "each seed component changes the seed" $
        length (nub [jitterSeed s k i n | s <- [7201, 7202], k <- [0, 10], i <- [0, 1], n <- [10, 11]]) @?= 16
    , testCase "only a search level is jittered; another level stays as it is (negative)" $ do
        s <- level "search:1000"
        ab <- level "ab:2"
        canJitter s @?= True
        canJitter ab @?= False
        jitterLevel 0.15 42 ab @?= ab
        case levelAlgorithm (jitterLevel 0.15 42 s) of
          Search c -> scNodes c @?= jitterNodes 0.15 42 1000
          _ -> assertFailure "not a search level any more"
    ]

continuationTests :: TestTree
continuationTests =
  testGroup
    "games from a position"
    [ testCase "jitter 0 plays the replay's own continuation, from every k and for every game index" $ do
        (a, b) <- smallPair
        rows <- recorded 3 2
        mapM_
          ( \r -> do
              let rp = replayOf a b r
              mapM_
                ( \k -> case positionAfter rp k of
                    Nothing -> assertFailure ("no position after " <> show k)
                    Just p ->
                      mapM_ (\i -> playOnJittered 0 a b (rowSeed r) k i p @?= (rpWinner rp, rpMoves rp - k)) [0, 5]
                )
                (nub [0, 1, rpMoves rp `div` 2, rpMoves rp - 1])
              positionAfter rp (rpMoves rp) @?= Nothing
          )
          rows
    , testCase "jittered games are deterministic per (seed, k, game) and end within the cut-off" $ do
        (a, b) <- smallPair
        r : _ <- recorded 3 1
        let rp = replayOf a b r
        p <- maybe (assertFailure' "no position") pure (positionAfter rp 1)
        let gs = [playOnJittered 0.15 a b (rowSeed r) 1 i p | i <- [0 .. 5]]
        gs @?= [playOnJittered 0.15 a b (rowSeed r) 1 i p | i <- [0 .. 5]]
        assertBool "moves played within 1 .. 300" (all (\(_, m) -> m >= 1 && m <= 300) gs)
    , testCase "the result is for the level asked about, in either column" $ do
        let r = Row "X" "Y" 1 "X" "Y" 10 [] []
        map (resultFor "X" r) [Just True, Just False, Nothing] @?= [1, 0, 0.5]
        map (resultFor "Y" r) [Just True, Just False, Nothing] @?= [0, 1, 0.5]
    ]

selectionTests :: TestTree
selectionTests =
  testCase "lostGames: ID's losses in either seat, by seed, without cut-off games or degenerate seeds" $ do
    let row a b sd w m = Row a b sd a w m [] []
        rows =
          [ row "X" "Y" 3 "Y" 20
          , row "Y" "X" 3 "Y" 25
          , row "Y" "X" 1 "Y" 30
          , row "X" "Y" 1 "X" 12
          , row "X" "Y" 2 "Y" 1 -- seed 2 is degenerate: both games ended after one move
          , row "Y" "X" 2 "X" 1
          , row "X" "Y" 4 "none" 301
          , row "X" "Z" 5 "Z" 40
          , row "Y" "Z" 6 "Z" 40
          ]
    [(rowA r, rowB r, rowSeed r) | r <- lostGames "X" rows] @?= [("Y", "X", 1), ("X", "Y", 3), ("Y", "X", 3), ("X", "Z", 5)]

resumeTests :: TestTree
resumeTests =
  testGroup
    "resume"
    [ testCase "a resumed run plays only the points not yet in the file" $
        withTempDir $ \dir -> do
          (a, b) <- smallPair
          rows <- recorded 3 2
          let out = dir </> "fp.csv"
              ks = [0, 1, 2, 400]
              quiet _ = pure ()
          calls <- newIORef (0 :: Int)
          let replay r = pure (replayOf a b r)
              play r k i p = do
                atomicModifyIORef' calls (\n -> (n + 1, ()))
                pure (playOnJittered 0.15 a b (rowSeed r) k i p)
          -- k = 400 is past every game's end: no point there
          n1 <- runFromPositions "search:300" ks 3 replay play out rows quiet
          n1 @?= 6
          readIORef calls >>= (@?= 18)
          txt <- readFile out
          let ls = lines txt
          length ls @?= 1 + 18
          take 1 ls @?= [fromPositionsHeader]
          -- keep the header and the first point, as if the run had been interrupted
          length txt `seq` writeFile out (unlines (take 4 ls))
          n2 <- runFromPositions "search:300" ks 3 replay play out rows quiet
          n2 @?= 5
          readIORef calls >>= (@?= 33)
          txt2 <- readFile out
          length (lines txt2) @?= 1 + 18
          -- the same games: the rows are those of the first run, maybe in another order
          length txt2 `seq` (filter (`notElem` lines txt2) ls @?= [])
          -- a run with everything done plays nothing
          n3 <- runFromPositions "search:300" ks 3 replay play out rows quiet
          n3 @?= 0
          readIORef calls >>= (@?= 33)
    , testCase "a point with a game missing, another game count or a bad header is refused (negative)" $ do
        let good = unlines [fromPositionsHeader, "A,B,7,0,0,1,30", "A,B,7,0,1,0,28"]
        doneBlocks 2 good @?= Right (Set.fromList [("A", "B", 7, 0)])
        assertBool "a point with one game of two" (isLeft (doneBlocks 2 (unlines [fromPositionsHeader, "A,B,7,0,0,1,30"])))
        assertBool "another game count" (isLeft (doneBlocks 3 good))
        assertBool "a game twice" (isLeft (doneBlocks 2 (unlines [fromPositionsHeader, "A,B,7,0,0,1,30", "A,B,7,0,0,1,30"])))
        assertBool "another header" (isLeft (doneBlocks 2 (unlines ["a,b,seed,k", "A,B,7,0,0,1,30", "A,B,7,0,1,0,28"])))
        assertBool "a last line cut short" (isLeft (doneBlocks 2 (fromPositionsHeader <> "\nA,B,7,0,0,1,30\nA,B,7,0,1")))
        assertBool "a malformed row" (isLeft (doneBlocks 2 (unlines [fromPositionsHeader, "A,B,7,0,x,1,30"])))
    , testCase "a replay that differs from its row stops the run before anything is written (negative)" $
        withTempDir $ \dir -> do
          (a, b) <- smallPair
          r : _ <- recorded 3 1
          let out = dir </> "fp.csv"
              wrong = r {rowMoves = rowMoves r + 1}
          res <- try (runFromPositions "search:300" [0] 2 (pure . replayOf a b) (\_ _ _ _ -> pure (Nothing, 0)) out [wrong] (const (pure ())))
          case res of
            Left e -> assertBool (show e) ("replayed" `isInfixOf` show (e :: IOError))
            Right _ -> assertFailure "the run went on"
          doesFileExist out >>= (@?= False)
    ]
  where
    isLeft = either (const True) (const False)

assertFailure' :: String -> IO a
assertFailure' = assertFailure

withTempDir :: (FilePath -> IO a) -> IO a
withTempDir act = do
  tmp <- getTemporaryDirectory
  t <- getMonotonicTimeNSec
  let dir = tmp </> ("paper-soccer-from-positions-" <> show t)
  bracket (createDirectoryIfMissing True dir >> pure dir) removeDirectoryRecursive act
