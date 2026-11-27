-- | E03 acceptance criteria (issues #13, #14): the bot answers with legal,
-- complete moves, takes a win in reach, avoids own goals, and stronger levels
-- beat weaker ones in a seeded series (R11).
module BotSpec (tests, playSeries) where

import Control.Concurrent (forkIO, newEmptyMVar, putMVar, takeMVar)
import Control.Exception qualified as X
import Data.List (sortOn)
import Data.Maybe (isJust)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Engine (readable)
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
    [ testCase "levels: depth-2 alpha-beta first, deeper alpha-beta and MCTS, ordered by rank (R11)" $ do
        map levelAlgorithm (take 1 levels) @?= [AlphaBeta 2]
        assertBool "a deeper alpha-beta level" (any (\l -> case levelAlgorithm l of AlphaBeta d -> d > 2; _ -> False) levels)
        assertBool "an MCTS level" (any (\l -> case levelAlgorithm l of Mcts _ -> True; _ -> False) levels)
        map levelRank levels @?= [1 .. length levels]
        map levelId (sortOn levelRank levels) @?= map levelId levels
        mapM_ (\l -> levelById (levelId l) @?= Just l) levels
    , testCase "every level answers sampled positions with complete legal moves (negative)" $
        mapM_
          ( \l -> mapM_
              ( \(s, h) -> case chooseMove l 7 (bb s h) of
                  Nothing -> assertFailure (levelId l <> ": no move after " <> show h)
                  Just m -> either (\e -> assertFailure (levelId l <> ": " <> e <> " after " <> show h)) (const (pure ())) (checkComplete s h m)
              )
              ([(Size10x8, h) | h <- samplePositions Size10x8 41 6] <> [(Size8x8, h) | h <- samplePositions Size8x8 43 6])
          )
          levels
    , testGroup
        "seeded series on 10x8: each level beats the one below it"
        [ testCaseInfo (levelId weak <> " < " <> levelId strong) $ do
            (strongWins, n) <- playSeriesParallel strong weak Size10x8 seriesSeeds
            let summary = levelId strong <> " won " <> show strongWins <> " of " <> show n
            assertBool summary (2 * strongWins > n)
            pure summary
        | (weak, strong) <- zip levels (drop 1 levels)
        ]
    ]

seriesSeeds :: [Int]
seriesSeeds = [1 .. 20]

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
-- the first level's wins and the number of games.
playSeries :: Level -> Level -> Size -> [Int] -> (Int, Int)
playSeries a b s seeds = (length (filter id results), length results)
  where
    results = map one seeds
    one seed =
      let aFirst = even seed
          start = opening seed (4 :: Int) (B.newGame s)
          final = play seed start (0 :: Int)
          aSeat = if aFirst then First else Second
       in fmap winner (B.ending final) == Just aSeat
      where
        play sd p n
          | isJust (B.ending p) || n > 300 = p
          | otherwise =
              let lvl = if (B.toMove p == First) == even seed then a else b
               in case chooseMove lvl (sd * 1000 + n) p of
                    Nothing -> p
                    Just m -> play sd (foldl (flip B.passUnchecked) p m) (n + 1)
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)
