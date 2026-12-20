-- | E49-S02 (issue #298): the search modifiers @+lmr:off@ and @+order:leaf@
-- of @bot-tune@ and the blind-spot diagnostic ("PaperSoccer.BlindSpots").
-- Level 5 itself must not change: its configuration keeps both shortcuts,
-- and the pinned moves and the bench reference checksums elsewhere in the
-- suite still hold.
module MoveOrderSpec (tests) where

import Data.Either (isLeft)
import Data.List (sortOn)
import Data.Maybe (isJust)
import PaperSoccer.BlindSpots
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), chooseMove, evaluate, learnedEval, levelById, levels, newGameLevel, searchOptions)
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.OpeningMatch (Budget (..), Step (..), resolveBudget)
import PaperSoccer.Search qualified as S
import PaperSoccer.SelfPlay (SearchModifier (..), resolveLevel, searchModifiers)
import PaperSoccer.Tournament (randomMoves)
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "search modifiers and blind spots (E49-S02)"
    [ parsingTests
    , levelFiveTests
    , searchTests
    , blindSpotTests
    ]

resolved :: String -> IO Level
resolved i = resolveLevel i >>= either (\e -> assertFailure e >> error e) pure

configOf :: Level -> SearchConfig
configOf l = case levelAlgorithm l of
  Search c -> c
  _ -> error (levelId l <> ": not a search level")

-- | Positions a few random complete moves into a game, as the tournaments'
-- starts are.
positions :: [B.Position]
positions = [snd (randomMoves r seed (B.newGame Size10x8)) | (r, seed) <- [(3, 1), (6, 2), (9, 3), (12, 4)]]

parsingTests :: TestTree
parsingTests =
  testGroup
    "parsing"
    [ testCase "trailing modifiers are split off in order; ids without them are left alone" $ do
        searchModifiers "search-learned-mlp:500000+lmr:off" @?= ("search-learned-mlp:500000", [LmrOff])
        searchModifiers "search-learned-mlp:500000+order:leaf" @?= ("search-learned-mlp:500000", [LeafOrder])
        searchModifiers "search-learned-mlp:500000+order:leaf+lmr:off" @?= ("search-learned-mlp:500000", [LeafOrder, LmrOff])
        searchModifiers "search-learned-mlp:500000" @?= ("search-learned-mlp:500000", [])
        searchModifiers "+lmr:off" @?= ("+lmr:off", [])
        searchModifiers "search-learned-mlp:250000+open:10:2000000" @?= ("search-learned-mlp:250000+open:10:2000000", [])
    , testCase "+lmr:off and +order:leaf change only their field; the id is kept whole" $ do
        base <- resolved "search-learned-mlp:500000"
        off <- resolved "search-learned-mlp:500000+lmr:off"
        leaf <- resolved "search-learned-mlp:500000+order:leaf"
        both <- resolved "search-learned-mlp:500000+lmr:off+order:leaf"
        levelId off @?= "search-learned-mlp:500000+lmr:off"
        levelId both @?= "search-learned-mlp:500000+lmr:off+order:leaf"
        levelAlgorithm off @?= Search (configOf base) {scReductions = False}
        levelAlgorithm leaf @?= Search (configOf base) {scLeafOrder = True}
        levelAlgorithm both @?= Search (configOf base) {scReductions = False, scLeafOrder = True}
        map levelRank [off, leaf, both] @?= [0, 0, 0]
    , testCase "a model file and other search families take them too" $ do
        l <- resolved "search-learned:3000@test/fixtures/mlp-1x64.json+lmr:off"
        scReductions (configOf l) @?= False
        a <- resolved "search-access:2000+order:leaf"
        scLeafOrder (configOf a) @?= True
        scEval (configOf a) @?= scEval (configOf (maybe (error "search-access") id (parseLevel "search-access:2000")))
    , testCase "refused: a modifier twice, a level without a search, an unknown base" $ do
        mapM_
          (\i -> resolveLevel i >>= \r -> assertBool (i <> " should be refused") (isLeft r))
          ["search-learned-mlp:500000+lmr:off+lmr:off", "ab:2+lmr:off", "mcts:100+order:leaf", "nonsense+lmr:off", "search-learned-mlp:x+lmr:off"]
    , testCase "a bare level id with a modifier is not public (rank 0)" $ do
        l <- resolved "search-learned-mlp+lmr:off"
        levelRank l @?= 0
        scReductions (configOf l) @?= False
    , testCase "with an opening budget the modifiers come first" $ do
        b <- resolveBudget "search-learned-mlp:250000+lmr:off+open:10:2000000"
        case b of
          Left e -> assertFailure e
          Right bu -> do
            buOpening bu @?= Just (10, 2000000)
            scReductions (configOf (buLevel bu)) @?= False
            scNodes (configOf (buLevel bu)) @?= 250000
        r <- resolveBudget "search-learned-mlp:250000+open:10:2000000+lmr:off"
        assertBool "the modifier after +open is refused" (isLeft r)
    , testCase "the server's resolvers do not know them" $ do
        fmap levelId (parseLevel "search-learned-mlp:500000+lmr:off") @?= Nothing
        fmap levelId (newGameLevel "search-learned-mlp+lmr:off") @?= Nothing
    ]

