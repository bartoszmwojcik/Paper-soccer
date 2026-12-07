-- | Creator mode's catalogue (spec
-- @.ai/specs/2026-11-29-creator-mode-bot-catalogue.md@): E13-S01 (issue
-- #71) the @ab-trap:D@ and @ab-guard:D@ levels; E13-S02 (issue #72) the
-- catalogue of every bot under its documented id. No strength assertions
-- here: strength is measured with @bot-tune@ and recorded in
-- @docs/engine.md@.
module CatalogueSpec (tests) where

import Data.List (isInfixOf, isPrefixOf)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Ladder (catalogueLevel, parseLevel)
import RetreatSpec (allConcede, oneSafe, oneSafeMove, pastTheBeam)
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "creator mode: the bot catalogue (E13)"
    [ trapGuardTests
    , catalogueTests
    ]

bb :: Size -> [Direction] -> B.Position
bb s ds = either (error . show) id (B.replay s ds)

level :: String -> IO Level
level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)

trapGuardTests :: TestTree
trapGuardTests =
  testGroup
    "E13-S01 ab-trap:D and ab-guard:D"
    [ testCase "parse; malformed ids do not (negative)" $ do
        fmap levelAlgorithm (parseLevel "ab-trap:4") @?= Just (AlphaBetaTrap 4)
        fmap levelAlgorithm (parseLevel "ab-guard:4") @?= Just (AlphaBetaGuard 4)
        fmap levelAlgorithm (parseLevel "ab-trap:2") @?= Just (AlphaBetaTrap 2)
        fmap levelId (parseLevel "ab-trap:x") @?= Nothing
        fmap levelId (parseLevel "ab-guard:") @?= Nothing
        fmap levelId (parseLevel "ab-trap") @?= Nothing
    , testCase "guardOnly scores every open position 0, ended ones +-1 000 000" $ do
        guardOnly First (bb Size10x8 []) @?= 0
        guardOnly Second (bb Size10x8 [N, E, S, SW]) @?= 0
        let won = bb Size10x8 [N, N, N, N, N, N]
        fmap winner (B.ending won) @?= Just First
        (guardOnly First won, guardOnly Second won) @?= (1000000, -1000000)
        (trapAware First won, trapAware Second won) @?= (1000000, -1000000)
    , testCase "trapAware is zero-sum on open positions" $
        mapM_
          (\h -> let p = bb Size10x8 h in trapAware First p @?= negate (trapAware Second p))
          [[], [N, E, S, SW], oneSafe]
    , testCase "never pick a conceding move when a safe one exists (the guard)" $
        mapM_
          ( \(i, h, safe) -> do
              lvl <- level i
              mapM_ (\seed -> chooseMove lvl seed (bb Size10x8 h) @?= Just safe) [1, 2, 3]
          )
          [ (i, h, safe)
          | i <- ["ab-trap:1", "ab-trap:4", "ab-guard:1", "ab-guard:4"]
          , (h, safe) <- [(oneSafe, oneSafeMove), (pastTheBeam, [SE, SW])]
          ]
    , testCase "still answer when every move concedes (negative)" $
        mapM_
          ( \i -> do
              lvl <- level i
              let m = chooseMove lvl 1 (bb Size10x8 allConcede)
              assertBool (i <> " answered " <> show m) (m `elem` [Just [NE], Just [SE]])
          )
          ["ab-trap:4", "ab-guard:4"]
    , testCase "are deterministic and answer legal complete moves" $
        mapM_
          ( \(i, h) -> do
              lvl <- level i
              let p = bb Size10x8 h
                  m = chooseMove lvl 5 p
              m @?= chooseMove lvl 5 p
              assertBool (i <> ": " <> show m <> " is not a complete move") (maybe False (`elem` map fst (completeMoves p)) m)
          )
          [(i, h) | i <- ["ab-trap:4", "ab-guard:4"], h <- [[], [N, E, S, SW]]]
    ]

