{-# LANGUAGE OverloadedStrings #-}

-- | The web API contract (@docs/api.md@, E04-S01-T02, issue #19), exercised
-- through the real WAI application. Covers the server side of the E04
-- stories: start a game with a size and level, pass by point, bot replies,
-- rejected passes leave the game unchanged, and endings.
module ApiSpec (tests) where

import Data.List (nub, sort)
import Data.Aeson (Value (..), decode, encode, object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString.Lazy qualified as BL
import Data.Foldable (toList)
import Data.Maybe (fromMaybe)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Network.HTTP.Types (Method, methodGet, methodPost)
import Network.Wai (Application, requestMethod)
import Network.Wai.Test
import PaperSoccer.Api (GameRecord (..), defaultNewGame, gameJson, pureThinker, startGame)
import PaperSoccer.Bot (Algorithm (..), CatalogueEntry (..), Level (..), catalogue, chooseMove, groupName)
import PaperSoccer.Board
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Creator (creatorThink, fallbackLevel, isPublicLevel)
import PaperSoccer.Ladder (catalogueLevel)
import PaperSoccer.Readable qualified as R
import PaperSoccer.Server (Build (..), Operator (..), app, findBuild, findEngine, loadOperator, newCreatorStoreWith, newStoreWith, withBuild, withEngine, withOperator)
import Numeric (readHex)
import Control.Concurrent (forkIO, newEmptyMVar, putMVar, takeMVar, tryReadMVar)
import Data.IORef (newIORef, readIORef, writeIORef)
import System.Timeout (timeout)
import Data.Maybe (isJust, isNothing)
import System.Directory (createDirectoryIfMissing, getTemporaryDirectory)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests = testGroup "web API" [baseTests, creatorOffTests, creatorTests, seriesTests, matchSeriesTests, engineTests, buildTests, operatorTests, trainingTests, heldTests, rematchWireTests]

baseTests :: TestTree
baseTests = withResource setup (const (pure ())) $ \getApp ->
  testGroup
    "web API (E04, docs/api.md)"
    [ testCase "config lists exactly 10x8 and 8x8 and the levels by rank (R05, R11)" $ do
        a <- getApp
        (code, v) <- call a methodGet "/api/v1/config" Nothing
        code @?= 200
        map (str "id") (arr "sizes" v) @?= ["10x8", "8x8"]
        map (num "rank") (arr "levels" v) @?= [1 .. length (arr "levels" v)]
        str "first" (obj "defaults" v) @?= "human"
    , testCase "config: the five public levels (E14, E26, 2026-12-05): ab2 and ab4 alpha-beta, ab-retreat4 alpha-beta with the retreat evaluation, search-access and search-learned-mlp searches with a time limit and their evaluations (R11, R11a, issue #60, P2)" $ do
        a <- getApp
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        arr "levels" v
          @?= [ object ["id" .= ("ab2" :: Text), "rank" .= (1 :: Int), "algorithm" .= ("alpha-beta" :: Text), "depth" .= (2 :: Int)]
              , object ["id" .= ("ab4" :: Text), "rank" .= (2 :: Int), "algorithm" .= ("alpha-beta" :: Text), "depth" .= (4 :: Int)]
              , object ["id" .= ("ab-retreat4" :: Text), "rank" .= (3 :: Int), "algorithm" .= ("alpha-beta" :: Text), "depth" .= (4 :: Int), "evaluation" .= ("retreat" :: Text)]
              , object ["id" .= ("search-access" :: Text), "rank" .= (4 :: Int), "algorithm" .= ("search" :: Text), "timeMs" .= (1000 :: Int), "evaluation" .= ("goal-access" :: Text)]
              , object ["id" .= ("search-learned-mlp" :: Text), "rank" .= (5 :: Int), "algorithm" .= ("search" :: Text), "timeMs" .= (1000 :: Int), "evaluation" .= ("learned" :: Text)]
              ]
    , testCase "a game against mcts, no longer a public level, is rejected (E14, negative)" $ do
        a <- getApp
        (code, _) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("mcts" :: Text)]))
        code @?= 400
    , testCase "a game against strong, no longer a public level, is rejected (2026-12-05, negative)" $ do
        a <- getApp
        (code, _) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("strong" :: Text)]))
        code @?= 400
    , testCase "search-learned-g3, level 5 until D38, still starts a game but is not listed (deprecated after v0.1.0)" $ do
        a <- getApp
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("search-learned-g3" :: Text)]))
        code @?= 201
        str "level" g @?= "search-learned-g3"
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        assertBool "listed" ("search-learned-g3" `notElem` map (str "id") (arr "levels" v))
    , testCase "a game against search-learned-mlp starts and the bot answers with a complete move (R11a)" $ do
        a <- getApp
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("search-learned-mlp" :: Text), "first" .= ("bot" :: Text)]))
        code @?= 201
        str "level" g @?= "search-learned-mlp"
        assertBool "the bot moved" (not (null (arr "botMove" g)))
        str "turn" g @?= "human"
    , testCase "while the bot thinks in one game, another game answers at once (R11d)" $ do
        dir <- testWebDir
        started <- newEmptyMVar
        release <- newEmptyMVar
        let think l seed p
              | levelId l == "ab4" = putMVar started () >> takeMVar release >> pure (chooseMove l seed p)
              | otherwise = pure (chooseMove l seed p)
        store <- newStoreWith think
        let a = app store dir
            start lvl = do
              (c, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= (lvl :: Text)]))
              c @?= 201
              pure g
            firstTarget g = case arr "legal" g of
              (t : _) -> point t
              [] -> error "no legal target"
        ga <- start "ab4"
        gb <- start "ab2"
        doneA <- newEmptyMVar
        -- the first pass from the centre lands on a free point, so the bot of game A starts thinking
        _ <- forkIO (pass a ga (firstTarget ga) >>= putMVar doneA)
        takeMVar started
        rb <- timeout 5000000 (pass a gb (firstTarget gb))
        assertBool "game B waited for game A's bot" (isJust rb)
        fmap fst rb @?= Just 200
        stillThinking <- tryReadMVar doneA
        assertBool "game A answered before its bot finished" (isNothing stillThinking)
        putMVar release ()
        (codeA, gA') <- takeMVar doneA
        codeA @?= 200
        assertBool "game A's bot moved" (not (null (arr "botMove" gA')))
    , testCase "a new game starts at the centre with the human to move (R01, D01: no login)" $ do
        a <- getApp
        mapM_
          ( \(size, ball) -> do
              (code, g) <- call a methodPost "/api/v1/games" (Just (object ["size" .= (size :: Text), "level" .= ("ab2" :: Text)]))
              code @?= 201
              str "id" (obj "size" g) @?= size
              point (obj "ball" g) @?= ball
              str "turn" g @?= "human"
              length (arr "legal" g) @?= 8
              arr "passes" g @?= []
              field "result" g @?= Null
          )
          [("10x8", (4, 5)), ("8x8", (4, 4))]
    , testCase "an unknown board size is rejected (R05, negative)" $ do
        a <- getApp
        (code, e) <- call a methodPost "/api/v1/games" (Just (object ["size" .= ("9x9" :: Text)]))
        code @?= 400
        str "code" (obj "error" e) @?= "bad-request"
        (code2, _) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("nope" :: Text)]))
        code2 @?= 400
    , testCase "a pass to a free point ends the move and the bot answers (R02, R03)" $ do
        a <- getApp
        g <- newGame a "10x8" "human"
        (code, g') <- pass a g (4, 4)
        code @?= 200
        let bot = arr "botMove" g'
        assertBool "the bot played" (not (null bot))
        mapM_ (\p -> str "by" p @?= "bot") bot
        str "turn" g' @?= "human"
        length (arr "passes" g') @?= 1 + length bot
        point (obj "to" (last bot)) @?= point (obj "ball" g')
    , testCase "a bounce keeps the turn and is shown as inMove (R03)" $ do
        a <- getApp
        g <- newGame a "10x8" "human"
        -- walk to the left side: the bot moves in between, so find a side
        -- point among the legal targets after the first move instead
        (_, g1) <- pass a g (3, 5)
        let ballX = fst (point (obj "ball" g1))
            targets = map point (arr "legal" g1)
            occupied = [t | t <- targets, t `elem` touched g1 || fst t == 0 || fst t == 8]
        case occupied of
          [] -> pure () -- no bounce reachable in this game; covered by the engine tests
          (t : _) -> do
            (code, g2) <- pass a g1 t
            code @?= 200
            str "turn" g2 @?= "human"
            field "inMove" g2 @?= Bool True
            arr "botMove" g2 @?= []
        assertBool "ball on the board" (ballX >= 0 && ballX <= 8)
    , testCase "a rejected pass changes nothing (R02, negative)" $ do
        a <- getApp
        g <- newGame a "10x8" "human"
        (c1, e1) <- pass a g (6, 5)
        c1 @?= 409
        str "reason" (obj "error" e1) @?= "not-neighbour"
        (_, g') <- call a methodGet (gameUrl g) Nothing
        arr "passes" g' @?= []
        -- a used segment: pass back along the bot's last pass is impossible
        (_, g2) <- pass a g (4, 4)
        let lastPass = last (arr "passes" g2)
        if point (obj "to" lastPass) == point (obj "ball" g2) && neighbour (point (obj "from" lastPass)) (point (obj "ball" g2))
          then do
            (c3, e3) <- pass a g2 (point (obj "from" lastPass))
            c3 @?= 409
            str "reason" (obj "error" e3) @?= "segment-used"
            (_, g3) <- call a methodGet (gameUrl g) Nothing
            length (arr "passes" g3) @?= length (arr "passes" g2)
          else pure ()
    , testCase "malformed pass bodies are rejected" $ do
        a <- getApp
        g <- newGame a "10x8" "human"
        (c1, _) <- callRaw a methodPost (gameUrl g <> "/passes") "not json"
        c1 @?= 400
        (c2, _) <- call a methodPost (gameUrl g <> "/passes") (Just (object ["to" .= ("x" :: Text)]))
        c2 @?= 400
    , testCase "when the bot moves first its move is in the response" $ do
        a <- getApp
        g <- newGame a "8x8" "bot"
        str "human" g @?= "second"
        assertBool "bot moved" (not (null (arr "botMove" g)))
        str "turn" g @?= "human"
    , testCase "a game played to its end has a result, no turn and no legal points (R06, N01)" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        final <- playUntilOver a g
        let r = field "result" final
        assertBool "the game ended" (r /= Null)
        assertBool "a known kind" (str "kind" r `elem` ["goal", "own-goal", "stuck"])
        assertBool "no tournament score (N01, R08)" (not (KeyMap.member "score" (asObject r)))
        field "turn" final @?= Null
        arr "legal" final @?= []
    , testCase "results name who did it and who won (R04, R07)" $ do
        let result ds = field "result" (gameJson (finished ds) [])
        -- the human plays First: own goal by Second (the bot) is a human win
        let r1 = result [N, N, N, N, N, N]
        (str "kind" r1, str "by" r1, str "winner" r1, str "rule" r1) @?= ("own-goal", "bot", "human", "R04")
        let r2 = result [N, N, N, N, N, E, S, NW, N]
        (str "kind" r2, str "by" r2, str "winner" r2) @?= ("goal", "human", "human")
        let r3 = result [NW, NW, NW, N, NW]
        (str "kind" r3, str "by" r3, str "winner" r3, str "rule" r3) @?= ("stuck", "human", "bot", "R07")
        let r4 = result [S, S, S, S, S, S]
        (str "kind" r4, str "by" r4, str "winner" r4) @?= ("goal", "bot", "bot")
    , testCase "a finished game rejects passes and resignation (R06, negative)" $ do
        a <- getApp
        g <- newGame a "10x8" "human"
        (c, r) <- call a methodPost (gameUrl g <> "/resign") Nothing
        c @?= 200
        str "kind" (obj "result" r) @?= "resign"
        str "winner" (obj "result" r) @?= "bot"
        (c2, e2) <- pass a g (4, 4)
        c2 @?= 409
        str "code" (obj "error" e2) @?= "game-over"
        (c3, _) <- call a methodPost (gameUrl g <> "/resign") Nothing
        c3 @?= 409
    , testCase "unknown games and API paths answer 404" $ do
        a <- getApp
        (c1, e1) <- call a methodGet "/api/v1/games/doesnotexist" Nothing
        c1 @?= 404
        str "code" (obj "error" e1) @?= "not-found"
        (c2, _) <- call a methodGet "/api/v2/anything" Nothing
        c2 @?= 404
    , testCase "the frontend is served, and nothing outside its directory" $ do
        a <- getApp
        r <- runSession (request (setPath defaultRequest "/")) a
        statusOf r @?= 200
        simpleBody r @?= "<!doctype html><title>t</title>"
        r2 <- runSession (request (setPath defaultRequest "/../paper-soccer.cabal")) a
        statusOf r2 @?= 404
        r3 <- runSession (request (setPath defaultRequest "/.hidden")) a
        statusOf r3 @?= 404
    ]

-- | Creator mode off (spec S2): the API exactly as before.
creatorOffTests :: TestTree
creatorOffTests = withResource setupOff (const (pure ())) $ \getApp ->
  testGroup
    "creator mode off (E15, S2)"
    [ testCase "config lists the five public levels and no catalogue" $ do
        a <- getApp
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        map (str "id") (arr "levels" v) @?= ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-mlp"]
        assertBool "no catalogue field" (not (KeyMap.member "catalogue" (asObject v)))
    , testCase "a catalogue-only id is rejected with 400 (C4, negative)" $ do
        a <- getApp
        mapM_
          ( \i -> do
              (code, e) <- call a methodPost "/api/v1/games" (Just (object ["level" .= (i :: Text)]))
              code @?= 400
              str "code" (obj "error" e) @?= "bad-request"
          )
          ["ab-trap:4", "ab:3", "mcts", "master", "search-learned:200000"]
    , testCase "the match endpoints answer 404" $ do
        a <- getApp
        (c1, e1) <- call a methodPost "/api/v1/matches" (Just (object ["first" .= ("ab2" :: Text), "second" .= ("ab4" :: Text)]))
        c1 @?= 404
        str "code" (obj "error" e1) @?= "not-found"
        (c2, _) <- call a methodGet "/api/v1/matches/0000000000000001" Nothing
        c2 @?= 404
        (c3, _) <- call a methodPost "/api/v1/matches/0000000000000001/next" Nothing
        c3 @?= 404
    ]

-- | Creator mode on (spec S3, M1-M4). Cheap catalogue ids keep it fast.
creatorTests :: TestTree
creatorTests = withResource setupCreator (const (pure ())) $ \getApp ->
  testGroup
    "creator mode on (E15, E16)"
    [ testCase "config lists the catalogue, in order, after the same five levels (S3)" $ do
        a <- getApp
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        map (str "id") (arr "levels" v) @?= ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-mlp"]
        map (\e -> (str "id" e, str "group" e, str "description" e)) (arr "catalogue" v)
          @?= [(T.pack (ceId e), T.pack (groupName (ceGroup e)), T.pack (ceDescription e)) | e <- catalogue]
        -- the four groups, in order, each id once (E27, C1)
        dedupe (map (str "group") (arr "catalogue" v)) @?= ["public", "classic", "experiment", "rejected"]
        let ids = map (str "id") (arr "catalogue" v)
        length ids @?= length (nub ids)
    , testCase "a game against a rejected id starts, keeps its id and the bot answers (S3, E27)" $ do
        a <- getApp
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("ab:3" :: Text), "size" .= ("8x8" :: Text)]))
        code @?= 201
        str "level" g @?= "ab:3"
        (c2, g2) <- pass a g (4, 3)
        c2 @?= 200
        assertBool "the bot answered" (not (null (arr "botMove" g2)))
        str "level" g2 @?= "ab:3"
    , testCase "a game against a classic id with the bot first starts and answers (S3, E27)" $ do
        a <- getApp
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("ab-guard:4" :: Text), "first" .= ("bot" :: Text), "size" .= ("8x8" :: Text)]))
        code @?= 201
        str "level" g @?= "ab-guard:4"
        assertBool "the bot moved" (not (null (arr "botMove" g)))
        str "turn" g @?= "human"
    , testCase "master, no longer a public level, still starts a game in creator mode (E26, P1)" $ do
        a <- getApp
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("master" :: Text)]))
        code @?= 201
        str "level" g @?= "master"
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        [str "group" e | e <- arr "catalogue" v, str "id" e == "master"] @?= ["rejected"]
        [str "group" e | e <- arr "catalogue" v, str "id" e == "search-access"] @?= ["public"]
        [str "group" e | e <- arr "catalogue" v, str "id" e == "search-learned-mlp"] @?= ["public"]
        [str "group" e | e <- arr "catalogue" v, str "id" e == "strong"] @?= ["rejected"]
        [str "group" e | e <- arr "catalogue" v, str "id" e == "search-learned-g3:200000"] @?= ["classic"]
    , testCase "search-learned:200000 is an experiment with its Elo, and starts a game (E33, I3)" $ do
        a <- getApp
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        [(str "group" e, "Elo" `T.isInfixOf` str "description" e) | e <- arr "catalogue" v, str "id" e == "search-learned:200000"] @?= [("experiment", True)]
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("search-learned:200000" :: Text)]))
        code @?= 201
        str "level" g @?= "search-learned:200000"
    , testCase "an id outside the catalogue gives 400 (C4, negative)" $ do
        a <- getApp
        mapM_
          ( \i -> do
              (code, _) <- call a methodPost "/api/v1/games" (Just (object ["level" .= (i :: Text)]))
              code @?= 400
              (c2, _) <- call a methodPost "/api/v1/matches" (Just (object ["first" .= (i :: Text), "second" .= ("ab2" :: Text)]))
              c2 @?= 400
          )
          ["ab:4", "ab-trap:3", "nope"]
        (c3, _) <- call a methodPost "/api/v1/matches" (Just (object ["first" .= ("ab2" :: Text)]))
        c3 @?= 400
        (c4, _) <- call a methodPost "/api/v1/matches" Nothing
        c4 @?= 400
        (c5, _) <- call a methodPost "/api/v1/matches" (Just (object ["first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text), "seed" .= ("x" :: Text)]))
        c5 @?= 400
    , testCase "a new match has both ids, no passes, the first seat to move, and its seed from its id (M1, M3)" $ do
        a <- getApp
        (code, m) <- call a methodPost "/api/v1/matches" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab:3" :: Text), "second" .= ("ab-retreat:2" :: Text)]))
        code @?= 201
        (str "first" m, str "second" m, str "turn" m) @?= ("ab:3", "ab-retreat:2", "first")
        str "id" (obj "size" m) @?= "8x8"
        point (obj "ball" m) @?= (4, 4)
        arr "passes" m @?= []
        arr "lastMove" m @?= []
        field "result" m @?= Null
        case readHex (T.unpack (str "id" m)) of
          [(w, "")] -> num "seed" m @?= fromIntegral (w :: Integer)
          _ -> assertFailure "the id is not hex"
        (c2, m2) <- call a methodGet ("/api/v1/matches/" <> str "id" m) Nothing
        c2 @?= 200
        m2 @?= m
    , testCase "a match's default seed is its id read as hex, exact in a browser, and a new match with that seed gets it back (M3)" $ do
        a <- getApp
        let body = object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text)]
        -- 40 ids: before the fix about half of the random 64-bit ids gave a
        -- negative seed, and almost every seed was past 2^53
        mapM_
          ( \_ -> do
              (_, m) <- call a methodPost "/api/v1/matches" (Just body)
              seed <- case field "seed" m of
                Number n | Just s <- toBoundedInteger n -> pure (toInteger (s :: Int))
                other' -> assertFailure ("the seed is not an integer: " <> show other')
              case readHex (T.unpack (str "id" m)) of
                [(w, "")] -> seed @?= w
                _ -> assertFailure "the id is not hex"
              assertBool ("the seed is a safe JavaScript integer: " <> show seed) (seed >= 0 && seed <= 2 ^ (53 :: Int) - 1)
              (c, m2) <- call a methodPost "/api/v1/matches" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text), "seed" .= seed]))
              c @?= 201
              field "seed" m2 @?= field "seed" m
          )
          [1 .. 40 :: Int]
    , testCase "a match runs to its end with next, one complete move per request, and next after the end gives 409 (M1, M2)" $ do
        a <- getApp
        (_, m) <- call a methodPost "/api/v1/matches" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab:3" :: Text), "second" .= ("ab-retreat:2" :: Text), "seed" .= (3 :: Int)]))
        final <- runMatch a m
        let r = field "result" final
        assertBool "the match ended" (r /= Null)
        assertBool "a known kind" (str "kind" r `elem` ["goal", "own-goal", "stuck"])
        assertBool "seats in the result" (str "by" r `elem` ["first", "second"] && str "winner" r `elem` ["first", "second"])
        field "turn" final @?= Null
        (c, e) <- call a methodPost (matchUrl final <> "/next") Nothing
        c @?= 409
        str "code" (obj "error" e) @?= "game-over"
        (c404, _) <- call a methodPost "/api/v1/matches/doesnotexist/next" Nothing
        c404 @?= 404
    , testCase "the same seed replays the same passes (M3)" $ do
        a <- getApp
        let body = Just (object ["size" .= ("10x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab:3" :: Text), "seed" .= (42 :: Int)])
        (_, m1) <- call a methodPost "/api/v1/matches" body
        (_, m2) <- call a methodPost "/api/v1/matches" body
        assertBool "two matches" (str "id" m1 /= str "id" m2)
        num "seed" m1 @?= 42
        f1 <- nexts a m1 8
        f2 <- nexts a m2 8
        assertBool "moves were played" (length (arr "passes" f1) >= 8)
        arr "passes" f1 @?= arr "passes" f2
        point (obj "ball" f1) @?= point (obj "ball" f2)
    , testCase "a bot that plays no pass on a live match answers 500 bot-no-move and leaves the match unchanged (#89)" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-no-move"
        mapM_
          ( \(label, answer) -> do
              store <- newCreatorStoreWith (\_ _ _ -> pure answer)
              let a = app store dir
              (_, m) <- call a methodPost "/api/v1/matches" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text), "seed" .= (5 :: Int)]))
              (c, e) <- call a methodPost (matchUrl m <> "/next") Nothing
              assertEqual (label <> ": status") 500 c
              assertEqual (label <> ": code") "bot-no-move" (str "code" (obj "error" e))
              (c2, m2) <- call a methodGet (matchUrl m) Nothing
              c2 @?= 200
              assertEqual (label <> ": the match is unchanged") m m2
              assertEqual (label <> ": still on") Null (field "result" m2)
          )
          [("no move", Nothing), ("an empty move", Just [])]
    , testCase "a bot whose first pass is rejected answers 500 bot-no-move and keeps its played moves (#89)" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-rejected"
        -- the first move is a real one; the second goes back along its last segment
        lastDir <- newIORef Nothing
        let think l seed p = do
              before <- readIORef lastDir
              case before of
                Nothing -> do
                  let mm = chooseMove l seed p
                  writeIORef lastDir (fmap last mm)
                  pure mm
                Just d -> pure (Just [opposite d])
        store <- newCreatorStoreWith think
        let a = app store dir
        (_, m) <- call a methodPost "/api/v1/matches" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text), "seed" .= (5 :: Int)]))
        (c1, m1) <- call a methodPost (matchUrl m <> "/next") Nothing
        c1 @?= 200
        assertBool "a move was played" (not (null (arr "lastMove" m1)))
        assertEqual "still on" Null (field "result" m1)
        (c, e) <- call a methodPost (matchUrl m <> "/next") Nothing
        c @?= 500
        str "code" (obj "error" e) @?= "bot-no-move"
        (_, m2) <- call a methodGet (matchUrl m) Nothing
        m2 @?= m1
    , testCase "creator thinking: a non-public id past its wall plays the shallower move (S4)" $ do
        assertBool "ab2 is public" (maybe False isPublicLevel (catalogueLevel "ab2"))
        assertBool "ab:5 is not public" (not (maybe True isPublicLevel (catalogueLevel "ab:5")))
        fmap (levelAlgorithm . fallbackLevel) (catalogueLevel "ab:5") @?= Just (AlphaBeta 2)
        fmap (levelAlgorithm . fallbackLevel) (catalogueLevel "ab-trap:4") @?= Just (AlphaBetaTrap 2)
        l <- maybe (assertFailure "ab:5 is in the catalogue" >> error "unreachable") pure (catalogueLevel "ab:5")
        mm <- creatorThink 1 l 7 (B.newGame Size10x8)
        case mm of
          Nothing -> assertFailure "no move past the wall"
          Just mv -> assertBool "a legal complete move" (either (const False) (const True) (B.replay Size10x8 mv))
    ]

