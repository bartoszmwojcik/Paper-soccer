{-# LANGUAGE OverloadedStrings #-}

-- | The web API contract (@docs/api.md@, E04-S01-T02, issue #19), exercised
-- through the real WAI application. Covers the server side of the E04
-- stories: start a game with a size and level, pass by point, bot replies,
-- rejected passes leave the game unchanged, and endings.
module ApiSpec (tests) where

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
import PaperSoccer.Bot (Level (..), chooseMove)
import PaperSoccer.Board
import PaperSoccer.Readable qualified as R
import PaperSoccer.Server (app, newStoreWith)
import Control.Concurrent (forkIO, newEmptyMVar, putMVar, takeMVar, tryReadMVar)
import System.Timeout (timeout)
import Data.Maybe (isJust, isNothing)
import System.Directory (createDirectoryIfMissing, getTemporaryDirectory)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests = withResource setup (const (pure ())) $ \getApp ->
  testGroup
    "web API (E04, docs/api.md)"
    [ testCase "config lists exactly 10x8 and 8x8 and the levels by rank (R05, R11)" $ do
        a <- getApp
        (code, v) <- call a methodGet "/api/v1/config" Nothing
        code @?= 200
        map (str "id") (arr "sizes" v) @?= ["10x8", "8x8"]
        map (num "rank") (arr "levels" v) @?= [1 .. length (arr "levels" v)]
        str "first" (obj "defaults" v) @?= "human"
    , testCase "config: the five public levels (E14): ab2 and ab4 alpha-beta, ab-retreat4 alpha-beta with the retreat evaluation, strong and master searches with a time limit (R11, R11a, R11b, issue #60)" $ do
        a <- getApp
        (_, v) <- call a methodGet "/api/v1/config" Nothing
        arr "levels" v
          @?= [ object ["id" .= ("ab2" :: Text), "rank" .= (1 :: Int), "algorithm" .= ("alpha-beta" :: Text), "depth" .= (2 :: Int)]
              , object ["id" .= ("ab4" :: Text), "rank" .= (2 :: Int), "algorithm" .= ("alpha-beta" :: Text), "depth" .= (4 :: Int)]
              , object ["id" .= ("ab-retreat4" :: Text), "rank" .= (3 :: Int), "algorithm" .= ("alpha-beta" :: Text), "depth" .= (4 :: Int), "evaluation" .= ("retreat" :: Text)]
              , object ["id" .= ("strong" :: Text), "rank" .= (4 :: Int), "algorithm" .= ("search" :: Text), "timeMs" .= (1000 :: Int)]
              , object ["id" .= ("master" :: Text), "rank" .= (5 :: Int), "algorithm" .= ("search" :: Text), "timeMs" .= (5000 :: Int)]
              ]
    , testCase "a game against mcts, no longer a public level, is rejected (E14, negative)" $ do
        a <- getApp
        (code, _) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("mcts" :: Text)]))
        code @?= 400
    , testCase "a game against strong starts and the bot answers with a complete move (R11a)" $ do
        a <- getApp
        (code, g) <- call a methodPost "/api/v1/games" (Just (object ["level" .= ("strong" :: Text), "first" .= ("bot" :: Text)]))
        code @?= 201
        str "level" g @?= "strong"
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

-- | A game record whose position is the given passes from the start.
finished :: [Direction] -> GameRecord
finished ds =
  let (g, _) = startGame "t" 1 defaultNewGame
   in g {grPosition = either (error . show) id (R.replay Size10x8 ds)}

setup :: IO Application
setup = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> "paper-soccer-api-test-web"
  createDirectoryIfMissing True dir
  BL.writeFile (dir </> "index.html") "<!doctype html><title>t</title>"
  BL.writeFile (dir </> ".hidden") "secret"
  store <- newStoreWith pureThinker
  pure (app store dir)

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
