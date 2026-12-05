-- | The retreat experiment (spec
-- @.ai/specs/2026-11-28-retreat-evaluation-experiment.md@): E10-S01 (issue
-- #54) the retreat evaluation, the no-concede guard and @ab-retreat@;
-- E11-S01 (issue #55) @mcts-retreat@; issue #60 the public @ab-retreat4@
-- and its time bound. No strength assertions here (Q7; the public level's
-- place is checked by the ordering series in @test/BotSpec.hs@):
-- strength is measured offline with @bot-tune@ and recorded in
-- @docs/engine.md@.
module RetreatSpec (tests, oneSafe, oneSafeMove, pastTheBeam, allConcede) where

import Data.List (isPrefixOf, sortOn)
import Data.Maybe (isNothing)
import Data.Ord (Down (..))
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Engine (bitboard)
import PaperSoccer.Ladder (exhaustiveMoves, parseLevel)
import PaperSoccer.Search (scoresWithin)
import RulesSpec (randomGame)
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))
import GHC.Clock (getMonotonicTime)

startsWith :: [String] -> [String] -> Assertion
startsWith xs pre = assertBool (show xs <> " does not start with " <> show pre) (pre `isPrefixOf` xs)

tests :: TestTree
tests =
  testGroup
    "the retreat experiment (E10, E11)"
    [ retreatTests
    , guardTests
    , levelTests
    ]

bb :: Size -> [Direction] -> B.Position
bb s ds = either (error . show) id (B.replay s ds)

-- | Positions along random games, as (size, passes), the game still on.
randomPositionGen :: QC.Gen (Size, [Direction])
randomPositionGen = do
  s <- QC.elements allSizes
  cs <- QC.listOf1 (QC.choose (0, 7 :: Int))
  let ds = map snd (randomGame bitboard s (cycle cs))
  k <- QC.choose (0, length ds)
  pure (s, take k ds)

-- | Second to move at (1,2) on 10x8, near the goal it defends (the top
-- one). Of its eleven complete moves ten leave First a scoring chain; the
-- only safe one, @[SW, SE]@ to (1,4), is the one the retreat evaluation
-- likes least.
oneSafe :: [Direction]
oneSafe = [NW, E, NW, N, N, SE, E, SE, W, W, NE, N, E, SW, NW, SW, W, W]

oneSafeMove :: Move
oneSafeMove = [SW, SE]

-- | Second to move at (0,2) on 10x8, late and dense: both complete moves
-- (@[NE]@ and @[SE]@) concede.
-- | Second to move at (7,4) on 10x8, with 14 complete moves: the 12 the
-- retreat evaluation likes best all concede, and the only safe one,
-- @[SE, SW]@, lies outside the 12-move beam. Only a guard applied before
-- the beam finds it.
pastTheBeam :: [Direction]
pastTheBeam = [SE, E, NW, NW, NW, E, SW, W, W, N, NE, E, SE, N, W, S, NE, E, NW, N, SE, E, SW, SE, S, E]

allConcede :: [Direction]
allConcede =
  [ S, E, NW, SW, W, SW, NW, E, NE, SE, N, N, SW, N, E, E, NW, S, SE, W
  , SW, SE, S, S, W, N, SE, SE, NE, N, NW, N, SE, E, E, N, SE, W, SE, W
  , SW, NW, W, S, E, NW, W, SE, SE, NE, W, NE, E, NW, NE, N, E, NW, NW, W
  , S, SE, E, SE, SW, SW, W, N, N, NE, S, SW, SW, N, SW, NW, E, N, SE, NE
  , E, NE, NW, S, NE, W, NE, SE, SW, N, NE, NW, NE, NW, S, NW, S, S, S, S
  , NW, W, S, SW, NW, SW, S, SW, E, N, SE, N, NW, W, NE, E, N, NW, E, N
  , SW, W
  ]