-- | A series against a bot (E05-S01, spec H1-H4, SR1-SR4), creator mode off.
seriesTests :: TestTree
seriesTests = withResource setupOff (const (pure ())) $ \getApp ->
  testGroup
    "series against a bot (E05-S01)"
    [ testCase "a best-of-3 series starts its first game; next before it ends is 409 game-not-over" $ do
        a <- getApp
        (code, sr) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text)]))
        code @?= 201
        num "bestOf" sr @?= 3
        str "level" sr @?= "ab2"
        str "id" (obj "size" sr) @?= "8x8"
        field "winner" sr @?= Null
        (num "human" (obj "score" sr), num "bot" (obj "score" sr)) @?= (0, 0)
        length (arr "games" sr) @?= 1
        let g = obj "game" sr
        assertBool "the human sits first or second" (str "human" g `elem` ["first", "second"])
        str "id" (obj "series" g) @?= str "id" sr
        num "index" (obj "series" g) @?= 0
        assertBool "the bot moved first when it starts" (str "human" g == "first" || not (null (arr "botMove" g)))
        (c2, e) <- call a methodPost (seriesUrl sr <> "/next") Nothing
        c2 @?= 409
        str "code" (obj "error" e) @?= "game-not-over"
    , testCase "resignations count as lost games; the start alternates; the series ends at 2 wins and refuses another game (R13-R15, D20)" $ do
        a <- getApp
        (_, sr) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (3 :: Int)]))
        let g0 = obj "game" sr
        (rc, _) <- call a methodPost (gameUrl g0 <> "/resign") Nothing
        rc @?= 200
        (_, sr1) <- call a methodGet (seriesUrl sr) Nothing
        (num "human" (obj "score" sr1), num "bot" (obj "score" sr1)) @?= (0, 1)
        str "winner" (firstOf (arr "games" sr1)) @?= "bot"
        field "winner" sr1 @?= Null
        (c2, sr2) <- call a methodPost (seriesUrl sr <> "/next") Nothing
        c2 @?= 200
        length (arr "games" sr2) @?= 2
        let g1 = obj "game" sr2
        assertBool "the other side starts game 2" (str "human" g1 /= str "human" g0)
        num "index" (obj "series" g1) @?= 1
        _ <- call a methodPost (gameUrl g1 <> "/resign") Nothing
        (_, sr3) <- call a methodGet (seriesUrl sr) Nothing
        str "winner" sr3 @?= "bot"
        (num "human" (obj "score" sr3), num "bot" (obj "score" sr3)) @?= (0, 2)
        (c4, e) <- call a methodPost (seriesUrl sr <> "/next") Nothing
        c4 @?= 409
        str "code" (obj "error" e) @?= "series-over"
    , testCase "a best-of-5 series is not over at 2 wins" $ do
        a <- getApp
        (_, sr) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (5 :: Int)]))
        _ <- call a methodPost (gameUrl (obj "game" sr) <> "/resign") Nothing
        (_, sr2) <- call a methodPost (seriesUrl sr <> "/next") Nothing
        _ <- call a methodPost (gameUrl (obj "game" sr2) <> "/resign") Nothing
        (_, sr3) <- call a methodGet (seriesUrl sr) Nothing
        field "winner" sr3 @?= Null
        (c, _) <- call a methodPost (seriesUrl sr <> "/next") Nothing
        c @?= 200
    , testCase "a game played to its end counts for its winner" $ do
        a <- getApp
        (_, sr) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text)]))
        end <- playUntilOver a (obj "game" sr)
        assertBool "the game ended" (field "result" end /= Null)
        (_, sr1) <- call a methodGet (seriesUrl sr) Nothing
        let w = str "winner" (obj "result" end)
        str "winner" (firstOf (arr "games" sr1)) @?= w
        num w (obj "score" sr1) @?= 1
    , testCase "a bad bestOf, size or level is 400; an unknown series is 404 (negative)" $ do
        a <- getApp
        mapM_
          ( \b -> do
              (c, e) <- call a methodPost "/api/v1/series" b
              c @?= 400
              str "code" (obj "error" e) @?= "bad-request"
          )
          [ Just (object ["bestOf" .= (4 :: Int)])
          , Just (object [])
          , Nothing
          , Just (object ["bestOf" .= (3 :: Int), "size" .= ("9x9" :: Text)])
          , Just (object ["bestOf" .= (3 :: Int), "level" .= ("ab-trap:4" :: Text)])
          , Just (object ["bestOf" .= (3 :: Int), "first" .= ("human" :: Text)])
          ]
        (c1, _) <- call a methodGet "/api/v1/series/0000000000000001" Nothing
        c1 @?= 404
        (c2, _) <- call a methodPost "/api/v1/series/0000000000000001/next" Nothing
        c2 @?= 404
    , testCase "a single game carries no series field (negative)" $ do
        a <- getApp
        g <- newGame a "10x8" "human"
        assertBool "no series" (not (KeyMap.member "series" (asObject g)))
    , testCase "the bot-series paths answer 404 with creator mode off (E05-S02, negative)" $ do
        a <- getApp
        (c1, _) <- call a methodPost "/api/v1/match-series" (Just (object ["bestOf" .= (3 :: Int), "bots" .= ["ab2" :: Text, "ab4"]]))
        c1 @?= 404
        (c2, _) <- call a methodGet "/api/v1/match-series/0000000000000001" Nothing
        c2 @?= 404
    ]