levelFiveTests :: TestTree
levelFiveTests =
  testGroup
    "level 5 is unchanged"
    [ testCase "every level and every plain id keeps late-move reductions and the old order" $ do
        let cs = [c | Level {levelAlgorithm = Search c} <- levels]
        assertBool "two search levels" (length cs == 2)
        mapM_ (\c -> (scReductions c, scLeafOrder c) @?= (True, False)) cs
        l <- resolved "search-learned-mlp:500000"
        (scReductions (configOf l), scLeafOrder (configOf l)) @?= (True, False)
    , testCase "level 5's search options: reductions on, moves ordered by evaluate" $ do
        let c = configOf (maybe (error "level 5") id (levelById "search-learned-mlp"))
            o = searchOptions c 1000
        S.soReductions o @?= True
        mapM_ (\p -> orderOf (S.staticOrder o (B.toMove p)) p @?= orderOf (S.staticOrder (S.defaultOptions evaluate 1) (B.toMove p)) p) positions
    ]
  where
    orderOf f p = map (B.stateKey . snd) (f (S.genMoves (S.moves p)))

searchTests :: TestTree
searchTests =
  testGroup
    "the variants' search"
    [ testCase "+lmr:off is the search with soReductions off, +order:leaf the one ordered by the leaves" $ do
        base <- resolved "search-learned-mlp:3000"
        off <- resolved "search-learned-mlp:3000+lmr:off"
        leaf <- resolved "search-learned-mlp:3000+order:leaf"
        let c = configOf base
            plainO = searchOptions c 3000
            ev = learnedEval Mlp.releaseModel
        mapM_
          ( \p -> do
              S.iterations (searchOptions (configOf off) 3000) p @?= S.iterations plainO {S.soReductions = False} p
              S.iterations (searchOptions (configOf leaf) 3000) p @?= S.iterations plainO {S.soOrder = ev} p
          )
          positions
    , testCase "the modifiers change the search somewhere, and each variant is deterministic" $ do
        base <- resolved "search-learned-mlp:20000"
        off <- resolved "search-learned-mlp:20000+lmr:off"
        leaf <- resolved "search-learned-mlp:20000+order:leaf"
        let its l p = S.iterations (searchOptions (configOf l) 20000) p
        assertBool "+lmr:off searches differently" (any (\p -> its off p /= its base p) positions)
        assertBool "+order:leaf searches differently" (any (\p -> its leaf p /= its base p) positions)
        -- resolved again, independently: the same moves
        off' <- resolved "search-learned-mlp:20000+lmr:off"
        leaf' <- resolved "search-learned-mlp:20000+order:leaf"
        mapM_ (\p -> do chooseMove off 7 p @?= chooseMove off' 7 p; chooseMove leaf 7 p @?= chooseMove leaf' 7 p) positions
    ]

blindSpotTests :: TestTree
blindSpotTests =
  testGroup
    "the diagnostic"
    [ testCase "orderRank follows staticOrder by evaluate from 1" $ do
        let p = positions !! 1
            pl = B.toMove p
            ms = S.genMoves (S.moves p)
            ranked = sortOn snd [(m, orderRank evaluate pl p m) | (m, _) <- ms]
        map snd ranked @?= map Just [1 .. length ms]
        fmap fst (take 1 ranked) @?= map fst (take 1 (S.staticOrder (S.defaultOptions evaluate 1) pl ms))
    , testCase "lastOwnSteps keeps one side's last k calls with a move, in order" $ do
        lvl <- resolved "search-learned-mlp:100"
        let st k a mv = Step k a lvl (B.newGame Size10x8) mv
            steps = [st 0 True (Just []), st 1 False (Just []), st 2 True (Just []), st 3 False (Just []), st 4 True Nothing]
        map stK (lastOwnSteps True 1 steps) @?= [2]
        map stK (lastOwnSteps True 5 steps) @?= [0, 2]
        map stK (lastOwnSteps False 1 steps) @?= [3]
    , testCase "probe replays the level's move; a deep search equal to the level agrees with it" $ do
        l <- resolved "search-learned-mlp:3000"
        let c = configOf l
        mapM_
          ( \p -> do
              Just m <- pure (chooseMove l 0 p)
              Just r <- pure (probe c c p m)
              prReplayed r @?= True
              prDiffer r @?= False
              prDeepMove r @?= m
              prRefutation r @?= Nothing
              prFirstCut r @?= False
          )
          positions
    , testCase "where the deep move differs, the refutation, its rank and both variants are filled; deterministic" $ do
        l <- resolved "search-learned-mlp:2000"
        deep <- resolved "search-learned-mlp:40000+lmr:off"
        let c = configOf l
            probes = [(p, r) | p <- positions, Just m <- [chooseMove l 0 p], Just r <- [probe c (configOf deep) p m]]
        assertBool "some position differs" (any (prDiffer . snd) probes)
        mapM_
          ( \(p, r) -> do
              probe c (configOf deep) p (prPlayed r) @?= Just r
              if prDiffer r
                then do
                  assertBool "played value" (isJust (prPlayedValue r))
                  assertBool "deep rank" (isJust (prDeepRank r))
                  assertBool "variants" (isJust (prNoLmr r) && isJust (prLeafOrder r))
                  assertBool "refutation rank" (isJust (prRefutation r) == isJust (prRefRank r))
                else prNoLmr r @?= Nothing
          )
          probes
    , testCase "a row has the header's columns" $ do
        l <- resolved "search-learned-mlp:2000"
        deep <- resolved "search-learned-mlp:40000+lmr:off"
        p : _ <- pure positions
        Just m <- pure (chooseMove l 0 p)
        Just r <- pure (probe (configOf l) (configOf deep) p m)
        length (splitOn (renderProbe p 1 "a" "b" 3 r)) @?= length (splitOn probeHeader)
    ]
  where
    splitOn s = case break (== ',') s of
      (a, []) -> [a]
      (a, _ : rest) -> a : splitOn rest