retreatTests :: TestTree
retreatTests =
  testGroup
    "E10-S01 the retreat evaluation"
    [ testCase "is +-winScore on ended positions" $ do
        -- First scores: NW bounces on (4,0), then N
        let won = bb Size10x8 [N, N, N, N, N, E, S, NW, N]
        B.ending won @?= Just (Goal First)
        retreat First won @?= 1000000
        retreat Second won @?= -1000000
        let stuck = bb Size10x8 [NW, NW, NW, N, NW]
        B.ending stuck @?= Just (Stuck First)
        retreat First stuck @?= -1000000
        retreat Second stuck @?= 1000000
    , testProperty "is zero-sum on open positions (random games, both sizes)" $
        QC.forAll randomPositionGen $ \(s, h) ->
          let p = bb s h
           in isNothing (B.ending p) QC.==> retreat First p === negate (retreat Second p)
    , testCase "does not depend on the column: every point of a row scores the same" $ do
        -- First to move with the ball at (5,4) and at (3,4), one row up
        let a = bb Size10x8 [N, E]
            b = bb Size10x8 [N, W]
        (B.ball a, B.ball b) @?= ((5, 4), (3, 4))
        mapM_ (\p -> B.toMove p @?= First) [a, b]
        retreat First a @?= retreat First b
        retreat First a @?= -200
    , testCase "scores 800 one row from the player's own goal line and 0 in the middle (10x8)" $ do
        -- the empty board: the ball in the middle row
        let mid = B.newGame Size10x8
        retreat First mid @?= 0
        retreat Second mid @?= 0
        -- First, to move, defends the bottom goal: the ball at (4,9)
        let low = bb Size10x8 [S, S, S, S]
        (B.ball low, B.toMove low) @?= ((4, 9), First)
        retreat First low @?= 800
        retreat Second low @?= -800
        -- Second defends the top goal: the ball at (4,1)
        let high = bb Size10x8 [N, N, N, N]
        B.ball high @?= (4, 1)
        retreat Second high @?= 800
    ]

guardTests :: TestTree
guardTests =
  testGroup
    "E10-S01 the no-concede guard"
    [ testCase "drops the moves that leave the opponent a scoring chain and keeps the safe one" $ do
        let p = bb Size10x8 oneSafe
            ms = completeMoves p
        (B.toMove p, B.ball p, length ms) @?= (Second, (1, 2), 11)
        -- [N] to (1,1): First scores from there
        assertBool "[N] concedes" (maybe False concedes (lookup [N] ms))
        assertBool "[SW, SE] does not concede" (maybe False (not . concedes) (lookup oneSafeMove ms))
        map fst (safeFilter ms) @?= [oneSafeMove]
    , testCase "runs before the beam: a safe move past the 12 best by retreat survives" $ do
        let p = bb Size10x8 pastTheBeam
            me = B.toMove p
            open = [x | x@(_, q) <- completeMoves p, isNothing (B.ending q)]
            byRetreat = sortOn (Down . retreat me . snd) open
        (me, length open) @?= (Second, 14)
        assertBool "the 12 best by retreat all concede" (all (concedes . snd) (take 12 byRetreat))
        map fst (take 12 (safeFilter byRetreat)) @?= [[SE, SW]]
    , testCase "the alpha-beta leaf: a side that can score at once wins one ply later" $ do
        -- after Second's [N] in 'oneSafe', First is to move and can score
        let q = bb Size10x8 (oneSafe <> [N])
        (B.toMove q, concedes q) @?= (First, True)
        retreatLeaf First 3 q @?= 1000000 - 4
        retreatLeaf Second 3 q @?= 4 - 1000000
        -- a quiet leaf keeps the static score
        let quiet = B.newGame Size10x8
        retreatLeaf First 3 quiet @?= retreat First quiet
    , testCase "keeps every move when every move concedes (negative)" $ do
        let p = bb Size10x8 allConcede
            ms = completeMoves p
        map fst ms @?= [[NE], [SE]]
        assertBool "both concede" (all (concedes . snd) ms)
        map fst (safeFilter ms) @?= map fst ms
    , testProperty "no kept move lets the opponent score, checked with the exhaustive generator" $
        QC.withNumTests 100 $
          QC.forAll randomPositionGen $ \(s, h) ->
            let p = bb s h
                ms = completeMoves p
                kept = safeFilter ms
                anySafe = any (\(_, q) -> isNothing (B.ending q) && guardCheck q == Just False) ms
                -- does the player to move at q have a scoring move? Nothing past the budget
                scores q = fmap (\(rs, _) -> any (\(_, r) -> fmap winner (B.ending r) == Just (B.toMove q)) rs) (exhaustiveMoves (\r -> fmap winner (B.ending r) == Just (B.toMove q)) 50000 q)
             in -- the sparse positions of real play; random play reaches far denser ones
                (length ms <= 30 && anySafe) QC.==>
                  QC.conjoin
                    [ QC.counterexample (show (h, m)) (scores q /= Just True)
                    | (m, q) <- kept
                    , -- a capped guard check counts as safe (Q8); it is not a claim
                      guardCheck q /= Nothing
                    ]
    , testCase "scoresWithin: a tiny cap gives Nothing on a score that needs a chain" $ do
        -- First at (5,1): NW bounces on (4,0), then N scores; no single pass does
        let p = bb Size10x8 [N, N, N, N, N, E, S]
        scoresWithin 20000 p @?= Just True
        scoresWithin 1 p @?= Nothing
        scoresWithin 20000 (B.newGame Size10x8) @?= Just False
    ]

