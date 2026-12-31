{-# LANGUAGE OverloadedStrings #-}

-- | Tournaments (E64-E66, spec @.ai/specs/2026-12-30-tournament.md@): the
-- pure rules of "PaperSoccer.League" (pairing, series, end, deletion,
-- table) and the HTTP flows of @docs/api.md@ › Tournaments against the real
-- WAI application, with its own clock and a data directory.
module LeagueSpec (tests) where

import Control.Concurrent (forkIO, threadDelay)
import Control.Concurrent.MVar (newEmptyMVar, putMVar, takeMVar)
import Control.Monad (forM_, replicateM_)
import System.Timeout (timeout)
import Data.Aeson (Value (..), decode, encode, object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.Foldable (toList)
import Data.IORef (IORef, atomicModifyIORef', newIORef, readIORef, writeIORef)
import Data.List (nub, sort)
import Data.Maybe (fromMaybe, isJust)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time
import Network.HTTP.Types (HeaderName, Method, methodGet, methodPost)
import Network.Wai (Application, requestHeaders, requestMethod)
import Network.Wai.Test (SRequest (..), SResponse (..), defaultRequest, runSession, setPath, srequest)
import PaperSoccer.Account (openAccounts, AccountsConfig (..))
import PaperSoccer.Api (pureThinker)
import PaperSoccer.Board (Player (..), Size (..))
import PaperSoccer.History (Body (..), Entry (..), GameDoc (..), decodeEntry, encodeEntry, flush, mTournament, newMeta, openHistory, prepareDataDir)
import PaperSoccer.League
import PaperSoccer.Server (Store, StoreConfig (..), app, startTournaments, storeHistory, leagueBotGames, leagueSweep, newStoreFrom, withAccounts, withLeagues)
import PaperSoccer.Totp (base32Decode, parseAccountsKey, totpAt)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, doesFileExist, getTemporaryDirectory, removeDirectoryRecursive)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (==>))

tests :: TestTree
tests =
  testGroup
    "tournaments (E64-E66)"
    [ pureTests
    , createTests
    , signUpTests
    , botTests
    , pvpTests
    , botBotTests
    , endTests
    , restartTests
    , deleteTests
    , startupTests
    ]

-- Pure rules -----------------------------------------------------------------------------

t0 :: UTCTime
t0 = UTCTime (fromGregorian 2026 12 30) (fromIntegral (10 * 3600 :: Int))

ala, ola :: Account
ala = ("ala", t0)
ola = ("ola", t0)

settings :: Int -> Settings
settings b = Settings Size10x8 b 24

-- | A league with @n@ people (ala first) started at 't0'.
started :: Int -> Int -> League
started b n =
  let l0 = newLeague "x" t0 ala (NewLeague "" (settings b) [] (Just "Ala"))
      l1 = foldl (\l i -> either (error . show) id (signUp ("p" <> T.pack (show i), t0) ("P" <> T.pack (show i)) l)) l0 [1 .. n - 1]
   in either (error . show) id (startLeague t0 7 ala l1)

pureTests :: TestTree
pureTests =
  testGroup
    "rules (PaperSoccer.League)"
    [ testProperty "every pair plays exactly one match (R23)" $ \n0 ->
        let n = 2 + (abs n0 `mod` 15)
            ms = leMatches (started 1 n)
         in length ms == n * (n - 1) `div` 2
              && nub [(maA m, maB m) | m <- ms] == [(maA m, maB m) | m <- ms]
              && all (\m -> maA m < maB m && maB m < n) ms
    , testProperty "equal points share a place; a place is 1 + those with more points (R25)" $ \ws ->
        let l = started 1 5
            ms = zipWith (\m w -> m {maResult = Just (if w then Just (maA m) else Nothing)}) (leMatches l) (ws <> repeat False)
            rows = standings l {leMatches = ms}
         in all (\r -> rPlace r == 1 + length (filter (\x -> rPoints x > rPoints r) rows)) rows
              && sort (map rNo rows) == [0 .. 4]
    , testCase "a best-of-3 match is decided at two wins and counts as one match" $ do
        let l = started 3 2
            l1 = endGame 0 1 l
            l2 = endGame 0 1 l1
        maResult (head (leMatches l1)) @?= Nothing
        maResult (head (leMatches l2)) @?= Just (Just 1)
        map rPoints (standings l2) @?= [1, 0]
        map rPlayed (standings l2) @?= [1, 1]
    , testCase "at the end: ahead wins, level is zero for both, not started is zero (R24, T10)" $ do
        let l = started 3 3
            l1 = endGame 0 0 (endGame 1 0 (endGame 1 2 l))
            end = addUTCTime (24 * 3600) t0
            l2 = settle end l1
        map maResult (leMatches l2) @?= [Just (Just 0), Just Nothing, Just Nothing]
        lePhase l2 @?= Ended t0 end end
    , testCase "a game on at the end finishes first; then the tournament ends" $ do
        let l = beginGame 0 (LiveGame LGame "g" (Just 0) False) (started 1 2)
            end = addUTCTime (24 * 3600) t0
            l1 = settle end l
        isJust (maResult (head (leMatches l1))) @?= False
        phaseText (lePhase l1) @?= "running"
        let l2 = settle (addUTCTime 60 end) (endGame 0 0 l1)
        maResult (head (leMatches l2)) @?= Just (Just 0)
        lePhase l2 @?= Ended t0 end (addUTCTime 60 end)
    , testCase "deleting an account: before the start the sign-up goes, a creator cancels (T13)" $ do
        let l0 = newLeague "x" t0 ala (NewLeague "" (settings 1) ["ab2"] (Just "Ala"))
            l1 = either (error . show) id (signUp ola "Ola" l0)
        length (leContestants (forgetUser t0 "ola" l1)) @?= 2
        lePhase (forgetUser t0 "ala" l1) @?= Cancelled t0
    , testCase "deleting an account after the start: results stay, the name goes, open matches close" $ do
        let l = endGame 0 1 (started 1 3)
            l1 = forgetUser t0 "p1" l
        leContestants l1 !! 1 @?= Person Nothing Nothing Nothing
        map maResult (leMatches l1) @?= [Just (Just 1), Nothing, Just Nothing]
        personNo ("p1", t0) l1 @?= Nothing
    , testCase "a new account with a freed username is someone else" $ do
        let l = started 1 2
        personNo ("p1", addUTCTime 1 t0) l @?= Nothing
        personNo ("p1", t0) l @?= Just 1
    , testCase "the saved document reads back as it was, without the games on" $ do
        let l = endGame 1 2 (beginGame 0 (LiveGame LPvp "g" (Just 0) True) (started 1 3))
        decodeLeague (encodeLeague l) @?= Right (cutGame 0 l)
    , testCase "a history entry keeps its tournament mark; one without it keeps its bytes" $ do
        let doc = BGame (GameDoc Size10x8 "ab2" First [] False Null Nothing)
            plain = Entry "g1" (newMeta t0 False Nothing) doc
            marked = plain {eMeta = (eMeta plain) {mTournament = Just ("t1", 3)}}
        decodeEntry (encodeEntry marked) @?= Right marked
        decodeEntry (encodeEntry plain) @?= Right plain
        KeyMap.member "tournament" (asObject (encodeEntry plain)) @?= False
    , testProperty "sign-up never adds an account twice" $ \k ->
        k > 0 ==>
          let l0 = newLeague "x" t0 ala (NewLeague "" (settings 1) [] Nothing)
              l = iterate (either (error . show) id . signUp ola "Ola") l0 !! k
           in length (leContestants l) == 1
    ]
  where
    asObject (Object o) = o
    asObject _ = KeyMap.empty

-- The server -----------------------------------------------------------------------------

data Srv = Srv
  { sApp :: Application
  , sStore :: Store
  , sClock :: IORef UTCTime
  , sDir :: FilePath
  }

freshDir :: String -> IO FilePath
freshDir name = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> ("paper-soccer-league-test-" <> name)
  exists <- doesDirectoryExist dir
  if exists then removeDirectoryRecursive dir else pure ()
  createDirectoryIfMissing True dir
  pure dir

adminToken :: ByteString
adminToken = "admin-token-for-the-league-tests"

-- | A server with accounts and tournaments on over the directory.
serverOver :: FilePath -> UTCTime -> IO Srv
serverOver dir start = do
  prepareDataDir dir >>= either assertFailure pure
  clock <- newIORef start
  counter <- newIORef (0 :: Int)
  let random n = do
        k <- atomicModifyIORef' counter (\c -> (c + 1, c))
        pure (BS.pack (take n (cycle (map fromIntegral [k, k `div` 256, 7 * k + 3, 13]))))
      key = fromMaybe (error "key") (parseAccountsKey (BC.pack (replicate 64 'b')))
  h <- openHistory (Just dir) (readIORef clock)
  store0 <- newStoreFrom (StoreConfig False pureThinker h (Just adminToken))
  r <- openAccounts (AccountsConfig dir key (readIORef clock) random)
  (ax, _) <- either (\e -> assertFailure e >> undefined) pure r
  leagues <- openLeagues (Just dir)
  let store = withLeagues leagues (withAccounts ax store0)
  web <- (</> "paper-soccer-league-test-web") <$> getTemporaryDirectory
  createDirectoryIfMissing True web
  pure (Srv (app store web) store clock dir)

server :: String -> IO Srv
server name = freshDir name >>= \d -> serverOver d t0

advance :: Srv -> Double -> IO ()
advance s secs = readIORef (sClock s) >>= writeIORef (sClock s) . addUTCTime (realToFrac secs)

data Resp = Resp {rStatus :: Int, rBody :: Value, rCookie :: Maybe ByteString}

request :: Srv -> Method -> Text -> [(HeaderName, ByteString)] -> Maybe Value -> IO Resp
request s m path hs body = do
  let base = setPath defaultRequest (encodeUtf8 path)
      req = base {requestMethod = m, requestHeaders = hs <> requestHeaders base}
  resp <- runSession (srequest (SRequest req (maybe "" encode body))) (sApp s)
  let cookie = case [v | (k, v) <- simpleHeaders resp, k == "Set-Cookie"] of
        (c : _) | Just rest <- BS.stripPrefix "ps_session=" c, let t = BC.takeWhile (/= ';') rest, not (BS.null t) -> Just t
        _ -> Nothing
  pure (Resp (fromEnum (simpleStatus resp)) (fromMaybe Null (decode (simpleBody resp))) cookie)

type Who' = [(HeaderName, ByteString)]

json :: Who'
json = [("Content-Type", "application/json")]

as :: ByteString -> Who'
as tok = ("Cookie", "ps_session=" <> tok) : json

post :: Srv -> Who' -> Text -> Value -> IO Resp
post s hs path body = request s methodPost path (json <> hs) (Just body)

get :: Srv -> Who' -> Text -> IO Resp
get s hs path = request s methodGet path hs Nothing

field :: Text -> Value -> Value
field k (Object o) = fromMaybe Null (KeyMap.lookup (Key.fromText k) o)
field _ _ = Null

str :: Text -> Value -> Text
str k v = case field k v of
  String t -> t
  _ -> ""

int :: Text -> Value -> Maybe Int
int k v = case field k v of
  Number n -> toBoundedInteger n
  _ -> Nothing

list :: Text -> Value -> [Value]
list k v = case field k v of
  Array xs -> toList xs
  _ -> []

errCode :: Resp -> Text
errCode = str "code" . field "error" . rBody

-- | Creates an account and answers its session token.
account :: Srv -> Text -> IO ByteString
account s user = do
  r <- post s [] "/api/v1/account/setup" (object ["username" .= user])
  let secret = fromMaybe "" (base32Decode (str "secret" (rBody r)))
  now <- readIORef (sClock s)
  let code = let x = show (totpAt secret now) in replicate (6 - length x) '0' <> x
  c <- post s [] "/api/v1/account/confirm" (object ["setupId" .= str "setupId" (rBody r), "code" .= code, "storeGames" .= True])
  rStatus c @?= 201
  pure (fromMaybe "" (rCookie c))

-- | Creates a tournament; answers it.
create :: Srv -> ByteString -> Value -> IO Value
create s tok body = do
  r <- post s (as tok) "/api/v1/tournaments" body
  rStatus r @?= 201
  pure (rBody r)

tourPath :: Value -> Text
tourPath t = "/api/v1/tournaments/" <> str "id" t

-- | Three people (ala creates and plays, ola and ela sign up), the given
-- bots; started. Answers the tokens and the tournament.
threePeople :: Srv -> Int -> [Text] -> IO ([ByteString], Value)
threePeople s bestOf bots = do
  a <- account s "ala"
  o <- account s "ola"
  e <- account s "ela"
  t <- create s a (object ["hours" .= (24 :: Int), "bestOf" .= bestOf, "bots" .= bots, "play" .= True, "name" .= ("Ala" :: Text)])
  _ <- post s (as o) (tourPath t <> "/join") (object ["name" .= ("Ola" :: Text)])
  _ <- post s (as e) (tourPath t <> "/join") (object ["name" .= ("Ela" :: Text)])
  r <- post s (as a) (tourPath t <> "/start") (object [])
  rStatus r @?= 200
  pure ([a, o, e], rBody r)

-- | The number of the match between two contestants.
matchOf :: Value -> Int -> Int -> Int
matchOf t x y = head [fromMaybe (-1) (int "no" m) | m <- list "matches" t, (int "a" m, int "b" m) `elem` [(Just x, Just y), (Just y, Just x)]]

matchAt :: Value -> Int -> Value
matchAt t k = list "matches" t !! k

play :: Srv -> ByteString -> Value -> Int -> IO Resp
play s tok t k = post s (as tok) (tourPath t <> "/matches/" <> T.pack (show k) <> "/play") (object [])

-- HTTP flows -------------------------------------------------------------------------------

createTests :: TestTree
createTests =
  testGroup
    "setting up (E64-S01)"
    [ testCase "without accounts the paths do not exist" $ do
        h <- openHistory Nothing (pure t0)
        store <- newStoreFrom (StoreConfig False pureThinker h Nothing)
        web <- (</> "paper-soccer-league-test-web") <$> getTemporaryDirectory
        let s = Srv (app store web) store undefined ""
        r <- get s [] "/api/v1/tournaments/abc"
        rStatus r @?= 404
    , testCase "a logged-in person creates one, open for sign-up; nobody else lists it" $ do
        s <- server "create"
        a <- account s "ala"
        o <- account s "ola"
        t <- create s a (object ["title" .= ("Zespół" :: Text), "size" .= ("8x8" :: Text), "bestOf" .= (3 :: Int), "hours" .= (48 :: Int), "bots" .= ["ab2", "ab4" :: Text], "play" .= True, "name" .= ("Ala" :: Text)])
        str "state" t @?= "open"
        T.length (str "id" t) @?= 32
        str "id" (field "size" t) @?= "8x8"
        int "bestOf" t @?= Just 3
        length (list "contestants" t) @?= 3
        field "you" t @?= object ["creator" .= True, "no" .= (0 :: Int)]
        mine <- get s (as a) "/api/v1/tournaments"
        map (str "id") (list "tournaments" (rBody mine)) @?= [str "id" t]
        theirs <- get s (as o) "/api/v1/tournaments"
        list "tournaments" (rBody theirs) @?= []
        anon <- get s [] (tourPath t)
        rStatus anon @?= 200
        field "you" (rBody anon) @?= Null
    , testCase "not logged in: refused, nothing created" $ do
        s <- server "create-anon"
        r <- post s [] "/api/v1/tournaments" (object ["hours" .= (24 :: Int)])
        rStatus r @?= 401
        listing <- get s [] "/api/v1/tournaments"
        rStatus listing @?= 401
    , testCase "outside the limits: refused with the reason (T1)" $ do
        s <- server "create-limits"
        a <- account s "ala"
        let bad body reason = do
              r <- post s (as a) "/api/v1/tournaments" body
              rStatus r @?= 400
              str "reason" (field "error" (rBody r)) @?= reason
        bad (object ["hours" .= (0 :: Int)]) "hours"
        bad (object ["hours" .= (721 :: Int)]) "hours"
        bad (object []) "hours"
        bad (object ["hours" .= (1 :: Int), "bestOf" .= (2 :: Int)]) "bestOf"
        bad (object ["hours" .= (1 :: Int), "bots" .= replicate 9 ("ab2" :: Text)]) "bots"
        bad (object ["hours" .= (1 :: Int), "bots" .= ["no-such-level" :: Text]]) "bots"
        bad (object ["hours" .= (1 :: Int), "play" .= True]) "nickname"
        bad (object ["hours" .= (1 :: Int), "size" .= ("9x9" :: Text)]) "size"
        noJson <- request s methodPost "/api/v1/tournaments" [("Cookie", "ps_session=" <> a)] (Just (object ["hours" .= (1 :: Int)]))
        rStatus noJson @?= 400
        listing <- get s (as a) "/api/v1/tournaments"
        list "tournaments" (rBody listing) @?= []
    , testCase "an account has at most 5 tournaments it created that have not ended" $ do
        s <- server "create-five"
        a <- account s "ala"
        mapM_ (const (create s a (object ["hours" .= (1 :: Int)]))) [1 .. 5 :: Int]
        r <- post s (as a) "/api/v1/tournaments" (object ["hours" .= (1 :: Int)])
        rStatus r @?= 409
        errCode r @?= "too-many-tournaments"
    ]

signUpTests :: TestTree
signUpTests =
  testGroup
    "signing up and starting (E64-S02, S03, S04)"
    [ testCase "an invited person signs up once; the creator starts; the pairs are there" $ do
        s <- server "signup"
        a <- account s "ala"
        o <- account s "ola"
        t <- create s a (object ["hours" .= (24 :: Int), "bots" .= ["ab2" :: Text]])
        early <- post s (as a) (tourPath t <> "/start") (object [])
        rStatus early @?= 409
        errCode early @?= "too-few-contestants"
        j1 <- post s (as o) (tourPath t <> "/join") (object ["name" .= ("Ola" :: Text)])
        rStatus j1 @?= 200
        j2 <- post s (as o) (tourPath t <> "/join") (object ["name" .= ("Ola" :: Text)])
        length (list "contestants" (rBody j2)) @?= 2
        field "you" (rBody j2) @?= object ["creator" .= False, "no" .= (0 :: Int)]
        anon <- post s [] (tourPath t <> "/join") (object ["name" .= ("X" :: Text)])
        rStatus anon @?= 401
        badName <- post s (as a) (tourPath t <> "/join") (object ["name" .= ("" :: Text)])
        rStatus badName @?= 400
        notCreator <- post s (as o) (tourPath t <> "/start") (object [])
        rStatus notCreator @?= 403
        errCode notCreator @?= "not-creator"
        go <- post s (as a) (tourPath t <> "/start") (object [])
        rStatus go @?= 200
        let v = rBody go
        str "state" v @?= "running"
        length (list "matches" v) @?= 1
        length (list "table" v) @?= 2
        str "endsAt" v @?= "2026-12-31T10:00:00.000Z"
        e <- account s "ela"
        late <- post s (as e) (tourPath t <> "/join") (object ["name" .= ("Ela" :: Text)])
        rStatus late @?= 409
        errCode late @?= "sign-up-closed"
        mine <- get s (as o) "/api/v1/tournaments"
        map (str "state") (list "tournaments" (rBody mine)) @?= ["running"]
        missing <- get s [] "/api/v1/tournaments/0123456789abcdef0123456789abcdef"
        rStatus missing @?= 404
    ]

botTests :: TestTree
botTests =
  testGroup
    "a person against a bot (E65-S02, S04)"
    [ testCase "the game starts at once, its result enters the table once" $ do
        s <- server "bot"
        ([a, _, _], t) <- threePeople s 1 ["ab2"]
        let k = matchOf t 0 3
        p <- play s a t k
        rStatus p @?= 200
        let g = field "game" (rBody p)
        str "kind" g @?= "game"
        again <- play s a t k
        str "id" (field "game" (rBody again)) @?= str "id" g
        gameNow <- get s [] ("/api/v1/games/" <> str "id" g)
        str "id" (field "size" (rBody gameNow)) @?= "10x8"
        str "level" (rBody gameNow) @?= "ab2"
        _ <- post s [] ("/api/v1/games/" <> str "id" g <> "/resign") (object [])
        t1 <- rBody <$> get s [] (tourPath t)
        field "result" (matchAt t1 k) @?= object ["winner" .= (3 :: Int)]
        [fromMaybe 0 (int "points" r) | r <- list "table" t1, int "no" r == Just 3] @?= [1]
        closed <- play s a t k
        errCode closed @?= "match-closed"
        o <- play s a t (matchOf t 1 2)
        errCode o @?= "not-your-match"
    , testCase "a game left for 10 minutes on the person's turn is lost (T8)" $ do
        s <- server "bot-idle"
        ([a, _, _], t) <- threePeople s 1 ["ab2"]
        let k = matchOf t 0 3
        _ <- play s a t k
        advance s 601
        t1 <- rBody <$> get s [] (tourPath t)
        field "result" (matchAt t1 k) @?= object ["winner" .= (3 :: Int)]
    , testCase "a bot game carries the turn clock; a held pass confirms itself after a minute (#440, #441)" $ do
        s <- server "bot-held"
        ([a, _, _], t) <- threePeople s 1 ["ab2"]
        p <- play s a t (matchOf t 0 3)
        let gp = "/api/v1/games/" <> str "id" (field "game" (rBody p))
        g <- rBody <$> get s (as a) gp
        str "turn" g @?= "human"
        (str "turnDeadline" g /= "") @?= True
        field "confirmDeadline" g @?= Null
        let to = case list "legal" g of
              (x : _) -> x
              [] -> Null
        h <- post s (as a) (gp <> "/passes") (object ["to" .= to, "hold" .= True])
        rStatus h @?= 200
        field "awaitingConfirm" (rBody h) @?= Bool True
        (str "confirmDeadline" (rBody h) /= "") @?= True
        advance s 30
        early <- rBody <$> get s (as a) gp
        length (list "pending" early) @?= 1
        advance s 31
        done <- rBody <$> get s (as a) gp
        list "pending" done @?= []
        field "awaitingConfirm" done @?= Bool False
        (length (list "passes" done) >= 2) @?= True
        str "turn" done @?= "human"
    , testCase "best of 3: the match goes on until a side has two wins (R14, R15)" $ do
        s <- server "bot-series"
        ([a, _, _], t) <- threePeople s 3 ["ab2"]
        let k = matchOf t 0 3
            loseOne = do
              p <- play s a t k
              _ <- post s [] ("/api/v1/games/" <> str "id" (field "game" (rBody p)) <> "/resign") (object [])
              rBody <$> get s [] (tourPath t)
        t1 <- loseOne
        field "result" (matchAt t1 k) @?= Null
        list "wins" (matchAt t1 k) @?= [Number 3]
        t2 <- loseOne
        field "result" (matchAt t2 k) @?= object ["winner" .= (3 :: Int)]
        list "score" (matchAt t2 k) @?= [Number 0, Number 2]
        closed <- play s a t k
        errCode closed @?= "match-closed"
    ]

pvpTests :: TestTree
pvpTests =
  testGroup
    "two people (E65-S01)"
    [ testCase "one opens, only the opponent joins, the result enters the table" $ do
        s <- server "pvp"
        ([a, o, e], t) <- threePeople s 1 []
        let k = matchOf t 0 1
        p1 <- play s a t k
        let g = field "game" (rBody p1)
        str "kind" g @?= "pvp"
        field "live" (matchAt (field "tournament" (rBody p1)) k) @?= object ["kind" .= ("pvp" :: Text), "by" .= (0 :: Int), "waiting" .= True]
        -- #442: the opponent's own list says who waits for them; the opener's and a third person's do not
        let aName = head [str "name" c | c <- list "contestants" (field "tournament" (rBody p1)), field "no" c == Number 0]
            waitingOf r = [w | x <- list "tournaments" (rBody r), str "id" x == str "id" t, Array ws <- [field "waiting" x], String w <- toList ws]
        forOpp <- get s (as o) "/api/v1/tournaments"
        waitingOf forOpp @?= [aName]
        forOpener <- get s (as a) "/api/v1/tournaments"
        waitingOf forOpener @?= []
        forThird <- get s (as e) "/api/v1/tournaments"
        waitingOf forThird @?= []
        intruder <- play s e t k
        errCode intruder @?= "not-your-match"
        byLink <- post s [] ("/api/v1/pvp/" <> str "id" g <> "/join") (object ["nickname" .= ("X" :: Text)])
        rStatus byLink @?= 403
        p2 <- play s o t k
        let g2 = field "game" (rBody p2)
        joined <- get s (as o) "/api/v1/tournaments"
        [w | x <- list "tournaments" (rBody joined), Array ws <- [field "waiting" x], w <- toList ws] @?= []
        str "id" g2 @?= str "id" g
        p2again <- play s o t k
        str "seatToken" (field "game" (rBody p2again)) @?= str "seatToken" g2
        view <- get s [] ("/api/v1/pvp/" <> str "id" g)
        str "state" (rBody view) @?= "on"
        field "tournament" (rBody view) @?= object ["id" .= str "id" t, "match" .= k]
        field "code" (rBody view) @?= Null
        str "nickname" (field "guest" (rBody view)) @?= "Ola"
        _ <- post s [("X-Seat-Token", encodeUtf8 (str "seatToken" g2))] ("/api/v1/pvp/" <> str "id" g <> "/resign") (object [])
        t1 <- rBody <$> get s [] (tourPath t)
        field "result" (matchAt t1 k) @?= object ["winner" .= (0 :: Int)]
        rematch <- post s [("X-Seat-Token", encodeUtf8 (str "seatToken" g))] ("/api/v1/pvp/" <> str "id" g <> "/rematch") (object [])
        errCode rematch @?= "no-rematch"
    , testCase "an invite nobody joined within the hour leaves the match to be played again (T7)" $ do
        s <- server "pvp-expire"
        ([a, _, _], t) <- threePeople s 1 []
        let k = matchOf t 0 1
        _ <- play s a t k
        advance s 3601
        t1 <- rBody <$> get s [] (tourPath t)
        field "live" (matchAt t1 k) @?= Null
        field "result" (matchAt t1 k) @?= Null
        again <- play s a t k
        rStatus again @?= 200
    , testCase "tournament games are marked in the admin view (E66-S02)" $ do
        s <- server "pvp-admin"
        ([a, _, _], t) <- threePeople s 1 ["ab2"]
        _ <- play s a t (matchOf t 0 1)
        _ <- play s a t (matchOf t 0 3)
        r <- get s [("X-Admin-Token", adminToken)] "/api/v1/admin/entries"
        let tagged = [str "kind" x | x <- list "entries" (rBody r), field "tournament" x /= Null]
        sort tagged @?= ["game", "pvp"]
    ]

botBotTests :: TestTree
botBotTests =
  testGroup
    "bots against bots (E65-S03)"
    [ testCase "the server plays them by itself; they are in the admin view as matches" $ do
        s <- server "botbot"
        a <- account s "ala"
        t <- create s a (object ["hours" .= (24 :: Int), "bestOf" .= (3 :: Int), "bots" .= ["ab2", "ab2", "ab4" :: Text]])
        _ <- post s (as a) (tourPath t <> "/start") (object [])
        leagueBotGames (sStore s)
        t1 <- rBody <$> get s [] (tourPath t)
        map (\m -> field "result" m /= Null) (list "matches" t1) @?= [True, True, True]
        sum [fromMaybe 0 (int "points" r) | r <- list "table" t1] @?= 3
        str "state" t1 @?= "running"
        r <- get s [("X-Admin-Token", adminToken)] "/api/v1/admin/entries?kind=match"
        let tagged = [x | x <- list "entries" (rBody r), field "tournament" x /= Null]
        length tagged >= 6 @? "every game of the series is a match entry"
    , testCase "not before the start, and not again" $ do
        s <- server "botbot-once"
        a <- account s "ala"
        t <- create s a (object ["hours" .= (24 :: Int), "bots" .= ["ab2", "ab2" :: Text]])
        leagueBotGames (sStore s)
        r0 <- get s [("X-Admin-Token", adminToken)] "/api/v1/admin/entries?kind=match"
        list "entries" (rBody r0) @?= []
        _ <- post s (as a) (tourPath t <> "/start") (object [])
        leagueBotGames (sStore s)
        leagueBotGames (sStore s)
        r1 <- get s [("X-Admin-Token", adminToken)] "/api/v1/admin/entries?kind=match"
        length (list "entries" (rBody r1)) @?= 1
    ]

endTests :: TestTree
endTests =
  testGroup
    "the end of the period (E65-S05)"
    [ testCase "unplayed matches score zero for both, the table is final, nothing starts" $ do
        s <- server "end"
        ([a, _, _], t) <- threePeople s 1 ["ab2"]
        let k = matchOf t 0 3
        p <- play s a t k
        _ <- post s [] ("/api/v1/games/" <> str "id" (field "game" (rBody p)) <> "/resign") (object [])
        advance s (24 * 3600)
        leagueSweep (sStore s)
        t1 <- rBody <$> get s [] (tourPath t)
        str "state" t1 @?= "ended"
        str "endedAt" t1 @?= "2026-12-31T10:00:00.000Z"
        [field "result" m | m <- list "matches" t1, int "no" m /= Just k] @?= replicate 5 (object ["winner" .= Null])
        [(int "no" r, int "place" r) | r <- list "table" t1] @?= [(Just 3, Just 1), (Just 0, Just 2), (Just 1, Just 2), (Just 2, Just 2)]
        late <- play s a t (matchOf t 0 1)
        errCode late @?= "match-closed"
        past <- get s (as a) "/api/v1/tournaments"
        map (str "state") (list "tournaments" (rBody past)) @?= ["ended"]
        int "place" (head (list "tournaments" (rBody past))) @?= Just 2
    ]

restartTests :: TestTree
restartTests =
  testGroup
    "restarts (T12)"
    [ testCase "the tournament, its contestants and results are still there; a game cut is played again" $ do
        dir <- freshDir "restart"
        s <- serverOver dir t0
        ([a, _, _], t) <- threePeople s 1 ["ab2"]
        let k = matchOf t 0 3
            k2 = matchOf t 0 1
        p <- play s a t k
        _ <- post s [] ("/api/v1/games/" <> str "id" (field "game" (rBody p)) <> "/resign") (object [])
        _ <- get s [] (tourPath t)
        _ <- play s a t k2
        flush (storeHistory (sStore s))
        s2 <- serverOver dir (addUTCTime 60 t0)
        t1 <- rBody <$> get s2 [] (tourPath t)
        str "state" t1 @?= "running"
        length (list "contestants" t1) @?= 4
        field "result" (matchAt t1 k) @?= object ["winner" .= (3 :: Int)]
        field "live" (matchAt t1 k2) @?= Null
        str "endsAt" t1 @?= str "endsAt" t
        again <- play s2 a t k2
        rStatus again @?= 200
    ]

deleteTests :: TestTree
deleteTests =
  testGroup
    "deleting an account (E66-S03)"
    [ testCase "the results stay as a deleted account; open matches close; a new namesake gains nothing" $ do
        s <- server "delete"
        ([a, o, _], t) <- threePeople s 1 []
        let k = matchOf t 0 1
        p <- play s a t k
        _ <- play s o t k
        _ <- post s [("X-Seat-Token", encodeUtf8 (str "seatToken" (field "game" (rBody p))))] ("/api/v1/pvp/" <> str "id" (field "game" (rBody p)) <> "/resign") (object [])
        _ <- get s [] (tourPath t)
        -- ala deletes her account with a fresh code
        deleteWithCode s a
        t1 <- rBody <$> get s [] (tourPath t)
        let me = head (list "contestants" t1)
        field "name" me @?= Null
        field "deleted" me @?= Bool True
        field "result" (matchAt t1 k) @?= object ["winner" .= (1 :: Int)]
        field "result" (matchAt t1 (matchOf t 0 2)) @?= object ["winner" .= Null]
        a2 <- account s "ala"
        mine <- get s (as a2) "/api/v1/tournaments"
        list "tournaments" (rBody mine) @?= []
        raw <- readFile (sDir s </> "tournaments" </> (T.unpack (str "id" t) <> ".json"))
        ("\"ala\"" `T.isInfixOf` T.pack raw, "\"Ala\"" `T.isInfixOf` T.pack raw) @?= (False, False)
    ]
  where
    deleteWithCode s tok = do
      -- the account's secret is not kept by 'account'; delete through the admin instead
      _ <- pure tok
      r <- post s [("X-Admin-Token", adminToken)] "/api/v1/admin/accounts/ala/delete" (object [])
      rStatus r @?= 200

startupTests :: TestTree
startupTests =
  testGroup
    "the server's start and its locks (review of #438)"
    [ testCase "startTournaments saves to the data directory and runs the bot worker by itself" $ do
        dir <- freshDir "startup"
        s0 <- serverOver dir t0
        st <- startTournaments (Just dir) (sStore s0)
        web <- (</> "paper-soccer-league-test-web") <$> getTemporaryDirectory
        let s = s0 {sApp = app st web, sStore = st}
        a <- account s "ala"
        t <- create s a (object ["hours" .= (24 :: Int), "bots" .= ["ab2", "ab2" :: Text]])
        saved <- doesFileExist (dir </> "tournaments" </> (T.unpack (str "id" t) <> ".json"))
        saved @?= True
        _ <- post s (as a) (tourPath t <> "/start") (object [])
        let waitDone n = do
              v <- rBody <$> get s [] (tourPath t)
              if field "result" (matchAt v 0) /= Null || n <= (0 :: Int) then pure v else threadDelay 500000 >> waitDone (n - 1)
        v <- waitDone 40
        field "result" (matchAt v 0) /= Null @? "the worker played the bot match without being called"
    , testCase "deleting an account while its matches are played does not hang" $ do
        s <- server "delete-race"
        ([a, o, _], t) <- threePeople s 1 ["ab2"]
        done <- newEmptyMVar
        forM_ [(a, matchOf t 0 3), (a, matchOf t 0 1), (o, matchOf t 0 1), (o, matchOf t 1 3)] $ \(tok, k) ->
          forkIO (replicateM_ 20 (play s tok t k) >> putMVar done ())
        r <- timeout 20000000 $ do
          d <- post s [("X-Admin-Token", adminToken)] "/api/v1/admin/accounts/ala/delete" (object [])
          replicateM_ 4 (takeMVar done)
          pure (rStatus d)
        r @?= Just 200
        t1 <- timeout 5000000 (get s [] (tourPath t))
        fmap (field "deleted" . head . list "contestants" . rBody) t1 @?= Just (Bool True)
    ]