-- | A series between two bots (E05-S02, E05-S03, spec B1-B5, O1-O3),
-- creator mode on.
matchSeriesTests :: TestTree
matchSeriesTests = withResource setupCreator (const (pure ())) $ \getApp ->
  testGroup
    "series between two bots (E05-S02, E05-S03)"
    [ testCase "a best-of-3 bot series plays to its winner: seats alternate, each match opens with 4 marked random passes, openings differ, next after the end is 409" $ do
        a <- getApp
        ms <- runSeries a (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "bots" .= ["ab2" :: Text, "ab:3"], "seed" .= (11 :: Int)])
        let gs = arr "games" ms
        assertBool "two or three games" (length gs `elem` [2, 3])
        assertBool "a winner" (field "winner" ms /= Null)
        let firsts = map (num "first") gs
        and (zipWith (/=) firsts (drop 1 firsts)) @?= True
        matches <- mapM (\g -> snd <$> call a methodGet ("/api/v1/matches/" <> str "id" g) Nothing) gs
        mapM_
          ( \(i, m) -> do
              num "opening" m @?= 4
              num "index" (obj "series" m) @?= i
              let ps = arr "passes" m
              map (\p -> field "opening" p == Bool True) ps @?= replicate 4 True <> replicate (length ps - 4) False
              str "first" m @?= (if num "first" (gs !! i) == 0 then "ab2" else "ab:3")
          )
          (zip [0 ..] matches)
        let openings = map (map (\p -> (point (obj "from" p), point (obj "to" p))) . take 4 . arr "passes") matches
        length (nub openings) @?= length openings
        (c, e) <- call a methodPost ("/api/v1/match-series/" <> str "id" ms <> "/next") Nothing
        c @?= 409
        str "code" (obj "error" e) @?= "series-over"
    , testCase "the same seed replays every game and the series result (B3, R16)" $ do
        a <- getApp
        let body = object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "bots" .= ["ab2" :: Text, "ab:3"], "seed" .= (23 :: Int)]
        m1 <- runSeries a body
        m2 <- runSeries a body
        field "score" m1 @?= field "score" m2
        field "winner" m1 @?= field "winner" m2
        p1 <- mapM (\g -> arr "passes" . snd <$> call a methodGet ("/api/v1/matches/" <> str "id" g) Nothing) (arr "games" m1)
        p2 <- mapM (\g -> arr "passes" . snd <$> call a methodGet ("/api/v1/matches/" <> str "id" g) Nothing) (arr "games" m2)
        p1 @?= p2
    , testCase "next while the match is on is 409 game-not-over; bad bodies are 400" $ do
        a <- getApp
        (code, ms) <- call a methodPost "/api/v1/match-series" (Just (object ["bestOf" .= (5 :: Int), "bots" .= ["ab2" :: Text, "ab2"]]))
        code @?= 201
        num "bestOf" ms @?= 5
        map (\v -> case v of String t -> t; _ -> "") (arr "bots" ms) @?= ["ab2", "ab2"]
        (c, e) <- call a methodPost ("/api/v1/match-series/" <> str "id" ms <> "/next") Nothing
        c @?= 409
        str "code" (obj "error" e) @?= "game-not-over"
        mapM_
          ( \b -> do
              (c4, _) <- call a methodPost "/api/v1/match-series" (Just b)
              c4 @?= 400
          )
          [ object ["bestOf" .= (3 :: Int), "bots" .= ["ab2" :: Text]]
          , object ["bestOf" .= (3 :: Int), "bots" .= ["ab2" :: Text, "nope"]]
          , object ["bots" .= ["ab2" :: Text, "ab2"]]
          , object ["bestOf" .= (3 :: Int), "bots" .= ["ab2" :: Text, "ab2"], "seed" .= ("x" :: Text)]
          ]
    , testCase "a single match plays no opening and has no series fields (negative)" $ do
        a <- getApp
        (_, m) <- call a methodPost "/api/v1/matches" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text), "seed" .= (5 :: Int)]))
        arr "passes" m @?= []
        assertBool "no opening, no series" (not (KeyMap.member "opening" (asObject m)) && not (KeyMap.member "series" (asObject m)))
        m' <- nexts a m 3
        assertBool "no opening pass" (all (not . KeyMap.member "opening" . asObject) (arr "passes" m'))
    , testCase "a human series against a catalogue bot starts in creator mode (D17)" $ do
        a <- getApp
        (code, sr) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (3 :: Int), "level" .= ("ab:3" :: Text), "size" .= ("8x8" :: Text)]))
        code @?= 201
        str "level" sr @?= "ab:3"
    ]

