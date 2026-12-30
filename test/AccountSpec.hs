{-# LANGUAGE OverloadedStrings #-}

-- | Accounts and login, the server side (spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@, E53-S01-S03,
-- Acceptance). Every test drives the real WAI application with its own
-- clock and a counting random source; codes are computed from the setup
-- answer's key with the server's TOTP.
module AccountSpec (tests) where

import Control.Exception (IOException, try)
import Control.Monad (forM_, replicateM_, when)
import Data.Aeson (Value (..), decode, encode, object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.IORef (IORef, atomicModifyIORef', newIORef, readIORef, writeIORef)
import Data.List (isInfixOf, sort)
import Data.Maybe (fromMaybe)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time
import GHC.Clock (getMonotonicTime)
import Network.HTTP.Types (HeaderName, Method, methodGet, methodPost)
import Network.Wai (Application, requestHeaders, requestMethod)
import Network.Wai.Test (SRequest (..), SResponse (..), defaultRequest, runSession, setPath, srequest)
import PaperSoccer.Account (Accounts, AccountsConfig (..), openAccounts, trustProxies)
import PaperSoccer.Api (pureThinker)
import PaperSoccer.History (History, flush, forgetAccount, openHistory, prepareDataDir)
import PaperSoccer.Server (StoreConfig (..), app, newStoreFrom, withAccounts)
import PaperSoccer.Totp (AccountsKey, base32Decode, parseAccountsKey, totpAt)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, doesFileExist, getPermissions, getTemporaryDirectory, listDirectory, removeDirectoryRecursive, removeFile, setOwnerWritable, setPermissions)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "accounts and login (E53)"
    [ offTests
    , createTests
    , loginTests
    , sessionTests
    , resetTests
    , storeTests
    , ownTests
    , deleteTests
    , saveTests
    , deleteRequestTests
    ]

-- Fixed times, keys and the server ------------------------------------------------------

t0 :: UTCTime
t0 = UTCTime (fromGregorian 2026 12 24) (fromIntegral (10 * 3600 + 15 * 60 :: Int) + 0.123)

later :: Double -> UTCTime -> UTCTime
later s = addUTCTime (realToFrac s)

day :: Double
day = 86400

keyOf :: Char -> AccountsKey
keyOf c = fromMaybe (error "key") (parseAccountsKey (BC.pack (replicate 64 c)))

adminToken :: ByteString
adminToken = "admin-token-for-the-accounts-tests"

data Srv = Srv
  { sApp :: Application
  , sClock :: IORef UTCTime
  , sHistory :: History
  }

freshDir :: String -> IO FilePath
freshDir name = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> ("paper-soccer-account-test-" <> name)
  exists <- doesDirectoryExist dir
  if exists then removeDirectoryRecursive dir else pure ()
  createDirectoryIfMissing True dir
  pure dir

-- | A server with accounts on over the directory, with the given key, a
-- clock starting at the given time and a random source that never repeats.
serverAt :: FilePath -> AccountsKey -> UTCTime -> IO (Srv, [String])
serverAt = serverAtWith id

-- | 'serverAt' with a change to the account store (#417: the trusted proxies).
serverAtWith :: (Accounts -> Accounts) -> FilePath -> AccountsKey -> UTCTime -> IO (Srv, [String])
serverAtWith change dir key start = do
  prepareDataDir dir >>= either assertFailure pure
  clock <- newIORef start
  counter <- newIORef (0 :: Int)
  let random n = do
        k <- atomicModifyIORef' counter (\c -> (c + 1, c))
        pure (BS.pack (take n (cycle (map fromIntegral [k, k `div` 256, 7 * k + 3, 11]))))
  h <- openHistory (Just dir) (readIORef clock)
  store <- newStoreFrom (StoreConfig False pureThinker h (Just adminToken))
  r <- openAccounts (AccountsConfig dir key (readIORef clock) random)
  (ax, logs) <- either (\e -> assertFailure e >> undefined) pure r
  web <- (</> "paper-soccer-account-test-web") <$> getTemporaryDirectory
  createDirectoryIfMissing True web
  pure (Srv (app (withAccounts (change ax) store) web) clock h, logs)

server :: String -> IO Srv
server name = do
  dir <- freshDir name
  fst <$> serverAt dir (keyOf 'a') t0

setClock :: Srv -> UTCTime -> IO ()
setClock s = writeIORef (sClock s)

advance :: Srv -> Double -> IO ()
advance s secs = readIORef (sClock s) >>= setClock s . later secs

-- Requests ------------------------------------------------------------------------------

data Resp = Resp
  { rStatus :: Int
  , rHeaders :: [(HeaderName, ByteString)]
  , rBody :: Value
  }

request :: Application -> Method -> Text -> [(HeaderName, ByteString)] -> Maybe Value -> IO Resp
request a m path hs body = do
  let base = setPath defaultRequest (encodeUtf8 path)
      req = base {requestMethod = m, requestHeaders = hs <> requestHeaders base}
  resp <- runSession (srequest (SRequest req (maybe "" encode body))) a
  let v = fromMaybe Null (decode (simpleBody resp))
  pure (Resp (fromEnum (simpleStatus resp)) (simpleHeaders resp) v)

json :: [(HeaderName, ByteString)]
json = [("Content-Type", "application/json")]

post :: Srv -> Text -> [(HeaderName, ByteString)] -> Value -> IO Resp
post s path hs body = request (sApp s) methodPost path (json <> hs) (Just body)

get :: Srv -> Text -> [(HeaderName, ByteString)] -> IO Resp
get s path hs = request (sApp s) methodGet path hs Nothing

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

errCode :: Resp -> Text
errCode = str "code" . field "error" . rBody

errReason :: Resp -> Text
errReason = str "reason" . field "error" . rBody

setCookies :: Resp -> [ByteString]
setCookies r = [v | (k, v) <- rHeaders r, k == "Set-Cookie"]

-- | The session token of an answer's cookie.
cookieToken :: Resp -> Maybe ByteString
cookieToken r = case setCookies r of
  (c : _) | Just rest <- BS.stripPrefix "ps_session=" c, let t = BC.takeWhile (/= ';') rest, not (BS.null t) -> Just t
  _ -> Nothing

withCookie :: ByteString -> [(HeaderName, ByteString)]
withCookie t = [("Cookie", "theme=dark; ps_session=" <> t)]

username :: Resp -> Maybe Text
username r = case field "account" (rBody r) of
  Object _ -> Just (str "username" (field "account" (rBody r)))
  _ -> Nothing

-- Flows ---------------------------------------------------------------------------------

-- | The current code of a setup answer's key.
codeNow :: Srv -> ByteString -> IO Text
codeNow s secret = do
  now <- readIORef (sClock s)
  pure (T.pack (pad (show (totpAt secret now))))
  where
    pad x = replicate (6 - length x) '0' <> x

setup :: Srv -> Text -> IO (Resp, ByteString)
setup s user = setupWith s (object ["username" .= user])

setupWith :: Srv -> Value -> IO (Resp, ByteString)
setupWith s body = do
  r <- post s "/api/v1/account/setup" [] body
  pure (r, fromMaybe "" (base32Decode (str "secret" (rBody r))))

confirm :: Srv -> Resp -> Text -> IO Resp
confirm s setupR code = post s "/api/v1/account/confirm" [] (object ["setupId" .= str "setupId" (rBody setupR), "code" .= code])

-- | Creates an account and answers its secret and the session token.
createAccount :: Srv -> Text -> IO (ByteString, ByteString)
createAccount s user = do
  (r, secret) <- setup s user
  rStatus r @?= 200
  code <- codeNow s secret
  c <- confirm s r code
  rStatus c @?= 201
  pure (secret, fromMaybe "" (cookieToken c))

login :: Srv -> Text -> Text -> IO Resp
login s user code = post s "/api/v1/account/login" [] (object ["username" .= user, "code" .= code])

-- | Logs in with the next code (the clock moves 30 s, so the code is new).
loginNext :: Srv -> Text -> ByteString -> IO Resp
loginNext s user secret = do
  advance s 30
  code <- codeNow s secret
  login s user code

whoAmI :: Srv -> Maybe ByteString -> IO Resp
whoAmI s tok = get s "/api/v1/account" (maybe [] withCookie tok)

admin :: [(HeaderName, ByteString)]
admin = [("X-Admin-Token", adminToken)]

-- Off -----------------------------------------------------------------------------------

offTests :: TestTree
offTests =
  testGroup
    "with accounts off (L1)"
    [ testCase "Config says accounts: false and every account path answers 404" $ do
        clock <- newIORef t0
        h <- openHistory Nothing (readIORef clock)
        store <- newStoreFrom (StoreConfig False pureThinker h (Just adminToken))
        web <- (</> "paper-soccer-account-test-web") <$> getTemporaryDirectory
        createDirectoryIfMissing True web
        let a = app store web
        cfg <- request a methodGet "/api/v1/config" [] Nothing
        field "accounts" (rBody cfg) @?= Bool False
        forM_ [(methodGet, "/api/v1/account"), (methodPost, "/api/v1/account/setup"), (methodPost, "/api/v1/account/login"), (methodPost, "/api/v1/account/logout"), (methodPost, "/api/v1/account/store-games"), (methodPost, "/api/v1/account/delete"), (methodPost, "/api/v1/account/delete-request"), (methodPost, "/api/v1/account/delete-notice-seen"), (methodGet, "/api/v1/account/history"), (methodGet, "/api/v1/account/history/game/0000000000000000")] $ \(m, p) -> do
          r <- request a m p json (Just (object ["username" .= ("ala" :: Text)]))
          rStatus r @?= 404
        r1 <- request a methodGet "/api/v1/admin/accounts" admin Nothing
        rStatus r1 @?= 404
        r2 <- request a methodPost "/api/v1/admin/accounts/ala/reset" admin Nothing
        rStatus r2 @?= 404
        r3 <- request a methodPost "/api/v1/admin/accounts/ala/delete" admin Nothing
        rStatus r3 @?= 404
        r4 <- request a methodPost "/api/v1/admin/accounts/ala/reject-delete" admin Nothing
        rStatus r4 @?= 404
    , testCase "with accounts on, Config says accounts: true" $ do
        s <- server "on"
        cfg <- get s "/api/v1/config" []
        field "accounts" (rBody cfg) @?= Bool True
    ]

-- Create (S01) -----------------------------------------------------------------------------

createTests :: TestTree
createTests =
  testGroup
    "create an account (E53-S01)"
    [ testCase "setup answers the key, the otpauth URI and the setup id; confirm creates the account and logs in" $ do
        s <- server "create"
        (r, secret) <- setup s " Ala "
        rStatus r @?= 200
        str "username" (rBody r) @?= "ala"
        BS.length secret @?= 20
        T.length (str "setupId" (rBody r)) @?= 32
        assertBool "otpauth URI" ("otpauth://totp/Paper%20soccer:ala?secret=" `T.isPrefixOf` str "otpauth" (rBody r))
        str "expiresAt" (rBody r) @?= "2026-12-24T10:25:00.123Z"
        code <- codeNow s secret
        c <- confirm s r code
        rStatus c @?= 201
        username c @?= Just "ala"
        case setCookies c of
          [ck] -> do
            let attrs = map BC.strip (BC.split ';' ck)
            forM_ ["Max-Age=2592000", "Path=/", "HttpOnly", "Secure", "SameSite=Lax"] $ \a ->
              assertBool ("cookie attribute " <> BC.unpack a) (a `elem` attrs)
            fmap BS.length (cookieToken c) @?= Just 43
          other -> assertFailure ("one Set-Cookie expected, got " <> show other)
        me <- whoAmI s (cookieToken c)
        username me @?= Just "ala"
    , testCase "a wrong code creates nothing; the fifth wrong code drops the setup" $ do
        s <- server "wrong"
        (r, secret) <- setup s "ala"
        good <- codeNow s secret
        let bad = if good == "000000" then "111111" else "000000"
        replicateM_ 4 $ do
          c <- confirm s r bad
          rStatus c @?= 401
          errCode c @?= "bad-code"
        (r2, _) <- setup s "ala"
        rStatus r2 @?= 200
        c5 <- confirm s r bad
        rStatus c5 @?= 401
        c6 <- confirm s r good
        rStatus c6 @?= 404
    , testCase "an unknown or expired setup id answers 404" $ do
        s <- server "expired"
        (r, secret) <- setup s "ala"
        advance s 600
        code <- codeNow s secret
        c <- confirm s r code
        rStatus c @?= 404
        c2 <- post s "/api/v1/account/confirm" [] (object ["setupId" .= ("00" :: Text), "code" .= ("123456" :: Text)])
        rStatus c2 @?= 404
    , testCase "a taken username is refused at setup and at confirm; the first confirmed wins" $ do
        s <- server "taken"
        (r1, k1) <- setup s "ala"
        (r2, k2) <- setup s "ALA"
        c1 <- codeNow s k1 >>= confirm s r1
        rStatus c1 @?= 201
        c2 <- codeNow s k2 >>= confirm s r2
        rStatus c2 @?= 409
        errCode c2 @?= "username-taken"
        (r3, _) <- setup s "Ala"
        rStatus r3 @?= 409
        errCode r3 @?= "username-taken"
    , testCase "usernames outside L9 are refused with reason username" $ do
        s <- server "names"
        forM_ ["ab", "a234567890123456789012", "_ala", "ala!", "żaba", "a la", ""] $ \u -> do
          (r, _) <- setup s u
          rStatus r @?= 400
          errReason r @?= "username"
        forM_ ["ala", "a.b-c_d", "0ala", "abcdefghij0123456789"] $ \u -> do
          (r, _) <- setup s u
          rStatus r @?= 200
    , testCase "a code that is not 6 digits answers 400 reason code" $ do
        s <- server "codefmt"
        (r, _) <- setup s "ala"
        forM_ ["12345", "1234567", "abcdef", ""] $ \bad -> do
          c <- confirm s r bad
          rStatus c @?= 400
          errReason c @?= "code"
    , testCase "an account POST without Content-Type: application/json answers 400 reason content-type" $ do
        s <- server "ctype"
        r <- request (sApp s) methodPost "/api/v1/account/setup" [] (Just (object ["username" .= ("ala" :: Text)]))
        rStatus r @?= 400
        errReason r @?= "content-type"
    , testCase "games start exactly as before, logged in or not (S7)" $ do
        s <- server "play"
        (_, tok) <- createAccount s "ala"
        g1 <- post s "/api/v1/games" [] (object [])
        g2 <- post s "/api/v1/games" (withCookie tok) (object [])
        rStatus g1 @?= 201
        rStatus g2 @?= 201
        setCookies g2 @?= []
    ]

-- Login (S02) ------------------------------------------------------------------------------

loginTests :: TestTree
loginTests =
  testGroup
    "log in (E53-S02)"
    [ testCase "a correct code logs in; the same code again is refused" $ do
        s <- server "login"
        (secret, _) <- createAccount s "ala"
        r <- loginNext s "Ala" secret
        rStatus r @?= 200
        username r @?= Just "ala"
        assertBool "a cookie" (cookieToken r /= Nothing)
        code <- codeNow s secret
        again <- login s "ala" code
        rStatus again @?= 401
        errCode again @?= "bad-code"
    , testCase "the confirm code cannot log in again" $ do
        s <- server "reuse"
        (secret, _) <- createAccount s "ala"
        code <- codeNow s secret
        r <- login s "ala" code
        rStatus r @?= 401
    , testCase "L7: locked after the 5th failure for 15 min, then 30 min; a correct code ends the count" $ do
        s <- server "lock"
        (secret, _) <- createAccount s "ala"
        advance s 30
        good <- codeNow s secret
        let bad = if good == "000000" then "111111" else "000000"
        replicateM_ 5 $ do
          r <- login s "ala" bad
          rStatus r @?= 401
        locked <- login s "ala" good
        rStatus locked @?= 429
        errCode locked @?= "too-many-attempts"
        int "retryAfter" (field "error" (rBody locked)) @?= Just 900
        advance s 600
        locked2 <- login s "ala" good
        int "retryAfter" (field "error" (rBody locked2)) @?= Just 300
        advance s 300
        r6 <- login s "ala" bad
        rStatus r6 @?= 401
        locked3 <- login s "ala" bad
        int "retryAfter" (field "error" (rBody locked3)) @?= Just 1800
        advance s 1800
        ok <- codeNow s secret >>= login s "ala"
        rStatus ok @?= 200
        r7 <- login s "ala" bad
        rStatus r7 @?= 401
    , testCase "L8: an unknown username answers exactly as a known one" $ do
        s <- server "unknown"
        _ <- createAccount s "ala"
        replicateM_ 5 $ do
          r <- login s "nobody" "123456"
          rStatus r @?= 401
          rBody r @?= object ["error" .= object ["code" .= ("bad-code" :: Text), "message" .= ("wrong code" :: Text)]]
        r <- login s "nobody" "123456"
        rStatus r @?= 429
        int "retryAfter" (field "error" (rBody r)) @?= Just 900
    , testCase "L7: failures on 10 000 other names never lift a lock; a table full of locks holds new names back" $ do
        s <- server "evict"
        replicateM_ 5 (login s "victim" "000000")
        v1 <- login s "victim" "000000"
        rStatus v1 @?= 429
        -- 10 000 names, each one failure below the threshold, are dropped first
        forM_ [1 .. 10000 :: Int] $ \i -> login s ("junk" <> T.pack (show i)) "000000"
        v2 <- login s "victim" "000000"
        rStatus v2 @?= 429
        -- fill the table with locked names only
        s2 <- server "evict2"
        forM_ [1 .. 2000 :: Int] $ \i -> replicateM_ 5 (login s2 ("lock" <> T.pack (show i)) "000000")
        forM_ [1 .. 8000 :: Int] $ \i -> replicateM_ 5 (login s2 ("more" <> T.pack (show i)) "000000")
        fresh <- login s2 "newcomer" "000000"
        rStatus fresh @?= 429
        old <- login s2 "lock1" "000000"
        rStatus old @?= 429
    , testCase "a bad username or code format is not counted" $ do
        s <- server "notcounted"
        (secret, _) <- createAccount s "ala"
        replicateM_ 10 $ do
          r <- login s "ala" "12"
          rStatus r @?= 400
        ok <- loginNext s "ala" secret
        rStatus ok @?= 200
    , testCase "S12: X-Browser-Id and X-Admin-Token never log in" $ do
        s <- server "headers"
        _ <- createAccount s "ala"
        r <- get s "/api/v1/account" [("X-Browser-Id", BC.pack (replicate 32 'a')), ("X-Admin-Token", adminToken)]
        rStatus r @?= 200
        field "account" (rBody r) @?= Null
    ]

-- Sessions (S02) ---------------------------------------------------------------------------

sessionTests :: TestTree
sessionTests =
  testGroup
    "stay logged in, log out (R21, L11, L12)"
    [ testCase "a visit within 30 days keeps the login and starts the 30 days again" $ do
        s <- server "month"
        (_, tok) <- createAccount s "ala"
        advance s (29 * day)
        r1 <- whoAmI s (Just tok)
        username r1 @?= Just "ala"
        assertBool "the cookie is sent again" (cookieToken r1 == Just tok)
        advance s (29 * day)
        r2 <- whoAmI s (Just tok)
        username r2 @?= Just "ala"
        advance s (30 * day)
        r3 <- whoAmI s (Just tok)
        field "account" (rBody r3) @?= Null
        assertBool "the cookie is cleared" (any ("Max-Age=0" `BS.isInfixOf`) (setCookies r3))
        r4 <- whoAmI s (Just tok)
        field "account" (rBody r4) @?= Null
    , testCase "30 days without a visit end the login even if other requests came" $ do
        s <- server "month2"
        (_, tok) <- createAccount s "ala"
        advance s (15 * day)
        _ <- post s "/api/v1/games" (withCookie tok) (object [])
        advance s (15 * day)
        r <- whoAmI s (Just tok)
        field "account" (rBody r) @?= Null
    , testCase "no cookie: account null and no Set-Cookie; an unknown cookie is cleared" $ do
        s <- server "nocookie"
        r <- whoAmI s Nothing
        field "account" (rBody r) @?= Null
        setCookies r @?= []
        r2 <- whoAmI s (Just (BC.pack (replicate 43 'x')))
        field "account" (rBody r2) @?= Null
        assertBool "cleared" (any ("Max-Age=0" `BS.isInfixOf`) (setCookies r2))
    , testCase "logging out ends this device only" $ do
        s <- server "logout"
        (secret, tokA) <- createAccount s "ala"
        rB <- loginNext s "ala" secret
        let tokB = fromMaybe "" (cookieToken rB)
        out <- post s "/api/v1/account/logout" (withCookie tokA) (object [])
        rStatus out @?= 200
        field "account" (rBody out) @?= Null
        assertBool "cleared" (any ("Max-Age=0" `BS.isInfixOf`) (setCookies out))
        a <- whoAmI s (Just tokA)
        field "account" (rBody a) @?= Null
        b <- whoAmI s (Just tokB)
        username b @?= Just "ala"
    , testCase "a 21st login drops the session seen longest ago" $ do
        s <- server "twenty"
        (secret, first) <- createAccount s "ala"
        toks <- mapM (const (fromMaybe "" . cookieToken <$> loginNext s "ala" secret)) [1 .. 20 :: Int]
        r1 <- whoAmI s (Just first)
        field "account" (rBody r1) @?= Null
        forM_ toks $ \t -> do
          r <- whoAmI s (Just t)
          username r @?= Just "ala"
    ]

-- Reset (S03) ------------------------------------------------------------------------------

resetTests :: TestTree
resetTests =
  testGroup
    "the administrator's reset (E53-S03)"
    [ testCase "the list shows accounts without secrets; reset ends every login and the old codes" $ do
        s <- server "reset"
        (secret, tokA) <- createAccount s "ala"
        rB <- loginNext s "ala" secret
        _ <- createAccount s "ola"
        lst <- get s "/api/v1/admin/accounts" admin
        rStatus lst @?= 200
        case field "accounts" (rBody lst) of
          Array rows -> do
            map (str "username") (foldr (:) [] rows) @?= ["ala", "ola"]
            ala <- case foldr (:) [] rows of
              (x : _) -> pure x
              [] -> assertFailure "no rows" >> pure Null
            str "state" ala @?= "active"
            int "sessions" ala @?= Just 2
            keysOf ala @?= ["createdAt", "deleteRequest", "historyGames", "historyOpens", "lastSeenAt", "sessions", "state", "storeGames", "username"]
            field "deleteRequest" ala @?= Null
          other -> assertFailure (show other)
        rr <- post s "/api/v1/admin/accounts/ala/reset" admin (object [])
        rStatus rr @?= 200
        let code = str "resetCode" (rBody rr)
        T.length code @?= 10
        str "resetExpiresAt" (rBody rr) @?= "2026-12-31T10:15:30.123Z"
        forM_ [tokA, fromMaybe "" (cookieToken rB)] $ \t -> do
          r <- whoAmI s (Just t)
          field "account" (rBody r) @?= Null
        old <- loginNext s "ala" secret
        rStatus old @?= 401
        lst2 <- get s "/api/v1/admin/accounts" admin
        case field "accounts" (rBody lst2) of
          Array rows -> map (str "state") (take 1 (foldr (:) [] rows)) @?= ["reset"]
          other -> assertFailure (show other)
        -- nobody takes the name without the code
        (plain, _) <- setup s "ala"
        rStatus plain @?= 409
        -- the player sets up a new app entry with the reset code
        (r, secret2) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= T.toLower code])
        rStatus r @?= 200
        assertBool "a new secret" (secret2 /= secret)
        c <- codeNow s secret2 >>= confirm s r
        rStatus c @?= 201
        username c @?= Just "ala"
        again <- loginNext s "ala" secret2
        rStatus again @?= 200
        -- the code works once
        (r3, _) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= code])
        rStatus r3 @?= 401
    , testCase "a wrong or expired reset code is refused and counts toward the lock" $ do
        s <- server "resetcode"
        _ <- createAccount s "ala"
        rr <- post s "/api/v1/admin/accounts/ala/reset" admin (object [])
        let code = str "resetCode" (rBody rr)
        (w, _) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= ("AAAAAAAAAA" :: Text)])
        rStatus w @?= 401
        errCode w @?= "bad-code"
        advance s (7 * day)
        (e, _) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= code])
        rStatus e @?= 401
        replicateM_ 3 (setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= code]))
        (l, _) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= code])
        rStatus l @?= 429
    , testCase "the reset lifts the lock, so a locked-out player can use the reset code at once" $ do
        s <- server "resetlock"
        _ <- createAccount s "ala"
        replicateM_ 6 (login s "ala" "000000")
        locked <- login s "ala" "000000"
        rStatus locked @?= 429
        rr <- post s "/api/v1/admin/accounts/ala/reset" admin (object [])
        (r, secret2) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= str "resetCode" (rBody rr)])
        rStatus r @?= 200
        c <- codeNow s secret2 >>= confirm s r
        rStatus c @?= 201
    , testCase "a correct reset code works even after someone re-locks the name" $ do
        s <- server "relock"
        _ <- createAccount s "ala"
        rr <- post s "/api/v1/admin/accounts/ala/reset" admin (object [])
        replicateM_ 6 (login s "ala" "000000")
        locked <- login s "ala" "000000"
        rStatus locked @?= 429
        (wrong, _) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= ("AAAAAAAAAA" :: Text)])
        rStatus wrong @?= 429
        (r, secret2) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= str "resetCode" (rBody rr)])
        rStatus r @?= 200
        c <- codeNow s secret2 >>= confirm s r
        rStatus c @?= 201
    , testCase "the admin account paths need the admin token; a session cookie does not grant them" $ do
        s <- server "adminonly"
        (_, tok) <- createAccount s "ala"
        r1 <- get s "/api/v1/admin/accounts" (withCookie tok)
        rStatus r1 @?= 401
        r2 <- post s "/api/v1/admin/accounts/ala/reset" [("X-Admin-Token", "wrong-token-wrong-token")] (object [])
        rStatus r2 @?= 401
        me <- whoAmI s (Just tok)
        username me @?= Just "ala"
        r3 <- post s "/api/v1/admin/accounts/nobody/reset" admin (object [])
        rStatus r3 @?= 404
    ]
  where
    keysOf (Object o) = map Key.toText (KeyMap.keys o)
    keysOf _ = []

