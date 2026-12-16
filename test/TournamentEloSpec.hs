-- | The Elo report of @bot-tune elo@ (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, T2 and T3; issue
-- #103): the fit gives known ratings on a hand-made file, degenerate seeds are
-- dropped and listed, a game cut off counts half, and the committed files of
-- the record give its published table.
module TournamentEloSpec (tests) where

import Data.List (isInfixOf)
import Data.Map.Strict qualified as Map
import PaperSoccer.Ladder (eloEstimates)
import PaperSoccer.Tournament (Row (..), parseRows)
import PaperSoccer.TournamentElo
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "bot-tune elo (E24-S02)"
    [ fitTests
    , degenerateTests
    , recordTests
    , clusterTests
    , pythonTests
    ]

recordDir :: FilePath
recordDir = ".ai/specs/research/2026-11-30-bot-tournament"

-- | A game between @a@ and @b@ on its own seed, long enough to count.
game :: Int -> String -> String -> String -> Row
game s a b w = Row a b s a w 40 [1] [1]

close :: Double -> Double -> Assertion
close want got = assertBool ("expected " <> show want <> ", got " <> show got) (abs (want - got) < 1e-6)

-- | Strengths 4 : 2 : 1 exactly, with half a win added each way per pair:
-- A–B 1 win and 1 cut off (2 : 1), B–C the same, A–C 3 wins and 1 cut off (4 : 1).
handMade :: [Row]
handMade =
  zipWith
    (\s (a, b, w) -> game s a b w)
    [1 ..]
    ( [("A", "B", "A"), ("B", "A", "none")]
        <> [("B", "C", "B"), ("C", "B", "none")]
        <> [("A", "C", "A"), ("C", "A", "A"), ("A", "C", "A"), ("C", "A", "none")]
    )

closeAll :: [Double] -> [Double] -> Assertion
closeAll want got = do
  length got @?= length want
  sequence_ (zipWith close want got)

fitTests :: TestTree
fitTests =
  testGroup
    "the fit"
    [ testCase "a hand-made file with known strengths 4 : 2 : 1 gives their ratings" $ do
        closeAll [400 * logBase 10 4, 400 * logBase 10 2, 0] (fitElo ["A", "B", "C"] "C" handMade)
    , testCase "the anchor is 0 and moves every rating by the same amount" $ do
        closeAll [400 * logBase 10 2, 0, -400 * logBase 10 2] (fitElo ["A", "B", "C"] "B" handMade)
    , testCase "a game cut off counts half to each side: 9 wins and 1 cut off is 10 : 1, +400" $ do
        let rows = [game s "A" "B" "A" | s <- [1 .. 9]] <> [game 10 "B" "A" "none"]
        map round (fitElo ["A", "B"] "B" rows) @?= [400, 0 :: Int]
        score "A" (game 10 "B" "A" "none") @?= 0.5
        score "B" (game 10 "B" "A" "none") @?= 0.5
        score "B" (game 1 "A" "B" "A") @?= 0
    , testCase "a clean sweep stays finite (half a win each way)" $ do
        closeAll [400 * logBase 10 41, 0] (fitElo ["A", "B"] "B" [game s "A" "B" "A" | s <- [1 .. 20]])
    , testCase "the ladder's eloEstimates is unchanged (negative)" $ do
        closeAll [0, 400 * logBase 10 (1.5 / 3.5)] (eloEstimates [[0, 3], [1, 0]])
    , testCase "--boot 0: no intervals" $ do
        report <- either assertFailure pure (eloReport ["x.csv"] (Just "C") 0 handMade)
        assertBool report ("| 1 | `A` | +241 | — | 5/6 (83%) |" `elem` lines report)
    , testCase "no counted game is refused (negative)" $ do
        let short = (game 1 "A" "B" "A") {rowMoves = 1}
        assertBool "only degenerate seeds" (either (const True) (const False) (eloReport [] Nothing 10 [short]))
        assertBool "no rows" (either (const True) (const False) (eloReport [] Nothing 10 []))
    , testCase "an unknown anchor is refused (negative)" $
        assertBool "Left" (either (const True) (const False) (eloReport [] (Just "Z") 10 handMade))
    ]

degenerateTests :: TestTree
degenerateTests =
  testGroup
    "degenerate seeds"
    [ testCase "a seed whose every game ended after one move is dropped and listed" $ do
        let short s a b w = (game s a b w) {rowMoves = 1}
            rows =
              handMade
                <> [short 50 "A" "B" "A", short 50 "B" "A" "B"]
                <> [short 51 "A" "B" "A", game 51 "B" "A" "B"]
            an = analyse rows
        degenerateSeeds rows @?= [50]
        anDegenerate an @?= [50]
        assertBool "seed 51 is counted" (51 `elem` anSeeds an)
        length (anGames an) @?= length handMade + 2
        -- the dropped games do not move the fit
        fitElo ["A", "B", "C"] "C" (anGames an) /= fitElo ["A", "B", "C"] "C" handMade @? "seed 51 counts"
        let an' = analyse (handMade <> [short 50 "A" "B" "A", short 50 "B" "A" "B"])
        fitElo ["A", "B", "C"] "C" (anGames an') @?= fitElo ["A", "B", "C"] "C" handMade
        report <- either assertFailure pure (eloReport ["x.csv"] (Just "C") 20 rows)
        assertBool report ("dropped degenerate seeds: [50] (2 games)" `isInfixOf` report)
    , testCase "no degenerate seed: none" $ do
        report <- either assertFailure pure (eloReport ["x.csv"] Nothing 20 handMade)
        assertBool report ("dropped degenerate seeds: none (0 games); cut off at 300 moves: 3" `isInfixOf` report)
    ]

recordTests :: TestTree
recordTests =
  testGroup
    "the record (2026-11-30)"
    [ testCase "round1.csv + round2.csv give the published table, intervals included" $ do
        rows <- concat <$> mapM (\f -> readFile (recordDir </> f) >>= either assertFailure pure . parseRows) ["round1.csv", "round2.csv"]
        report <- either assertFailure pure (eloReport ["round1.csv", "round2.csv"] Nothing 1000 rows)
        let expect =
              [ "games: 1410 on 47 seeds (1002-1050); dropped degenerate seeds: [1001, 1008, 1015] (90 games); cut off at 300 moves: 0"
              , "| 1 | `search-access:200000` | +243 | +197 … +292 | 322/470 (69%) |"
              , "| 2 | `ab-phase:4` | +181 | +140 … +226 | 276/470 (59%) |"
              , "| 3 | `ab-access:4` | +138 | +98 … +177 | 242/470 (51%) |"
              , "| 4 | `strong` | +107 | +67 … +150 | 218/470 (46%) |"
              , "| 5 | `ab-trap:4` | +102 | +57 … +151 | 214/470 (46%) |"
              , "| 6 | `ab-guard:4` | 0 | — | 138/470 (29%) |"
              , "Model fit: chi^2 = 18.7 on 10 degrees of freedom (about 10 ± 4 expected if the ratings are transitive)."
              , "- `ab-access:4` vs `ab-phase:4`: 29 of 94, model expects 41 (|z| = 2.5)"
              , "| `search-access:200000` | 11468 | 950 | 757 | 2213 | 27737 |"
              , "| `strong` | 111/111 (100%) | 39/44 (89%) | 68/315 (22%) |"
              , "Game length: median 53, range 10-62 complete moves."
              ]
        mapM_ (\l -> assertBool ("missing line: " <> l) (l `elem` lines report)) expect
    , testCase "control.csv with --anchor strong gives the control table" $ do
        rows <- readFile (recordDir </> "control.csv") >>= either assertFailure pure . parseRows
        report <- either assertFailure pure (eloReport ["control.csv"] (Just "strong") 1000 rows)
        mapM_
          (\l -> assertBool ("missing line: " <> l) (l `elem` lines report))
          [ "| 1 | `search-access:200000` | +112 | +36 … +206 | 97/144 (67%) |"
          , "| 5 | `ab-access:4` | -105 | -203 … -4 | 43/144 (30%) |"
          ]
    ]

-- | E50-S01b (#274): the bootstrap over clusters of seeds.
clusterTests :: TestTree
clusterTests =
  testGroup
    "the bootstrap over clusters (E50-S01b)"
    [ testCase "one cluster per seed is the bootstrap over seeds, draw for draw" $ do
        rows <- concat <$> mapM (\f -> readFile (recordDir </> f) >>= either assertFailure pure . parseRows) ["round1.csv", "round2.csv"]
        let an = analyse rows
            anchor = "ab-guard:4"
        bootstrapClustered 200 anchor [[sd] | sd <- anSeeds an] an @?= bootstrapElo 200 anchor an
    , testCase "seeds are grouped by label, in the order of their first seed; a counted seed without a label is refused" $ do
        let an = analyse handMade
            labels = Map.fromList (zip [1 ..] ["x", "y", "x", "z", "y", "x", "z", "z"])
        clustersOf labels an @?= Right [[1, 3, 6], [2, 5], [4, 7, 8]]
        assertBool "seed 8 has no label" (either (const True) (const False) (clustersOf (Map.delete 8 labels) an))
        -- a label for a seed that is not counted is ignored
        clustersOf (Map.insert 99 "w" labels) an @?= Right [[1, 3, 6], [2, 5], [4, 7, 8]]
    , testCase "copies of one game in one cluster weigh as one: the interval widens to the clusters' evidence" $ do
        -- 10 distinct seeds, A wins 7; each seed copied 5 times under its own label
        let base = [game sd "A" "B" (if sd <= 7 then "A" else "B") | sd <- [1 .. 10]]
            copies = [r {rowSeed = rowSeed r * 100 + c} | r <- base, c <- [1 .. 5]]
            an = analyse copies
            labels = Map.fromList [(rowSeed r, show (rowSeed r `div` 100)) | r <- copies]
            width xs = maximum xs - minimum xs
        cs <- either assertFailure pure (clustersOf labels an)
        length cs @?= 10
        let bySeed = bootstrapElo 400 "B" an
            byCluster = bootstrapClustered 400 "B" cs an
        case (bySeed, byCluster) of
          (s : _, c : _) -> assertBool (show (width s, width c)) (width c > 1.5 * width s)
          _ -> assertFailure "no samples"
    , testCase "the report adds the clustered interval and keeps the rest" $ do
        let labels = Map.fromList (zip [1 ..] ["x", "y", "x", "z", "y", "x", "z", "z"])
        plain <- either assertFailure pure (eloReport ["x.csv"] (Just "C") 50 handMade)
        clustered <- either assertFailure pure (eloReportClustered ["x.csv"] (Just "C") 50 (Just labels) handMade)
        assertBool clustered ("## Elo, 95% bootstrap over clusters of seeds (3 clusters, largest 3 seeds, 50 resamples)" `elem` lines clustered)
        assertBool clustered ("| `C` | 0 | — |" `elem` lines clustered)
        filter (`notElem` lines clustered) (lines plain) @?= []
        assertBool "a missing label is refused" (either (const True) (const False) (eloReportClustered [] (Just "C") 50 (Just (Map.delete 8 labels)) handMade))
    ]

pythonTests :: TestTree
pythonTests =
  testGroup
    "CPython compatibility"
    [ testCase "random.Random(1): getrandbits(32) and choice(range(47))" $ do
        take 3 (pyRandom 1) @?= [577090037, 2444712010, 3639700191]
        let draws 0 _ = []
            draws k g = let (i, g') = pyRandBelow 47 g in i : draws (k - 1 :: Int) g'
        draws 5 (pyRandom 1) @?= [8, 36, 4, 16, 7]
    , testCase "sum: Neumaier summation" $
        neumaierSum [1e16, 1, -1e16] @?= 1
    , testCase "format: half to even on the exact value, -0" $ do
        map (fixed 0) [0.5, 1.5, 2.5, -0.3, 242.6] @?= ["0", "2", "2", "-0", "243"]
        map (fixed 1) [2.25, 18.66, 0.05] @?= ["2.2", "18.7", "0.1"]
        map (fixed 0) [0 / 0, 1 / 0, -1 / 0] @?= ["nan", "inf", "-inf"]
    ]