catalogueTests :: TestTree
catalogueTests =
  testGroup
    "E13-S02 the catalogue"
    [ testCase "every catalogue id resolves to a level under the same id" $
        mapM_
          (\e -> fmap levelId (catalogueLevel (ceId e)) @?= Just (ceId e))
          catalogue
    , testCase "ids are unique and every entry has a description" $ do
        let ids = map ceId catalogue
        length ids @?= length (foldr (\x acc -> if x `elem` acc then acc else x : acc) [] ids)
        mapM_ (\e -> assertBool (ceId e <> ": no description") (not (null (ceDescription e)))) catalogue
    , testCase "the public group is exactly the public levels, by rank, first" $ do
        map ceId (takeWhile ((== GroupPublic) . ceGroup) catalogue) @?= map levelId levels
        map ceId (filter ((== GroupPublic) . ceGroup) catalogue) @?= map levelId levels
        mapM_ (\l -> catalogueLevel (levelId l) @?= Just l) levels
    , testCase "the groups hold exactly the ids of C2, in the order public, classic, experiment, rejected (E27, C1, C2)" $ do
        let inGroup g = [ceId e | e <- catalogue, ceGroup e == g]
        map groupName [minBound .. maxBound] @?= ["public", "classic", "experiment", "rejected"]
        -- the groups come one after another, in that order
        map ceGroup catalogue @?= concatMap (\g -> replicate (length (inGroup g)) g) [minBound .. maxBound]
        inGroup GroupPublic @?= ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-mlp"]
        inGroup GroupClassic @?= ["search-learned-mlp-g3:200000", "search-learned-mlp:200000", "search-learned-g3:200000", "search-access:200000", "ab-phase:4", "ab-access:4", "search:200000", "ab-trap:4", "ab-guard:4", "ab-progress:4", "ab-retreat:4"]
        inGroup GroupExperiment @?= ["search-phase:200000", "search-learned:200000"]
        inGroup GroupRejected
          @?= ["strong", "master", "master:200000", "mcts", "ab:3", "ab:5", "mcts:5000", "mcts:10000", "ab-retreat:2", "ab-retreat:5", "mcts-retreat:5000", "search:20000", "search-hand:20000", "search-old:200000"]
        fmap levelAlgorithm (catalogueLevel "mcts") @?= Just (Mcts 3000)
    , testCase "no id was lost or renamed: every earlier id, the four new ones and ab-retreat:4 parse and are listed (C3)" $
        mapM_
          (\i -> do
              fmap levelId (catalogueLevel i) @?= Just i
              assertBool (i <> " is not in the catalogue") (i `elem` map ceId catalogue))
          ( [ "ab2", "ab4", "ab-retreat4", "strong", "master", "mcts", "ab:3", "ab:5", "mcts:5000", "mcts:10000", "ab-retreat:2", "ab-retreat:5"
            , "mcts-retreat:5000", "search:20000", "search-hand:20000", "search-old:200000", "master:200000", "ab-trap:4", "ab-guard:4", "ab-phase:4", "ab-access:4" ]
              <> ["ab-progress:4", "search:200000", "search-access:200000", "search-phase:200000", "ab-retreat:4"]
          )
    , testCase "a classic entry names its tournament Elo; a rejected one says why in one line (C4)" $ do
        mapM_
          (\e -> case ceGroup e of
              GroupClassic | ceId e `notElem` ["ab-progress:4", "ab-retreat:4"] ->
                assertBool (ceId e <> ": no Elo") ("tournament Elo" `isInfixOf` ceDescription e)
              GroupClassic -> assertBool (ceId e <> ": not marked as outside the tournament") ("not in the tournament" `isInfixOf` ceDescription e)
              GroupRejected -> case lookup (ceId e) rejectedReasons of
                Just r -> assertBool (ceId e <> ": the reason " <> show r <> " is missing") (r `isInfixOf` ceDescription e && '\n' `notElem` ceDescription e)
                Nothing -> assertFailure (ceId e <> ": no pinned reason")
              _ -> pure ())
          catalogue
    , testCase "the classic and experiment ids play by their counts, the public twins keep their bounds (C2, negative)" $ do
        fmap levelAlgorithm (catalogueLevel "search-access:200000") @?= fmap levelAlgorithm (levelById "search-access")
        fmap levelAlgorithm (catalogueLevel "search:200000") @?= fmap levelAlgorithm (catalogueLevel "strong")
        fmap levelAlgorithm (catalogueLevel "search-learned-g3:200000") @?= fmap levelAlgorithm (newGameLevel "search-learned-g3")
        fmap levelAlgorithm (catalogueLevel "search-learned-mlp:200000") @?= fmap levelAlgorithm (levelById "search-learned-mlp")
        fmap levelAlgorithm (catalogueLevel "ab-progress:4") @?= fmap levelAlgorithm (levelById "ab4")
        fmap levelAlgorithm (catalogueLevel "ab-retreat:4") @?= fmap levelAlgorithm (levelById "ab-retreat4")
        -- the count twins are not public levels, so the server plays them by counts
        mapM_ (\i -> fmap levelRank (catalogueLevel i) @?= Just 0) ["search-access:200000", "search:200000", "ab-progress:4", "ab-retreat:4", "search-phase:200000", "search-learned:200000", "search-learned-g3:200000", "search-learned-mlp:200000", "search-learned-mlp-g3:200000"]
        mapM_ (\i -> fmap levelRank (catalogueLevel i) @?= fmap levelRank (levelById i)) ["search-access", "search-learned-mlp", "ab4", "ab-retreat4"]
        -- strong left the public list (2026-12-05): rank 0, played by its counts
        fmap levelRank (catalogueLevel "strong") @?= Just 0
        levelById "strong" @?= Nothing
    , testCase "an id parseLevel knows but the catalogue does not list is rejected (C4, negative)" $ do
        fmap levelId (parseLevel "ab:7") @?= Just "ab:7"
        catalogueLevel "ab:7" @?= Nothing
        catalogueLevel "ab-trap:3" @?= Nothing
        catalogueLevel "nope" @?= Nothing
        catalogueLevel "" @?= Nothing
    , testCase "every catalogue id is a row of the table in docs/engine.md (C5)" $ do
        doc <- readFile "docs/engine.md"
        let rows = filter ("| `" `isPrefixOf`) (lines doc)
        mapM_
          (\e -> assertBool (ceId e <> " is not documented") (any (("| `" <> ceId e <> "` |") `isPrefixOf`) rows))
          catalogue
    ]

-- | Why each rejected bot is set aside (C4), pinned so a description cannot
-- lose its reason.
rejectedReasons :: [(String, String)]
rejectedReasons =
  [ ("strong", "superseded by search-access and the learned level 5")
  , ("master", "superseded by search-access")
  , ("master:200000", "superseded by search-access")
  , ("mcts", "superseded by ab-retreat4 and strong")
  , ("ab:3", "odd depth")
  , ("ab:5", "not measured against the tournament set")
  , ("mcts:5000", "superseded by the search")
  , ("mcts:10000", "superseded by strong")
  , ("ab-retreat:2", "fallback depth")
  , ("ab-retreat:5", "up to 36 s per move")
  , ("mcts-retreat:5000", "lost to its twin mcts:5000 8 of 20")
  , ("search:20000", "superseded by search:200000")
  , ("search-hand:20000", "lost to the fitted weights")
  , ("search-old:200000", "lost to the trap-aware evaluation")
  ]