-- The store -----------------------------------------------------------------------------

storeTests :: TestTree
storeTests =
  testGroup
    "the saved account store"
    [ testCase "accounts and sessions survive a restart" $ do
        dir <- freshDir "restart"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok) <- createAccount s "ala"
        now <- readIORef (sClock s)
        (s2, logs) <- serverAt dir (keyOf 'a') (later 60 now)
        assertBool "loaded" (any ("1 accounts loaded" `isInfixOf`) logs)
        me <- whoAmI s2 (Just tok)
        username me @?= Just "ala"
        r <- loginNext s2 "ala" secret
        rStatus r @?= 200
    , testCase "files hold no plain secret, session token or reset code" $ do
        dir <- freshDir "secrets"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok) <- createAccount s "ala"
        (_, tok2) <- createAccount s "ola"
        rr <- post s "/api/v1/admin/accounts/ola/reset" admin (object [])
        let code = encodeUtf8 (str "resetCode" (rBody rr))
        files <- listDirectory (dir </> "accounts")
        sort files @?= ["ala.json", "ola.json"]
        raws <- mapM (BS.readFile . ((dir </> "accounts") </>)) files
        forM_ raws $ \raw -> do
          forM_ [secret, tok, tok2, code, encodeUtf8 (T.pack (show secret))] $ \needle ->
            assertBool "no secret in the file" (not (needle `BS.isInfixOf` raw))
          assertBool "no base32 secret" (not (BC.pack "secret\":\"G" `BS.isInfixOf` raw))
    , testCase "a file with an unknown format or a wrong key is skipped, and its name stays taken" $ do
        dir <- freshDir "skipped"
        (s, _) <- serverAt dir (keyOf 'a') t0
        _ <- createAccount s "ala"
        BL.writeFile (dir </> "accounts" </> "zed.json") (encode (object ["format" .= (2 :: Int), "username" .= ("zed" :: Text)]))
        (s2, logs) <- serverAt dir (keyOf 'b') t0
        assertBool "two skipped" (length (filter ("skipped the account file" `isInfixOf`) logs) == 2)
        forM_ ["ala", "zed"] $ \u -> do
          (r, _) <- setup s2 u
          rStatus r @?= 409
        lst <- get s2 "/api/v1/admin/accounts" admin
        field "accounts" (rBody lst) @?= Array mempty
        -- the right key reads it again
        (s3, _) <- serverAt dir (keyOf 'a') t0
        lst3 <- get s3 "/api/v1/admin/accounts" admin
        case field "accounts" (rBody lst3) of
          Array rows -> length rows @?= 1
          other -> assertFailure (show other)
    ]

