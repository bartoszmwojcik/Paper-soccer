-- | The tournament of @bot-tune tournament@ (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, T1 and T3; issue
-- #102): the plan pairs every opening with both colours, a resumed run plays
-- only the missing games, and the rows follow the record's CSV schema
-- (@.ai/specs/research/2026-11-30-bot-tournament/@).
module TournamentSpec (tests) where

import Control.Exception (bracket, try)
import Control.Monad (forM_)
import Data.IORef (atomicModifyIORef', newIORef, readIORef)
import Data.List (nub, sort)
import GHC.Clock (getMonotonicTimeNSec)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), SearchEval (..))
import PaperSoccer.Ladder (GameRecord (..), parseLevel, playGameRecord)
import PaperSoccer.Tournament
import System.Directory (createDirectoryIfMissing, getTemporaryDirectory, removeDirectoryRecursive)
import System.FilePath ((</>))
import System.Timeout (timeout)
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "bot-tune tournament (E24-S01)"
    [ planTests
    , gameTests
    , csvTests
    , resumeTests
    ]

recordDir :: FilePath
recordDir = ".ai/specs/research/2026-11-30-bot-tournament"

level :: String -> IO Level
level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)

planTests :: TestTree
planTests =
  testGroup
    "the plan"
    [ testCase "three levels and two seeds: every pair, both argument orders, 12 games" $ do
        let plan = tournamentPlan Nothing ["A", "B", "C"] [1, 2]
        length plan @?= 12
        length (nub plan) @?= 12
        sort plan
          @?= sort [(x, y, s) | s <- [1, 2], (x, y) <- [("A", "B"), ("B", "A"), ("A", "C"), ("C", "A"), ("B", "C"), ("C", "B")]]
    , testCase "each opening is played with colours swapped" $
        let plan = tournamentPlan Nothing ["A", "B", "C"] [7, 8]
         in mapM_ (\(x, y, s) -> assertBool (show (x, y, s)) ((y, x, s) `elem` plan)) plan
    , testCase "--with A plays only the pairs containing A" $ do
        let plan = tournamentPlan (Just "A") ["A", "B", "C"] [1, 2]
        length plan @?= 8
        assertBool "every game has A" (all (\(x, y, _) -> "A" `elem` [x, y]) plan)
    , testCase "a level listed twice is played once per pair; no level plays itself (negative)" $ do
        let plan = tournamentPlan Nothing ["A", "B", "A"] [1]
        sort plan @?= [("A", "B", 1), ("B", "A", 1)]
    ]

