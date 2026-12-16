-- | The opening's ceiling (E50-S01, issue #267): the opening budget
-- @BASE+open:K:N1@ searches N1 nodes for its side's first K moves and BASE's
-- budget after them; the empty-board games start with no opening passes and
-- jitter each move's budget from a seed per game and move, so a rerun gives
-- the same games.
module OpeningMatchSpec (tests) where

import Data.Either (isLeft)
import Data.List (nub)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), chooseMove, completeMoves)
import PaperSoccer.FromPositions (jitterNodes)
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.OpeningMatch
import PaperSoccer.Tournament (Row (..), TimedGame (..), gameRow, playTimedR)
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "the opening's ceiling (E50-S01)"
    [ specTests
    , budgetGameTests
    , emptyBoardTests
    , randomStartTests
    , agreementTests
    ]

level :: String -> IO Level
level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)

budget :: String -> IO Budget
budget i = resolveBudget i >>= either (\e -> assertFailure e >> error e) pure

nodesOf :: Level -> Int
nodesOf l = case levelAlgorithm l of
  Search c -> scNodes c
  _ -> -1

deepId, plainId :: String
deepId = "search:300+open:3:1200"
plainId = "search:600"

-- | The column a's own move index of each of its steps.
ownSteps :: Bool -> [Step] -> [(Int, Step)]
ownSteps isA steps = zip [0 ..] [st | st <- steps, stA st == isA]

specTests :: TestTree
specTests =
  testGroup
    "BASE+open:K:N1"
    [ testCase "parses the base, K and N1" $ do
        parseOpening "search-learned-mlp:250000+open:10:2000000" @?= Just ("search-learned-mlp:250000", 10, 2000000)
        parseOpening "search-learned:5000@m.json+open:2:9" @?= Just ("search-learned:5000@m.json", 2, 9)
    , testCase "refuses other forms" $
        mapM_
          (\s -> parseOpening s @?= Nothing)
          ["search:300", "search:300+open:10", "search:300+open:0:5", "search:300+open:3:0", "search:300+open:a:5", "+open:3:5", "search:300+open:3:5x", "search:300+open:-1:5"]
    , testCase "resolves to the base level, its id the whole spec" $ do
        b <- budget deepId
        base <- level "search:300"
        buId b @?= deepId
        buOpening b @?= Just (3, 1200)
        levelAlgorithm (buLevel b) @?= levelAlgorithm base
    , testCase "needs a search level" $ do
        r <- resolveBudget "ab:2+open:3:10"
        assertBool "ab:2 has no node budget" (isLeft r)
    , testCase "N1 for the side's moves 0 .. K-1, the base after; the plain spec at N1 before K" $ do
        b <- budget deepId
        at1200 <- level "search:1200"
        base <- level "search:300"
        mapM_ (\j -> levelAlgorithm (budgetLevel b j) @?= levelAlgorithm at1200) [0, 1, 2]
        mapM_ (\j -> levelAlgorithm (budgetLevel b j) @?= levelAlgorithm base) [3, 4, 50]
    , testCase "a level without an opening keeps its budget" $ do
        p <- budget plainId
        mapM_ (\j -> nodesOf (budgetLevel p j) @?= 600) [0, 3, 50]
    ]

-- | A game of the deep spec (column a) long enough to pass K = 3 own moves.
longGame :: Double -> IO (Int, [Step])
longGame j = do
  a <- budget deepId
  b <- budget plainId
  let go sd
        | sd > 20 = assertFailure "no game with 5 moves of column a" >> error "no game"
        | otherwise =
            let (steps, _, _) = jitteredTrace j EmptyBoard a b Size10x8 sd 0
             in if length (filter stA steps) >= 5 then pure (sd, steps) else go (sd + 1)
  go (1 :: Int)

budgetGameTests :: TestTree
budgetGameTests =
  testGroup
    "a game with an opening budget"
    [ testCase "its moves up to K are the plain spec's at N1, then the base's (jitter 0)" $ do
        (sd, steps) <- longGame 0
        at1200 <- level "search:1200"
        base <- level "search:300"
        mapM_
          ( \(j, st) -> do
              let plain = if j < 3 then at1200 else base
              nodesOf (stLevel st) @?= nodesOf plain
              stMove st @?= chooseMove plain (sd * 1000 + stK st) (stPosition st)
          )
          (ownSteps True steps)
    , testCase "in the first seat too (even seed): N1 for K moves, then the base" $ do
        a <- budget deepId
        b <- budget plainId
        let (steps, _, _) = jitteredTrace 0 EmptyBoard a b Size10x8 9002 0
            own = ownSteps True steps
        assertBool "a moves first" (take 1 (map stA steps) == [True])
        assertBool "a plays past K" (length own >= 4)
        mapM_ (\(j, st) -> nodesOf (stLevel st) @?= (if j < 3 then 1200 else 300)) own
    , testCase "jittered, its budget stays within 15% of N1 for K moves, of the base after" $ do
        (_, steps) <- longGame 0.15
        mapM_
          ( \(j, st) -> do
              let nominal = if j < (3 :: Int) then 1200 else 300 :: Int
                  n = fromIntegral (nodesOf (stLevel st)) :: Double
                  x = fromIntegral nominal :: Double
              assertBool (show (j, n)) (n >= 0.85 * x && n <= 1.15 * x)
          )
          (ownSteps True steps)
        mapM_ (\(_, st) -> assertBool "the plain side's budget" (abs (nodesOf (stLevel st) - 600) <= 90)) (ownSteps False steps)
    ]

