-- | @bot-tune corpus@ and @bot-tune bench@ (E48-S01, #253): a corpus
-- position replays from its passes to the game's own position, the draw is
-- fixed by its seed and keeps to searched positions, the bench plays the
-- move of 'chooseMove', and the checksum catches any changed result.
module BenchSpec (tests) where

import Data.Either (isLeft)
import Data.List (sort)
import Data.Set qualified as Set
import PaperSoccer.Bench
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Level (..), chooseMove)
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.Search qualified as S
import PaperSoccer.SelfPlay (Replayed (..), replayTournament)
import PaperSoccer.Tournament (Row (..))
import PaperSoccer.Tournament qualified as T
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "bot-tune corpus and bench (E48-S01)"
    [ passTests
    , corpusFileTests
    , drawTests
    , benchTests
    , checksumTests
    , committedTests
    ]

level :: String -> IO Level
level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)

-- | A small game: @search:300@ against @search:600@ on a seed, replayed.
smallGame :: Int -> IO (Row, Replayed)
smallGame sd = do
  a <- level "search:300"
  b <- level "search:600"
  let rp = replayTournament 0 a b Size10x8 sd
      won = maybe "none" (\aw -> if aw then "search:300" else "search:600") (rpWinner rp)
      first = if even sd then "search:300" else "search:600"
  pure (Row "search:300" "search:600" sd first won (rpMoves rp) [] [], rp)

-- | The drawn games' positions, as @bot-tune corpus@ builds them.
smallGames :: Int -> [Int] -> IO [(Int, Row, [(Int, B.Position, [Direction])])]
smallGames kmax sds = mapM one (zip [0 ..] sds)
  where
    one (i, sd) = do
      (r, rp) <- smallGame sd
      xs <- either assertFailure' pure (gamePasses Size10x8 sd kmax rp)
      pure (i, r, xs)

assertFailure' :: String -> IO a
assertFailure' m = assertFailure m >> error m

sameAs :: B.Position -> B.Position -> Bool
sameAs p q = p == q && B.hash p == B.hash q

passTests :: TestTree
passTests =
  testGroup
    "positions as passes"
    [ testCase "the opening's passes reach the tournament's opening position" $
        mapM_
          ( \sd -> case openingPasses Size10x8 sd of
              Nothing -> assertFailure ("seed " <> show sd <> ": no opening found")
              Just ps -> do
                length ps @?= 4
                case B.replay Size10x8 ps of
                  Right p -> assertBool ("seed " <> show sd) (p `sameAs` T.randomOpening 0 Size10x8 sd)
                  Left e -> assertFailure (show e)
          )
          [1 .. 30]
    , testCase "every position of a replayed game, up to kmax, replays from its passes" $ do
        games <- smallGames 300 [1, 2, 3]
        mapM_
          ( \(_, r, xs) -> do
              (_, rp) <- smallGame (rowSeed r)
              map (\(k, _, _) -> k) xs @?= map fst (rpPositions rp)
              mapM_
                ( \(k, p, ps) -> case B.replay Size10x8 ps of
                    Right q -> assertBool ("seed " <> show (rowSeed r) <> " k " <> show k) (q `sameAs` p)
                    Left e -> assertFailure (show e)
                )
                xs
          )
          games
    , testCase "kmax stops the positions" $ do
        games <- smallGames 5 [1, 2]
        mapM_ (\(_, _, xs) -> assertBool "k <= 5" (all (\(k, _, _) -> k <= 5) xs && length xs == 6)) games
    ]

corpusFileTests :: TestTree
corpusFileTests =
  testGroup
    "the corpus file"
    [ testCase "a drawn corpus reads back to the same entries and positions" $ do
        games <- smallGames 55 [1, 2, 3, 4]
        let pool = poolOf games
            corpus = drawCorpus 7 12 pool
            txt = renderCorpus ["a test corpus"] corpus
        case parseCorpus txt of
          Left e -> assertFailure e
          Right es -> do
            map fst es @?= corpus
            mapM_
              (\(e, p) -> assertBool (ceId e) (any (\pe -> pePosition pe `sameAs` p && peK pe == ceK e && rowSeed (peRow pe) == ceSeed e) pool))
              es
    , testCase "a wrong hash, an illegal pass, a repeated id or a missing header is refused" $ do
        games <- smallGames 55 [1, 2]
        (e0, e1) <- case drawCorpus 7 3 (poolOf games) of
          x : y : _ -> pure (x, y)
          _ -> assertFailure' "a corpus of 3"
        let withE es = parseCorpus (renderCorpus [] es)
        assertBool "wrong hash" (isLeft (withE [e0 {ceHash = ceHash e0 + 1}]))
        assertBool "illegal pass" (isLeft (withE [e0 {cePasses = cePasses e0 <> replicate 20 N}]))
        assertBool "repeated id" (isLeft (withE [e0, e1 {ceId = ceId e0}]))
        assertBool "no header" (isLeft (parseCorpus "p001,1,a,b,0,a,10x8,0,N\n"))
    ]