gameTests :: TestTree
gameTests =
  testGroup
    "one timed game"
    [ testCase "seeded exactly as Ladder.playGameRecord (winner and length)" $ do
        a <- level "ab:1"
        b <- level "ab:2"
        mapM_
          ( \(x, y, s) -> do
              g <- playTimed x y Size10x8 s
              let r = playGameRecord x y Size10x8 s
              (tgWinner g, tgMoves g) @?= (grWinner r, grMoves r)
          )
          [(x, y, s) | s <- [1 .. 4], (x, y) <- [(a, b), (b, a)]]
    , testCase "on the clock (--timed): count levels play the same game, a search level stops at its time limit" $ do
        a <- level "ab:1"
        b <- level "ab:2"
        onClock <- playClocked a b Size10x8 3
        byCounts <- playTimed a b Size10x8 3
        (tgWinner onClock, tgMoves onClock) @?= (tgWinner byCounts, tgMoves byCounts)
        -- a node budget nobody waits for: only the time limit ends its moves
        let endless = Level "endless" 0 (Search SearchConfig {scTimeMs = 5, scNodes = maxBound `div` 100, scSolver = False, scEval = OldEval, scReductions = True, scLeafOrder = False})
        g <- timeout 60000000 (playClocked endless a Size10x8 3)
        assertBool "the search level did not stop at its time limit" (maybe False ((> 0) . tgMoves) g)
    , testCase "--random R: R seeded complete moves after the opening; 0 is the old opening (E34 J1)" $ do
        let starts r = [randomOpening r Size10x8 sd | sd <- [600001 .. 600150]]
            distinct = length . nub
        assertBool "the same seeds give the same openings" (starts 2 == starts 2)
        assertBool "fewer than 70 different openings without random moves" (distinct (starts 0) < 70)
        assertBool "at least 140 of 150 different openings with 2 random moves" (distinct (starts 2) >= 140)
        a <- level "ab:1"
        b <- level "ab:2"
        g1 <- playTimedR 2 a b Size10x8 600003
        g2 <- playTimedR 2 a b Size10x8 600003
        (tgWinner g1, tgMoves g1) @?= (tgWinner g2, tgMoves g2)
        g0 <- playTimedR 0 a b Size10x8 3
        let r0 = playGameRecord a b Size10x8 3
        (tgWinner g0, tgMoves g0) @?= (grWinner r0, grMoves r0)
    , testCase "playFinalR: the game of playTimedR, and the position it ended in (E47, bot-tune endings)" $ do
        a <- level "ab:1"
        b <- level "ab-retreat:2"
        forM_ [(0 :: Int, 3001 :: Int), (0, 3002), (2, 600003)] $ \(r, sd) -> do
          g <- playTimedR r a b Size10x8 sd
          (f, final) <- playFinalR r a b Size10x8 sd
          (tgWinner f, tgMoves f) @?= (tgWinner g, tgMoves g)
          case (B.ending final, tgWinner f) of
            (Just e, Just aWon) -> (winner e == (if even sd then First else Second)) @?= aWon
            (e, w) -> assertBool ("a decided game ends in an ending: " <> show (e, w)) (e == Nothing && w == Nothing)
    , testCase "one time per move, the two sides alternate" $ do
        a <- level "ab:1"
        b <- level "ab:2"
        g <- playTimed a b Size10x8 5
        assertBool "a time per complete move (and at most one call that found none)" $
          length (tgTimesA g) + length (tgTimesB g) `elem` [tgMoves g, tgMoves g + 1]
        assertBool "the sides alternate" (abs (length (tgTimesA g) - length (tgTimesB g)) <= 1)
    , testCase "the first column: a on an even seed, b on an odd one, so both colours per opening" $ do
        let g = TimedGame (Just True) 2 [0.0004, 0.0016] [0.25]
        rowFirst (gameRow ("A", "B", 4) g) @?= "A"
        rowFirst (gameRow ("B", "A", 4) g) @?= "B"
        rowFirst (gameRow ("A", "B", 5) g) @?= "B"
        rowWinner (gameRow ("A", "B", 5) g) @?= "A"
        rowWinner (gameRow ("A", "B", 5) g {tgWinner = Just False}) @?= "B"
        rowWinner (gameRow ("A", "B", 5) g {tgWinner = Nothing}) @?= "none"
        renderRow (gameRow ("A", "B", 4) g) @?= "A,B,4,A,A,2,2,2,2,250,1,250,0 2,250"
    , testCase "replays committed check.csv games: every column but the times matches" $ do
        rows <- either assertFailure' pure . parseRows =<< readFile (recordDir </> "check.csv")
        -- the two shortest games of the file keep the test quick
        let pick = [r | r <- rows, (rowA r, rowB r, rowSeed r) `elem` [("ab-phase:4", "strong", 1004), ("ab-phase:4", "ab-trap:4", 1002)]]
        length pick @?= 2
        mapM_
          ( \r -> do
              x <- level (rowA r)
              y <- level (rowB r)
              g <- playTimed x y Size10x8 (rowSeed r)
              noTimes (gameRow (rowA r, rowB r, rowSeed r) g) @?= noTimes r
          )
          pick
    ]
  where
    noTimes r = r {rowTimesA = map (const 0) (rowTimesA r), rowTimesB = map (const 0) (rowTimesB r)}

csvTests :: TestTree
csvTests =
  testGroup
    "the CSV schema"
    [ testCase "the header of the record" $ do
        txt <- readFile (recordDir </> "round1.csv")
        takeWhile (/= '\n') txt @?= csvHeader
    , testCase "every committed file parses and re-renders unchanged" $
        mapM_
          ( \f -> do
              txt <- readFile (recordDir </> f)
              rows <- either assertFailure' pure (parseRows txt)
              unlines (csvHeader : map renderRow rows) @?= txt
          )
          ["round1.csv", "round2.csv", "control.csv", "gate.csv", "check.csv"]
    , testCase "a malformed row is refused (negative)" $ do
        assertBool "too few columns" (isLeft (parseRows (csvHeader <> "\nA,B,1\n")))
        assertBool "bad seed" (isLeft (parseRows (csvHeader <> "\nA,B,x,A,A,1,0,0,0,0,0,0,,\n")))
    ]
  where
    isLeft = either (const True) (const False)

