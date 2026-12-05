-- | E03 acceptance criteria (issues #13, #14): the bot answers with legal,
-- complete moves, takes a win in reach, avoids own goals, and stronger levels
-- beat weaker ones in a seeded series (R11). E06-S02 (issue #32): the seeded
-- round robin is deterministic. E10-S01 (issue #57): today's moves of the
-- alpha-beta and MCTS levels are pinned.
module BotSpec (tests, playSeries, bb, checkComplete, pinnedGame, randomSamples) where

import Control.Concurrent (forkIO, newEmptyMVar, putMVar, takeMVar)
import Control.Exception qualified as X
import Data.List (sortOn)
import Data.Maybe (isJust)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Engine (readable)
import PaperSoccer.Ladder (GameRecord (..), eloEstimates, parMapIO, parseLevel, playGame, playGameRecord, roundRobin)
import PaperSoccer.Readable qualified as R
import RulesSpec (infiniteChoices, randomGame)
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "bot (E03)"
    [ weakestTests
    , levelTests
    , ladderTests
    , evalSeries
    , pinnedMoves
    , abProgressTests
    ]

-- | E25-S02 (issue #105, spec B4): @ab-progress:D@ is alpha-beta at depth D
-- with the progress evaluation, the algorithm of @ab:D@ and @ab4@, under the
-- name of the classic group. @ab-progress:4@ plays @ab4@'s pinned moves.
abProgressTests :: TestTree
abProgressTests =
  testGroup
    "E25-S02 ab-progress:D plays exactly as ab4"
    [ testCase "ab-progress:D parses to alpha-beta at depth D with the progress evaluation" $ do
        fmap levelAlgorithm (parseLevel "ab-progress:4") @?= Just (AlphaBeta 4)
        fmap levelAlgorithm (parseLevel "ab-progress:2") @?= Just (AlphaBeta 2)
        fmap levelId (parseLevel "ab-progress:4") @?= Just "ab-progress:4"
        fmap levelAlgorithm (levelById "ab4") @?= Just (AlphaBeta 4)
    , testCase "ab:D still parses as a bot-tune id, and malformed ids do not (negative)" $ do
        fmap levelAlgorithm (parseLevel "ab:4") @?= Just (AlphaBeta 4)
        fmap levelAlgorithm (parseLevel "ab:3") @?= Just (AlphaBeta 3)
        mapM_ (\i -> fmap levelId (parseLevel i) @?= Nothing) ["ab-progress:x", "ab-progress", "ab-progress4"]
    , testGroup
        "ab-progress:4 plays ab4's pinned moves (seed 1, 10x8)"
        [ testCase ("after " <> show k <> " passes") $ do
            let p = bb Size10x8 (take k pinnedGame)
            ab4Move <- maybe (assertFailure "no pinned ab4 move") pure (lookup "ab4" (zip ["ab2", "ab4", "mcts"] ms))
            fmap (\l -> chooseMove l 1 p) (parseLevel "ab-progress:4") @?= Just (Just ab4Move)
            fmap (\l -> chooseMove l 1 p) (levelById "ab4") @?= Just (Just ab4Move)
        | (k, ms) <- pinnedCases
        ]
    ]

-- | E10-S01-T01 (issue #57): a characterization test. It pins the moves
-- @ab2@, @ab4@ and @mcts@ choose today at seed 1 on five fixed 10x8
-- positions, so threading the retreat evaluation through the shared
-- alpha-beta and MCTS code cannot change these levels by accident. The
-- positions are move boundaries of one game (ab4 against mcts, ladder seed
-- 3): the empty board, three middle positions and a late, dense one. A
-- failure here means an existing level now plays differently; that is a
-- behaviour change, not a fixture to update.
pinnedMoves :: TestTree
pinnedMoves =
  testGroup
    "E10-S01 today's moves of ab2, ab4 and mcts (seed 1, 10x8)"
    [ testCase (lvl <> " after " <> show k <> " passes") $ do
        let p = bb Size10x8 (take k pinnedGame)
        fmap (\l -> chooseMove l 1 p) (parseLevel lvl) @?= Just (Just expected)
    | (k, moves) <- pinnedCases
    , (lvl, expected) <- zip ["ab2", "ab4", "mcts"] moves
    ]

-- | The passes of the game the pinned positions come from.
pinnedGame :: [Direction]
pinnedGame =
  [ SE, E, NW, SW, E, N, W, NE, S, NE, NE, SE, SW, NW, NW, S, E, S, NW, NE
  , W, SW, NW, SW, N, NW, NW, NE, SE, SW, SW, SE, NE, E, NE, SE, NE, SE, W, N
  , N, NW, S, W, S, S, SE, W, N, W, NW, S, SE, NE, E, N, NE, W, SW, E
  , SE, SE, SE, W, N, N, NE, NW, N, SW, E, SW, NW, S, NW, NW, SW, S, SW, S
  , W, NE, NW, E, E, NE, NW, S, W, S, S, SE, E, E, SE, E, NE, NE, NW
  ]

-- | Passes played before the position, and the moves of ab2, ab4 and mcts.
pinnedCases :: [(Int, [Move])]
pinnedCases =
  [ (0, [[N], [N], [N]])
  , (8, [[S, E], [E], [S, NW]])
  , (24, [[N], [NW], [N]])
  , -- 577 complete moves: the long bounce chains of a middle game
    (56, [[NE, W, SE, W, SE, SE], [NE, W, SE, W, SE, SE], [NE, W, SW, E, SE, SE]])
  , -- late and dense
    (99, [[NW, N, SW, NW], [NW, N, SW, NW], [W, W, SW, NW]])
  ]

weakest :: Level
weakest = head' levels
  where
    head' (l : _) = l
    head' [] = error "no levels"

bb :: Size -> [Direction] -> B.Position
bb s ds = either (error . show) id (B.replay s ds)

-- | Checks a bot move on the readable engine: every pass is legal, only the
-- last one ends the move (R03), and the bot did not change seats on the way.
checkComplete :: Size -> [Direction] -> Move -> Either String R.Position
checkComplete s history move = do
  start <- either (Left . show) Right (R.replay s history)
  let me = R.toMove start
      go p [] = Left ("empty move from " <> show (R.ball p))
      go p [d] = do
        p' <- either (Left . show) Right (R.passAs me d p)
        if isJust (R.ending p') || R.toMove p' /= me then Right p' else Left "the move stops on an occupied point"
      go p (d : ds) = do
        p' <- either (Left . show) Right (R.passAs me d p)
        if isJust (R.ending p') || R.toMove p' /= me then Left "the move continues after it ended" else go p' ds
  go start move

-- | Positions from seeded random play, each as the passes reaching it, where
-- the game is still on.
samplePositions :: Size -> Int -> Int -> [[Direction]]
samplePositions s seed count =
  take count
    [ take k ds
    | i <- [0 .. count * 4]
    , let ds = map snd (randomGame readable s (infiniteChoices (seed + i)))
    , let k = (i * 7) `mod` max 1 (length ds)
    , R.ending (either (error . show) id (R.replay s (take k ds))) == Nothing
    ]

-- | Seeded random-play positions on both sizes, the ones every level
-- answers in 'levelTests'.
randomSamples :: [(Size, [Direction])]
randomSamples = [(Size10x8, h) | h <- samplePositions Size10x8 41 6] <> [(Size8x8, h) | h <- samplePositions Size8x8 43 6]

endingOf :: Size -> [Direction] -> Move -> Maybe Ending
endingOf s history move = B.ending (bb s (history <> move))

weakestTests :: TestTree
weakestTests =
  testGroup
    "E03-S01 the weakest level"
    [ testCase "is alpha-beta at depth 2 (R11)" $
        levelAlgorithm weakest @?= AlphaBeta 2
    , testCase "answers every sampled position with a complete legal move (R03, R11)" $
        mapM_
          ( \s -> mapM_
              ( \h -> case chooseMove weakest 1 (bb s h) of
                  Nothing -> assertFailure ("no move for " <> show h)
                  Just m -> either (\e -> assertFailure (e <> " after " <> show h <> " playing " <> show m)) (const (pure ())) (checkComplete s h m)
              )
              (samplePositions s 11 60)
          )
          allSizes
    , testCase "plays a winning move when one exists (R04)" $ do
        -- First to move at (5,1): NW bounces on (4,0), then N scores.
        let h1 = [N, N, N, N, N, E, S]
        fmap (endingOf Size10x8 h1) (chooseMove weakest 3 (bb Size10x8 h1)) @?= Just (Just (Goal First))
        -- Second to move at (5,7) on 8x8: SW bounces on (4,8), then S scores.
        let h2 = [S, S, S, S, E, N]
        fmap (endingOf Size8x8 h2) (chooseMove weakest 3 (bb Size8x8 h2)) @?= Just (Just (Goal Second))
    , testCase "plays a winning move in every sampled position that has one (R04)" $
        mapM_
          ( \s -> mapM_
              ( \h ->
                  let p = bb s h
                      me = B.toMove p
                      canWin = any (\(_, q) -> fmap winner (B.ending q) == Just me) (completeMoves p)
                   in if canWin
                        then fmap (fmap winner . endingOf s h) (chooseMove weakest 5 p) @?= Just (Just me)
                        else pure ()
              )
              (samplePositions s 23 80)
          )
          allSizes
    , testCase "does not play an own goal when another move exists (negative)" $ do
        -- Second to move on the top goal-line middle: N, NE, NW are own goals.
        let h = [N, N, N, N, N]
        case chooseMove weakest 1 (bb Size10x8 h) of
          Nothing -> assertFailure "no move"
          Just m -> case endingOf Size10x8 h m of
            Just (OwnGoal _) -> assertFailure ("own goal " <> show m)
            _ -> pure ()
    , testCase "never plays an own goal in sampled positions with another choice (negative)" $
        mapM_
          ( \s -> mapM_
              ( \h ->
                  let p = bb s h
                      me = B.toMove p
                      ownGoal q = B.ending q == Just (OwnGoal me)
                      hasOther = any (not . ownGoal . snd) (completeMoves p)
                   in case chooseMove weakest 2 p of
                        Just m | hasOther, ownGoal (bb s (h <> m)) -> assertFailure ("own goal after " <> show h)
                        _ -> pure ()
              )
              (samplePositions s 37 80)
          )
          allSizes
    , testCase "returns no move when stuck, and the engine reports it (R07)" $ do
        let p = bb Size10x8 [NW, NW, NW, N, NW]
        B.ending p @?= Just (Stuck First)
        chooseMove weakest 1 p @?= Nothing
        completeMoves p @?= []
    ]

levelTests :: TestTree
levelTests =
  testGroup
    "E03-S02 stronger levels"
    [ testCase "levels: the five public levels, depth-2 alpha-beta first, ordered by rank (R11, E14, E26, 2026-12-05)" $ do
        map levelAlgorithm (take 1 levels) @?= [AlphaBeta 2]
        assertBool "a deeper alpha-beta level" (any (\l -> case levelAlgorithm l of AlphaBeta d -> d > 2; _ -> False) levels)
        map levelId levels @?= ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-g3"]
        -- mcts left the public list and stays in the catalogue (E14)
        levelById "mcts" @?= Nothing
        fmap levelAlgorithm (parseLevel "mcts") @?= Just (Mcts 3000)
        -- strong left the public list and stays in the catalogue (2026-12-05)
        levelById "strong" @?= Nothing
        fmap levelRank (parseLevel "strong") @?= Just 0
        fmap (fmap scTimeMs . searchOf . levelAlgorithm) (parseLevel "strong") @?= Just (Just 1000)
        -- search-access is level 4 (E26, P1, Q2; 2026-12-05): 1 s and the
        -- test budget with the goal-access evaluation at the leaves
        fmap levelAlgorithm (levelById "search-access")
          @?= Just (Search SearchConfig {scTimeMs = 1000, scNodes = 200000, scSolver = False, scEval = AccessEval defaultAccess})
        -- search-learned-g3 is level 5 (2026-12-05): the same search with the
        -- learned evaluation of G3, the count twin search-learned-g3:200000
        fmap levelAlgorithm (levelById "search-learned-g3") @?= fmap levelAlgorithm (parseLevel "search-learned-g3:200000")
        fmap (fmap scTimeMs . searchOf . levelAlgorithm) (levelById "search-learned-g3") @?= Just (Just 1000)
        -- master left the public list and stays in the catalogue (E26)
        levelById "master" @?= Nothing
        fmap levelRank (parseLevel "master") @?= Just 0
        fmap (fmap scTimeMs . searchOf . levelAlgorithm) (parseLevel "master") @?= Just (Just 5000)
        fmap (fmap scSolver . searchOf . levelAlgorithm) (parseLevel "master") @?= Just (Just True)
        fmap (fmap scNodes . searchOf . levelAlgorithm) (parseLevel "master") @?= Just (Just 1000000)
        map levelRank levels @?= [1 .. length levels]
        map levelId (sortOn levelRank levels) @?= map levelId levels
        mapM_ (\l -> levelById (levelId l) @?= Just l) levels
    , testCase "every level answers sampled positions with complete legal moves (negative; search levels at 20 000 nodes)" $
        mapM_
          ( \l -> mapM_
              ( \(s, h) -> case chooseMove l 7 (bb s h) of
                  Nothing -> assertFailure (levelId l <> ": no move after " <> show h)
                  Just m -> either (\e -> assertFailure (levelId l <> ": " <> e <> " after " <> show h)) (const (pure ())) (checkComplete s h m)
              )
              randomSamples
          )
          -- legality does not depend on the budget; the random-play positions
          -- here are far denser than real games, so the budget is kept small
          [ case levelAlgorithm l of
              Search c -> l {levelAlgorithm = Search c {scNodes = 20000}}
              _ -> l
          | l <- levels
          ]
    , testGroup
        "seeded series on 10x8: each level beats the one below it"
        [ testCaseInfo (levelId weak <> " < " <> levelId strong <> marginNote weak strong) $ do
            (strongWins, n) <- playSeriesParallel strong weak Size10x8 seriesSeeds
            let summary = levelId strong <> " won " <> show strongWins <> " of " <> show n
            assertBool summary (strongWins >= requiredWins weak strong n)
            pure summary
        | (weak, strong) <- zip levels (drop 1 levels)
        ]
    ]

seriesSeeds :: [Int]
seriesSeeds = [1 .. 20]

-- | Wins the stronger level of a pair needs. The search levels must win
-- clearly (at least 70%), so a slim margin cannot pass for an ordering; the
-- older pairs keep "more than half". One exception: @strong@ over
-- @ab-retreat4@ needs only "more than half" (confirmed by the owner,
-- PR #62). The owner placed
-- @ab-retreat4@ by measured strength (issue #60), and @strong@ beats it 23
-- of 40, not 70%. The 40-game numbers are measured with @bot-tune match@
-- (@docs/engine.md@); the gate plays 20 to bound CI time. The last pair,
-- @strong < search-access@ (E26, Q1), keeps the 70% bar: on these seeds,
-- with @search-access@ as the first argument of 'playGame', it wins 15 of
-- 20 (14 needed). The gate is deterministic, but the margin is one game: a
-- change to either bot re-measures the pair before it touches the bar.
-- Since 2026-12-05 the top pair is @search-access < search-learned-g3@. It
-- needs only "more than half" too: the owner promoted the learned bot to
-- level 5 knowing it is not 70% stronger (it won 12 of 20 here, 11 needed;
-- 59 of 94 against @search-access:200000@ in the final tournament, E33).
-- The pair is a fact of the owner's decision, not of D27's bar, which
-- still holds for a future level 6.
requiredWins :: Level -> Level -> Int -> Int
requiredWins weak strong n = case (levelAlgorithm weak, levelAlgorithm strong) of
  (AlphaBetaRetreat _, _) -> n `div` 2 + 1
  (_, Search c) | isLearned c -> n `div` 2 + 1
  (_, Search _) -> (7 * n + 9) `div` 10
  _ -> n `div` 2 + 1

marginNote :: Level -> Level -> String
marginNote weak strong = case (levelAlgorithm weak, levelAlgorithm strong) of
  (AlphaBetaRetreat _, Search _) -> " (needs more than half, issue #60)"
  (_, Search c) | isLearned c -> " (needs more than half, owner's decision of 2026-12-05)"
  (_, Search _) -> " (needs 70%)"
  _ -> ""

isLearned :: SearchConfig -> Bool
isLearned c = case scEval c of
  LearnedEval _ -> True
  _ -> False

-- | 'playSeries', one thread per game (the suite runs with @-N@).
playSeriesParallel :: Level -> Level -> Size -> [Int] -> IO (Int, Int)
playSeriesParallel a b s seeds = do
  vars <- mapM (\seed -> do
    v <- newEmptyMVar
    _ <- forkIO (X.evaluate (fst (playSeries a b s [seed])) >>= putMVar v)
    pure v) seeds
  wins <- mapM takeMVar vars
  pure (sum wins, length seeds)

-- | Plays one game per seed between two levels, alternating who moves first.
-- Each game opens with four seeded random passes so the games differ. Returns
-- the first level's wins and the number of games. The games themselves are
-- 'PaperSoccer.Ladder.playGame', shared with the round robin.
playSeries :: Level -> Level -> Size -> [Int] -> (Int, Int)
playSeries a b s seeds = (length (filter id results), length results)
  where
    results = map (playGame a b s) seeds

searchOf :: Algorithm -> Maybe SearchConfig
searchOf (Search c) = Just c
searchOf _ = Nothing

-- | E08 (issues #37, #38): at an equal node budget, the search with the
-- trap-aware evaluation beats the search with the old one, and the fitted
-- weights beat the hand-picked ones. 40 games each, at 20 000 nodes so the
-- gate stays short.
evalSeries :: TestTree
evalSeries =
  testGroup
    "E08 the evaluation, at 20 000 nodes, 40 games"
    [ testCaseInfo (a <> " beats " <> b) $ do
        let la = maybe (error a) id (parseLevel a)
            lb = maybe (error b) id (parseLevel b)
        (wins, n) <- playSeriesParallel la lb Size10x8 [1 .. 40]
        let summary = a <> " won " <> show wins <> " of " <> show n
        assertBool summary (2 * wins > n)
        pure summary
    | (a, b) <- [("search:20000", "search-old:20000"), ("search:20000", "search-hand:20000")]
    ]

ladderTests :: TestTree
ladderTests =
  testGroup
    "E06-S02 the round robin"
    [ testCase "a small seeded ladder gives the same matrix twice, and a sane one" $ do
        let ls = take 2 levels
            seeds = [1, 2]
            m1 = roundRobin ls Size8x8 seeds
        -- the same games counted again, one by one, on several threads
        (fwd, back) <-
          (,) <$> parMapIO (\sd -> playGame (ls !! 0) (ls !! 1) Size8x8 sd) seeds
            <*> parMapIO (\sd -> grWinner (playGameRecord (ls !! 1) (ls !! 0) Size8x8 sd)) seeds
        m1 !! 0 !! 1 @?= length (filter id fwd) + length (filter (== Just False) back)
        m1 @?= roundRobin ls Size8x8 seeds
        length m1 @?= 2
        map length m1 @?= [2, 2]
        [m1 !! i !! i | i <- [0, 1]] @?= [0, 0]
        assertBool "more wins than games in a pair" (m1 !! 0 !! 1 + m1 !! 1 !! 0 <= 2 * length seeds)
        let elo = eloEstimates m1
        length elo @?= 2
        take 1 elo @?= [0]
    , testCase "Elo follows the win matrix (stronger row, higher Elo; even matrix, equal Elo)" $ do
        case (eloEstimates [[0, 2], [18, 0]], eloEstimates [[0, 10], [10, 0]]) of
          ([a, b], [c, d]) -> do
            assertBool "the level that won 18 of 20 rates higher" (b > a + 200)
            assertBool "an even pair rates equal" (abs (c - d) < 1)
          other' -> assertFailure ("unexpected shape " <> show other')
    , testCase "ad hoc levels parse (ab:D, mcts:N) and unknown ids do not (negative)" $ do
        fmap levelAlgorithm (parseLevel "mcts:10000") @?= Just (Mcts 10000)
        fmap levelAlgorithm (parseLevel "ab:3") @?= Just (AlphaBeta 3)
        fmap levelId (parseLevel "ab4") @?= Just "ab4"
        fmap levelId (parseLevel "nope") @?= Nothing
        fmap levelId (parseLevel "mcts:x") @?= Nothing
    ]