drawTests :: TestTree
drawTests =
  testGroup
    "the draw"
    [ testCase "the games: decided, without degenerate seeds, fixed by the seed" $ do
        let row sd a b w mv = Row a b sd a w mv [] []
            rows =
              [row sd "x" "y" (if odd sd then "x" else "y") 30 | sd <- [1 .. 40]]
                <> [row sd "y" "x" "none" 300 | sd <- [1 .. 40]]
                <> [row 41 "x" "y" "x" 1, row 41 "y" "x" "y" 1]
            ds = decidedGames rows
            gs = drawGames 11 10 rows
        length ds @?= 40
        length gs @?= 10
        map fst gs @?= sort (map fst gs)
        Set.size (Set.fromList (map fst gs)) @?= 10
        assertBool "only decided games" (all (\(_, r) -> rowWinner r /= "none" && rowSeed r /= 41) gs)
        gs @?= drawGames 11 10 rows
        assertBool "another seed draws other games" (map fst (drawGames 12 10 rows) /= map fst gs)
    , testCase "the positions: n of the searched ones, fixed by the seed, in game and k order" $ do
        games <- smallGames 55 [1, 2, 3, 4]
        let pool = poolOf games
            c = drawCorpus 3 15 pool
        length c @?= 15
        map ceId c @?= ["p" <> pad i | i <- [1 .. 15 :: Int]]
        assertBool "searched only" (all (searched . pePosition) pool)
        c @?= drawCorpus 3 15 pool
        assertBool "another seed draws other positions" (drawCorpus 4 15 pool /= c)
    , testCase "the phase shares add up to 1 over k = 0..55" $ do
        let s = phaseShares [0 .. 55]
        abs (sum (map snd s) - 1) < 1e-9 @? "sum"
        map fst s @?= [n | (n, _, _) <- phaseBins]
    , testCase "jobOrder: every job searches each position once, from its own start" $ do
        jobOrder 1 0 5 @?= [0, 1, 2, 3, 4]
        jobOrder 2 1 5 @?= [2, 3, 4, 0, 1]
        jobOrder 3 2 300 @?= [200 .. 299] <> [0 .. 199]
        jobOrder 4 0 0 @?= []
        mapM_ (\j -> sort (jobOrder 4 j 7) @?= [0 .. 6]) [0 .. 3]
    , testCase "median" $ do
        median [3, 1, 2] @?= 2
        median [4, 1, 2, 3] @?= 2.5
        median [] @?= 0
        median [5] @?= 5
        median [2, 1] @?= 1.5
    ]
  where
    pad i = let s = show i in replicate (3 - length s) '0' <> s