-- Own history (E54, spec .ai/specs/2026-12-25-own-game-history.md) -------------------------

storeGames :: Srv -> ByteString -> Bool -> IO Resp
storeGames s tok on = post s "/api/v1/account/store-games" (withCookie tok) (object ["on" .= on])

-- | Starts a single game (the human first, so the answer is deterministic
-- with the pure thinker) and answers it.
startGame :: Srv -> [(HeaderName, ByteString)] -> IO Resp
startGame s hs = do
  r <- post s "/api/v1/games" hs (object ["size" .= ("8x8" :: Text), "first" .= ("human" :: Text)])
  rStatus r @?= 201
  pure r

startSeries :: Srv -> [(HeaderName, ByteString)] -> IO Resp
startSeries s hs = do
  r <- post s "/api/v1/series" hs (object ["bestOf" .= (5 :: Int), "size" .= ("8x8" :: Text)])
  rStatus r @?= 201
  pure r

-- | Resigns the series' current game and starts the next one with the given
-- headers (the cookie, or none); answers the series.
nextGame :: Srv -> [(HeaderName, ByteString)] -> Resp -> IO Resp
nextGame s hs sr = do
  let gid = str "id" (field "game" (rBody sr))
  rg <- post s ("/api/v1/games/" <> gid <> "/resign") [] (object [])
  rStatus rg @?= 200
  r <- post s ("/api/v1/series/" <> str "id" (rBody sr) <> "/next") hs (object [])
  rStatus r @?= 200
  pure r

idOf :: Resp -> Text
idOf = str "id" . rBody

seriesGameIds :: Resp -> [Text]
seriesGameIds r = map (str "id") (items "games" (rBody r))

items :: Text -> Value -> [Value]
items k v = case field k v of
  Array xs -> foldr (:) [] xs
  _ -> []

ownList :: Srv -> ByteString -> IO Resp
ownList s tok = get s "/api/v1/account/history" (withCookie tok)

ownIds :: Resp -> [Text]
ownIds = map (str "id") . items "entries" . rBody

-- | The admin's list item of an entry.
adminItem :: Srv -> Text -> IO Value
adminItem s i = do
  r <- get s "/api/v1/admin/entries" admin
  case [x | x <- items "entries" (rBody r), str "id" x == i] of
    (x : _) -> pure x
    [] -> assertFailure ("not in the admin list: " <> T.unpack i) >> pure Null

adminRow :: Srv -> Text -> IO Value
adminRow s u = do
  r <- get s "/api/v1/admin/accounts" admin
  case [x | x <- items "accounts" (rBody r), str "username" x == u] of
    (x : _) -> pure x
    [] -> assertFailure ("no row " <> T.unpack u) >> pure Null

storeOf :: Resp -> Value
storeOf = field "storeGames" . field "account" . rBody

-- | The body without its id (random per game).
withoutId :: Value -> Value
withoutId (Object o) = Object (KeyMap.delete "id" o)
withoutId v = v

-- | A PvP game: created with the host's headers (nickname Kasia), joined
-- with the guest's (nickname Basia); answers the create and the join.
pvpGame :: Srv -> [(HeaderName, ByteString)] -> [(HeaderName, ByteString)] -> IO (Resp, Resp)
pvpGame s hostHs guestHs = do
  h <- post s "/api/v1/pvp" hostHs (object ["nickname" .= ("Kasia" :: Text)])
  rStatus h @?= 201
  g <- post s ("/api/v1/pvp/" <> idOf h <> "/join") guestHs (object ["nickname" .= ("Basia" :: Text)])
  rStatus g @?= 200
  pure (h, g)

-- | The seats of a join answer.
hostSeat, guestSeat :: Resp -> Value
hostSeat = field "seat" . field "host" . rBody
guestSeat = field "seat" . field "guest" . rBody

-- | An entry's item in the account's own list.
ownItem :: Srv -> ByteString -> Text -> IO Value
ownItem s tok i = do
  r <- ownList s tok
  case [x | x <- items "entries" (rBody r), str "id" x == i] of
    (x : _) -> pure x
    [] -> assertFailure ("not in the own list: " <> T.unpack i) >> pure Null

hasKey :: Text -> Value -> Bool
hasKey k (Object o) = KeyMap.member (Key.fromText k) o
hasKey _ _ = False