levelTests :: TestTree
levelTests =
  testGroup
    "E10-S01, E11-S01 the retreat levels"
    [ testCase "ab-retreat:D and mcts-retreat:N parse; malformed ids do not (negative)" $ do
        fmap levelAlgorithm (parseLevel "ab-retreat:4") @?= Just (AlphaBetaRetreat 4)
        fmap levelAlgorithm (parseLevel "mcts-retreat:5000") @?= Just (MctsRetreat 5000)
        fmap levelId (parseLevel "ab-retreat:x") @?= Nothing
        fmap levelId (parseLevel "mcts-retreat:x") @?= Nothing
    , testCase "ab-retreat4 is the one public retreat level, rank 3 between ab4 and search-access (issue #60, E14, R11; 2026-12-05)" $ do
        let retreatAlgo a = case a of
              AlphaBetaRetreat _ -> True
              MctsRetreat _ -> True
              _ -> False
        map (\l -> (levelId l, levelRank l, levelAlgorithm l)) (filter (retreatAlgo . levelAlgorithm) levels)
          @?= [("ab-retreat4", 3, AlphaBetaRetreat 4)]
        let ids = map levelId levels
        dropWhile (/= "ab4") ids `startsWith` ["ab4", "ab-retreat4", "search-access"]
        levelById "ab-retreat:4" @?= Nothing
        fmap levelAlgorithm (parseLevel "ab-retreat4") @?= Just (AlphaBetaRetreat 4)
    , testCase "on the server, ab-retreat4 plays its depth-4 move when it finishes in time (issue #60)" $
        mapM_
          ( \h -> do
              lvl <- maybe (assertFailure "ab-retreat4" >> error "ab-retreat4") pure (levelById "ab-retreat4")
              let p = bb Size10x8 h
              m <- chooseMoveTimed lvl 5 p
              m @?= chooseMove lvl 5 p
          )
          [[], [N, E, S, SW]]
    , testCase "on the server, a retreat level out of time plays its shallow move (issue #60, time bound)" $ do
        -- depth 12 cannot finish on the empty board in the time limit
        let deep = Level "ab-retreat:12" 0 (AlphaBetaRetreat 12)
            p = bb Size10x8 []
        t0 <- getMonotonicTime
        m <- chooseMoveTimed deep 5 p
        t1 <- getMonotonicTime
        m @?= chooseMove (Level "ab-retreat:2" 0 (AlphaBetaRetreat retreatFallbackDepth)) 5 p
        let ms = round ((t1 - t0) * 1000) :: Int
        assertBool ("answered after " <> show ms <> " ms") (ms >= retreatTimeMs - 50 && ms < retreatTimeMs + 1500)
    , testCase "never pick a conceding move when a safe one exists (depth 1 sees only the guard)" $
        mapM_
          ( \(i, h, safe) -> do
              let p = bb Size10x8 h
              lvl <- maybe (assertFailure i >> error i) pure (parseLevel i)
              mapM_ (\seed -> chooseMove lvl seed p @?= Just safe) [1, 2, 3]
          )
          [ (i, h, safe)
          | i <- ["ab-retreat:1", "ab-retreat:4", "mcts-retreat:500"]
          , (h, safe) <- [(oneSafe, oneSafeMove), (pastTheBeam, [SE, SW])]
          ]
    , testCase "still answer when every move concedes (negative)" $
        mapM_
          ( \i -> do
              lvl <- maybe (assertFailure i >> error i) pure (parseLevel i)
              let m = chooseMove lvl 1 (bb Size10x8 allConcede)
              assertBool (i <> " answered " <> show m) (m `elem` [Just [NE], Just [SE]])
          )
          ["ab-retreat:4", "mcts-retreat:500"]
    , testCase "are deterministic: pinned moves at seed 5" $
        mapM_
          ( \(i, h, expected) -> do
              lvl <- maybe (assertFailure i >> error i) pure (parseLevel i)
              chooseMove lvl 5 (bb Size10x8 h) @?= Just expected
          )
          [ ("ab-retreat:4", [], [S])
          , ("ab-retreat:4", [N, E, S, SW], [S])
          , ("mcts-retreat:500", [], [NW])
          , ("mcts-retreat:500", [N, E, S, SW], [NW])
          ]
    ]