resumeTests :: TestTree
resumeTests =
  testGroup
    "resume"
    [ testCase "a resumed run plays only the missing games, and a later round extends the file" $
        withTempDir $ \dir -> do
          let out = dir </> "t.csv"
              plan = tournamentPlan Nothing ["A", "B", "C"] [1, 2]
          calls <- newIORef (0 :: Int)
          let player _ = atomicModifyIORef' calls (\n -> (n + 1, ())) >> pure (TimedGame (Just True) 3 [0.001, 0.002] [0.003])
              quiet _ = pure ()
          first12 <- runTournament player out plan quiet
          length first12 @?= 12
          -- keep the header and five rows, as if the run had been interrupted
          txt <- readFile out
          length txt `seq` writeFile out (unlines (take 6 (lines txt)))
          written <- runTournament player out plan quiet
          length written @?= 7
          readIORef calls >>= (@?= 19)
          -- a run with everything done plays nothing
          again <- runTournament player out plan quiet
          again @?= []
          readIORef calls >>= (@?= 19)
          -- a later round with a new level extends the file
          more <- runTournament player out (tournamentPlan (Just "D") ["D", "A", "B", "C"] [1, 2]) quiet
          length more @?= 12
          rows <- either assertFailure' pure . parseRows =<< readFile out
          length rows @?= 24
          let keys = [(rowA r, rowB r, rowSeed r) | r <- rows]
          length (nub keys) @?= 24
    , testCase "a game already in the file is never written twice (negative)" $
        withTempDir $ \dir -> do
          let out = dir </> "t.csv"
              plan = tournamentPlan Nothing ["A", "B"] [1]
              player _ = pure (TimedGame Nothing 301 [] [])
          _ <- runTournament player out plan (const (pure ()))
          _ <- runTournament player out (plan <> plan) (const (pure ()))
          rows <- either assertFailure' pure . parseRows =<< readFile out
          map rowWinner rows @?= ["none", "none"]
    , testCase "a file cut short or with another header is refused (negative)" $
        withTempDir $ \dir -> do
          let out = dir </> "t.csv"
              plan = tournamentPlan Nothing ["A", "B"] [1]
              player _ = pure (TimedGame (Just True) 1 [0] [])
          writeFile out (csvHeader <> "\nA,B,1,B,A,1,0,1")
          r1 <- tryIO (runTournament player out plan (const (pure ())))
          assertBool "cut short" (either (const True) (const False) r1)
          writeFile out "x,y\n"
          r2 <- tryIO (runTournament player out plan (const (pure ())))
          assertBool "other header" (either (const True) (const False) r2)
    , testCase "real games: the rows are those of playTimed" $
        withTempDir $ \dir -> do
          a <- level "ab:1"
          b <- level "ab:2"
          let out = dir </> "t.csv"
              lv i = if i == "ab:1" then a else b
          rows <- runTournament (\(x, y, s) -> playTimed (lv x) (lv y) Size10x8 s) out (tournamentPlan Nothing ["ab:1", "ab:2"] [1, 2]) (const (pure ()))
          mapM_
            ( \r -> do
                let g = playGameRecord (lv (rowA r)) (lv (rowB r)) Size10x8 (rowSeed r)
                rowMoves r @?= grMoves g
                rowWinner r @?= maybe "none" (\w -> if w then rowA r else rowB r) (grWinner g)
            )
            rows
    ]

assertFailure' :: String -> IO a
assertFailure' = assertFailure

tryIO :: IO a -> IO (Either IOError a)
tryIO = try

withTempDir :: (FilePath -> IO a) -> IO a
withTempDir act = do
  tmp <- getTemporaryDirectory
  t <- getMonotonicTimeNSec
  let dir = tmp </> ("paper-soccer-tournament-" <> show t)
  bracket (createDirectoryIfMissing True dir >> pure dir) removeDirectoryRecursive act