emptyBoardTests :: TestTree
emptyBoardTests =
  testGroup
    "games from the empty board"
    [ testCase "start from the empty board, no opening passes" $ do
        a <- budget deepId
        b <- budget plainId
        mapM_
          ( \sd -> do
              let (steps, _, _) = jitteredTrace 0.15 EmptyBoard a b Size10x8 sd 0
              case steps of
                st : _ -> do
                  B.stateKey (stPosition st) @?= B.stateKey (B.newGame Size10x8)
                  stK st @?= 0
                [] -> assertFailure "no move"
          )
          [9001, 9002]
    , testCase "the seeded opening starts elsewhere" $ do
        a <- budget deepId
        b <- budget plainId
        case jitteredTrace 0 (SeededOpening 0) a b Size10x8 9001 0 of
          (st : _, _, _) -> assertBool "4 opening passes" (B.stateKey (stPosition st) /= B.stateKey (B.newGame Size10x8))
          _ -> assertFailure "no move"
    , testCase "each move's budget comes from the seed per game and move, and a rerun gives the same game" $ do
        a <- budget deepId
        b <- budget plainId
        let run sd g = let (steps, _, n) = jitteredTrace 0.15 EmptyBoard a b Size10x8 sd g in (map stMove steps, map (nodesOf . stLevel) steps, n)
            (steps0, _, _) = jitteredTrace 0.15 EmptyBoard a b Size10x8 9003 1
            js = ownSteps True steps0
            ks = ownSteps False steps0
        r1 <- playJittered 0.15 EmptyBoard a b Size10x8 9003
        r2 <- playJittered 0.15 EmptyBoard a b Size10x8 9003
        let row = gameRow (deepId, plainId, 9003)
            key r = (rowWinner r, rowMoves r, length (rowTimesA r), length (rowTimesB r))
        key (row r1) @?= key (row r2)
        mapM_ (\(j, st) -> nodesOf (stLevel st) @?= jitterNodes 0.15 (moveSeed 9003 1 (stK st)) (if j < 3 then 1200 else 300)) js
        mapM_ (\(_, st) -> nodesOf (stLevel st) @?= jitterNodes 0.15 (moveSeed 9003 1 (stK st)) 600) ks
        let (_, n0, _) = run 9003 0
            (_, n1, _) = run 9003 1
        assertBool "the two games of a seed draw differently" (take 3 n0 /= take 3 n1)
    , testCase "the two seats of a seed are different games indices" $ do
        gameIndex deepId plainId @?= 0
        gameIndex plainId deepId @?= 1
    , testCase "with jitter 0, the seeded opening and no opening budget it is the tournament's game" $ do
        x <- level "search:300"
        y <- level "search:600"
        mapM_
          ( \sd -> do
              g1 <- playJittered 0 (SeededOpening 0) (plainBudget "search:300" x) (plainBudget "search:600" y) Size10x8 sd
              g2 <- playTimedR 0 x y Size10x8 sd
              (tgWinner g1, tgMoves g1) @?= (tgWinner g2, tgMoves g2)
          )
          [1 .. 4]
    , testCase "a row of playJittered replays and checks; a changed row does not" $ do
        a <- budget deepId
        b <- budget plainId
        g <- playJittered 0.15 EmptyBoard a b Size10x8 9004
        let r = gameRow (deepId, plainId, 9004) g
            tr = jitteredTrace 0.15 EmptyBoard a b Size10x8 9004 (gameIndex deepId plainId)
        length (tgTimesA g) + length (tgTimesB g) @?= let (steps, _, _) = tr in length steps
        checkTrace r tr @?= Right ()
        assertBool "a changed length is refused" (isLeft (checkTrace r {rowMoves = rowMoves r + 1} tr))
    ]