benchTests :: TestTree
benchTests =
  testGroup
    "the bench search"
    [ testCase "plays chooseMove's move at search-access, search-learned-mlp and search-learned-g3" $ do
        games <- smallGames 55 [1, 2]
        let ps = map pePosition (take 4 (poolOf games))
        mapM_
          ( \i -> do
              l <- level i
              mapM_
                ( \p -> case benchSearch l p of
                    Right (Just it) -> do
                      Just (S.itMove it) @?= chooseMove l 0 p
                      assertBool "nodes within the budget" (S.itNodes it <= 3000)
                    res -> assertFailure (i <> ": " <> show res)
                )
                ps
          )
          ["search-access:3000", "search-learned-mlp:3000", "search-learned-g3:3000"]
    , testCase "is deterministic at a node count" $ do
        games <- smallGames 55 [3]
        l <- level "search-learned-mlp:5000"
        let ps = map pePosition (take 3 (poolOf games))
            run = [fmap (fmap (resultOf "x")) (benchSearch l p) | p <- ps]
        run @?= [fmap (fmap (resultOf "x")) (benchSearch l p) | p <- ps]
    , testCase "spent nodes: the budget when it ran out, the count when it ended early" $ do
        games <- smallGames 55 [1]
        l <- level "search-access:3000"
        p <- case poolOf games of
          e : _ -> pure (pePosition e)
          [] -> assertFailure' "an empty pool"
        case benchSearch l p of
          Right (Just it) -> do
            spentNodes l p it @?= max 3000 (S.itNodes it)
            spentNodes l p it {S.itScore = S.winScore - 5} @?= S.itNodes it
            spentNodes l p it {S.itDepth = 64} @?= S.itNodes it
          res -> assertFailure (show res)
    , testCase "refuses levels that are not the search alone" $ do
        mapM_
          ( \i -> do
              l <- level i
              assertBool i (isLeft (benchSearch l (T.randomOpening 0 Size10x8 1)))
          )
          ["ab2", "master"]
    ]

checksumTests :: TestTree
checksumTests =
  testGroup
    "results and checksum"
    [ testCase "FNV-1a 64 test vectors" $ do
        fnv1a64 "" @?= 0xcbf29ce484222325
        fnv1a64 "a" @?= 0xaf63dc4c8601ec8c
        fnv1a64 "foobar" @?= 0x85944171f73967e8
    , testCase "a result file reads back; any changed field changes the checksum" $ do
        let r1 = BenchResult "p001" [N, NE] 120 7 249000
            r2 = BenchResult "p002" [S] (-35) 6 250100
            rs = [r1, r2]
            txt = renderResults ["a comment"] rs
        parseResults txt @?= Right (rs, checksum rs)
        let changed =
              [ [r1 {brMove = [N]}, r2]
              , [r1 {brScore = 121}, r2]
              , [r1 {brDepth = 8}, r2]
              , [r1 {brNodes = 249001}, r2]
              , [r2, r1]
              ]
        mapM_ (\c -> assertBool (show c) (checksum c /= checksum rs)) changed
        length (checksum rs) @?= 16
    , testCase "a tampered result file is refused" $ do
        let rs = [BenchResult "p001" [N, NE] 120 7 249000]
            txt = renderResults [] rs
            tampered = unlines [if l == "p001,N NE,120,7,249000" then "p001,N NE,121,7,249000" else l | l <- lines txt]
        assertBool "tampered" (isLeft (parseResults tampered))
        assertBool "no checksum" (isLeft (parseResults (unlines (init (lines txt)))))
    , testCase "compareResults names each difference" $ do
        let a = BenchResult "p001" [N] 1 2 3
            b = BenchResult "p002" [S] 1 2 3
        compareResults [a, b] [a, b] @?= []
        length (compareResults [a, b] [a, b {brScore = 9}]) @?= 1
        length (compareResults [a, b] [a]) @?= 1
        length (compareResults [a] [a, b]) @?= 1
    ]

-- | The committed corpus and reference files (@bench/@): the corpus loads
-- (every position replays to its hash), keeps to its draw's rules, and each
-- reference covers every position with a valid checksum.
committedTests :: TestTree
committedTests =
  testGroup
    "the committed corpus and references"
    [ testCase "bench/corpus.csv: about 300 searched positions, k from 0 to 55" $ do
        es <- corpus
        assertBool (show (length es) <> " positions") (length es >= 250 && length es <= 350)
        assertBool "k in 0..55" (all (\(e, _) -> ceK e >= 0 && ceK e <= 55) es)
        assertBool "searched" (all (searched . snd) es)
        assertBool "the mover is a level of its game" (all (\(e, _) -> ceMover e `elem` [ceA e, ceB e]) es)
    , testCase "each reference file covers the corpus, with a valid checksum" $ do
        es <- corpus
        mapM_
          ( \f -> do
              txt <- readFile f
              case parseResults txt of
                Left e -> assertFailure (f <> ": " <> e)
                Right (rs, _) -> map brId rs @?= map (ceId . fst) es
          )
          references
    ]
  where
    corpus = readFile "bench/corpus.csv" >>= either assertFailure' pure . parseCorpus
    references = ["bench/ref-" <> l <> "-250000.csv" | l <- ["search-learned-mlp", "search-access", "search-learned-g3"]]