ownTests :: TestTree
ownTests =
  testGroup
    "own history (E54)"
    [ testCase "the box starts unticked, is saved, and survives a restart (H1)" $ do
        dir <- freshDir "box"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (_, tok) <- createAccount s "ala"
        me <- whoAmI s (Just tok)
        storeOf me @?= Bool False
        raw <- BL.readFile (dir </> "accounts" </> "ala.json")
        let file = fromMaybe Null (decode raw)
        (field "storeGames" file, field "historyOpens" file, field "format" file) @?= (Bool False, Number 0, Number 1)
        on <- storeGames s tok True
        rStatus on @?= 200
        storeOf on @?= Bool True
        username on @?= Just "ala"
        setCookies on @?= []
        (s2, _) <- serverAt dir (keyOf 'a') (later 60 t0)
        me2 <- whoAmI s2 (Just tok)
        storeOf me2 @?= Bool True
        off <- storeGames s2 tok False
        storeOf off @?= Bool False
        (s3, _) <- serverAt dir (keyOf 'a') (later 120 t0)
        whoAmI s3 (Just tok) >>= (@?= Bool False) . storeOf
    , testCase "#409: confirm's storeGames sets the new account's box: true ticks it, false, left out or not a boolean leaves it unticked; it survives a restart" $ do
        dir <- freshDir "confirm-box"
        (s, _) <- serverAt dir (keyOf 'a') t0
        let make user extra = do
              (r, secret) <- setup s user
              code <- codeNow s secret
              c <- post s "/api/v1/account/confirm" [] (object (["setupId" .= str "setupId" (rBody r), "code" .= code] <> extra))
              rStatus c @?= 201
              pure c
        on <- make "ala" ["storeGames" .= True]
        off <- make "ola" ["storeGames" .= False]
        none <- make "ewa" []
        weird <- mapM (\(u, v) -> make u ["storeGames" .= v]) [("ida", String "true"), ("iga", Number 1), ("iza", Null), ("ula", object ["on" .= True])]
        map storeOf (on : off : none : weird) @?= Bool True : replicate 6 (Bool False)
        -- saved together with the account: a ticked game at once, and after a restart
        g <- startGame s (withCookie (fromMaybe "" (cookieToken on)))
        flush (sHistory s)
        ownIds <$> ownList s (fromMaybe "" (cookieToken on)) >>= (@?= [idOf g])
        ownIds <$> ownList s (fromMaybe "" (cookieToken off)) >>= (@?= [])
        raw <- BL.readFile (dir </> "accounts" </> "ala.json")
        field "storeGames" (fromMaybe Null (decode raw)) @?= Bool True
        (s2, _) <- serverAt dir (keyOf 'a') (later 60 t0)
        forM_ [(on, Bool True), (off, Bool False), (none, Bool False)] $ \(c, want) ->
          whoAmI s2 (cookieToken c) >>= (@?= want) . storeOf
    , testCase "#409: a reset account keeps its box whatever confirm sends (H11)" $ do
        s <- server "confirm-box-reset"
        forM_ [("ala", True, False), ("ola", False, True)] $ \(user, had, sent) -> do
          (_, tok) <- createAccount s user
          _ <- storeGames s tok had
          rr <- post s ("/api/v1/admin/accounts/" <> user <> "/reset") admin (object [])
          (r, secret2) <- setupWith s (object ["username" .= user, "resetCode" .= str "resetCode" (rBody rr)])
          rStatus r @?= 200
          code <- codeNow s secret2
          c <- post s "/api/v1/account/confirm" [] (object ["setupId" .= str "setupId" (rBody r), "code" .= code, "storeGames" .= sent])
          rStatus c @?= 201
          storeOf c @?= Bool had
    , testCase "an E53 account file without storeGames and historyOpens reads unticked with no opens; it is otherwise the same account" $ do
        dir <- freshDir "e53file"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        let path = dir </> "accounts" </> "ala.json"
        raw <- BL.readFile path
        full <- maybe (assertFailure "not JSON" >> pure KeyMap.empty) pure (decode raw)
        let e53 = KeyMap.delete "storeGames" (KeyMap.delete "historyOpens" full)
        BL.writeFile path (encode (Object e53))
        (s2, logs) <- serverAt dir (keyOf 'a') (later 60 t0)
        assertBool "loaded" (any ("1 accounts loaded" `isInfixOf`) logs)
        me <- whoAmI s2 (Just tok)
        username me @?= Just "ala"
        storeOf me @?= Bool False
        str "createdAt" (field "account" (rBody me)) @?= "2026-12-24T10:15:00.123Z"
        row <- adminRow s2 "ala"
        (field "storeGames" row, field "historyOpens" row, field "historyGames" row) @?= (Bool False, Number 0, Number 0)
        r <- loginNext s2 "ala" secret
        rStatus r @?= 200
        -- the new server writes both fields back
        _ <- storeGames s2 tok True
        file <- fromMaybe Null . decode <$> BL.readFile path
        (field "storeGames" file, field "historyOpens" file) @?= (Bool True, Number 0)
    , testCase "store-games: Content-Type json, a boolean on, a session; never a cookie" $ do
        s <- server "storegames"
        (_, tok) <- createAccount s "ala"
        nc <- request (sApp s) methodPost "/api/v1/account/store-games" (withCookie tok) (Just (object ["on" .= True]))
        (rStatus nc, errReason nc) @?= (400, "content-type")
        forM_ [object ["on" .= ("yes" :: Text)], object [], object ["on" .= (1 :: Int)], toJSONList' [Bool True]] $ \b -> do
          r <- post s "/api/v1/account/store-games" (withCookie tok) b
          (rStatus r, errCode r, errReason r) @?= (400, "bad-request", "on")
        bad <- request (sApp s) methodPost "/api/v1/account/store-games" (json <> withCookie tok) Nothing
        (rStatus bad, errReason bad) @?= (400, "on")
        anon <- post s "/api/v1/account/store-games" [] (object ["on" .= True])
        (rStatus anon, errCode anon) @?= (401, "unauthorized")
        unknown <- storeGames s (BC.replicate 43 'x') True
        (rStatus unknown, setCookies unknown) @?= (401, [])
        adm <- post s "/api/v1/account/store-games" admin (object ["on" .= True])
        rStatus adm @?= 401
        whoAmI s (Just tok) >>= (@?= Bool False) . storeOf
    , testCase "R3: tick, game A; untick, game B; tick, game C: the history holds A and C only (R2-R4, R6)" $ do
        s <- server "abc"
        (_, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        a <- startGame s (withCookie tok)
        advance s 1
        _ <- storeGames s tok False
        b <- startGame s (withCookie tok)
        advance s 1
        _ <- storeGames s tok True
        c <- startGame s (withCookie tok)
        l <- ownList s tok
        rStatus l @?= 200
        setCookies l @?= []
        ownIds l @?= [idOf c, idOf a]
        int "total" (rBody l) @?= Just 2
        forM_ (items "entries" (rBody l)) $ \x -> str "account" x @?= "ala"
        -- the admin view saves every game; account only on the marked ones (H9)
        ia <- adminItem s (idOf a)
        ib <- adminItem s (idOf b)
        field "account" ia @?= String "ala"
        field "account" ib @?= Null
        -- unticking keeps what is marked (R4)
        _ <- storeGames s tok False
        ownIds <$> ownList s tok >>= (@?= [idOf c, idOf a])
        -- the detail of an own game, passes included
        d <- get s ("/api/v1/account/history/game/" <> idOf a) (withCookie tok)
        rStatus d @?= 200
        setCookies d @?= []
        (str "id" (rBody d), str "account" (rBody d)) @?= (idOf a, "ala")
        assertBool "passes" (field "passes" (rBody d) /= Null)
        dB <- get s ("/api/v1/account/history/game/" <> idOf b) (withCookie tok)
        (rStatus dB, errCode dB) @?= (404, "not-found")
    , testCase "a series and its next games: marked while the box stays ticked; a series started unticked is never marked (H2)" $ do
        s <- server "series"
        (_, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        s1 <- startSeries s (withCookie tok)
        s1b <- nextGame s (withCookie tok) s1
        _ <- storeGames s tok False
        s1c <- nextGame s (withCookie tok) s1b
        (g1, g2, g3) <- case seriesGameIds s1c of
          [x, y, z] -> pure (x, y, z)
          other -> assertFailure (show other) >> pure ("", "", "")
        l <- ownList s tok
        ownIds l @?= [idOf s1]
        let row = case items "entries" (rBody l) of
              (x : _) -> x
              [] -> Null
        (str "kind" row, num' "bestOf" row, num' "games" row) @?= ("series", Just 5, Just 3)
        d <- get s ("/api/v1/account/history/series/" <> idOf s1) (withCookie tok)
        rStatus d @?= 200
        map (str "id") (items "items" (rBody d)) @?= [g1, g2]
        adminDetail <- get s ("/api/v1/admin/entries/series/" <> idOf s1) admin
        map (str "id") (items "items" (rBody adminDetail)) @?= [g1, g2, g3]
        map (str "account") (items "items" (rBody adminDetail)) @?= ["ala", "ala", ""]
        -- a series started unticked stays unmarked after ticking (D48)
        s2 <- startSeries s (withCookie tok)
        _ <- storeGames s tok True
        s2b <- nextGame s (withCookie tok) s2
        length (seriesGameIds s2b) @?= 2
        ownIds <$> ownList s tok >>= (@?= [idOf s1])
        d2 <- get s ("/api/v1/admin/entries/series/" <> idOf s2) admin
        map (field "account") (items "items" (rBody d2)) @?= [Null, Null]
        field "account" (rBody d2) @?= Null
        -- a series started without a cookie is not marked either
        s3 <- startSeries s []
        ownIds <$> ownList s tok >>= (@?= [idOf s1])
        field "account" <$> adminItem s (idOf s3) >>= (@?= Null)
    , testCase "R5: no cookie, an unknown or an ended session mark nothing, and the game start answers as before (H3)" $ do
        s <- server "nocookie"
        (_, tok) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        _ <- storeGames s tok True
        plain <- startGame s []
        marked' <- startGame s (withCookie tok)
        unknown <- startGame s (withCookie (BC.replicate 43 'x'))
        unticked <- startGame s (withCookie tokO)
        forM_ [marked', unknown, unticked] $ \r -> do
          withoutId (rBody r) @?= withoutId (rBody plain)
          rHeaders r @?= rHeaders plain
          setCookies r @?= []
        ownIds <$> ownList s tok >>= (@?= [idOf marked'])
        ownIds <$> ownList s tokO >>= (@?= [])
        forM_ [plain, unknown, unticked] $ \r -> field "account" <$> adminItem s (idOf r) >>= (@?= Null)
        -- 30 days without a visit end the session: a start then is not marked
        advance s (30 * day + 1)
        ended <- startGame s (withCookie tok)
        setCookies ended @?= []
        field "account" <$> adminItem s (idOf ended) >>= (@?= Null)
        l <- ownList s tok
        rStatus l @?= 401
    , testCase "the history paths read the session without a visit: no cookie, and the 30 days do not start again (H3)" $ do
        s <- server "readonly"
        (_, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        g <- startGame s (withCookie tok)
        advance s (29 * day)
        forM_ ["/api/v1/account/history", "/api/v1/account/history/game/" <> idOf g] $ \p -> do
          r <- get s p (withCookie tok)
          (rStatus r, setCookies r) @?= (200, [])
        r <- storeGames s tok False
        (rStatus r, setCookies r) @?= (200, [])
        _ <- startGame s (withCookie tok)
        advance s (day + 1)
        -- the last visit was the login, 30 days ago
        me <- whoAmI s (Just tok)
        field "account" (rBody me) @?= Null
        l <- ownList s tok
        rStatus l @?= 401
    , testCase "H8: 401 without a session; another account's, an unmarked, an unknown entry and other kinds all 404" $ do
        s <- server "h8"
        (_, tok) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        _ <- storeGames s tok True
        _ <- storeGames s tokO True
        a <- startGame s (withCookie tok)
        o <- startGame s (withCookie tokO)
        u <- startGame s []
        advance s 1
        sr <- startSeries s (withCookie tok)
        let sGame = str "id" (field "game" (rBody sr))
            detail k i = "/api/v1/account/history/" <> k <> "/" <> i
        forM_ ["/api/v1/account/history", detail "game" (idOf a), detail "game" "nope", detail "pvp" (idOf a)] $ \p -> do
          forM_ [[], admin, [("X-Browser-Id", "0123456789abcdef0123456789abcdef")], withCookie (BC.replicate 43 'x')] $ \hs -> do
            r <- get s p hs
            (rStatus r, errCode r) @?= (401, "unauthorized")
            setCookies r @?= []
        forM_ [detail "game" (idOf o), detail "game" (idOf u), detail "game" "0000000000000000", detail "match" (idOf a), detail "pvp" (idOf a), detail "match-series" (idOf sr), detail "series" (idOf a), detail "game" (idOf sr), detail "game" (idOf a) <> "/more"] $ \p -> do
          r <- get s p (withCookie tok)
          (rStatus r, errCode r) @?= (404, "not-found")
        -- the account's own entries open; a series' game is the account's too
        forM_ [detail "game" (idOf a), detail "series" (idOf sr), detail "game" sGame] $ \p -> do
          r <- get s p (withCookie tok)
          rStatus r @?= 200
        -- the other account sees only its own
        ownIds <$> ownList s tokO >>= (@?= [idOf o])
        r <- get s (detail "game" (idOf a)) (withCookie tokO)
        rStatus r @?= 404
        -- bad paging is 400 for a logged-in player
        bad <- get s "/api/v1/account/history?offset=-1" (withCookie tok)
        rStatus bad @?= 400
        paged <- get s "/api/v1/account/history?offset=1&limit=1" (withCookie tok)
        (ownIds paged, int "total" (rBody paged)) @?= ([idOf a], Just 2)
        -- a session cookie grants nothing on the admin paths (unchanged)
        adm <- get s "/api/v1/admin/entries" (withCookie tok)
        rStatus adm @?= 401
    , testCase "H10: AccountRow carries storeGames, historyGames and historyOpens; opens count only answered entries" $ do
        s <- server "counts"
        (_, tok) <- createAccount s "ala"
        _ <- createAccount s "ola"
        _ <- storeGames s tok True
        a <- startGame s (withCookie tok)
        sr <- startSeries s (withCookie tok)
        _ <- startGame s []
        row0 <- adminRow s "ala"
        (field "storeGames" row0, field "historyGames" row0, field "historyOpens" row0) @?= (Bool True, Number 2, Number 0)
        forM_ ["/api/v1/account/history/game/" <> idOf a, "/api/v1/account/history/series/" <> idOf sr, "/api/v1/account/history/game/" <> idOf a] $ \p -> do
          r <- get s p (withCookie tok)
          rStatus r @?= 200
        _ <- ownList s tok
        _ <- get s "/api/v1/account/history/game/nope" (withCookie tok)
        row <- adminRow s "ala"
        (field "storeGames" row, field "historyGames" row, field "historyOpens" row) @?= (Bool True, Number 2, Number 3)
        rowO <- adminRow s "ola"
        (field "storeGames" rowO, field "historyGames" rowO, field "historyOpens" rowO) @?= (Bool False, Number 0, Number 0)
    , testCase "a series' next game is marked only with the same account's session (H2, N14)" $ do
        s <- server "series-session"
        (_, tok) <- createAccount s "ala"
        (_, tokB) <- createAccount s "ola"
        _ <- storeGames s tok True
        _ <- storeGames s tokB True
        -- best of 5: three resigned games decide it, so each series has three games
        s1 <- startSeries s (withCookie tok)
        -- logged out on this device (no cookie), then someone else logged in on it
        s1b <- nextGame s [] s1
        s1c <- nextGame s (withCookie tokB) s1b
        d1 <- get s ("/api/v1/admin/entries/series/" <> idOf s1) admin
        map (str "account") (items "items" (rBody d1)) @?= ["ala", "", ""]
        -- another login in between, then Ala again
        s2 <- startSeries s (withCookie tok)
        s2b <- nextGame s (withCookie tokB) s2
        s2c <- nextGame s (withCookie tok) s2b
        (g1, g3) <- case seriesGameIds s2c of
          [x, _, z] -> pure (x, z)
          other -> assertFailure (show other) >> pure ("", "")
        d2 <- get s ("/api/v1/admin/entries/series/" <> idOf s2) admin
        map (str "account") (items "items" (rBody d2)) @?= ["ala", "", "ala"]
        own <- get s ("/api/v1/account/history/series/" <> idOf s2) (withCookie tok)
        map (str "id") (items "items" (rBody own)) @?= [g1, g3]
        length (seriesGameIds s1c) @?= 3
        ownIds <$> ownList s tokB >>= (@?= [])
    , testCase "the open counter is written at most once an hour; memory keeps every open (H10, L2)" $ do
        dir <- freshDir "opens-throttle"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (_, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        a <- startGame s (withCookie tok)
        forM_ [1 :: Int .. 3] $ \_ -> get s ("/api/v1/account/history/game/" <> idOf a) (withCookie tok)
        row <- adminRow s "ala"
        field "historyOpens" row @?= Number 3
        flush (sHistory s)
        (s2, _) <- serverAt dir (keyOf 'a') (later 60 t0)
        row2 <- adminRow s2 "ala"
        -- only the first open of the hour reached the file
        field "historyOpens" row2 @?= Number 1
    , testCase "the open counter survives a restart; the history stays the account's after a reset (H11)" $ do
        dir <- freshDir "opens"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (_, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        a <- startGame s (withCookie tok)
        _ <- get s ("/api/v1/account/history/game/" <> idOf a) (withCookie tok)
        flush (sHistory s)
        (s2, _) <- serverAt dir (keyOf 'a') (later 60 t0)
        row <- adminRow s2 "ala"
        (field "storeGames" row, field "historyGames" row, field "historyOpens" row) @?= (Bool True, Number 1, Number 1)
        rr <- post s2 "/api/v1/admin/accounts/ala/reset" admin (object [])
        (r, secret2) <- setupWith s2 (object ["username" .= ("ala" :: Text), "resetCode" .= str "resetCode" (rBody rr)])
        c <- codeNow s2 secret2 >>= confirm s2 r
        rStatus c @?= 201
        storeOf c @?= Bool True
        ownIds <$> ownList s2 (fromMaybe "" (cookieToken c)) >>= (@?= [idOf a])
    , testCase "PvP, host ticked and guest unticked: only the host has it, with you its seat; the other way round only the guest (R14, H14, H16)" $ do
        s <- server "pvp-host"
        (_, tokA) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        _ <- storeGames s tokA True
        (h, g) <- pvpGame s (withCookie tokA) (withCookie tokO)
        let pid = idOf h
        ownIds <$> ownList s tokA >>= (@?= [pid])
        ownIds <$> ownList s tokO >>= (@?= [])
        item <- ownItem s tokA pid
        field "kind" item @?= String "pvp"
        field "you" item @?= hostSeat g
        field "account" item @?= String "ala"
        assertBool "no guestAccount in the own item" (not (hasKey "guestAccount" item))
        d <- get s ("/api/v1/account/history/pvp/" <> pid) (withCookie tokA)
        rStatus d @?= 200
        field "you" (rBody d) @?= hostSeat g
        field "players" (rBody d) @?= field "players" item
        dO <- get s ("/api/v1/account/history/pvp/" <> pid) (withCookie tokO)
        (rStatus dO, errCode dO) @?= (404, "not-found")
        ai <- adminItem s pid
        (field "account" ai, field "guestAccount" ai) @?= (String "ala", Null)
        rowA <- adminRow s "ala"
        rowO <- adminRow s "ola"
        (int "historyGames" rowA, int "historyGames" rowO) @?= (Just 1, Just 0)
        -- the other way round: the host unticked, the guest ticked
        _ <- storeGames s tokA False
        _ <- storeGames s tokO True
        advance s 1
        (h2, g2) <- pvpGame s (withCookie tokA) (withCookie tokO)
        ownIds <$> ownList s tokA >>= (@?= [pid])
        ownIds <$> ownList s tokO >>= (@?= [idOf h2])
        itemO <- ownItem s tokO (idOf h2)
        field "you" itemO @?= guestSeat g2
        field "account" itemO @?= String "ola"
        ai2 <- adminItem s (idOf h2)
        (field "account" ai2, field "guestAccount" ai2) @?= (Null, String "ola")
    , testCase "PvP, both ticked: both have it, each with their own you and never the other's account; a third account 404; a seat token marks nothing (R14-R16, H15)" $ do
        s <- server "pvp-both"
        (_, tokA) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        (_, tokE) <- createAccount s "ewa"
        forM_ [tokA, tokO, tokE] $ \t -> storeGames s t True
        (h, g) <- pvpGame s (withCookie tokA) (withCookie tokO)
        let pid = idOf h
            detailPath = "/api/v1/account/history/pvp/" <> pid
        -- the guest resigns with its seat token while ewa's cookie rides along: no mark
        rr <- post s ("/api/v1/pvp/" <> pid <> "/resign") (("X-Seat-Token", encodeUtf8 (str "seatToken" (rBody g))) : withCookie tokE) (object [])
        rStatus rr @?= 200
        ownIds <$> ownList s tokA >>= (@?= [pid])
        ownIds <$> ownList s tokO >>= (@?= [pid])
        ownIds <$> ownList s tokE >>= (@?= [])
        itemA <- ownItem s tokA pid
        itemO <- ownItem s tokO pid
        (field "you" itemA, field "you" itemO) @?= (hostSeat g, guestSeat g)
        assertBool "the seats differ" (field "you" itemA /= field "you" itemO)
        (field "account" itemA, field "account" itemO) @?= (String "ala", String "ola")
        dA <- get s detailPath (withCookie tokA)
        dO <- get s detailPath (withCookie tokO)
        (rStatus dA, rStatus dO) @?= (200, 200)
        (field "you" (rBody dA), field "you" (rBody dO)) @?= (hostSeat g, guestSeat g)
        -- the nicknames show, the other player's username never does
        forM_ [(itemA, "ola"), (rBody dA, "ola"), (itemO, "ala"), (rBody dO, "ala")] $ \(v, other) -> do
          assertBool "no guestAccount in an own view" (not (hasKey "guestAccount" v))
          assertBool ("the other account leaks: " <> show v) (not (BS.isInfixOf ("\"" <> other <> "\"") (BL.toStrict (encode v))))
        field "players" itemA @?= field "players" itemO
        dE <- get s detailPath (withCookie tokE)
        (rStatus dE, errCode dE) @?= (404, "not-found")
        ai <- adminItem s pid
        (field "account" ai, field "guestAccount" ai) @?= (String "ala", String "ola")
        ad <- get s ("/api/v1/admin/entries/pvp/" <> pid) admin
        rStatus ad @?= 200
        (field "account" (rBody ad), field "guestAccount" (rBody ad)) @?= (String "ala", String "ola")
        rows <- mapM (adminRow s) ["ala", "ola", "ewa"]
        map (int "historyGames") rows @?= [Just 1, Just 1, Just 0]
        -- the same account in both seats: one entry, the host's seat
        advance s 1
        (h2, g2) <- pvpGame s (withCookie tokE) (withCookie tokE)
        ownIds <$> ownList s tokE >>= (@?= [idOf h2])
        itemE <- ownItem s tokE (idOf h2)
        field "you" itemE @?= hostSeat g2
        int "historyGames" <$> adminRow s "ewa" >>= (@?= Just 1)
    , testCase "PvP rematch: the proposer is marked by the proposal, the accepter by the acceptance, never one by the other's request (#395, R-11, H14)" $ do
        s <- server "pvp-rematch"
        (_, tokA) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        forM_ [tokA, tokO] $ \t -> storeGames s t True
        (h, g) <- pvpGame s (withCookie tokA) (withCookie tokO)
        let pid = idOf h
            seatOf r = [("X-Seat-Token", encodeUtf8 (str "seatToken" (rBody r)))]
            rematchBy r hs = post s ("/api/v1/pvp/" <> pid <> "/rematch") (seatOf r <> hs) (object [])
        rr <- post s ("/api/v1/pvp/" <> pid <> "/resign") (seatOf g) (object [])
        rStatus rr @?= 200
        -- the guest proposes with her own cookie; the host accepts with none
        advance s 1
        p <- rematchBy g (withCookie tokO)
        rStatus p @?= 200
        a <- rematchBy h []
        rStatus a @?= 200
        let nid = str "game" (field "rematch" (rBody a))
        ownIds <$> ownList s tokO >>= (@?= [nid, pid])
        ownIds <$> ownList s tokA >>= (@?= [pid])
        ai <- adminItem s nid
        (field "account" ai, field "guestAccount" ai) @?= (Null, String "ola")
        -- the host's cookie riding on the guest's re-read marks nothing
        _ <- rematchBy g (withCookie tokA)
        ai' <- adminItem s nid
        (field "account" ai', field "guestAccount" ai') @?= (Null, String "ola")
    , testCase "PvP: no cookie on create and join marks nothing; an invite nobody took never shows, expired or not (H14, H15)" $ do
        s <- server "pvp-none"
        (_, tokA) <- createAccount s "ala"
        _ <- storeGames s tokA True
        (h, _) <- pvpGame s [] []
        ai <- adminItem s (idOf h)
        (field "account" ai, field "guestAccount" ai) @?= (Null, Null)
        ownIds <$> ownList s tokA >>= (@?= [])
        -- ticked, but nobody joins
        advance s 1
        w <- post s "/api/v1/pvp" (withCookie tokA) (object ["nickname" .= ("Kasia" :: Text)])
        rStatus w @?= 201
        field "account" <$> adminItem s (idOf w) >>= (@?= String "ala")
        ownIds <$> ownList s tokA >>= (@?= [])
        dw <- get s ("/api/v1/account/history/pvp/" <> idOf w) (withCookie tokA)
        rStatus dw @?= 404
        -- the invite expires: still nothing
        advance s 86400
        e <- get s ("/api/v1/pvp/" <> idOf w) []
        rStatus e @?= 200
        str "kind" (field "result" (rBody e)) @?= "invite-expired"
        ownIds <$> ownList s tokA >>= (@?= [])
        de <- get s ("/api/v1/account/history/pvp/" <> idOf w) (withCookie tokA)
        rStatus de @?= 404
        int "historyGames" <$> adminRow s "ala" >>= (@?= Just 0)
    ]
  where
    num' k v = int k v
    toJSONList' xs = Array (foldr (\x acc -> pure x <> acc) mempty xs)

-- Deleting an account (#408) -------------------------------------------------------------

-- | Deletes the session's account with the given code.
deleteWith :: Srv -> ByteString -> Text -> IO Resp
deleteWith s tok code = post s "/api/v1/account/delete" (withCookie tok) (object ["code" .= code])

-- | A browser id (32 lowercase hex characters) of one letter.
browser :: Char -> ByteString
browser c = BC.pack (replicate 32 c)

-- | The cookie and the browser id of a player.
as' :: ByteString -> Char -> [(HeaderName, ByteString)]
as' tok c = ("X-Browser-Id", browser c) : withCookie tok

-- | A PvP game between two nicknames: created and joined with the given
-- headers; answers the create and the join.
pvpBetween :: Srv -> (Text, [(HeaderName, ByteString)]) -> (Text, [(HeaderName, ByteString)]) -> IO (Resp, Resp)
pvpBetween s (hn, hh) (gn, gh) = do
  h <- post s "/api/v1/pvp" hh (object ["nickname" .= hn])
  rStatus h @?= 201
  g <- post s ("/api/v1/pvp/" <> idOf h <> "/join") gh (object ["nickname" .= gn])
  rStatus g @?= 200
  pure (h, g)

seatHeader :: Resp -> [(HeaderName, ByteString)]
seatHeader r = [("X-Seat-Token", encodeUtf8 (str "seatToken" (rBody r)))]

-- | Every saved entry file of the data directory, as raw bytes.
entryFiles :: FilePath -> IO [(FilePath, ByteString)]
entryFiles dir = do
  names <- filter (".json" `isSuffix`) <$> listDirectory (dir </> "entries")
  mapM (\n -> (,) n <$> BS.readFile (dir </> "entries" </> n)) names
  where
    isSuffix suf x = reverse suf == take (length suf) (reverse x)

-- | No saved entry holds any of the needles.
assertNoneHolds :: FilePath -> [ByteString] -> IO ()
assertNoneHolds dir needles = do
  files <- entryFiles dir
  assertBool "entries on disk" (not (null files))
  forM_ files $ \(n, raw) -> forM_ needles $ \needle ->
    assertBool (n <> " still holds " <> BC.unpack needle) (not (needle `BS.isInfixOf` raw))

deleteTests :: TestTree
deleteTests =
  testGroup
    "deleting an account (#408)"
    [ testCase "a wrong, a used and a malformed code delete nothing; a fresh code deletes the account and ends every session; the name is free" $ do
        dir <- freshDir "delete"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok1) <- createAccount s "ala"
        r2 <- loginNext s "ala" secret
        let tok2 = fromMaybe "" (cookieToken r2)
        good <- codeNow s secret
        let bad = if good == "000000" then "111111" else "000000"
        w <- deleteWith s tok1 bad
        (rStatus w, errCode w) @?= (401, "bad-code")
        -- the code the second login just used is not fresh
        used <- deleteWith s tok1 good
        (rStatus used, errCode used) @?= (401, "bad-code")
        f <- deleteWith s tok1 "12345"
        (rStatus f, errReason f) @?= (400, "code")
        nc <- request (sApp s) methodPost "/api/v1/account/delete" (withCookie tok1) (Just (object ["code" .= good]))
        (rStatus nc, errReason nc) @?= (400, "content-type")
        ns <- post s "/api/v1/account/delete" [] (object ["code" .= good])
        (rStatus ns, errCode ns) @?= (401, "unauthorized")
        forM_ [tok1, tok2] $ \t -> whoAmI s (Just t) >>= (@?= Just "ala") . username
        doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= True)
        advance s 30
        fresh <- codeNow s secret
        ok <- deleteWith s tok2 fresh
        rStatus ok @?= 200
        field "account" (rBody ok) @?= Null
        assertBool "the cookie is cleared" (any ("ps_session=;" `BS.isPrefixOf`) (setCookies ok))
        forM_ [tok1, tok2] $ \t -> do
          me <- whoAmI s (Just t)
          field "account" (rBody me) @?= Null
          (rStatus <$> storeGames s t True) >>= (@?= 401)
        doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= False)
        again <- loginNext s "ala" secret
        rStatus again @?= 401
        field "accounts" . rBody <$> get s "/api/v1/admin/accounts" admin >>= (@?= Array mempty)
        -- the same after a restart, and the name is free for someone else
        (s2, _) <- serverAt dir (keyOf 'a') (later 120 t0)
        whoAmI s2 (Just tok1) >>= (@?= Null) . field "account" . rBody
        (_, tokNew) <- createAccount s2 "ala"
        whoAmI s2 (Just tokNew) >>= (@?= Just "ala") . username
    , testCase "wrong codes for a deletion count toward the login's lock (L7)" $ do
        s <- server "delete-lock"
        (secret, tok) <- createAccount s "ala"
        replicateM_ 5 $ do
          r <- deleteWith s tok "000000"
          rStatus r @?= 401
        locked <- deleteWith s tok "000000"
        (rStatus locked, errCode locked) @?= (429, "too-many-attempts")
        advance s 30
        good <- codeNow s secret
        (rStatus <$> login s "ala" good) >>= (@?= 429)
        (rStatus <$> deleteWith s tok good) >>= (@?= 429)
        whoAmI s (Just tok) >>= (@?= Just "ala") . username
    , testCase "the games stay without the person: marks, nickname and browser id gone from games, series and both PvP seats, in memory and on disk; the opponent keeps them; a game in progress ends without them" $ do
        dir <- freshDir "delete-history"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secretA, tokA) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        forM_ [tokA, tokO] $ \t -> storeGames s t True
        let ala = as' tokA 'a'
            ola = as' tokO 'b'
        g1 <- startGame s ala
        sr <- startSeries s ala
        sr2 <- nextGame s ala sr
        advance s 1
        (pa, pag) <- pvpBetween s ("AlaNick", ala) ("OlaNick", ola)
        _ <- post s ("/api/v1/pvp/" <> idOf pa <> "/resign") (seatHeader pag) (object [])
        advance s 1
        (po, _) <- pvpBetween s ("OlaNick", ola) ("AlaNick", ala)
        _ <- post s ("/api/v1/pvp/" <> idOf po <> "/resign") (seatHeader po) (object [])
        -- still on when the account goes: a single game and a PvP game
        advance s 1
        live <- startGame s ala
        (pl, _) <- pvpBetween s ("AlaNick", ala) ("OlaNick", ola)
        flush (sHistory s)
        ownIds <$> ownList s tokO >>= (@?= [idOf pl, idOf po, idOf pa])
        advance s 30
        code <- codeNow s secretA
        d <- deleteWith s tokA code
        rStatus d @?= 200
        let pvps = [idOf pa, idOf po, idOf pl]
            gameIds = [idOf g1, idOf live]
        forM_ (gameIds <> [idOf sr]) $ \i -> do
          item <- adminItem s i
          field "account" item @?= Null
        -- in PvP only ala's seat loses its mark: ola keeps hers where she is the host
        forM_ pvps $ \i -> do
          item <- adminItem s i
          assertBool ("no account of ala: " <> show item) (field "account" item /= String "ala" && field "guestAccount" item /= String "ala")
        (field "account" <$> adminItem s (idOf po)) >>= (@?= String "ola")
        -- the series' games lose the mark too (the admin's detail of the series)
        sd <- get s ("/api/v1/admin/entries/series/" <> idOf sr) admin
        map (field "account") (items "items" (rBody sd)) @?= [Null, Null]
        forM_ pvps $ \i -> do
          item <- adminItem s i
          assertBool ("ala's nickname replaced: " <> show (field "players" item)) (String "(deleted account)" `elem` items' "players" item && String "OlaNick" `elem` items' "players" item)
        -- the opponent keeps them, with the neutral text
        ownIds <$> ownList s tokO >>= (@?= [idOf pl, idOf po, idOf pa])
        dO <- get s ("/api/v1/account/history/pvp/" <> idOf pa) (withCookie tokO)
        rStatus dO @?= 200
        (field "host" (rBody dO), field "guest" (rBody dO)) @?= (String "(deleted account)", String "OlaNick")
        dO2 <- get s ("/api/v1/account/history/pvp/" <> idOf po) (withCookie tokO)
        (field "host" (rBody dO2), field "guest" (rBody dO2)) @?= (String "OlaNick", String "(deleted account)")
        -- the games in progress go on and end without the mark, the name or the browser id
        rl <- post s ("/api/v1/games/" <> idOf live <> "/resign") [] (object [])
        rStatus rl @?= 200
        rp <- post s ("/api/v1/pvp/" <> idOf pl <> "/resign") (seatHeader pl) (object [])
        rStatus rp @?= 200
        str "kind" (field "result" (rBody rp)) @?= "resign"
        -- the series goes on too: its next game carries nothing of ala
        sr3 <- nextGame s [] sr2
        flush (sHistory s)
        let needles = ["\"ala\"", "AlaNick", browser 'a']
        assertNoneHolds dir needles
        files <- entryFiles dir
        assertBool "ola's marks stay" (any (BS.isInfixOf "\"ola\"" . snd) files && any (BS.isInfixOf (browser 'b') . snd) files)
        assertBool "the series' new game is saved" (length (seriesGameIds sr3) == 3)
        -- after a restart: the same, and a new ala starts with an empty history
        (s2, _) <- serverAt dir (keyOf 'a') (later 3600 t0)
        assertNoneHolds dir needles
        forM_ pvps $ \i -> do
          item <- adminItem s2 i
          assertBool "still the neutral text after a restart" (String "(deleted account)" `elem` items' "players" item)
        ownIds <$> ownList s2 tokO >>= (@?= [idOf pl, idOf po, idOf pa])
        (_, tokNew) <- createAccount s2 "ala"
        _ <- storeGames s2 tokNew True
        ownIds <$> ownList s2 tokNew >>= (@?= [])
        int "historyGames" <$> adminRow s2 "ala" >>= (@?= Just 0)
    , testCase "a rematch proposed by the deleted player and accepted afterwards carries nothing of them" $ do
        dir <- freshDir "delete-rematch"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secretA, tokA) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        forM_ [tokA, tokO] $ \t -> storeGames s t True
        (h, g) <- pvpBetween s ("AlaNick", as' tokA 'a') ("OlaNick", as' tokO 'b')
        let pid = idOf h
        _ <- post s ("/api/v1/pvp/" <> pid <> "/resign") (seatHeader g) (object [])
        advance s 1
        p <- post s ("/api/v1/pvp/" <> pid <> "/rematch") (seatHeader h <> as' tokA 'a') (object [])
        rStatus p @?= 200
        advance s 30
        code <- codeNow s secretA
        (rStatus <$> deleteWith s tokA code) >>= (@?= 200)
        a <- post s ("/api/v1/pvp/" <> pid <> "/rematch") (seatHeader g <> as' tokO 'b') (object [])
        rStatus a @?= 200
        let nid = str "game" (field "rematch" (rBody a))
        item <- adminItem s nid
        (field "account" item, field "guestAccount" item) @?= (Null, String "ola")
        assertBool "the host's nickname is the neutral text" (String "(deleted account)" `elem` items' "players" item)
        flush (sHistory s)
        assertNoneHolds dir ["\"ala\"", "AlaNick", browser 'a']
    , testCase "an interrupted deletion (marks gone, the account file still there) is completed by repeating it" $ do
        dir <- freshDir "delete-interrupted"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        g <- startGame s (as' tok 'a')
        -- the crash: the history forgot the account, the file was never removed
        n <- forgetAccount (sHistory s) "ala"
        n @?= 1
        (s2, _) <- serverAt dir (keyOf 'a') (later 60 t0)
        field "account" <$> adminItem s2 (idOf g) >>= (@?= Null)
        whoAmI s2 (Just tok) >>= (@?= Just "ala") . username
        doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= True)
        advance s2 30
        code <- codeNow s2 secret
        (rStatus <$> deleteWith s2 tok code) >>= (@?= 200)
        doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= False)
        assertNoneHolds dir ["\"ala\"", browser 'a']
    , testCase "a deletion the disk refuses answers 500 and keeps the account; a repeat completes it, and a new account with the name owns none of the old games" $ do
        dir <- freshDir "delete-disk"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        g <- startGame s (as' tok 'a')
        flush (sHistory s)
        refused <- readOnly (dir </> "entries")
        -- as root the disk cannot be made to refuse: nothing to show then
        when refused $ do
          ra <- post s "/api/v1/admin/accounts/ala/delete" admin (object [])
          (rStatus ra, errCode ra) @?= (500, "server-error")
          advance s 30
          code <- codeNow s secret
          r <- deleteWith s tok code
          (rStatus r, errCode r) @?= (500, "server-error")
          assertBool "no cookie is cleared" (not (any ("ps_session=;" `BS.isPrefixOf`) (setCookies r)))
          doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= True)
          whoAmI s (Just tok) >>= (@?= Just "ala") . username
          raw <- BS.readFile (dir </> "entries" </> ("game-" <> T.unpack (idOf g) <> ".json"))
          assertBool "the saved game still holds the mark" ("\"ala\"" `BS.isInfixOf` raw)
        writable (dir </> "entries")
        advance s 30
        code <- codeNow s secret
        (rStatus <$> deleteWith s tok code) >>= (@?= 200)
        doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= False)
        assertNoneHolds dir ["\"ala\"", browser 'a']
        (s2, _) <- serverAt dir (keyOf 'a') (later 3600 t0)
        (_, tokNew) <- createAccount s2 "ala"
        _ <- storeGames s2 tokNew True
        ownIds <$> ownList s2 tokNew >>= (@?= [])
        int "historyGames" <$> adminRow s2 "ala" >>= (@?= Just 0)
    , testCase "a game marked by an earlier account of the same name is not the new account's (#408)" $ do
        dir <- freshDir "delete-stale-mark"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (_, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        g <- startGame s (as' tok 'a')
        flush (sHistory s)
        -- the account file goes with the marks left on disk (a lost write): a new ala after a restart
        removeFile (dir </> "accounts" </> "ala.json")
        (s2, _) <- serverAt dir (keyOf 'a') (later 3600 t0)
        field "account" <$> adminItem s2 (idOf g) >>= (@?= String "ala")
        (_, tokNew) <- createAccount s2 "ala"
        _ <- storeGames s2 tokNew True
        ownIds <$> ownList s2 tokNew >>= (@?= [])
        (rStatus <$> get s2 ("/api/v1/account/history/game/" <> idOf g) (withCookie tokNew)) >>= (@?= 404)
        int "historyGames" <$> adminRow s2 "ala" >>= (@?= Just 0)
        g2 <- startGame s2 (as' tokNew 'a')
        ownIds <$> ownList s2 tokNew >>= (@?= [idOf g2])
        int "historyGames" <$> adminRow s2 "ala" >>= (@?= Just 1)
    , testCase "the administrator deletes an account with the token only; an unknown name is 404, an unreadable file 409 and kept" $ do
        dir <- freshDir "delete-admin"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, tok) <- createAccount s "ala"
        _ <- storeGames s tok True
        g <- startGame s (as' tok 'a')
        forM_ [withCookie tok, [("X-Admin-Token", "wrong-token-wrong-token")], []] $ \hs -> do
          r <- post s "/api/v1/admin/accounts/ala/delete" hs (object [])
          rStatus r @?= 401
        whoAmI s (Just tok) >>= (@?= Just "ala") . username
        r <- post s "/api/v1/admin/accounts/ALA/delete" admin (object [])
        rStatus r @?= 200
        (field "username" (rBody r), field "deleted" (rBody r)) @?= (String "ala", Bool True)
        whoAmI s (Just tok) >>= (@?= Null) . field "account" . rBody
        field "account" <$> adminItem s (idOf g) >>= (@?= Null)
        flush (sHistory s)
        assertNoneHolds dir ["\"ala\"", browser 'a']
        (rStatus <$> loginNext s "ala" secret) >>= (@?= 401)
        r404 <- post s "/api/v1/admin/accounts/nobody/delete" admin (object [])
        rStatus r404 @?= 404
        -- a file that does not read under this key stays, and so does its name
        _ <- createAccount s "zed"
        (s2, _) <- serverAt dir (keyOf 'b') t0
        r409 <- post s2 "/api/v1/admin/accounts/zed/delete" admin (object [])
        (rStatus r409, errCode r409) @?= (409, "account-unreadable")
        doesFileExist (dir </> "accounts" </> "zed.json") >>= (@?= True)
        (rStatus . fst <$> setup s2 "zed") >>= (@?= 409)
    ]
  where
    items' k v = case field k v of
      Array xs -> foldr (:) [] xs
      _ -> []

-- | Makes a directory read-only; 'True' when a write in it is then refused
-- (not as root).
readOnly :: FilePath -> IO Bool
readOnly d = do
  p <- getPermissions d
  setPermissions d (setOwnerWritable False p)
  r <- try (BS.writeFile (d </> ".probe") "x")
  case r of
    Left (_ :: IOException) -> pure True
    Right () -> False <$ removeFile (d </> ".probe")

writable :: FilePath -> IO ()
writable d = getPermissions d >>= setPermissions d . setOwnerWritable True

-- Saving a finished game to an account (#415) ---------------------------------------

saveGame :: Srv -> [(HeaderName, ByteString)] -> Text -> Text -> IO Resp
saveGame s hs kind i = post s "/api/v1/account/games" hs (object ["kind" .= kind, "id" .= i])

-- | A guest's finished game against the bot (resigned) with the given headers.
guestGame :: Srv -> [(HeaderName, ByteString)] -> IO Text
guestGame s hs = do
  g <- startGame s hs
  r <- post s ("/api/v1/games/" <> idOf g <> "/resign") [] (object [])
  rStatus r @?= 200
  pure (idOf g)

savedOf :: Resp -> (Text, Text)
savedOf r = let v = field "saved" (rBody r) in (str "kind" v, str "id" v)

saveTests :: TestTree
saveTests =
  testGroup
    "saving a finished game to an account (#415)"
    [ testCase "a guest's game is saved to an account created after it, once; it is in the own history, also after a restart" $ do
        dir <- freshDir "save-guest"
        (s, _) <- serverAt dir (keyOf 'a') t0
        gid <- guestGame s [("X-Browser-Id", browser 'a')]
        advance s 120
        (_, tok) <- createAccount s "ala"
        ownIds <$> ownList s tok >>= (@?= [])
        r <- saveGame s (as' tok 'a') "game" gid
        (rStatus r, savedOf r) @?= (200, ("game", gid))
        ownIds <$> ownList s tok >>= (@?= [gid])
        again <- saveGame s (as' tok 'a') "game" gid
        (rStatus again, savedOf again) @?= (200, ("game", gid))
        ownIds <$> ownList s tok >>= (@?= [gid])
        flush (sHistory s)
        now <- readIORef (sClock s)
        (s2, _) <- serverAt dir (keyOf 'a') (later 60 now)
        ownIds <$> ownList s2 tok >>= (@?= [gid])
        -- after the restart the game is no longer in memory: nothing more can be saved from it
        gone <- saveGame s2 (as' tok 'a') "game" gid
        (rStatus gone, errCode gone) @?= (404, "not-found")
    , testCase "refusals: no session, no JSON, a bad body, an unknown, unfinished or training game, another browser, no browser id, another account's seat (negative)" $ do
        s <- server "save-refuse"
        (_, tok) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        gid <- guestGame s [("X-Browser-Id", browser 'a')]
        ns <- saveGame s [("X-Browser-Id", browser 'a')] "game" gid
        (rStatus ns, errCode ns) @?= (401, "unauthorized")
        nc <- request (sApp s) methodPost "/api/v1/account/games" (as' tok 'a') (Just (object ["kind" .= ("game" :: Text), "id" .= gid]))
        (rStatus nc, errReason nc) @?= (400, "content-type")
        forM_ [object [], object ["kind" .= ("series" :: Text), "id" .= gid], object ["kind" .= ("game" :: Text)], object ["kind" .= ("game" :: Text), "id" .= ("" :: Text)]] $ \b -> do
          r <- post s "/api/v1/account/games" (as' tok 'a') b
          (rStatus r, errCode r) @?= (400, "bad-request")
        unknown <- saveGame s (as' tok 'a') "game" "0000000000000000"
        (rStatus unknown, errCode unknown) @?= (404, "not-found")
        on <- startGame s [("X-Browser-Id", browser 'a')]
        unfinished <- saveGame s (as' tok 'a') "game" (idOf on)
        (rStatus unfinished, errCode unfinished) @?= (409, "game-not-over")
        other <- saveGame s (as' tok 'b') "game" gid
        (rStatus other, errCode other) @?= (403, "not-your-game")
        noId <- saveGame s (withCookie tok) "game" gid
        (rStatus noId, errCode noId) @?= (403, "not-your-game")
        anon <- guestGame s []
        noBrowser <- saveGame s (as' tok 'a') "game" anon
        (rStatus noBrowser, errCode noBrowser) @?= (403, "not-your-game")
        tg <- post s "/api/v1/games" [("X-Browser-Id", browser 'a')] (object ["size" .= ("8x8" :: Text), "first" .= ("human" :: Text), "training" .= True])
        rStatus tg @?= 201
        _ <- post s ("/api/v1/games/" <> idOf tg <> "/resign") [] (object [])
        training <- saveGame s (as' tok 'a') "game" (idOf tg)
        (rStatus training, errCode training) @?= (409, "training-not-saved")
        ok <- saveGame s (as' tokO 'a') "game" gid
        rStatus ok @?= 200
        taken <- saveGame s (as' tok 'a') "game" gid
        (rStatus taken, errCode taken) @?= (409, "seat-taken")
        ownIds <$> ownList s tok >>= (@?= [])
        ownIds <$> ownList s tokO >>= (@?= [gid])
    , testCase "a game of a series saves the series with its finished games" $ do
        s <- server "save-series"
        let hs = [("X-Browser-Id", browser 'a')]
        sr <- startSeries s hs
        sr2 <- nextGame s hs sr
        let [g1, _] = seriesGameIds sr2
        (_, tok) <- createAccount s "ala"
        r <- saveGame s (as' tok 'a') "game" g1
        (rStatus r, savedOf r) @?= (200, ("series", idOf sr))
        ownIds <$> ownList s tok >>= (@?= [idOf sr])
        d <- get s ("/api/v1/account/history/series/" <> idOf sr) (withCookie tok)
        rStatus d @?= 200
        assertBool "the series' finished game is among its items" (g1 `elem` map (str "id") (items "items" (rBody d)))
    , testCase "person vs person: each player saves only their own seat, with their seat token; neither sees the other's account" $ do
        s <- server "save-pvp"
        (_, tokA) <- createAccount s "ala"
        (_, tokB) <- createAccount s "ola"
        (h, g) <- pvpBetween s ("Ala", [("X-Browser-Id", browser 'a')]) ("Ola", [("X-Browser-Id", browser 'b')])
        let pid = idOf h
        early <- saveGame s (withCookie tokB <> seatHeader g) "pvp" pid
        (rStatus early, errCode early) @?= (409, "game-not-over")
        rr <- post s ("/api/v1/pvp/" <> pid <> "/resign") (seatHeader h) (object [])
        rStatus rr @?= 200
        noSeat <- saveGame s (withCookie tokB) "pvp" pid
        (rStatus noSeat, errCode noSeat) @?= (403, "not-your-game")
        rb <- saveGame s (withCookie tokB <> seatHeader g) "pvp" pid
        (rStatus rb, savedOf rb) @?= (200, ("pvp", pid))
        ownIds <$> ownList s tokB >>= (@?= [pid])
        ownIds <$> ownList s tokA >>= (@?= [])
        -- the guest's token cannot save the host's seat; it is the guest's, so another account is refused
        steal <- saveGame s (withCookie tokA <> seatHeader g) "pvp" pid
        (rStatus steal, errCode steal) @?= (409, "seat-taken")
        ra <- saveGame s (withCookie tokA <> seatHeader h) "pvp" pid
        rStatus ra @?= 200
        ownIds <$> ownList s tokA >>= (@?= [pid])
        forM_ [(tokA, "ola"), (tokB, "ala")] $ \(t, otherName) -> do
          v <- ownItem s t pid
          assertBool "no other account's username" (not (encodeUtf8 otherName `BS.isInfixOf` BL.toStrict (encode v)))
    , testCase "a re-registered namesake cannot take a deleted account's saved game (negative)" $ do
        s <- server "save-namesake"
        gid <- guestGame s [("X-Browser-Id", browser 'a')]
        (secret, tok) <- createAccount s "bob"
        rStatus <$> saveGame s (as' tok 'a') "game" gid >>= (@?= 200)
        advance s 30
        code <- codeNow s secret
        rStatus <$> deleteWith s tok code >>= (@?= 200)
        advance s 30
        (_, tok2) <- createAccount s "bob"
        r <- saveGame s (as' tok2 'a') "game" gid
        (rStatus r, errCode r) @?= (409, "seat-taken")
        ownIds <$> ownList s tok2 >>= (@?= [])
    , testCase "deleting the account forgets a saved game, on disk too; an entry without the new fields is unchanged" $ do
        dir <- freshDir "save-delete"
        (s, _) <- serverAt dir (keyOf 'a') t0
        plain <- guestGame s [("X-Browser-Id", browser 'c')]
        gid <- guestGame s [("X-Browser-Id", browser 'a')]
        (secret, tok) <- createAccount s "ala"
        rStatus <$> saveGame s (as' tok 'a') "game" gid >>= (@?= 200)
        flush (sHistory s)
        files <- entryFiles dir
        let holds needle n = any (\(f, raw) -> T.unpack n `isInfixOf` f && needle `BS.isInfixOf` raw) files
        assertBool "the saved entry holds accountAt" (holds "\"accountAt\"" gid)
        assertBool "an untouched entry has no accountAt" (not (holds "accountAt" plain))
        advance s 30
        code <- codeNow s secret
        rStatus <$> deleteWith s tok code >>= (@?= 200)
        flush (sHistory s)
        assertNoneHolds dir ["\"ala\"", "accountAt", BC.replicate 32 'a']
    ]

-- Deletion requests (#417) ----------------------------------------------------------------

-- | A server that believes @X-Forwarded-For@ from the test connection
-- (@0.0.0.0@), as from a proxy given with @--trusted-proxy@.
trustingServer :: String -> IO (Srv, FilePath)
trustingServer name = do
  dir <- freshDir name
  (s, _) <- serverAtWith (trustProxies ["0.0.0.0"]) dir (keyOf 'a') t0
  pure (s, dir)

-- | A deletion request, with the given headers (an @X-Forwarded-For@).
askDelete :: Srv -> [(HeaderName, ByteString)] -> Value -> IO Resp
askDelete s hs body = post s "/api/v1/account/delete-request" hs body

-- | A request for the username from the address (through the trusted proxy).
askFrom :: Srv -> ByteString -> Text -> IO Resp
askFrom s addr user = askDelete s [("X-Forwarded-For", addr)] (object ["username" .= user])

-- | The waiting request of an account's admin row ('Null' when none).
requestOf :: Srv -> Text -> IO Value
requestOf s u = field "deleteRequest" <$> adminRow s u

requestedAt :: Srv -> Text -> IO Text
requestedAt s u = str "requestedAt" <$> requestOf s u

cancelledOf :: Resp -> Value
cancelledOf = field "deleteRequestCancelled" . field "account" . rBody

-- | The one answer every deletion request gets.
sameAnswer :: Resp -> Assertion
sameAnswer r = do
  rStatus r @?= 200
  rBody r @?= object ["requested" .= True]

deleteRequestTests :: TestTree
deleteRequestTests =
  testGroup
    "a request to delete an account (#417)"
    [ testCase "a real account's request is saved with its date and survives a restart; an unknown, a malformed name or body answers the same and saves nothing" $ do
        dir <- freshDir "delreq-save"
        (s, _) <- serverAt dir (keyOf 'a') t0
        _ <- createAccount s "ala"
        _ <- createAccount s "ola"
        before <- BS.readFile (dir </> "accounts" </> "ola.json")
        assertBool "no request in a file without one" (not ("deleteRequest" `BS.isInfixOf` before))
        advance s 60
        t1 <- getMonotonicTime
        real <- askDelete s [] (object ["username" .= (" ALA " :: Text)])
        t2 <- getMonotonicTime
        sameAnswer real
        requestedAt s "ala" >>= (@?= "2026-12-24T10:16:00.123Z")
        str "readyAt" <$> requestOf s "ala" >>= (@?= "2027-01-23T10:16:00.123Z")
        field "ready" <$> requestOf s "ala" >>= (@?= Bool False)
        requestOf s "ola" >>= (@?= Null)
        t3 <- getMonotonicTime
        unknown <- askDelete s [] (object ["username" .= ("nobody" :: Text)])
        t4 <- getMonotonicTime
        sameAnswer unknown
        -- both take at least the floor, so the disk write does not show
        assertBool "the real request takes the floor" (t2 - t1 >= 0.05)
        assertBool "the unknown request takes the floor" (t4 - t3 >= 0.05)
        -- the third request of the day from this address: a bad name (the limit is per address)
        askDelete s [] (object ["username" .= ("x" :: Text)]) >>= sameAnswer
        sort <$> listDirectory (dir </> "accounts") >>= (@?= ["ala.json", "ola.json"])
        BS.readFile (dir </> "accounts" </> "ola.json") >>= (@?= before)
        -- a restart keeps the request
        (s2, _) <- serverAt dir (keyOf 'a') (later 3600 t0)
        requestedAt s2 "ala" >>= (@?= "2026-12-24T10:16:00.123Z")
        requestOf s2 "ola" >>= (@?= Null)
        forM_ [object [], String "ala", object ["username" .= (5 :: Int)], object ["user" .= ("ola" :: Text)]] $ \b ->
          askDelete s2 [] b >>= sameAnswer
        requestOf s2 "ola" >>= (@?= Null)
    , testCase "a request needs Content-Type: application/json, as the other account POSTs" $ do
        s <- server "delreq-content"
        _ <- createAccount s "ala"
        r <- request (sApp s) methodPost "/api/v1/account/delete-request" [] (Just (object ["username" .= ("ala" :: Text)]))
        (rStatus r, errReason r) @?= (400, "content-type")
        requestOf s "ala" >>= (@?= Null)
    , testCase "limits: one waiting request per account, 3 a day per network address; above them nothing is saved and the answer is the same" $ do
        (s, dir) <- trustingServer "delreq-limits"
        _ <- createAccount s "ala"
        _ <- createAccount s "ola"
        askFrom s "10.0.0.1" "ala" >>= sameAnswer
        at <- requestedAt s "ala"
        advance s 60
        -- one waiting request: a second one does not move its date
        askFrom s "10.0.0.2" "ala" >>= sameAnswer
        requestedAt s "ala" >>= (@?= at)
        -- 3 a day from one address, whatever they name
        forM_ ["nobody", "ala", "x"] (askFrom s "10.0.0.3")
        askFrom s "10.0.0.3" "ola" >>= sameAnswer
        requestOf s "ola" >>= (@?= Null)
        -- a client cannot pick its address: only the proxy's last hop counts
        askDelete s [("X-Forwarded-For", "10.0.0.9, 10.0.0.3")] (object ["username" .= ("ola" :: Text)]) >>= sameAnswer
        requestOf s "ola" >>= (@?= Null)
        -- a day later the address may ask again
        advance s day
        askFrom s "10.0.0.3" "ola" >>= sameAnswer
        assertBool "saved" . (/= Null) =<< requestOf s "ola"
        -- the address is never on disk
        raws <- mapM (BS.readFile . ((dir </> "accounts") </>)) ["ala.json", "ola.json"]
        forM_ raws $ \raw -> assertBool "no address" (not ("10.0.0" `BS.isInfixOf` raw))
    , testCase "without a trusted proxy X-Forwarded-For is ignored: the connection's own address counts" $ do
        s <- server "delreq-untrusted"
        _ <- createAccount s "ala"
        forM_ ["10.0.0.1", "10.0.0.2", "10.0.0.3"] $ \a -> askFrom s a "nobody"
        askFrom s "10.0.0.4" "ala" >>= sameAnswer
        requestOf s "ala" >>= (@?= Null)
    , testCase "the site saves at most 50 requests a day; the 51st saves nothing and answers the same" $ do
        (s, _) <- trustingServer "delreq-site"
        let users = [T.pack ("user" <> show i) | i <- [1 .. 51 :: Int]]
        forM_ users (createAccount s)
        forM_ (zip [1 :: Int ..] users) $ \(i, u) -> askFrom s (BC.pack ("10.1.0." <> show i)) u >>= sameAnswer
        saved <- mapM (requestOf s) users
        length (filter (/= Null) saved) @?= 50
        requestOf s "user51" >>= (@?= Null)
        advance s day
        askFrom s "10.2.0.1" "user51" >>= sameAnswer
        assertBool "saved a day later" . (/= Null) =<< requestOf s "user51"
    , testCase "a login cancels the request; the player is told until delete-notice-seen; a new request waits 30 days" $ do
        (s, _) <- trustingServer "delreq-login"
        (secret, _) <- createAccount s "ala"
        askFrom s "10.0.0.1" "ala" >>= sameAnswer
        advance s (2 * day)
        r <- loginNext s "ala" secret
        rStatus r @?= 200
        cancelledOf r @?= Bool True
        requestOf s "ala" >>= (@?= Null)
        let tok = fromMaybe "" (cookieToken r)
        -- told on every answer until the page says it was shown
        cancelledOf <$> whoAmI s (Just tok) >>= (@?= Bool True)
        noCookie <- post s "/api/v1/account/delete-notice-seen" [] (object [])
        rStatus noCookie @?= 401
        seen <- post s "/api/v1/account/delete-notice-seen" (withCookie tok) (object [])
        (rStatus seen, cancelledOf seen) @?= (200, Bool False)
        assertBool "no cookie on delete-notice-seen" (null (setCookies seen))
        cancelledOf <$> whoAmI s (Just tok) >>= (@?= Bool False)
        -- a new request is taken only 30 days after the cancellation
        askFrom s "10.0.0.2" "ala" >>= sameAnswer
        requestOf s "ala" >>= (@?= Null)
        advance s (30 * day - 1)
        askFrom s "10.0.0.3" "ala" >>= sameAnswer
        requestOf s "ala" >>= (@?= Null)
        advance s 1
        askFrom s "10.0.0.4" "ala" >>= sameAnswer
        assertBool "taken after 30 days" . (/= Null) =<< requestOf s "ala"
    , testCase "a visit with a live session cancels it, written at once (a restart keeps it); an ended session does not" $ do
        dir <- freshDir "delreq-visit"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (_, tok) <- createAccount s "ala"
        (_, tokO) <- createAccount s "ola"
        askDelete s [] (object ["username" .= ("ala" :: Text)]) >>= sameAnswer
        advance s 600
        -- within the hour a visit is not written, but a cancellation is
        cancelledOf <$> whoAmI s (Just tok) >>= (@?= Bool True)
        (s2, _) <- serverAt dir (keyOf 'a') (later 900 t0)
        requestOf s2 "ala" >>= (@?= Null)
        cancelledOf <$> whoAmI s2 (Just tok) >>= (@?= Bool True)
        -- an ended session is not a use
        askDelete s2 [] (object ["username" .= ("ola" :: Text)]) >>= sameAnswer
        advance s2 (30 * day)
        whoAmI s2 (Just tokO) >>= (@?= Null) . field "account" . rBody
        field "ready" <$> requestOf s2 "ola" >>= (@?= Bool True)
    , testCase "a confirmed reset cancels it; the administrator's reset alone does not" $ do
        s <- server "delreq-reset"
        _ <- createAccount s "ala"
        askDelete s [] (object ["username" .= ("ala" :: Text)]) >>= sameAnswer
        rr <- post s "/api/v1/admin/accounts/ala/reset" admin (object [])
        assertBool "still waiting after the reset" . (/= Null) =<< requestOf s "ala"
        (r, secret2) <- setupWith s (object ["username" .= ("ala" :: Text), "resetCode" .= str "resetCode" (rBody rr)])
        c <- codeNow s secret2 >>= confirm s r
        (rStatus c, cancelledOf c) @?= (201, Bool True)
        requestOf s "ala" >>= (@?= Null)
    , testCase "ready at 30 days, not a second before; nothing is deleted without the administrator; reject keeps the account; delete removes both" $ do
        dir <- freshDir "delreq-decide"
        (s, _) <- serverAt dir (keyOf 'a') t0
        (secret, _) <- createAccount s "ala"
        _ <- createAccount s "ola"
        askDelete s [] (object ["username" .= ("ala" :: Text)]) >>= sameAnswer
        askDelete s [] (object ["username" .= ("ola" :: Text)]) >>= sameAnswer
        advance s (30 * day - 1)
        field "ready" <$> requestOf s "ala" >>= (@?= Bool False)
        advance s 1
        field "ready" <$> requestOf s "ala" >>= (@?= Bool True)
        advance s (100 * day)
        field "ready" <$> requestOf s "ala" >>= (@?= Bool True)
        doesFileExist (dir </> "accounts" </> "ala.json") >>= (@?= True)
        -- reject: admin token only
        forM_ [[], [("X-Admin-Token", "wrong-token-wrong-token")]] $ \hs -> do
          r <- post s "/api/v1/admin/accounts/ala/reject-delete" hs (object [])
          rStatus r @?= 401
        rj <- post s "/api/v1/admin/accounts/ALA/reject-delete" admin (object [])
        rStatus rj @?= 200
        rBody rj @?= object ["username" .= ("ala" :: Text), "deleteRequest" .= Null]
        requestOf s "ala" >>= (@?= Null)
        again <- post s "/api/v1/admin/accounts/ala/reject-delete" admin (object [])
        (rStatus again, errCode again) @?= (404, "not-found")
        (rStatus <$> post s "/api/v1/admin/accounts/nobody/reject-delete" admin (object [])) >>= (@?= 404)
        r <- loginNext s "ala" secret
        (rStatus r, cancelledOf r) @?= (200, Bool False)
        -- a rejected request waits 30 days too
        askDelete s [("X-Forwarded-For", "10.0.0.1")] (object ["username" .= ("ala" :: Text)]) >>= sameAnswer
        requestOf s "ala" >>= (@?= Null)
        -- deleting is today's admin deletion; the request goes with the file
        d <- post s "/api/v1/admin/accounts/ola/delete" admin (object [])
        rStatus d @?= 200
        doesFileExist (dir </> "accounts" </> "ola.json") >>= (@?= False)
        r2 <- get s "/api/v1/admin/accounts" admin
        map (str "username") (items "accounts" (rBody r2)) @?= ["ala"]
    ]