-- | E50-S01b (#274): games from the empty board after R seeded random
-- complete moves, so that the games of a match differ.
randomStartTests :: TestTree
randomStartTests =
  testGroup
    "random starts from the empty board (E50-S01b)"
    [ testCase "R complete moves from the empty board, each legal, then the bots; the first step is at k = 0" $ do
        a <- budget deepId
        b <- budget plainId
        mapM_
          ( \sd -> do
              let (ms, p) = randomStart 2 Size10x8 sd
                  replay = foldl (\q m -> foldl (flip B.passUnchecked) q m) (B.newGame Size10x8) ms
                  legalAt q m = m `elem` map fst (completeMoves q)
              length ms @?= 2
              assertBool "each move is a complete move of its position" (and (zipWith legalAt (scanl (\q m -> foldl (flip B.passUnchecked) q m) (B.newGame Size10x8) ms) ms))
              B.stateKey replay @?= B.stateKey p
              B.toMove p @?= First
              case jitteredTrace 0.15 (EmptyRandom 2) a b Size10x8 sd 0 of
                (st : _, _, _) -> do
                  B.stateKey (stPosition st) @?= B.stateKey p
                  stK st @?= 0
                  stA st @?= even sd
                _ -> assertFailure "no move"
          )
          [9201, 9202, 9203, 9204]
    , testCase "uniform over the distinct moves: every first move appears, 2 moves give many starts" $ do
        let firsts = nub [ms | sd <- [1 .. 400], let (ms, _) = randomStart 1 Size10x8 sd]
            seconds = nub [ms | sd <- [1 .. 400], let (ms, _) = randomStart 2 Size10x8 sd]
        length firsts @?= length (completeMoves (B.newGame Size10x8))
        length firsts @?= 8
        assertBool ("starts after 2 moves: " <> show (length seconds)) (length seconds >= 50)
    , testCase "R = 0 is the empty board; the seeded opening is not" $ do
        B.stateKey (startPosition (EmptyRandom 0) Size10x8 9201) @?= B.stateKey (B.newGame Size10x8)
        B.stateKey (startPosition (EmptyRandom 2) Size10x8 9201) @?= B.stateKey (snd (randomStart 2 Size10x8 9201))
        assertBool "no opening passes" (B.stateKey (startPosition (EmptyRandom 2) Size10x8 9201) /= B.stateKey (startPosition (SeededOpening 2) Size10x8 9201))
    , testCase "both games of a seed start alike, with the seats swapped, and a rerun gives the same game" $ do
        a <- budget deepId
        b <- budget plainId
        let first x y g = case jitteredTrace 0.15 (EmptyRandom 2) x y Size10x8 9205 g of
              (st : _, _, _) -> Just (B.stateKey (stPosition st), stA st)
              _ -> Nothing
        fmap fst (first a b 0) @?= fmap fst (first b a 1)
        fmap snd (first a b 0) @?= Just False
        fmap snd (first b a 1) @?= Just False
        r1 <- playJittered 0.15 (EmptyRandom 2) a b Size10x8 9205
        r2 <- playJittered 0.15 (EmptyRandom 2) a b Size10x8 9205
        let row = gameRow (deepId, plainId, 9205)
            key r = (rowWinner r, rowMoves r, length (rowTimesA r), length (rowTimesB r))
        key (row r1) @?= key (row r2)
        checkTrace (row r1) (jitteredTrace 0.15 (EmptyRandom 2) a b Size10x8 9205 (gameIndex deepId plainId)) @?= Right ()
    , testCase "the cluster of a start is the same for its mirror image, and differs otherwise" $ do
        startCluster [[NE], [W]] @?= startCluster [[NW], [E]]
        startCluster [[N], [SE]] @?= startCluster [[N], [SW]]
        startCluster [[N], [SE]] @?= "N SE"
        assertBool "N then E is not N then N" (startCluster [[N], [E]] /= startCluster [[N], [N]])
        startCluster [] @?= "-"
        let cs = nub [startCluster ms | sd <- [1 .. 400], let (ms, _) = randomStart 2 Size10x8 sd]
            ss = nub [ms | sd <- [1 .. 400], let (ms, _) = randomStart 2 Size10x8 sd]
        assertBool (show (length cs, length ss)) (length cs < length ss && 2 * length cs >= length ss)
    ]

agreementTests :: TestTree
agreementTests =
  testGroup
    "the move-agreement diagnostic"
    [ testCase "the side's positions before kmax, each distinct one once with its count" $ do
        a <- budget deepId
        b <- budget plainId
        let traceOf sd = let (steps, _, _) = jitteredTrace 0 EmptyBoard a b Size10x8 sd (gameIndex deepId plainId) in steps
            -- seeds 9002 and 9004: the plain side (b) moves second in both,
            -- from the same first move of a (jitter 0), so k = 1 repeats
            ps = concatMap (ownPositions False 4 . traceOf) [9002, 9004]
            us = uniquePositions ps
        assertBool "only the plain side's moves before k = 4" (all (\(k, _) -> k < 4 && odd k) ps)
        sum [c | (_, _, c) <- us] @?= length ps
        case us of
          (k, _, c) : _ -> (k, c) @?= (1, 2)
          [] -> assertFailure "no positions"
    , testCase "a move renders as its passes" $ do
        renderMove (Just [N, NE, E]) @?= "N-NE-E"
        renderMove Nothing @?= "none"
    ]
