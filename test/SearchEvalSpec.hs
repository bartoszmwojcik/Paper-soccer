-- | E25-S01 (issue #104): the search with the evaluations of @ab-phase@ and
-- @ab-access@ at its leaves, @search-phase:N@ and @search-access:N@ (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, B1–B3). They
-- parse like @search-old:N@, play deterministically at a fixed budget,
-- answer with legal complete moves, and really use their evaluation at the
-- leaves. The levels that existed before keep their moves (negative).
module SearchEvalSpec (tests) where

import BotSpec (bb, checkComplete, pinnedGame, randomSamples)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.Search qualified as S
import Test.Tasty
import Test.Tasty.HUnit

level :: String -> Level
level i = maybe (error ("no level " <> i)) id (parseLevel i)

-- | The search configuration of an ad hoc search id.
searchAt :: Int -> SearchEval -> Maybe Algorithm
searchAt n e = Just (Search SearchConfig {scTimeMs = 1000, scNodes = n, scSolver = False, scEval = e, scReductions = True, scLeafOrder = False})

-- | The move of the plain search with @leaf@ at the leaves and the old score
-- for move order, at @n@ nodes: what a search level with that evaluation
-- must play.
searchWith :: S.Evaluator -> Int -> B.Position -> Maybe Move
searchWith leaf n p = fmap S.itMove (S.bestAtBudget ((S.defaultOptions leaf n) {S.soOrder = evaluate}) p)

tests :: TestTree
tests =
  testGroup
    "E25-S01 search-phase:N and search-access:N (B1-B3)"
    [ testCase "they parse to the search with the phase-aware and the goal-access evaluation (B2)" $ do
        fmap levelAlgorithm (parseLevel "search-access:200000") @?= searchAt 200000 (AccessEval defaultAccess)
        fmap levelAlgorithm (parseLevel "search-phase:200000") @?= searchAt 200000 (PhaseEval defaultPhase)
        fmap levelAlgorithm (parseLevel "search-access:20000") @?= searchAt 20000 (AccessEval defaultAccess)
        fmap levelId (parseLevel "search-access:200000") @?= Just "search-access:200000"
    , testCase "the bare search-access is the public level 4 (E26; 2026-12-05), search-access:200000 its count twin" $ do
        fmap levelRank (parseLevel "search-access") @?= Just 4
        fmap levelAlgorithm (parseLevel "search-access") @?= fmap levelAlgorithm (parseLevel "search-access:200000")
    , testCase "malformed budgets and the bare search-phase do not parse (negative)" $
        mapM_ (\i -> fmap levelId (parseLevel i) @?= Nothing) ["search-access:x", "search-phase:", "search-phase"]
    , testCase "the same position and budget give the same move, whatever the seed (determinism, pinned)" $
        mapM_
          ( \(k, ms) -> do
              let p = bb Size10x8 (take k pinnedGame)
              map (\i -> chooseMove (level i) 1 p) ["search-access:20000", "search-phase:20000"] @?= map Just ms
              map (\i -> chooseMove (level i) 7 p) ["search-access:20000", "search-phase:20000"] @?= map Just ms
          )
          [ (0, [[SE], [S]])
          , (24, [[S], [S]])
          , (60, [[E, NW, NE, S, E], [E, NW, NE, SE]])
          ]
    , testCase "they answer sampled positions on both sizes with complete legal moves" $
        mapM_
          ( \(i, (s, h)) -> case chooseMove (level i) 7 (bb s h) of
              Nothing -> assertFailure (i <> ": no move after " <> show h)
              Just m -> either (\e -> assertFailure (i <> ": " <> e <> " after " <> show h)) (const (pure ())) (checkComplete s h m)
          )
          [(i, sh) | i <- ["search-access:20000", "search-phase:20000"], sh <- randomSamples]
    , testCase "each plays its own evaluation's move where the evaluations disagree (B1)" $
        -- the empty board and a middle position of the pinned game, where the
        -- trap-aware, goal-access and phase-aware leaves choose three
        -- different moves at 20 000 nodes
        mapM_
          ( \(k, (trap', access', phase')) -> do
              let p = bb Size10x8 (take k pinnedGame)
                  access = searchWith (accessEval defaultAccess) 20000 p
                  phase = searchWith (phaseAware defaultPhase) 20000 p
                  trap = chooseMove (level "search:20000") 1 p
              -- the three searches really differ here
              (trap, access, phase) @?= (Just trap', Just access', Just phase')
              chooseMove (level "search-access:20000") 1 p @?= access
              chooseMove (level "search-phase:20000") 1 p @?= phase
          )
          [ (0, ([NE], [SE], [S]))
          , (60, ([NW, NW, SW, W], [E, NW, NE, S, E], [E, NW, NE, SE]))
          ]
    , testCase "strong, search-old:20000 and search:20000 keep their moves on the pinned positions (negative)" $
        mapM_
          ( \(k, ms) ->
              let p = bb Size10x8 (take k pinnedGame)
               in map (\i -> chooseMove (level i) 1 p) ["strong", "search-old:20000", "search:20000"] @?= map Just ms
          )
          pinnedSearchMoves
    ]

-- | The moves @strong@, @search-old:20000@ and @search:20000@ chose at seed 1
-- before the new evaluators were added (measured on @b537890@, the code of
-- the base @f1682da@), at the
-- pinned positions of 'BotSpec.pinnedMoves'.
pinnedSearchMoves :: [(Int, [Move])]
pinnedSearchMoves =
  [ (0, [[N], [N], [NE]])
  , (8, [[N], [SE], [NE]])
  , (24, [[NW], [N], [NW]])
  , (56, [[NE, N, SW, SE, W, NW, NW, SW, S, W, W, NE], [N, E, SW, SE, S, E], [E, NW, NE, S, W, SW, E, NW, NW, SW, S, W, W, NE]])
  , (99, [[N, NW, SW, NW], [N, NW, SW, NW], [N, NW, SW, NW]])
  ]