-- | The browser engine served from the web directory (E59-S06, #360).
engineTests :: TestTree
engineTests =
  testGroup
    "the browser engine (E59-S06)"
    [ testCase "with web/engine/engine-wasm.wasm at start: Config.engine is true and the module is served as application/wasm" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-engine"
        createDirectoryIfMissing True (dir </> "engine")
        let wasm = "\0asm\1\0\0\0" :: BL.ByteString
        BL.writeFile (dir </> "engine" </> "engine-wasm.wasm") wasm
        BL.writeFile (dir </> "engine" </> "ghc_wasm_jsffi.js") "export default () => ({});"
        BL.writeFile (dir </> "engine" </> "worker.mjs") "self.onmessage = () => {};"
        on <- findEngine dir
        on @?= True
        store <- newStoreWith pureThinker
        let a = app (withEngine on store) dir
        (c, v) <- call a methodGet "/api/v1/config" Nothing
        c @?= 200
        field "engine" v @?= Bool True
        r <- raw a "/engine/engine-wasm.wasm"
        fromEnum (simpleStatus r) @?= 200
        lookup "Content-Type" (simpleHeaders r) @?= Just "application/wasm"
        simpleBody r @?= wasm
        forM' [("/engine/ghc_wasm_jsffi.js", "text/javascript; charset=utf-8"), ("/engine/worker.mjs", "text/javascript; charset=utf-8")] $ \(path, ct) -> do
          rj <- raw a path
          fromEnum (simpleStatus rj) @?= 200
          lookup "Content-Type" (simpleHeaders rj) @?= Just ct
    , testCase "without the engine files: Config.engine is false and every other answer is unchanged (negative)" $ do
        withDir <- webDirNamed "paper-soccer-api-test-web-engine2"
        createDirectoryIfMissing True (withDir </> "engine")
        BL.writeFile (withDir </> "engine" </> "engine-wasm.wasm") "\0asm"
        dir <- webDirNamed "paper-soccer-api-test-web-noengine"
        off <- findEngine dir
        off @?= False
        store <- newStoreWith pureThinker
        let a = app (withEngine off store) dir
            b = app (withEngine True store) withDir
        (c, v) <- call a methodGet "/api/v1/config" Nothing
        c @?= 200
        field "engine" v @?= Bool False
        (_, vOn) <- call b methodGet "/api/v1/config" Nothing
        KeyMap.delete "engine" (asObject v) @?= KeyMap.delete "engine" (asObject vOn)
        -- a store never told about the engine answers false too
        (_, vDefault) <- call (app store dir) methodGet "/api/v1/config" Nothing
        vDefault @?= v
        r <- raw a "/engine/engine-wasm.wasm"
        fromEnum (simpleStatus r) @?= 404
        ri <- raw a "/"
        rb <- raw b "/"
        (simpleStatus ri, simpleBody ri) @?= (simpleStatus rb, simpleBody rb)
        -- a game starts and answers as before
        (cg, g) <- call a methodPost "/api/v1/games" (Just (object ["size" .= ("8x8" :: Text)]))
        cg @?= 201
        field "result" g @?= Null
    ]
  where
    forM' xs f = mapM_ f xs

-- | The installed version (#411): the web directory's build.json and Config.build.
buildTests :: TestTree
buildTests =
  testGroup
    "the installed version (#411)"
    [ testCase "a release: Config.build has the version and the commit; nothing else changes" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-build-release"
        BL.writeFile (dir </> "build.json") (encode (object ["version" .= ("0.4.0" :: Text), "commit" .= ("C31B491AB" :: Text)]))
        b <- findBuild dir
        b @?= Right (Just (Build (Just "0.4.0") "c31b491ab"))
        store <- newStoreWith pureThinker
        (c, v) <- call (app (withBuild (either (const Nothing) id b) store) dir) methodGet "/api/v1/config" Nothing
        c @?= 200
        field "build" v @?= object ["version" .= ("0.4.0" :: Text), "commit" .= ("c31b491ab" :: Text)]
        (_, plain) <- call (app store dir) methodGet "/api/v1/config" Nothing
        KeyMap.delete "build" (asObject v) @?= KeyMap.delete "build" (asObject plain)
    , testCase "another commit: no version (absent or null), only the commit" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-build-commit"
        forM' [object ["commit" .= ("aac96e6" :: Text)], object ["version" .= Null, "commit" .= ("aac96e6" :: Text)]] $ \body -> do
          BL.writeFile (dir </> "build.json") (encode body)
          b <- findBuild dir
          b @?= Right (Just (Build Nothing "aac96e6"))
          store <- newStoreWith pureThinker
          (_, v) <- call (app (withBuild (either (const Nothing) id b) store) dir) methodGet "/api/v1/config" Nothing
          field "build" v @?= object ["version" .= Null, "commit" .= ("aac96e6" :: Text)]
    , testCase "no version file: Config.build is null (started by hand)" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-build-none"
        findBuild dir >>= (@?= Right Nothing)
        store <- newStoreWith pureThinker
        (_, v) <- call (app store dir) methodGet "/api/v1/config" Nothing
        field "build" v @?= Null
    , testCase "a malformed version file is an error naming the file, and the server answers as without one (negative)" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-build-bad"
        let file = dir </> "build.json"
        forM'
          [ "not json"
          , encode (object ["version" .= ("0.4.0" :: Text)])
          , encode (object ["commit" .= ("abc12" :: Text)])
          , encode (object ["commit" .= ("zzzzzzz" :: Text)])
          , encode (object ["commit" .= T.replicate 41 "a"])
          , encode (object ["version" .= ("v0.4.0" :: Text), "commit" .= ("aac96e6" :: Text)])
          , encode (object ["version" .= ("0.4" :: Text), "commit" .= ("aac96e6" :: Text)])
          , encode (object ["version" .= ("0.4.0-rc1" :: Text), "commit" .= ("aac96e6" :: Text)])
          , encode (object ["version" .= ("0.4.0\"><script>" :: Text), "commit" .= ("aac96e6" :: Text)])
          ]
          $ \body -> do
            BL.writeFile file body
            r <- findBuild dir
            case r of
              Left e -> assertBool ("names the file: " <> e) (file `isIn` e)
              Right b -> assertFailure ("accepted " <> show b)
    ]
  where
    forM' xs f = mapM_ f xs
    isIn needle hay = T.pack needle `T.isInfixOf` T.pack hay

-- | The privacy page's operator (#408): @--operator-file@ and Config.operator.
operatorTests :: TestTree
operatorTests =
  testGroup
    "the operator of the privacy page (#408)"
    [ testCase "Config.operator is null without --operator-file and the file's name, contact and backupDays with it; nothing else changes" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-operator"
        store <- newStoreWith pureThinker
        (_, off) <- call (app store dir) methodGet "/api/v1/config" Nothing
        field "operator" off @?= Null
        let file = dir </> "operator.json"
        BL.writeFile file (encode (object ["name" .= (" Jan Kowalski " :: Text), "contact" .= ("jan@example.org" :: Text), "backupDays" .= (30 :: Int)]))
        op <- loadOperator file
        op @?= Right (Operator "Jan Kowalski" "jan@example.org" (Just 30))
        (_, on) <- call (app (either (const store) (`withOperator` store) op) dir) methodGet "/api/v1/config" Nothing
        field "operator" on @?= object ["name" .= ("Jan Kowalski" :: Text), "contact" .= ("jan@example.org" :: Text), "backupDays" .= (30 :: Int)]
        KeyMap.delete "operator" (asObject on) @?= KeyMap.delete "operator" (asObject off)
        BL.writeFile file (encode (object ["name" .= ("Jan" :: Text), "contact" .= ("jan@example.org" :: Text)]))
        loadOperator file >>= (@?= Right (Operator "Jan" "jan@example.org" Nothing))
    , testCase "a bad operator file is an error naming the file (missing, not JSON, an empty name, a bad backupDays)" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-operator-bad"
        let file = dir </> "operator.json"
        missing <- loadOperator (dir </> "nope.json")
        assertBool "missing" (either (const True) (const False) missing)
        forM' ["not json", encode (object ["name" .= ("" :: Text), "contact" .= ("x" :: Text)]), encode (object ["name" .= ("a" :: Text)]), encode (object ["name" .= ("a" :: Text), "contact" .= ("b" :: Text), "backupDays" .= (1.5 :: Double)]), encode (object ["name" .= ("a" :: Text), "contact" .= ("b" :: Text), "backupDays" .= (-1 :: Int)])] $ \body -> do
          BL.writeFile file body
          r <- loadOperator file
          case r of
            Left e -> assertBool ("names the file: " <> e) (file `isIn` e)
            Right o -> assertFailure ("accepted " <> show o)
    ]
  where
    forM' xs f = mapM_ f xs
    isIn needle hay = T.pack needle `T.isInfixOf` T.pack hay

-- | Training games and takebacks (E61-S02 #364, E61-S03 #365).
trainingTests :: TestTree
trainingTests = withResource (setupNamed "paper-soccer-api-test-web-training") (const (pure ())) $ \getApp ->
  testGroup
    "training games (E61)"
    [ testCase "NewGame training: true starts a training game; without it, or false, an ordinary one; Game.training is always present" $ do
        a <- getApp
        t <- training a "8x8" "human"
        field "training" t @?= Bool True
        (_, t') <- call a methodGet (gameUrl t) Nothing
        field "training" t' @?= Bool True
        forM' [object ["size" .= ("8x8" :: Text)], object ["size" .= ("8x8" :: Text), "training" .= False]] $ \b -> do
          (c, g) <- call a methodPost "/api/v1/games" (Just b)
          c @?= 201
          field "training" g @?= Bool False
        (c0, g0) <- call a methodPost "/api/v1/games" Nothing
        c0 @?= 201
        field "training" g0 @?= Bool False
    , testCase "a training field that is not a boolean is 400 (negative)" $ do
        a <- getApp
        forM' [String "yes", Number 1, Null] $ \v -> do
          (c, e) <- call a methodPost "/api/v1/games" (Just (object ["training" .= v]))
          (c, str "code" (obj "error" e)) @?= (400, "bad-request")
    , testCase "a series or pvp start with training is 400 bad-request; with training false it starts as before (negative)" $ do
        a <- getApp
        (cs, es) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "training" .= True]))
        (cs, str "code" (obj "error" es)) @?= (400, "bad-request")
        (cp, ep) <- call a methodPost "/api/v1/pvp" (Just (object ["nickname" .= ("Ala" :: Text), "training" .= True]))
        (cp, str "code" (obj "error" ep)) @?= (400, "bad-request")
        (cs', sr) <- call a methodPost "/api/v1/series" (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "training" .= False]))
        cs' @?= 201
        field "training" (obj "game" sr) @?= Bool False
        (cp', _) <- call a methodPost "/api/v1/pvp" (Just (object ["nickname" .= ("Ala" :: Text), "training" .= False]))
        cp' @?= 201
    , testCase "takeback on an unknown game is 404 not-found" $ do
        a <- getApp
        (c, e) <- call a methodPost "/api/v1/games/0000000000000000/takeback" Nothing
        (c, str "code" (obj "error" e)) @?= (404, "not-found")
    , testCase "takeback in an ordinary game is 409 not-training and the game is unchanged (negative)" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        (_, g1) <- pass a g (point (firstOf (arr "legal" g)))
        (c, e) <- call a methodPost (gameUrl g <> "/takeback") Nothing
        (c, str "code" (obj "error" e)) @?= (409, "not-training")
        (_, g2) <- call a methodGet (gameUrl g) Nothing
        g2 @?= g1 {- botMove of g1 is this request's reply -} `withField` ("botMove", Array mempty)
    , testCase "takeback before any move of the human is 409 nothing-to-take-back: seated first, and seated second with only the bot's move made" $ do
        a <- getApp
        forM' ["human", "bot"] $ \first -> do
          t <- training a "8x8" first
          (c, e) <- call a methodPost (gameUrl t <> "/takeback") Nothing
          (c, str "code" (obj "error" e)) @?= (409, "nothing-to-take-back")
          (_, t') <- call a methodGet (gameUrl t) Nothing
          arr "passes" t' @?= arr "passes" t
    , testCase "takeback removes the human's last complete move and the bot's reply; the human is to move again" $ do
        a <- getApp
        forM' ["human", "bot"] $ \first -> do
          t <- training a "8x8" first
          (_, t1) <- pass a t (point (firstOf (arr "legal" t)))
          assertBool "the bot replied" (not (null (arr "botMove" t1)))
          (_, t2) <- pass a t1 (point (firstOf (arr "legal" t1)))
          (c, back) <- call a methodPost (gameUrl t <> "/takeback") Nothing
          c @?= 200
          arr "passes" back @?= arr "passes" t1
          arr "passes" back @?= expectedAfterTakeback (arr "passes" t2)
          (str "turn" back, field "inMove" back, field "result" back, arr "botMove" back) @?= ("human", Bool False, Null, [])
          arr "legal" back @?= arr "legal" t1
          -- and again, back to the start
          (_, back2) <- call a methodPost (gameUrl t <> "/takeback") Nothing
          arr "passes" back2 @?= arr "passes" t
          -- play goes on from there, and the bot answers as before
          (c3, again) <- pass a back2 (point (firstOf (arr "legal" back2)))
          c3 @?= 200
          arr "passes" again @?= arr "passes" t1
    , testCase "mid-move, takeback removes the human's passes of the unfinished move first" $ do
        a <- getApp
        t <- training a "8x8" "human"
        (before, mid) <- playUntilBounce a t
        (str "turn" mid, field "inMove" mid) @?= ("human", Bool True)
        (c, back) <- call a methodPost (gameUrl t <> "/takeback") Nothing
        c @?= 200
        arr "passes" back @?= arr "passes" before
        arr "passes" back @?= expectedAfterTakeback (arr "passes" mid)
        (str "turn" back, field "inMove" back) @?= ("human", Bool False)
    , testCase "a finished training game reopens: result cleared, the human to move" $ do
        a <- getApp
        forM' ["human", "bot"] $ \first -> do
          t <- training a "8x8" first
          over <- playUntilOver a t
          assertBool "over" (field "result" over /= Null)
          (c, back) <- call a methodPost (gameUrl t <> "/takeback") Nothing
          c @?= 200
          (field "result" back, str "turn" back) @?= (Null, "human")
          arr "passes" back @?= expectedAfterTakeback (arr "passes" over)
          assertBool "legal passes" (not (null (arr "legal" back)))
    , testCase "a resignation is taken back together with the move before it" $ do
        a <- getApp
        t <- training a "8x8" "human"
        (_, t1) <- pass a t (point (firstOf (arr "legal" t)))
        (cr, r) <- call a methodPost (gameUrl t <> "/resign") Nothing
        cr @?= 200
        str "kind" (obj "result" r) @?= "resign"
        (c, back) <- call a methodPost (gameUrl t <> "/takeback") Nothing
        c @?= 200
        (field "result" back, str "turn" back, arr "passes" back) @?= (Null, "human", arr "passes" t)
        assertBool "t1 had passes" (not (null (arr "passes" t1)))
        -- a resignation before any move of the human's: only the resignation goes
        t' <- training a "8x8" "bot"
        _ <- call a methodPost (gameUrl t' <> "/resign") Nothing
        (c', back') <- call a methodPost (gameUrl t' <> "/takeback") Nothing
        c' @?= 200
        (field "result" back', str "turn" back', arr "passes" back') @?= (Null, "human", arr "passes" t')
    , testCase "takeback while a pass of the same game is processed is 409 busy; after it, it applies" $ do
        dir <- webDirNamed "paper-soccer-api-test-web-training-busy"
        started <- newEmptyMVar
        release <- newEmptyMVar
        blocking <- newIORef True
        let think l seed p = do
              b <- readIORef blocking
              if b then putMVar started () >> takeMVar release else pure ()
              pure (chooseMove l seed p)
        store <- newStoreWith think
        let a = app store dir
        writeIORef blocking False
        t <- training a "8x8" "human"
        writeIORef blocking True
        done <- newEmptyMVar
        _ <- forkIO (pass a t (point (firstOf (arr "legal" t))) >>= putMVar done)
        takeMVar started
        (c, e) <- call a methodPost (gameUrl t <> "/takeback") Nothing
        (c, str "code" (obj "error" e)) @?= (409, "busy")
        writeIORef blocking False
        putMVar release ()
        (cp, t1) <- takeMVar done
        cp @?= 200
        (c2, back) <- call a methodPost (gameUrl t <> "/takeback") Nothing
        c2 @?= 200
        arr "passes" back @?= expectedAfterTakeback (arr "passes" t1)
    ]
  where
    forM' xs f = mapM_ f xs
    training a size first = do
      (code, g) <- call a methodPost "/api/v1/games" (Just (object ["size" .= (size :: Text), "first" .= (first :: Text), "level" .= ("ab2" :: Text), "training" .= True]))
      code @?= 201
      pure g
    withField g (k, v) = Object (KeyMap.insert (Key.fromText k) v (asObject g))

-- | What a takeback leaves of a game's passes (spec, API Contracts), on the
-- wire: the bot's passes after the human's latest move go, and every pass
-- of that move (an unfinished one, or the last complete one).
expectedAfterTakeback :: [Value] -> [Value]
expectedAfterTakeback ps =
  let newestFirst = reverse ps
      rest = dropWhile ((== "bot") . str "by") newestFirst
      kept = case rest of
        [] -> newestFirst
        p : _ -> dropWhile (\q -> str "by" q == "human" && num "move" q == num "move" p) rest
   in reverse kept

-- | Plays until a pass of the human's bounces (the human must pass again):
-- the game before that move, and the game in the middle of it. It prefers a
-- target already touched or on the side line, where the ball bounces (R03).
playUntilBounce :: Application -> Value -> IO (Value, Value)
playUntilBounce a g0 = go (80 :: Int) g0
  where
    go 0 _ = assertFailure "no bounce in 80 moves" >> pure (Null, Null)
    go n cur = do
      let width = num "width" (obj "size" cur)
          bouncy t = point t `elem` touched cur || fst (point t) `elem` [0, width]
          targets = arr "legal" cur
          pick = firstOf ([t | t <- targets, bouncy t] <> targets)
      (c, next) <- pass a cur (point pick)
      c @?= 200
      if field "result" next /= Null
        then assertFailure "the game ended before a bounce" >> pure (Null, Null)
        else
          if field "inMove" next == Bool True && str "turn" next == "human"
            then pure (cur, next)
            else go (n - 1) next

-- | Held passes: take back and confirm (#440).
heldTests :: TestTree
heldTests = withResource (setupNamed "paper-soccer-api-test-web-held") (const (pure ())) $ \getApp ->
  testGroup
    "held passes (#440)"
    [ testCase "a held pass waits: no bot answer, not in passes, shown as pending with awaitingConfirm; a GET (a reload) shows it too" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        let t = point (firstOf (arr "legal" g))
        (c, h) <- hold a g t
        c @?= 200
        arr "passes" h @?= []
        arr "botMove" h @?= []
        str "turn" h @?= "human"
        map (\p -> (point (field "from" p), point (field "to" p), str "by" p, num "move" p, field "bounce" p)) (arr "pending" h)
          @?= [(point (field "ball" g), t, "human", 0, Bool False)]
        field "awaitingConfirm" h @?= Bool True
        field "pendingResult" h @?= Null
        arr "legal" h @?= []
        (_, r) <- call a methodGet (gameUrl g) Nothing
        arr "pending" r @?= arr "pending" h
        field "awaitingConfirm" r @?= Bool True
    , testCase "a finished held move takes no more passes (409 move-not-confirmed), held or not (negative)" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        let t = point (firstOf (arr "legal" g))
        _ <- hold a g t
        (c, e) <- hold a g (point (field "ball" g))
        (c, errCode e) @?= (409, "move-not-confirmed")
        (c2, e2) <- pass a g (point (field "ball" g))
        (c2, errCode e2) @?= (409, "move-not-confirmed")
    , testCase "take back: restores the ball and legal points; a stale count is 409 pending-changed, none held 409 nothing-pending (negative)" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        _ <- hold a g (point (firstOf (arr "legal" g)))
        (c0, e0) <- call a methodPost (gameUrl g <> "/passes/undo") (Just (object ["pending" .= (0 :: Int)]))
        (c0, errCode e0) @?= (409, "pending-changed")
        (c1, u) <- call a methodPost (gameUrl g <> "/passes/undo") (Just (object ["pending" .= (1 :: Int)]))
        c1 @?= 200
        arr "pending" u @?= []
        field "awaitingConfirm" u @?= Bool False
        arr "legal" u @?= arr "legal" g
        field "ball" u @?= field "ball" g
        (c2, e2) <- call a methodPost (gameUrl g <> "/passes/undo") Nothing
        (c2, errCode e2) @?= (409, "nothing-pending")
        (c3, e3) <- call a methodPost (gameUrl g <> "/confirm") Nothing
        (c3, errCode e3) @?= (409, "nothing-pending")
    , testCase "confirm: the move enters the game and the bot answers; a repeated confirm changes nothing (409)" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        let t = point (firstOf (arr "legal" g))
        _ <- hold a g t
        (c, k) <- call a methodPost (gameUrl g <> "/confirm") (Just (object ["pending" .= (1 :: Int)]))
        c @?= 200
        arr "pending" k @?= []
        point (field "to" (firstOf (arr "passes" k))) @?= t
        assertBool "the bot answered" (not (null (arr "botMove" k)))
        str "turn" k @?= "human"
        (c2, e2) <- call a methodPost (gameUrl g <> "/confirm") (Just (object ["pending" .= (1 :: Int)]))
        (c2, errCode e2) @?= (409, "pending-changed")
        (_, r) <- call a methodGet (gameUrl g) Nothing
        length (arr "passes" r) @?= length (arr "passes" k)
    , testCase "a held pass that is not a neighbour, or illegal, is refused and nothing is held (negative)" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        (c, e) <- hold a g (0, 0)
        (c, errCode e) @?= (409, "illegal-pass")
        (_, r) <- call a methodGet (gameUrl g) Nothing
        arr "pending" r @?= []
        (c2, e2) <- call a methodPost (gameUrl g <> "/passes") (Just (object ["to" .= object ["x" .= (4 :: Int), "y" .= (3 :: Int)], "hold" .= ("yes" :: Text)]))
        (c2, errCode e2) @?= (400, "bad-request")
    , testCase "resigning drops the held passes; in a training game Cofnij takes the held passes back first" $ do
        a <- getApp
        g <- newGame a "8x8" "human"
        _ <- hold a g (point (firstOf (arr "legal" g)))
        (_, rz) <- call a methodPost (gameUrl g <> "/resign") Nothing
        arr "pending" rz @?= []
        arr "passes" rz @?= []
        (_, t) <- call a methodPost "/api/v1/games" (Just (object ["size" .= ("8x8" :: Text), "first" .= ("human" :: Text), "level" .= ("ab2" :: Text), "training" .= True]))
        _ <- hold a t (point (firstOf (arr "legal" t)))
        (c, tb) <- call a methodPost (gameUrl t <> "/takeback") Nothing
        c @?= 200
        arr "pending" tb @?= []
        arr "legal" tb @?= arr "legal" t
    ]
  where
    hold :: Application -> Value -> (Int, Int) -> IO (Int, Value)
    hold a g (x, y) = call a methodPost (gameUrl g <> "/passes") (Just (object ["to" .= object ["x" .= x, "y" .= y], "hold" .= True]))
    errCode :: Value -> Text
    errCode e = str "code" (obj "error" e)

-- | A plain GET, the whole response.
raw :: Application -> Text -> IO SResponse
raw a path = runSession (srequest (SRequest (setPath defaultRequest {requestMethod = methodGet} (encodeUtf8 path)) "")) a

-- | Starts a bot series and plays it to its end, match after match.
runSeries :: Application -> Value -> IO Value
runSeries a body = do
  (code, ms0) <- call a methodPost "/api/v1/match-series" (Just body)
  code @?= 201
  let go 0 ms = pure ms
      go n ms = do
        _ <- runMatch a (obj "match" ms)
        (_, cur) <- call a methodGet ("/api/v1/match-series/" <> str "id" ms) Nothing
        if field "winner" cur /= Null
          then pure cur
          else do
            (c, ms') <- call a methodPost ("/api/v1/match-series/" <> str "id" ms <> "/next") Nothing
            c @?= 200
            go (n - 1 :: Int) ms'
  go 5 ms0

seriesUrl :: Value -> Text
seriesUrl sr = "/api/v1/series/" <> str "id" sr

-- | Calls next until the match is over (at most 300 moves); each answer
-- adds exactly its lastMove to the passes.
runMatch :: Application -> Value -> IO Value
runMatch a = go (300 :: Int)
  where
    go 0 cur = pure cur
    go n cur
      | field "result" cur /= Null = pure cur
      | otherwise = do
          (c, next) <- call a methodPost (matchUrl cur <> "/next") Nothing
          c @?= 200
          let lm = arr "lastMove" next
          assertBool "one complete move" (not (null lm))
          arr "passes" next @?= arr "passes" cur <> lm
          mapM_ (\p -> str "by" p @?= str "turn" cur) lm
          go (n - 1) next

nexts :: Application -> Value -> Int -> IO Value
nexts _ m 0 = pure m
nexts a m k
  | field "result" m /= Null = pure m
  | otherwise = do
      (_, m') <- call a methodPost (matchUrl m <> "/next") Nothing
      nexts a m' (k - 1)

matchUrl :: Value -> Text
matchUrl m = "/api/v1/matches/" <> str "id" m

-- | The rematch (#395) is additive (BACKWARD_COMPATIBILITY.md): a PvpGame
-- gains only the field @rematch@, the Game answer is unchanged, and the new
-- endpoints answer the documented error codes.
rematchWireTests :: TestTree
rematchWireTests = withResource setup (const (pure ())) $ \getApp ->
  testGroup
    "rematch wire format (#395, additive)"
    [ testCase "a PvpGame has exactly the released fields plus rematch (null before a proposal); a Game has no rematch" $ do
        a <- getApp
        (c, h) <- call a methodPost "/api/v1/pvp" (Just (object ["nickname" .= ("Ala" :: Text)]))
        c @?= 201
        sort (map Key.toText (KeyMap.keys (asObject h)))
          @?= sort
            ( ["id", "size", "state", "host", "guest", "you", "turn", "inMove", "ball", "legal", "passes", "result", "now", "code", "inviteExpiresAt", "turnDeadline", "rematch", "seatToken"]
                -- the held passes (#440), additive too
                <> ["pending", "awaitingConfirm", "pendingResult", "confirmDeadline"]
            )
        field "rematch" h @?= Null
        (_, g) <- call a methodPost "/api/v1/games" Nothing
        assertBool "no rematch on a Game" (not (KeyMap.member "rematch" (asObject g)))
    , testCase "the rematch endpoints: 403 not-your-seat without a token, 404 on an unknown game" $ do
        a <- getApp
        (_, h) <- call a methodPost "/api/v1/pvp" (Just (object ["nickname" .= ("Ala" :: Text)]))
        let base = "/api/v1/pvp/" <> str "id" h
        let refused path = do
              (c, e) <- call a methodPost path Nothing
              (c, str "code" (obj "error" e)) @?= (403, "not-your-seat")
        mapM_ refused [base <> "/rematch", base <> "/rematch/cancel"]
        (cu, eu) <- call a methodPost "/api/v1/pvp/0123456789abcdef0123456789abcdef/rematch" Nothing
        (cu, str "code" (obj "error" eu)) @?= (404, "not-found")
    ]

setupCreator :: IO Application
setupCreator = do
  dir <- webDirNamed "paper-soccer-api-test-web-creator"
  store <- newCreatorStoreWith pureThinker
  pure (app store dir)

setupOff :: IO Application
setupOff = do
  dir <- webDirNamed "paper-soccer-api-test-web-off"
  store <- newStoreWith pureThinker
  pure (app store dir)

-- | A game record whose position is the given passes from the start.
finished :: [Direction] -> GameRecord
finished ds =
  let (g, _) = startGame "t" 1 defaultNewGame
   in g {grPosition = either (error . show) id (R.replay Size10x8 ds)}

setupNamed :: String -> IO Application
setupNamed name = do
  dir <- webDirNamed name
  store <- newStoreWith pureThinker
  pure (app store dir)

setup :: IO Application
setup = do
  dir <- webDirNamed "paper-soccer-api-test-web"
  store <- newStoreWith pureThinker
  pure (app store dir)

-- | Consecutive duplicates dropped: the groups in the order they come.
dedupe :: Eq a => [a] -> [a]
dedupe = foldr (\x acc -> case acc of (y : _) | y == x -> acc; _ -> x : acc) []

-- | A web directory of its own per test group: the groups run in parallel.
webDirNamed :: String -> IO FilePath
webDirNamed name = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> name
  createDirectoryIfMissing True dir
  BL.writeFile (dir </> "index.html") "<!doctype html><title>t</title>"
  BL.writeFile (dir </> ".hidden") "secret"
  pure dir

testWebDir :: IO FilePath
testWebDir = (</> "paper-soccer-api-test-web") <$> getTemporaryDirectory

-- HTTP helpers -------------------------------------------------------------------

statusOf :: SResponse -> Int
statusOf = fromEnum . simpleStatus

send :: Application -> Method -> Text -> BL.ByteString -> IO (Int, Value)
send a m path body = do
  let req = setPath defaultRequest {requestMethod = m} (encodeUtf8 path)
  r <- runSession (srequest (SRequest req body)) a
  pure (statusOf r, fromMaybe Null (decode (simpleBody r)))

call :: Application -> Method -> Text -> Maybe Value -> IO (Int, Value)
call a m path body = send a m path (maybe "" encode body)

callRaw :: Application -> Method -> Text -> BL.ByteString -> IO (Int, Value)
callRaw = send

newGame :: Application -> Text -> Text -> IO Value
newGame a size first = do
  (code, g) <- send a methodPost "/api/v1/games" (encode (object ["size" .= size, "first" .= first, "level" .= ("ab2" :: Text)]))
  code @?= 201
  pure g

gameUrl :: Value -> Text
gameUrl g = "/api/v1/games/" <> str "id" g

pass :: Application -> Value -> (Int, Int) -> IO (Int, Value)
pass a g (x, y) = send a methodPost (gameUrl g <> "/passes") (encode (object ["to" .= object ["x" .= x, "y" .= y]]))

-- | Plays the first legal target each turn until the game ends.
playUntilOver :: Application -> Value -> IO Value
playUntilOver a g = go (200 :: Int) g
  where
    go 0 cur = pure cur
    go n cur = case (field "result" cur, arr "legal" cur) of
      (Null, t : _) -> do
        (_, next) <- pass a cur (point t)
        go (n - 1) next
      _ -> pure cur

-- JSON helpers -------------------------------------------------------------------

asObject :: Value -> KeyMap.KeyMap Value
asObject (Object o) = o
asObject _ = KeyMap.empty

field :: Text -> Value -> Value
field k v = fromMaybe Null (KeyMap.lookup (Key.fromText k) (asObject v))

obj :: Text -> Value -> Value
obj = field

arr :: Text -> Value -> [Value]
arr k v = case field k v of
  Array xs -> toList xs
  _ -> []

str :: Text -> Value -> Text
str k v = case field k v of
  String t -> t
  other' -> T.pack (show other')

num :: Text -> Value -> Int
num k v = case field k v of
  Number n -> fromMaybe (-1) (toBoundedInteger n)
  _ -> -1

point :: Value -> (Int, Int)
point v = (num "x" v, num "y" v)

neighbour :: (Int, Int) -> (Int, Int) -> Bool
neighbour (a, b) (c, d) = abs (a - c) <= 1 && abs (b - d) <= 1 && (a, b) /= (c, d)

touched :: Value -> [(Int, Int)]
touched g = concat [[point (obj "from" p), point (obj "to" p)] | p <- arr "passes" g]

firstOf :: [Value] -> Value
firstOf (x : _) = x
firstOf [] = Null
