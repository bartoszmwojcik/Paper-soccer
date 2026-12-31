{-# LANGUAGE OverloadedStrings #-}

-- | The admin view's server side (spec @.ai/specs/2026-12-07-admin-view.md@,
-- E36-E38, issues #182-#189): the saved history, retention, the admin token,
-- the marks on new entries, and the list, detail and statistics. Every test
-- uses its own temporary directory and a fixed clock.
module HistorySpec (tests) where

import Control.Exception (IOException, try)
import Control.Monad (forM_)
import Data.Aeson (Value (..), decode, eitherDecode, encode, object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Foldable (toList)
import Data.IORef (IORef, atomicModifyIORef', newIORef, readIORef, writeIORef)
import Data.List (sort)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe)
import Data.Scientific (toBoundedInteger, toRealFloat)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time
import Network.HTTP.Types (HeaderName, Method, methodGet, methodPost)
import Network.Wai (Application, requestHeaders, requestMethod)
import Network.Wai.Test (SRequest (..), SResponse (..), defaultRequest, runSession, setPath, srequest)
import PaperSoccer.Account (AccountsConfig (..), openAccounts)
import PaperSoccer.Api (pureThinker)
import PaperSoccer.Board (Player (..), Size (..))
import PaperSoccer.History
import PaperSoccer.Server (StoreConfig (..), app, loadAdminToken, newStoreFrom, tokenMatches, validBrowserId, withAccounts)
import PaperSoccer.Totp (base32Decode, parseAccountsKey, totpAt)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, doesFileExist, getPermissions, getTemporaryDirectory, listDirectory, removeDirectoryRecursive, removeFile, setOwnerWritable, setPermissions)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "history and admin view (E36-E38)"
    [ pureTests
    , savedTests
    , adminTests
    , marksTests
    , pvpTests
    , ownTests
    , ownPvpTests
    , forgetTests
    , trainingTests
    ]

-- Training games (E61-S02, #364) -------------------------------------------------------

-- | A training game lives in memory only (spec
-- @.ai/specs/2026-12-26-training-mode.md@, Q5, R19, D35): a logged-in player
-- with "store my games" ticked finishes one, and nothing is written, nothing
-- is in the own history, the admin list or its statistics.
trainingTests :: TestTree
trainingTests =
  testGroup
    "training games are never kept (E61-S02)"
    [ testCase "a logged-in player with store-games ticked finishes a training game (and takes back in it): nothing written, in neither Moje gry nor the admin view" $ do
        dir <- freshDir "training"
        clock <- newIORef t0
        prepareDataDir dir >>= either assertFailure pure
        h <- openHistory (Just dir) (readIORef clock)
        store <- newStoreFrom (StoreConfig False pureThinker h (Just token))
        let key = fromMaybe (error "key") (parseAccountsKey (BC.pack (replicate 64 'a')))
        counter <- newIORef (0 :: Int)
        let random n = do
              k <- atomicModifyIORef' counter (\c -> (c + 1, c))
              pure (BS.pack (take n (cycle (map fromIntegral [k, k `div` 256, 7 * k + 3, 11]))))
        ax <- openAccounts (AccountsConfig dir key (readIORef clock) random) >>= either assertFailure (pure . fst)
        web <- (</> "paper-soccer-history-test-web") <$> getTemporaryDirectory
        createDirectoryIfMissing True web
        let a = app (withAccounts ax store) web
            json = [("Content-Type", "application/json")]
        -- an account with the box ticked
        (c1, su) <- request a methodPost "/api/v1/account/setup" json (Just (object ["username" .= ("ala" :: Text)]))
        c1 @?= 200
        now <- readIORef clock
        let secret = fromMaybe "" (base32Decode (str "secret" su))
            code = let x = show (totpAt secret now) in T.pack (replicate (6 - length x) '0' <> x)
        (c2, hs, _) <- requestFull a methodPost "/api/v1/account/confirm" json (Just (object ["setupId" .= str "setupId" su, "code" .= code]))
        c2 @?= 201
        let cookie = case [v | (k, v) <- hs, k == "Set-Cookie"] of
              (v : _) -> [("Cookie", BC.takeWhile (/= ';') v)]
              [] -> []
        (c3, acc) <- request a methodPost "/api/v1/account/store-games" (json <> cookie) (Just (object ["on" .= True]))
        c3 @?= 200
        field "storeGames" (field "account" acc) @?= Bool True
        writeIORef clock (minutes 1 t0)
        -- a training game, played to its end, taken back once and finished again
        (c4, g) <- request a methodPost "/api/v1/games" (cookie <> [("X-Browser-Id", browserA)]) (Just (object ["size" .= ("8x8" :: Text), "first" .= ("human" :: Text), "training" .= True]))
        c4 @?= 201
        field "training" g @?= Bool True
        over <- playUntilOver a g
        assertBool "over" (field "result" over /= Null)
        (c5, back) <- request a methodPost (gameUrl g <> "/takeback") cookie Nothing
        c5 @?= 200
        over' <- playUntilOver a back
        assertBool "over again" (field "result" over' /= Null)
        _ <- request a methodPost (gameUrl g <> "/resign") cookie Nothing
        flush h
        files <- listDirectory (dir </> "entries")
        files @?= []
        (_, own) <- request a methodGet "/api/v1/account/history" cookie Nothing
        arrOf "entries" own @?= []
        (_, l) <- admin a "/api/v1/admin/entries"
        arrOf "entries" l @?= []
        (_, st) <- admin a "/api/v1/admin/stats"
        (_, st0) <- admin (app store web) "/api/v1/admin/stats"
        st @?= st0
        -- an ordinary game of the same player is kept, as before
        (c6, og) <- request a methodPost "/api/v1/games" cookie (Just (object ["size" .= ("8x8" :: Text), "first" .= ("human" :: Text)]))
        c6 @?= 201
        flush h
        files' <- listDirectory (dir </> "entries")
        files' @?= ["game-" <> T.unpack (str "id" og) <> ".json"]
        (_, own') <- request a methodGet "/api/v1/account/history" cookie Nothing
        map (str "id") (arrOf "entries" own') @?= [str "id" og]
    ]

-- Fixed times -------------------------------------------------------------------------

t0 :: UTCTime
t0 = UTCTime (fromGregorian 2026 12 7) (fromIntegral (10 * 3600 + 15 * 60 :: Int) + 0.123)

minutes :: Int -> UTCTime -> UTCTime
minutes n = addUTCTime (fromIntegral (n * 60))

token :: ByteString
token = "0123456789abcdef-admin"

browserA :: ByteString
browserA = "0123456789abcdef0123456789abcdef"

-- Pure functions ------------------------------------------------------------------------

pureTests :: TestTree
pureTests =
  testGroup
    "pure parts"
    [ testCase "expired: exactly three years old is expired, three years minus one day stays (H9, V10)" $ do
        let now = UTCTime (fromGregorian 2029 12 7) 43200
        expired now (UTCTime (fromGregorian 2026 12 7) 43200) @?= True
        expired now (UTCTime (fromGregorian 2026 12 8) 43200) @?= False
        expired now (UTCTime (fromGregorian 2026 12 7) 43201) @?= False
        -- calendar years: 29 February plus three years clips to 28 February
        expired (UTCTime (fromGregorian 2031 2 28) 0) (UTCTime (fromGregorian 2028 2 29) 0) @?= True
        expired (UTCTime (fromGregorian 2031 2 27) 0) (UTCTime (fromGregorian 2028 2 29) 0) @?= False
    , testCase "times are ISO 8601 UTC with milliseconds and Z (H1)" $ do
        formatTimeMs t0 @?= "2026-12-07T10:15:00.123Z"
        formatTimeMs (UTCTime (fromGregorian 2026 1 2) 3) @?= "2026-01-02T00:00:03.000Z"
        parseTimeMs "2026-12-07T10:15:00.123Z" @?= Just t0
        truncateMs (addUTCTime 0.0004 t0) @?= t0
    , testCase "the saved document of every kind reads back as it was written; format 2 is refused (H6, H7)" $ do
        forM_ sampleEntries $ \e -> decodeEntry (encodeEntry e) @?= Right e
        let v = encodeEntry (firstOf sampleEntries)
        field "format" v @?= Number 1
        field "kind" v @?= String "game"
        field "size" v @?= String "10x8"
        assertBool "format 2 refused" (either (const True) (const False) (decodeEntry (setField "format" (Number 2) v)))
    , testCase "the token compares whole, and the browser id is 32 lowercase hex characters (H11, H13)" $ do
        tokenMatches token token @?= True
        tokenMatches token (token <> "x") @?= False
        tokenMatches token "0123456789abcdef-admiN" @?= False
        tokenMatches token "" @?= False
        validBrowserId browserA @?= Just "0123456789abcdef0123456789abcdef"
        validBrowserId "0123456789ABCDEF0123456789ABCDEF" @?= Nothing
        validBrowserId "0123456789abcdef" @?= Nothing
        validBrowserId "0123456789abcdef0123456789abcdeg" @?= Nothing
    , testCase "the admin token file: trimmed, at least 16 characters, missing file refused (H10)" $ do
        dir <- freshDir "token"
        BL.writeFile (dir </> "ok") "  0123456789abcdef-admin \n"
        BL.writeFile (dir </> "short") "short-token\n"
        loadAdminToken (dir </> "ok") >>= (@?= Right token)
        loadAdminToken (dir </> "short") >>= assertBool "short refused" . either (const True) (const False)
        loadAdminToken (dir </> "missing") >>= assertBool "missing refused" . either (const True) (const False)
    , testCase "stats on a fixed set of entries (E38-S03)" $ do
        let now = minutes 30 t0
            v = stats now False fixedSet
        field "generatedAt" v @?= String "2026-12-07T10:45:00.123Z"
        field "abandonAfterMinutes" v @?= Number 60
        field "totals" v @?= object ["games" .= (6 :: Int), "series" .= (1 :: Int), "matches" .= (1 :: Int), "matchSeries" .= (0 :: Int), "pvp" .= (0 :: Int)]
        field "byKind" v @?= object ["single" .= (4 :: Int), "inSeries" .= (2 :: Int), "match" .= (1 :: Int), "pvp" .= (0 :: Int)]
        field "byLevel" v @?= toJSONList [object ["level" .= ("ab2" :: Text), "games" .= (5 :: Int)], object ["level" .= ("ab4" :: Text), "games" .= (1 :: Int)]]
        -- g3 ended with the human stuck: a bot win, also counted under "stuck"
        field "endings" v @?= object ["humanWon" .= (1 :: Int), "botWon" .= (1 :: Int), "resign" .= (1 :: Int), "unfinished" .= (1 :: Int), "abandoned" .= (2 :: Int)]
        field "stuck" v @?= object ["human" .= (1 :: Int), "bot" .= (0 :: Int)]
        -- finished games: 10, 5 and 7 moves; the one match 30
        number (field "game" (field "averageMoves" v)) @?= 22 / 3
        number (field "match" (field "averageMoves" v)) @?= 30
        field "browsers" v @?= Number 2
        let hours = arrOf "perHour" v
        length hours @?= 48
        field "hour" (last hours) @?= String "2026-12-07T10:00Z"
        field "hour" (firstOf hours) @?= String "2026-12-05T11:00Z"
        -- every game and match but g5 (three days old) started in the window
        sum (map (num "games") hours) @?= 6
        map (field "day") (arrOf "perDay" v) @?= [String "2026-12-04", String "2026-12-05", String "2026-12-06", String "2026-12-07"]
        map (num "games") (arrOf "perDay" v) @?= [1, 0, 0, 6]
        let hidden = stats now True fixedSet
        field "totals" hidden @?= object ["games" .= (5 :: Int), "series" .= (1 :: Int), "matches" .= (1 :: Int), "matchSeries" .= (0 :: Int), "pvp" .= (0 :: Int)]
        field "endings" hidden @?= object ["humanWon" .= (1 :: Int), "botWon" .= (1 :: Int), "resign" .= (0 :: Int), "unfinished" .= (1 :: Int), "abandoned" .= (2 :: Int)]
        field "stuck" hidden @?= object ["human" .= (1 :: Int), "bot" .= (0 :: Int)]
        field "browsers" hidden @?= Number 1
        field "averageMoves" (stats now False Map.empty) @?= object ["game" .= Null, "match" .= Null, "pvp" .= Null]
    , testCase "stats: a game the bot lost by getting stuck is a human win (R07)" $ do
        let g = gameE "g7" t0 (Just (minutes 5 t0)) False Nothing "ab2" First 8 (stuck "bot" "human") Nothing
            v = stats (minutes 30 t0) False (Map.fromList [(entryKey g, summarize True g)])
        field "endings" v @?= object ["humanWon" .= (1 :: Int), "botWon" .= (0 :: Int), "resign" .= (0 :: Int), "unfinished" .= (0 :: Int), "abandoned" .= (0 :: Int)]
        field "stuck" v @?= object ["human" .= (0 :: Int), "bot" .= (1 :: Int)]
    , testCase "the list: top-level entries only, newest first, filters, paging, series score (E38-S01)" $ do
        let now = minutes 30 t0
            list q = entryList now q fixedSet
            ids q = map (str "id") (arrOf "entries" (list q))
        ids defaultListQuery @?= ["m1", "g1", "g2", "s1", "g6", "g5"]
        num "total" (list defaultListQuery) @?= 6
        ids defaultListQuery {lqKind = Just KGame} @?= ["g1", "g2", "g6", "g5"]
        ids defaultListQuery {lqState = Just On} @?= ["s1"]
        ids defaultListQuery {lqState = Just Abandoned} @?= ["g6", "g5"]
        ids defaultListQuery {lqHideAdmin = True} @?= ["m1", "g1", "s1", "g6", "g5"]
        ids defaultListQuery {lqOffset = 1, lqLimit = 2} @?= ["g1", "g2"]
        num "total" (list defaultListQuery {lqOffset = 1, lqLimit = 2}) @?= 6
        let byId i = firstOf [e | e <- arrOf "entries" (list defaultListQuery), str "id" e == i]
            s1 = byId "s1"
        field "score" s1 @?= object ["human" .= (0 :: Int), "bot" .= (1 :: Int)]
        field "bestOf" s1 @?= Number 3
        field "games" s1 @?= Number 2
        field "moves" s1 @?= Number 10
        field "state" s1 @?= String "on"
        field "level" s1 @?= String "ab2"
        field "starter" s1 @?= String "bot"
        field "lastMoveAt" s1 @?= String (formatTimeMs (minutes 20 t0))
        let g1 = byId "g1"
        field "winner" g1 @?= String "human"
        field "moves" g1 @?= Number 10
        field "starter" g1 @?= String "human"
        field "bots" g1 @?= Null
        field "score" g1 @?= Null
        -- players is additive, null on every kind but pvp (H-PvP3)
        forM_ (arrOf "entries" (list defaultListQuery)) $ \e -> field "players" e @?= Null
        assertBool "no browser in the list" (not (KeyMap.member "browser" (asObject g1)))
        let m1 = byId "m1"
        field "bots" m1 @?= toJSONList [String "ab2", String "ab4"]
        field "winner" m1 @?= String "ab4"
        field "starter" m1 @?= String "ab2"
        field "level" m1 @?= Null
        field "state" (byId "g2") @?= String "over"
        field "admin" (byId "g2") @?= Bool True
    , testCase "query parameters: a malformed one is refused, limit is cut to 500" $ do
        parseListQuery [("kind", Just "nope")] @?= Left "kind must be game, series, match, match-series or pvp"
        fmap lqKind (parseListQuery [("kind", Just "pvp")]) @?= Right (Just KPvp)
        assertBool "bad state" (isLeft (parseListQuery [("state", Just "x")]))
        assertBool "bad offset" (isLeft (parseListQuery [("offset", Just "-1")]))
        assertBool "bad limit" (isLeft (parseListQuery [("limit", Just "ten")]))
        assertBool "bad hideAdmin" (isLeft (parseListQuery [("hideAdmin", Just "yes")]))
        fmap lqLimit (parseListQuery [("limit", Just "5000")]) @?= Right 500
        parseListQuery [("kind", Just "match-series"), ("state", Just "over"), ("hideAdmin", Just "1"), ("offset", Just "3"), ("limit", Just "7")]
          @?= Right (ListQuery (Just KMatchSeries) (Just Over) True 3 7)
    ]

-- | g1 single human win (b1), g2 single resign (admin, b2), s1 a series of
-- g3 (stuck, bot won, b1) and g4 (on), g5 loaded and unfinished, g6 live
-- but quiet for 61 minutes, m1 a single match won by the second seat.
fixedSet :: Map.Map Key Summary
fixedSet =
  Map.fromList
    [ (entryKey e, summarize live e)
    | (live, e) <-
        [ (True, gameE "g1" t0 (Just (minutes 5 t0)) False (Just "b1") "ab2" First 9 (goal "human") Nothing)
        , (True, gameE "g2" t0 (Just (minutes 6 t0)) True (Just "b2") "ab4" First 4 resigned Nothing)
        , (True, gameE "g3" (minutes (-10) t0) (Just (minutes 10 t0)) False (Just "b1") "ab2" Second 6 (stuck "human" "bot") (Just ("s1", 0)))
        , (True, gameE "g4" (minutes 11 t0) (Just (minutes 20 t0)) False (Just "b1") "ab2" First 2 Null (Just ("s1", 1)))
        , (False, gameE "g5" (minutes (-3 * 24 * 60) t0) (Just (minutes (-3 * 24 * 60 + 5) t0)) False Nothing "ab2" First 3 Null Nothing)
        , (True, gameE "g6" (minutes (-40) t0) (Just (minutes (-31) t0)) False Nothing "ab2" First 0 Null Nothing)
        , (True, Entry "s1" (Meta (minutes (-10) t0) Nothing False (Just "b1") Nothing Nothing Nothing) (BSeries (SeriesDoc 3 Size10x8 "ab2" False ["g3", "g4"])))
        , (True, Entry "m1" (Meta (minutes 1 t0) (Just (minutes 2 t0)) False Nothing Nothing Nothing Nothing) (BMatch (MatchDoc Size8x8 "ab2" "ab4" 7 0 (passesTo 29) (goalSeat "second") Nothing)))
        ]
    ]

gameE :: Text -> UTCTime -> Maybe UTCTime -> Bool -> Maybe Text -> Text -> Player -> Int -> Value -> Maybe (Text, Int) -> Entry
gameE i start lastMove adm browser level human lastMoveIx result tag =
  Entry i (Meta start lastMove adm browser Nothing Nothing Nothing) . BGame $
    GameDoc Size10x8 level human (passesTo lastMoveIx) (result == resigned) result tag

-- | Passes whose last one belongs to move @n@.
passesTo :: Int -> [Value]
passesTo n = [object ["from" .= object ["x" .= (4 :: Int), "y" .= (5 :: Int)], "to" .= object ["x" .= (4 :: Int), "y" .= (4 :: Int)], "by" .= ("human" :: Text), "move" .= k, "bounce" .= False] | k <- [0 .. n]]

goal :: Text -> Value
goal w = object ["kind" .= ("goal" :: Text), "by" .= w, "winner" .= w, "rule" .= ("R04" :: Text)]

goalSeat :: Text -> Value
goalSeat = goal

stuck :: Text -> Text -> Value
stuck by w = object ["kind" .= ("stuck" :: Text), "by" .= by, "winner" .= w, "rule" .= ("R07" :: Text)]

resigned :: Value
resigned = object ["kind" .= ("resign" :: Text), "by" .= ("human" :: Text), "winner" .= ("bot" :: Text), "rule" .= Null]

sampleEntries :: [Entry]
sampleEntries =
  [ gameE "00000000000000a1" t0 (Just (minutes 3 t0)) True (Just "0123456789abcdef0123456789abcdef") "ab2" Second 3 (goal "bot") (Just ("00000000000000b1", 2))
  , gameE "00000000000000a2" t0 Nothing False Nothing "search-access" First (-1) Null Nothing
  , Entry "00000000000000a3" (Meta t0 (Just t0) False Nothing Nothing Nothing Nothing) (BMatch (MatchDoc Size8x8 "ab2" "ab:3" 12345 4 (passesTo 5) Null (Just ("00000000000000b2", 0))))
  , Entry "00000000000000b1" (Meta t0 Nothing True Nothing Nothing Nothing Nothing) (BSeries (SeriesDoc 5 Size8x8 "ab4" True ["00000000000000a1"]))
  , Entry "00000000000000b2" (Meta t0 Nothing False (Just "ffffffffffffffffffffffffffffffff") Nothing Nothing Nothing) (BMatchSeries (MatchSeriesDoc 3 Size10x8 ("ab2", "ab:3") 99 1 ["00000000000000a3"]))
  ]

-- Saved history over a directory ------------------------------------------------------------

savedTests :: TestTree
savedTests =
  testGroup
    "saved history (E36)"
    [ testCase "save, restart over the same directory: list and detail unchanged; the unfinished game is 404 to players and abandoned (H3-H7, V4, V5)" $ do
        dir <- freshDir "restart"
        clock <- newIORef t0
        (a, h) <- server (Just dir) (Just token) clock
        -- a finished game, an unfinished game with a move, a series and a match
        (_, g1) <- request a methodPost "/api/v1/games" [] (Just (object ["size" .= ("8x8" :: Text), "level" .= ("ab2" :: Text)]))
        writeIORef clock (minutes 1 t0)
        g1' <- playUntilOver a g1
        assertBool "finished" (field "result" g1' /= Null)
        writeIORef clock (minutes 2 t0)
        (_, g2) <- request a methodPost "/api/v1/games" [] (Just (object ["level" .= ("ab2" :: Text)]))
        writeIORef clock (minutes 3 t0)
        (c2, g2') <- pass a g2 (point (firstOf (arrOf "legal" g2)))
        c2 @?= 200
        (cs, _) <- request a methodPost "/api/v1/series" [] (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "level" .= ("ab2" :: Text)]))
        cs @?= 201
        (cm, m) <- request a methodPost "/api/v1/matches" [] (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text), "seed" .= (3 :: Int)]))
        cm @?= 201
        (_, _) <- request a methodPost ("/api/v1/matches/" <> str "id" m <> "/next") [] Nothing
        flush h
        files <- listDirectory (dir </> "entries")
        length (filter (".json" `T.isSuffixOf`) (map T.pack files)) @?= 5 -- 2 games, series + its game, match
        (_, before) <- admin a "/api/v1/admin/entries"
        num "total" before @?= 4
        detailsBefore <- mapM (\e -> snd <$> admin a (entryUrl e)) (arrOf "entries" before)
        stateOf g2 before @?= "on"
        -- the saved game holds its start and last-move time (D30)
        saved <- readSaved (dir </> "entries" </> ("game-" <> T.unpack (str "id" g2) <> ".json"))
        field "startedAt" saved @?= String "2026-12-07T10:17:00.123Z"
        field "lastMoveAt" saved @?= String "2026-12-07T10:18:00.123Z"
        length (arrOf "passes" saved) @?= length (arrOf "passes" g2')
        -- restart
        (b, _) <- server (Just dir) (Just token) clock
        (_, later) <- admin b "/api/v1/admin/entries"
        map dropState (arrOf "entries" later) @?= map dropState (arrOf "entries" before)
        stateOf g2 later @?= "abandoned"
        stateOf g1 later @?= "over"
        detailsAfter <- mapM (\e -> snd <$> admin b (entryUrl e)) (arrOf "entries" later)
        map dropStates detailsAfter @?= map dropStates detailsBefore
        (code, _) <- request b methodGet (gameUrl g2) [] Nothing
        code @?= 404
        (code', _) <- request b methodPost (gameUrl g2 <> "/resign") [] Nothing
        code' @?= 404
    , testCase "without --data-dir nothing is written and the session says so (H8)" $ do
        dir <- freshDir "nodir"
        clock <- newIORef t0
        (a, h) <- server Nothing (Just token) clock
        g <- snd <$> request a methodPost "/api/v1/games" [] (Just (object ["size" .= ("8x8" :: Text)]))
        _ <- playUntilOver a g
        flush h
        historyOnDisk h @?= False
        listDirectory dir >>= (@?= [])
        (_, s) <- admin a "/api/v1/admin/session"
        s @?= object ["admin" .= True, "dataDir" .= False]
        (_, l) <- admin a "/api/v1/admin/entries"
        num "total" l @?= 1
        (_, d) <- admin a (entryUrl (firstOf (arrOf "entries" l)))
        assertBool "passes kept in memory" (not (null (arrOf "passes" d)))
    , testCase "a .tmp leftover is deleted and a corrupt file skipped; the other entries load (V3, H7)" $ do
        dir <- freshDir "corrupt"
        clock <- newIORef t0
        (a, h) <- server (Just dir) Nothing clock
        _ <- request a methodPost "/api/v1/games" [] Nothing
        _ <- request a methodPost "/api/v1/games" [] Nothing
        flush h
        let e = dir </> "entries"
        BL.writeFile (e </> "game-00000000000000ff.json.tmp") "{\"format\":1,\"ki"
        BL.writeFile (e </> "game-00000000000000fe.json") "not json"
        BL.writeFile (e </> "game-00000000000000fd.json") (encode (setField "format" (Number 2) (encodeEntry (firstOf sampleEntries))))
        h2 <- openHistory (Just dir) (readIORef clock)
        sums <- summaries h2
        Map.size sums @?= 2
        doesFileExist (e </> "game-00000000000000ff.json.tmp") >>= (@?= False)
        doesFileExist (e </> "game-00000000000000fe.json") >>= (@?= True)
    , testCase "retention: a game three years old goes from disk, list, review and stats; one day younger stays (H9, E36-S02)" $ do
        dir <- freshDir "retention"
        clock <- newIORef t0
        (a, h) <- server (Just dir) (Just token) clock
        (_, old) <- request a methodPost "/api/v1/games" [] Nothing
        writeIORef clock (addUTCTime 86400 t0)
        (_, young) <- request a methodPost "/api/v1/games" [] Nothing
        (_, sr) <- request a methodPost "/api/v1/series" [] (Just (object ["bestOf" .= (3 :: Int)]))
        flush h
        let threeYears = UTCTime (fromGregorian 2029 12 7) (utctDayTime t0)
        writeIORef clock threeYears
        gone <- retentionPass h
        sort gone @?= [(KGame, str "id" old)]
        (_, l) <- admin a "/api/v1/admin/entries"
        sort (map (str "id") (arrOf "entries" l)) @?= sort [str "id" sr, str "id" young]
        (c, _) <- admin a ("/api/v1/admin/entries/game/" <> str "id" old)
        c @?= 404
        (_, st) <- admin a "/api/v1/admin/stats"
        num "games" (field "totals" st) @?= 2
        doesFileExist (dir </> "entries" </> ("game-" <> T.unpack (str "id" old) <> ".json")) >>= (@?= False)
        -- a series goes with its game, judged by their latest activity
        writeIORef clock (addUTCTime 86400 threeYears)
        gone' <- retentionPass h
        sort gone' @?= sort [(KGame, str "id" young), (KSeries, str "id" sr), (KGame, str "id" (field "game" sr))]
        listDirectory (dir </> "entries") >>= (@?= [])
    , testCase "a data directory is created when missing; an unwritable one is refused (H5)" $ do
        base <- freshDir "prepare"
        prepareDataDir (base </> "new" </> "data") >>= (@?= Right ())
        doesDirectoryExist (base </> "new" </> "data" </> "entries") >>= (@?= True)
        BL.writeFile (base </> "file") "x"
        r <- prepareDataDir (base </> "file" </> "data")
        assertBool "refused" (isLeft r)
    ]

-- The admin token -------------------------------------------------------------------------

adminTests :: TestTree
adminTests =
  testGroup
    "admin endpoints (E37-S01, E38)"
    [ testCase "without --admin-token-file every admin path is 404 like an unknown path, even with a token (H12)" $ do
        clock <- newIORef t0
        (a, _) <- server Nothing Nothing clock
        forM_ ["/api/v1/admin/session", "/api/v1/admin/entries", "/api/v1/admin/stats", "/api/v1/admin/entries/game/x"] $ \p -> do
          (c, v) <- request a methodGet p [("X-Admin-Token", token)] Nothing
          c @?= 404
          str "code" (field "error" v) @?= "not-found"
    , testCase "with it: 401 without the header, with a wrong token, a browser id only or the token in the query; 200 with it, never cached (H11, H12)" $ do
        clock <- newIORef t0
        (a, _) <- server Nothing (Just token) clock
        forM_
          [ ("/api/v1/admin/session", [])
          , ("/api/v1/admin/session", [("X-Admin-Token", "0123456789abcdef-admiX")])
          , ("/api/v1/admin/session", [("X-Admin-Token", token <> " ")])
          , ("/api/v1/admin/entries", [("X-Browser-Id", browserA)])
          , ("/api/v1/admin/stats?token=0123456789abcdef-admin", [])
          , ("/api/v1/admin/nope", [])
          ]
          $ \(p, hs) -> do
            (c, hdrs, v) <- requestFull a methodGet p hs Nothing
            c @?= 401
            str "code" (field "error" v) @?= "unauthorized"
            lookup "Cache-Control" hdrs @?= Just "no-store"
        (c, hdrs, v) <- requestFull a methodGet "/api/v1/admin/session" [("X-Admin-Token", token)] Nothing
        c @?= 200
        v @?= object ["admin" .= True, "dataDir" .= False]
        lookup "Cache-Control" hdrs @?= Just "no-store"
        (c2, _) <- admin a "/api/v1/admin/entries/nope/1"
        c2 @?= 404
        (c3, _) <- admin a "/api/v1/admin/entries/game/unknown"
        c3 @?= 404
        (c4, e4) <- admin a "/api/v1/admin/entries?state=later"
        c4 @?= 400
        str "code" (field "error" e4) @?= "bad-request"
        (c5, _) <- admin a "/api/v1/admin/stats?hideAdmin=2"
        c5 @?= 400
        (c6, _) <- request a methodPost "/api/v1/admin/session" [("X-Admin-Token", token)] Nothing
        c6 @?= 404
    , testCase "a new token file and a restart revoke the old token (H12)" $ do
        clock <- newIORef t0
        (a, _) <- server Nothing (Just "another-token-0123456789") clock
        (c, _) <- admin a "/api/v1/admin/session"
        c @?= 401
    , testCase "players notice nothing: the game API is unchanged with both flags (H8)" $ do
        dir <- freshDir "players"
        clock <- newIORef t0
        (a, _) <- server (Just dir) (Just token) clock
        (c, g) <- request a methodPost "/api/v1/games" [("X-Admin-Token", token), ("X-Browser-Id", browserA)] Nothing
        c @?= 201
        assertBool "no new fields on Game" (all (`notElem` ["admin", "browser", "startedAt", "lastMoveAt"]) (KeyMap.keys (asObject g)))
    ]

-- Marks on new entries --------------------------------------------------------------------

marksTests :: TestTree
marksTests =
  testGroup
    "admin mark and browser id (E37-S02, E37-S03)"
    [ testCase "the token marks a new game the admin's; another token, none, or a server without a token leave it unmarked (H13)" $ do
        dir <- freshDir "marks"
        clock <- newIORef t0
        (a, h) <- server (Just dir) (Just token) clock
        (c1, g1) <- request a methodPost "/api/v1/games" [("X-Admin-Token", token), ("X-Browser-Id", browserA)] Nothing
        (c2, g2) <- request a methodPost "/api/v1/games" [("X-Admin-Token", "0123456789abcdef-wrong!"), ("X-Browser-Id", "NOT-AN-ID")] Nothing
        (c3, g3) <- request a methodPost "/api/v1/games" [] Nothing
        (c4, g4) <- request a methodPost "/api/v1/games" [("X-Browser-Id", browserA)] Nothing
        [c1, c2, c3, c4] @?= [201, 201, 201, 201]
        flush h
        let savedOf g = readSaved (dir </> "entries" </> ("game-" <> T.unpack (str "id" g) <> ".json"))
        s1 <- savedOf g1
        (field "admin" s1, field "browser" s1) @?= (Bool True, String (T.pack "0123456789abcdef0123456789abcdef"))
        s2 <- savedOf g2
        (field "admin" s2, field "browser" s2) @?= (Bool False, Null)
        s3 <- savedOf g3
        (field "admin" s3, field "browser" s3) @?= (Bool False, Null)
        s4 <- savedOf g4
        (field "admin" s4, field "browser" s4) @?= (Bool False, String "0123456789abcdef0123456789abcdef")
        -- nothing else of the request is kept (H14)
        sort (map Key.toText (KeyMap.keys (asObject s1)))
          @?= sort ["format", "kind", "id", "startedAt", "lastMoveAt", "admin", "browser", "size", "level", "human", "passes", "resigned", "result", "series"]
        (_, l) <- admin a "/api/v1/admin/entries?hideAdmin=1"
        num "total" l @?= 3
        -- a server without a token ignores any token
        clock2 <- newIORef t0
        (b, hb) <- server Nothing Nothing clock2
        (cb, _) <- request b methodPost "/api/v1/games" [("X-Admin-Token", token)] Nothing
        cb @?= 201
        sums <- summaries hb
        map (mAdmin . eMeta . suEntry) (Map.elems sums) @?= [False]
    , testCase "series games and bot-series matches inherit the marks, also after next (H2)" $ do
        dir <- freshDir "inherit"
        clock <- newIORef t0
        (a, h) <- server (Just dir) (Just token) clock
        let marks = [("X-Admin-Token", token), ("X-Browser-Id", browserA)]
        (c, sr) <- request a methodPost "/api/v1/series" marks (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "level" .= ("ab2" :: Text)]))
        c @?= 201
        _ <- playUntilOver a (field "game" sr)
        (cn, sr') <- request a methodPost ("/api/v1/series/" <> str "id" sr <> "/next") [] Nothing
        cn @?= 200
        (cm, ms) <- request a methodPost "/api/v1/match-series" marks (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "bots" .= ["ab2" :: Text, "ab2"], "seed" .= (11 :: Int)]))
        cm @?= 201
        flush h
        let gameIds = map (str "id") (arrOf "games" sr')
        length gameIds @?= 2
        forM_ gameIds $ \i -> do
          s <- readSaved (dir </> "entries" </> ("game-" <> T.unpack i <> ".json"))
          (field "admin" s, field "browser" s) @?= (Bool True, String "0123456789abcdef0123456789abcdef")
        s <- readSaved (dir </> "entries" </> ("match-" <> T.unpack (str "id" (field "match" ms)) <> ".json"))
        (field "admin" s, field "browser" s) @?= (Bool True, String "0123456789abcdef0123456789abcdef")
        -- the series detail lists every game as its own detail
        (_, d) <- admin a ("/api/v1/admin/entries/series/" <> str "id" sr)
        map (str "id") (arrOf "items" d) @?= gameIds
        assertBool "admin" (all ((== Bool True) . field "admin") (arrOf "items" d))
        field "size" d @?= object ["id" .= ("8x8" :: Text), "length" .= (8 :: Int), "width" .= (8 :: Int)]
        field "games" d @?= Number 2
        (_, l) <- admin a "/api/v1/admin/entries?hideAdmin=1"
        num "total" l @?= 0
        (_, st) <- admin a "/api/v1/admin/stats"
        field "browsers" st @?= Number 1
        num "inSeries" (field "byKind" st) @?= 2
    , testCase "a game in review is read-only: its detail changes nothing (V6)" $ do
        clock <- newIORef t0
        (a, _) <- server Nothing (Just token) clock
        (_, g) <- request a methodPost "/api/v1/games" [] Nothing
        (_, d) <- admin a ("/api/v1/admin/entries/game/" <> str "id" g)
        field "state" d @?= String "on"
        field "human" d @?= String "first"
        arrOf "passes" d @?= arrOf "passes" g
        (_, g') <- request a methodGet (gameUrl g) [] Nothing
        g' @?= g
    ]

-- Setup -------------------------------------------------------------------------------

-- | A creator-mode server over the given data directory (or none), with the
-- given token and the clock in the IORef.
server :: Maybe FilePath -> Maybe ByteString -> IORef UTCTime -> IO (Application, History)
server dir tok clock = do
  mapM_ (\d -> prepareDataDir d >>= either assertFailure pure) dir
  h <- openHistory dir (readIORef clock)
  store <- newStoreFrom (StoreConfig True pureThinker h tok)
  web <- (</> "paper-soccer-history-test-web") <$> getTemporaryDirectory
  createDirectoryIfMissing True web
  pure (app store web, h)

freshDir :: String -> IO FilePath
freshDir name = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> ("paper-soccer-history-test-" <> name)
  exists <- doesDirectoryExist dir
  if exists then removeDirectoryRecursive dir else pure ()
  createDirectoryIfMissing True dir
  pure dir

readSaved :: FilePath -> IO Value
readSaved p = BL.readFile p >>= either assertFailure pure . eitherDecode

-- HTTP helpers ------------------------------------------------------------------------

requestFull :: Application -> Method -> Text -> [(HeaderName, ByteString)] -> Maybe Value -> IO (Int, [(HeaderName, ByteString)], Value)
requestFull a m path hs body = do
  let req = setPath defaultRequest {requestMethod = m, requestHeaders = hs} (encodeUtf8 path)
  r <- runSession (srequest (SRequest req (maybe "" encode body))) a
  pure (fromEnum (simpleStatus r), simpleHeaders r, fromMaybe Null (decode (simpleBody r)))

request :: Application -> Method -> Text -> [(HeaderName, ByteString)] -> Maybe Value -> IO (Int, Value)
request a m path hs body = (\(c, _, v) -> (c, v)) <$> requestFull a m path hs body

admin :: Application -> Text -> IO (Int, Value)
admin a path = request a methodGet path [("X-Admin-Token", token)] Nothing

entryUrl :: Value -> Text
entryUrl e = "/api/v1/admin/entries/" <> str "kind" e <> "/" <> str "id" e

gameUrl :: Value -> Text
gameUrl g = "/api/v1/games/" <> str "id" g

pass :: Application -> Value -> (Int, Int) -> IO (Int, Value)
pass a g (x, y) = request a methodPost (gameUrl g <> "/passes") [] (Just (object ["to" .= object ["x" .= x, "y" .= y]]))

-- | Plays the first legal target each turn until the game ends.
playUntilOver :: Application -> Value -> IO Value
playUntilOver a = go (300 :: Int)
  where
    go 0 cur = pure cur
    go n cur = case (field "result" cur, arrOf "legal" cur) of
      (Null, t : _) -> do
        (_, next) <- pass a cur (point t)
        go (n - 1) next
      _ -> pure cur

stateOf :: Value -> Value -> Text
stateOf g l = case [e | e <- arrOf "entries" l, str "id" e == str "id" g] of
  e : _ -> str "state" e
  [] -> "missing"

dropState :: Value -> Value
dropState (Object o) = Object (KeyMap.delete "state" o)
dropState v = v

-- | The detail without the state, also in its items.
dropStates :: Value -> Value
dropStates (Object o) = Object (KeyMap.map dropStates (KeyMap.delete "state" o))
dropStates (Array xs) = Array (fmap dropStates xs)
dropStates v = v

-- JSON helpers ------------------------------------------------------------------------

asObject :: Value -> KeyMap.KeyMap Value
asObject (Object o) = o
asObject _ = KeyMap.empty

field :: Text -> Value -> Value
field k v = fromMaybe Null (KeyMap.lookup (Key.fromText k) (asObject v))

setField :: Text -> Value -> Value -> Value
setField k x (Object o) = Object (KeyMap.insert (Key.fromText k) x o)
setField _ _ v = v

arrOf :: Text -> Value -> [Value]
arrOf k v = case field k v of
  Array xs -> toList xs
  _ -> []

toJSONList :: [Value] -> Value
toJSONList = Array . foldr (\x acc -> pure x <> acc) mempty

str :: Text -> Value -> Text
str k v = case field k v of
  String t -> t
  other' -> T.pack (show other')

num :: Text -> Value -> Int
num k v = case field k v of
  Number n -> fromMaybe (-1) (toBoundedInteger n)
  _ -> -1

number :: Value -> Double
number (Number n) = toRealFloat n
number _ = -1

point :: Value -> (Int, Int)
point v = (num "x" v, num "y" v)

firstOf :: [a] -> a
firstOf (x : _) = x
firstOf [] = error "empty list"

isLeft :: Either a b -> Bool
isLeft = either (const True) (const False)

-- Person against person (E52, H-PvP3, H-PvP5, H-PvP6) -----------------------------------------

-- | Saved documents of every existing kind, byte for byte as the server
-- wrote them before E52 (captured from the release before the change).
goldenFiles :: [BL.ByteString]
goldenFiles =
  [ "{\"admin\":true,\"browser\":\"0123456789abcdef0123456789abcdef\",\"format\":1,\"human\":\"second\",\"id\":\"00000000000000a1\",\"kind\":\"game\",\"lastMoveAt\":\"2026-12-07T10:18:00.123Z\",\"level\":\"ab2\",\"passes\":[{\"bounce\":false,\"by\":\"human\",\"from\":{\"x\":4,\"y\":5},\"move\":0,\"to\":{\"x\":4,\"y\":4}},{\"bounce\":false,\"by\":\"human\",\"from\":{\"x\":4,\"y\":5},\"move\":1,\"to\":{\"x\":4,\"y\":4}}],\"resigned\":false,\"result\":{\"by\":\"bot\",\"kind\":\"goal\",\"rule\":\"R04\",\"winner\":\"bot\"},\"series\":{\"id\":\"00000000000000b1\",\"index\":2},\"size\":\"10x8\",\"startedAt\":\"2026-12-07T10:15:00.123Z\"}"
  , "{\"admin\":false,\"browser\":null,\"first\":\"ab2\",\"format\":1,\"id\":\"00000000000000a3\",\"kind\":\"match\",\"lastMoveAt\":\"2026-12-07T10:15:00.123Z\",\"opening\":4,\"passes\":[{\"bounce\":false,\"by\":\"human\",\"from\":{\"x\":4,\"y\":5},\"move\":0,\"to\":{\"x\":4,\"y\":4}}],\"result\":null,\"second\":\"ab:3\",\"seed\":12345,\"series\":{\"id\":\"00000000000000b2\",\"index\":0},\"size\":\"8x8\",\"startedAt\":\"2026-12-07T10:15:00.123Z\"}"
  , "{\"admin\":true,\"bestOf\":5,\"browser\":null,\"format\":1,\"games\":[\"00000000000000a1\"],\"humanFirst\":true,\"id\":\"00000000000000b1\",\"kind\":\"series\",\"lastMoveAt\":null,\"level\":\"ab4\",\"size\":\"8x8\",\"startedAt\":\"2026-12-07T10:15:00.123Z\"}"
  , "{\"admin\":false,\"bestOf\":3,\"bots\":[\"ab2\",\"ab:3\"],\"browser\":\"ffffffffffffffffffffffffffffffff\",\"firstBot\":1,\"format\":1,\"games\":[\"00000000000000a3\"],\"id\":\"00000000000000b2\",\"kind\":\"match-series\",\"lastMoveAt\":null,\"seed\":99,\"size\":\"10x8\",\"startedAt\":\"2026-12-07T10:15:00.123Z\"}"
  ]

-- | What 'goldenFiles' hold.
goldenEntries :: [Entry]
goldenEntries =
  [ gameE "00000000000000a1" t0 (Just (minutes 3 t0)) True (Just "0123456789abcdef0123456789abcdef") "ab2" Second 1 (goal "bot") (Just ("00000000000000b1", 2))
  , Entry "00000000000000a3" (Meta t0 (Just t0) False Nothing Nothing Nothing Nothing) (BMatch (MatchDoc Size8x8 "ab2" "ab:3" 12345 4 (passesTo 0) Null (Just ("00000000000000b2", 0))))
  , Entry "00000000000000b1" (Meta t0 Nothing True Nothing Nothing Nothing Nothing) (BSeries (SeriesDoc 5 Size8x8 "ab4" True ["00000000000000a1"]))
  , Entry "00000000000000b2" (Meta t0 Nothing False (Just "ffffffffffffffffffffffffffffffff") Nothing Nothing Nothing) (BMatchSeries (MatchSeriesDoc 3 Size10x8 ("ab2", "ab:3") 99 1 ["00000000000000a3"]))
  ]

-- | A PvP entry: id, start, last pass, admin, host browser, host seat (none
-- while waiting), guest browser, last move index, result.
pvpE :: Text -> UTCTime -> Maybe UTCTime -> Bool -> Maybe Text -> Maybe Player -> Maybe Text -> Int -> Value -> Entry
pvpE i start lastMove adm browser hostSeat guestBrowser lastMoveIx result =
  Entry i (Meta start lastMove adm browser Nothing Nothing Nothing) . BPvp $
    PvpDoc
      { pdSize = Size10x8
      , pdHost = "Ala"
      , pdGuest = "Ola" <$ hostSeat
      , pdHostSeat = hostSeat
      , pdGuestBrowser = guestBrowser
      , pdJoinedAt = minutes 1 start <$ hostSeat
      , pdPasses = seatPassesTo lastMoveIx
      , pdResult = result
      , pdGuestAccount = Nothing
      , pdGuestAccountAt = Nothing
      }

seatPassesTo :: Int -> [Value]
seatPassesTo n = [object ["from" .= object ["x" .= (4 :: Int), "y" .= (5 :: Int)], "to" .= object ["x" .= (4 :: Int), "y" .= (4 :: Int)], "by" .= (if even k then "first" else "second" :: Text), "move" .= k, "bounce" .= False] | k <- [0 .. n]]

pvpResult :: Text -> Value -> Value -> Value -> Value
pvpResult kind by w rule = object ["kind" .= kind, "by" .= by, "winner" .= w, "rule" .= rule]

-- | p1 a goal by the first seat (the guest, host second), p2 a resignation
-- by the host (first, admin), p3 a timeout, p4 an expired invite, p5 a
-- live invite waiting, p6 live and on, p7 an unfinished game of an earlier
-- run, p8 own goal, p9 stuck.
pvpSet :: Map.Map Key Summary
pvpSet =
  Map.fromList
    [ (entryKey e, summarize live e)
    | (live, e) <-
        [ (True, pvpE "p1" t0 (Just (minutes 5 t0)) False (Just "b1") (Just Second) (Just "b3") 9 (pvpResult "goal" "first" "first" "R04"))
        , (True, pvpE "p2" (minutes 1 t0) (Just (minutes 2 t0)) True (Just "b2") (Just First) Nothing 3 (pvpResult "resign" "first" "second" Null))
        , (True, pvpE "p3" (minutes 2 t0) (Just (minutes 3 t0)) False Nothing (Just First) (Just "b1") 5 (pvpResult "timeout" "second" "first" Null))
        , (True, pvpE "p4" (minutes (-90) t0) Nothing False (Just "b4") Nothing Nothing (-1) (pvpResult "invite-expired" Null Null Null))
        , (True, pvpE "p5" (minutes 3 t0) Nothing False Nothing Nothing Nothing (-1) Null)
        , (True, pvpE "p6" (minutes (-200) t0) (Just (minutes (-190) t0)) False Nothing (Just First) Nothing 1 Null)
        , (False, pvpE "p7" (minutes (-300) t0) (Just (minutes (-299) t0)) False Nothing (Just First) Nothing 1 Null)
        , (True, pvpE "p8" (minutes 4 t0) (Just (minutes 6 t0)) False Nothing (Just First) Nothing 1 (pvpResult "own-goal" "second" "first" "R04"))
        , (True, pvpE "p9" (minutes 5 t0) (Just (minutes 7 t0)) False Nothing (Just Second) Nothing 7 (pvpResult "stuck" "second" "first" "R07"))
        ]
    ]

pvpTests :: TestTree
pvpTests =
  testGroup
    "the pvp kind (E52, H-PvP3-H-PvP6)"
    [ testCase "H-PvP6 up: a format-1 file of each existing kind, as written before E52, reads unchanged and is written back byte for byte" $ do
        length goldenFiles @?= length goldenEntries
        forM_ (zip goldenFiles goldenEntries) $ \(bytes, e) -> do
          (eitherDecode bytes >>= decodeEntry) @?= Right e
          encode (encodeEntry e) @?= bytes
    , testCase "H-PvP6 up, over a directory: the old files load next to a pvp file" $ do
        dir <- freshDir "pvp-up"
        prepareDataDir dir >>= either assertFailure pure
        forM_ (zip [0 :: Int ..] goldenFiles) $ \(i, bytes) -> BL.writeFile (dir </> "entries" </> ("old-" <> show i <> ".json")) bytes
        let p = pvpE "0123456789abcdef0123456789abcdef" t0 (Just (minutes 1 t0)) False Nothing (Just First) Nothing 2 Null
        BL.writeFile (dir </> "entries" </> "pvp-0123456789abcdef0123456789abcdef.json") (encode (encodeEntry p))
        h <- openHistory (Just dir) (pure t0)
        sums <- summaries h
        sort (Map.keys sums) @?= sort (map entryKey (p : goldenEntries))
        closeHistory h
    , testCase "H-PvP6 round trip: a pvp entry in every state encodes and decodes to itself, format 1, kind pvp" $ do
        forM_ (Map.elems pvpSet) $ \s -> do
          let e = suEntry s
          full <- pure (case eBody e of BPvp d -> e {eBody = BPvp d {pdPasses = seatPassesTo 3}}; _ -> e)
          decodeEntry (encodeEntry full) @?= Right full
          (eitherDecode (encode (encodeEntry full)) >>= decodeEntry) @?= Right full
        let v = encodeEntry (pvpE "p" t0 Nothing False Nothing Nothing Nothing (-1) Null)
        field "format" v @?= Number 1
        field "kind" v @?= String "pvp"
        sort (map Key.toText (KeyMap.keys (asObject v)))
          @?= sort ["format", "kind", "id", "startedAt", "lastMoveAt", "admin", "browser", "size", "host", "guest", "hostSeat", "guestBrowser", "joinedAt", "passes", "result"]
        map (`field` v) ["guest", "hostSeat", "guestBrowser", "joinedAt", "result"] @?= replicate 5 Null
    , testCase "H-PvP6 down: a file of a kind the reader does not know is skipped and the load goes on (the released server meets pvp so)" $ do
        dir <- freshDir "pvp-down"
        prepareDataDir dir >>= either assertFailure pure
        let unknown = setField "kind" (String "tournament") (encodeEntry (firstOf goldenEntries))
        assertBool "an unknown kind is refused" (isLeft (decodeEntry unknown))
        BL.writeFile (dir </> "entries" </> "tournament-1.json") (encode unknown)
        BL.writeFile (dir </> "entries" </> "game-00000000000000a1.json") (firstOf goldenFiles)
        h <- openHistory (Just dir) (pure t0)
        sums <- summaries h
        Map.keys sums @?= [entryKey (firstOf goldenEntries)]
        closeHistory h
    , testCase "linkBase is never saved: not on create, not after the join, not after the end (E58)" $ do
        dir <- freshDir "pvp-linkbase"
        clock <- newIORef t0
        (a, h) <- server (Just dir) (Just token) clock
        let base = "https://pilkarzyki.example/zaproszenie/" :: Text
        (c, g) <- request a methodPost "/api/v1/pvp" [] (Just (object ["nickname" .= ("Ala" :: Text), "linkBase" .= base]))
        c @?= 201
        assertBool "the host's answer has its qr" (KeyMap.member "qr" (asObject g))
        let file = dir </> "entries" </> ("pvp-" <> T.unpack (str "id" g) <> ".json")
            check what = do
              flush h
              raw <- BL.toStrict <$> BL.readFile file
              assertBool (what <> ": no linkBase key") (not (BS.isInfixOf "linkBase" raw))
              assertBool (what <> ": no base address") (not (BS.isInfixOf (encodeUtf8 base) raw))
              assertBool (what <> ": no qr") (not (BS.isInfixOf "\"qr\"" raw))
              assertBool (what <> ": no code") (not (BS.isInfixOf (encodeUtf8 (str "code" g)) raw))
        check "waiting"
        (cj, _) <- request a methodPost ("/api/v1/pvp/" <> str "id" g <> "/join") [] (Just (object ["nickname" .= ("Ola" :: Text)]))
        cj @?= 200
        check "on"
        (_, d) <- admin a ("/api/v1/admin/entries/pvp/" <> str "id" g)
        assertBool "the admin detail has no linkBase" (not (BS.isInfixOf (encodeUtf8 base) (BL.toStrict (encode d))))
        (cr, _) <- request a methodPost ("/api/v1/pvp/" <> str "id" g <> "/resign") [("X-Seat-Token", encodeUtf8 (str "seatToken" g))] Nothing
        cr @?= 200
        check "over"
    , testCase "EntryList kind=pvp: players, starter and winner by nickname, level and bots null, states (H-PvP3)" $ do
        let now = minutes 30 t0
            l = entryList now defaultListQuery {lqKind = Just KPvp} (Map.union pvpSet fixedSet)
            byId i = firstOf [e | e <- arrOf "entries" l, str "id" e == i]
        num "total" l @?= 9
        sort (map (str "kind") (arrOf "entries" l)) @?= replicate 9 "pvp"
        let p1 = byId "p1"
        field "players" p1 @?= toJSONList [String "Ola", String "Ala"]
        field "starter" p1 @?= String "Ola"
        field "winner" p1 @?= String "Ola"
        field "level" p1 @?= Null
        field "bots" p1 @?= Null
        field "moves" p1 @?= Number 10
        field "games" p1 @?= Number 1
        field "bestOf" p1 @?= Null
        field "score" p1 @?= Null
        field "state" p1 @?= String "over"
        assertBool "no browser ids in the list" (all (\k -> not (KeyMap.member k (asObject p1))) ["browser", "guestBrowser"])
        field "winner" (byId "p2") @?= String "Ola"
        field "players" (byId "p2") @?= toJSONList [String "Ala", String "Ola"]
        field "admin" (byId "p2") @?= Bool True
        field "players" (byId "p5") @?= toJSONList [String "Ala", Null]
        field "starter" (byId "p5") @?= Null
        field "winner" (byId "p5") @?= Null
        field "state" (byId "p5") @?= String "on"
        field "moves" (byId "p5") @?= Number 0
        field "state" (byId "p4") @?= String "over"
        field "players" (byId "p4") @?= toJSONList [String "Ala", Null]
        -- a live PvP game is on however quiet: its limits end it (P23)
        field "state" (byId "p6") @?= String "on"
        field "state" (byId "p7") @?= String "abandoned"
        let ids q = map (str "id") (arrOf "entries" (entryList now q (Map.union pvpSet fixedSet)))
        ids defaultListQuery {lqKind = Just KPvp, lqState = Just On} @?= ["p5", "p6"]
        ids defaultListQuery {lqKind = Just KPvp, lqHideAdmin = True} @?= filter (/= "p2") (ids defaultListQuery {lqKind = Just KPvp})
        -- and the full list holds them among the other kinds
        num "total" (entryList now defaultListQuery (Map.union pvpSet fixedSet)) @?= 6 + 9
    , testCase "EntryDetail of a pvp entry: host, guest, hostSeat, passes, the size object (H-PvP4)" $ do
        let full = pvpE "p1" t0 (Just (minutes 5 t0)) False (Just "b1") (Just Second) (Just "b3") 9 (pvpResult "goal" "first" "first" "R04")
            sums = Map.fromList [(entryKey full, summarize True full)]
            d = fromMaybe Null (entryDetail (minutes 30 t0) sums (Map.fromList [(entryKey full, full)]) (KPvp, "p1"))
        field "host" d @?= String "Ala"
        field "guest" d @?= String "Ola"
        field "hostSeat" d @?= String "second"
        arrOf "passes" d @?= seatPassesTo 9
        field "size" d @?= object ["id" .= ("10x8" :: Text), "length" .= (10 :: Int), "width" .= (8 :: Int)]
        field "players" d @?= toJSONList [String "Ola", String "Ala"]
        assertBool "no browser ids in the detail" (all (\k -> not (KeyMap.member k (asObject d))) ["browser", "guestBrowser"])
    , testCase "Stats: totals.pvp, byKind.pvp, pvpEndings adding up, averageMoves.pvp, perHour and perDay, guest browsers; the bot figures unchanged (H-PvP5)" $ do
        let now = minutes 30 t0
            both = Map.union pvpSet fixedSet
            v = stats now False both
            bots = stats now False fixedSet
        num "pvp" (field "totals" v) @?= 9
        num "pvp" (field "byKind" v) @?= 9
        let endings = field "pvpEndings" v
        endings @?= object ["won" .= (3 :: Int), "resign" .= (1 :: Int), "timeout" .= (1 :: Int), "inviteExpired" .= (1 :: Int), "unfinished" .= (2 :: Int), "abandoned" .= (1 :: Int)]
        sum (map (`num` endings) ["won", "resign", "timeout", "inviteExpired", "unfinished", "abandoned"]) @?= num "pvp" (field "totals" v)
        -- finished, not expired: p1 10, p2 4, p3 6, p8 2, p9 8 moves
        number (field "pvp" (field "averageMoves" v)) @?= 30 / 5
        field "pvp" (field "averageMoves" bots) @?= Null
        forM_ ["games", "series", "matches", "matchSeries"] $ \k -> field k (field "totals" v) @?= field k (field "totals" bots)
        forM_ ["single", "inSeries", "match"] $ \k -> field k (field "byKind" v) @?= field k (field "byKind" bots)
        forM_ ["endings", "stuck", "byLevel"] $ \k -> field k v @?= field k bots
        field "game" (field "averageMoves" v) @?= field "game" (field "averageMoves" bots)
        field "match" (field "averageMoves" v) @?= field "match" (field "averageMoves" bots)
        -- every PvP game started in the last 48 hours and today
        sum (map (num "games") (arrOf "perHour" v)) @?= sum (map (num "games") (arrOf "perHour" bots)) + 9
        sum (map (num "games") (arrOf "perDay" v)) @?= sum (map (num "games") (arrOf "perDay" bots)) + 9
        -- b1, b2 as before; b3 (a guest) and b4 (a host) are new
        field "browsers" v @?= Number 4
        -- hideAdmin leaves out p2
        num "pvp" (field "totals" (stats now True both)) @?= 8
    ]

-- Own history (E54, spec .ai/specs/2026-12-25-own-game-history.md) -------------------------

-- | An entry marked with the account.
marked :: Text -> Entry -> Entry
marked u e = e {eMeta = (eMeta e) {mAccount = Just u}}

-- | The reader before E54: the format-1 field set, without @account@.
olderReader :: Value -> Either String Entry
olderReader (Object o) = decodeEntry (Object (KeyMap.delete "account" o))
olderReader v = decodeEntry v

unmark :: Entry -> Entry
unmark e = e {eMeta = (eMeta e) {mAccount = Nothing}}

-- | o1 ala's single game, o2 ala's series of o3 (ala) and o4 (started after
-- ala unticked: not marked), o5 ola's game, o6 an unmarked game, o7 ala's
-- game in an unmarked series s9 (cannot happen on the server, but a series
-- child never lists on its own), m9 a match and v9 a pvp entry carrying
-- ala's mark (kinds outside H5).
ownSet :: Map.Map Key Summary
ownSet =
  Map.fromList
    [ (entryKey e, summarize True e)
    | e <-
        [ marked "ala" (gameE "o1" (minutes 1 t0) (Just (minutes 2 t0)) False Nothing "ab2" First 5 (goal "human") Nothing)
        , marked "ala" (Entry "o2" (Meta (minutes 3 t0) Nothing False Nothing Nothing Nothing Nothing) (BSeries (SeriesDoc 3 Size10x8 "ab4" True ["o3", "o4"])))
        , marked "ala" (gameE "o3" (minutes 3 t0) (Just (minutes 4 t0)) False Nothing "ab4" First 3 (goal "bot") (Just ("o2", 0)))
        , gameE "o4" (minutes 5 t0) (Just (minutes 6 t0)) False Nothing "ab4" Second 2 Null (Just ("o2", 1))
        , marked "ola" (gameE "o5" (minutes 7 t0) Nothing False Nothing "ab2" First (-1) Null Nothing)
        , gameE "o6" (minutes 8 t0) Nothing False Nothing "ab2" First (-1) Null Nothing
        , Entry "s9" (Meta (minutes 9 t0) Nothing False Nothing Nothing Nothing Nothing) (BSeries (SeriesDoc 3 Size10x8 "ab2" True ["o7"]))
        , marked "ala" (gameE "o7" (minutes 9 t0) Nothing False Nothing "ab2" First (-1) Null (Just ("s9", 0)))
        , marked "ala" (Entry "m9" (Meta (minutes 10 t0) Nothing False Nothing Nothing Nothing Nothing) (BMatch (MatchDoc Size8x8 "ab2" "ab4" 7 0 (passesTo 3) Null Nothing)))
        , marked "ala" (pvpE "v9" (minutes 11 t0) Nothing False Nothing Nothing Nothing (-1) Null)
        ]
    ]

-- | A pvp entry's guest mark.
guestMarked :: Text -> Entry -> Entry
guestMarked u e = case eBody e of
  BPvp d -> e {eBody = BPvp d {pdGuestAccount = Just u}}
  _ -> e

-- | A pvp file as written before E54's pvp marks (no @account@, no
-- @guestAccount@), and the entry it holds.
pvpGoldenFile :: BL.ByteString
pvpGoldenFile =
  "{\"admin\":false,\"browser\":\"b1\",\"format\":1,\"guest\":\"Ola\",\"guestBrowser\":\"b3\",\"host\":\"Ala\",\"hostSeat\":\"second\",\"id\":\"00000000000000c1\",\"joinedAt\":\"2026-12-07T10:16:00.123Z\",\"kind\":\"pvp\",\"lastMoveAt\":\"2026-12-07T10:20:00.123Z\",\"passes\":[{\"bounce\":false,\"by\":\"first\",\"from\":{\"x\":4,\"y\":5},\"move\":0,\"to\":{\"x\":4,\"y\":4}},{\"bounce\":false,\"by\":\"second\",\"from\":{\"x\":4,\"y\":5},\"move\":1,\"to\":{\"x\":4,\"y\":4}}],\"result\":{\"by\":\"first\",\"kind\":\"goal\",\"rule\":\"R04\",\"winner\":\"first\"},\"size\":\"10x8\",\"startedAt\":\"2026-12-07T10:15:00.123Z\"}"

pvpGoldenEntry :: Entry
pvpGoldenEntry = pvpE "00000000000000c1" t0 (Just (minutes 5 t0)) False (Just "b1") (Just Second) (Just "b3") 1 (pvpResult "goal" "first" "first" "R04")

-- | q1 ala hosts (second) and ola guests, both marked; q2 only the host ala
-- marked (host first); q3 only the guest ola marked (host first); q4 ala's
-- invite nobody took yet; q5 ala's expired invite; q6 eve in both seats
-- (host second).
pvpOwnSet :: Map.Map Key Summary
pvpOwnSet = Map.fromList [(entryKey e, summarize True e) | e <- pvpOwnEntries]

pvpOwnEntries :: [Entry]
pvpOwnEntries =
        [ marked "ala" (guestMarked "ola" (pvpE "q1" (minutes 20 t0) (Just (minutes 25 t0)) False Nothing (Just Second) Nothing 9 (pvpResult "goal" "first" "first" "R04")))
        , marked "ala" (pvpE "q2" (minutes 21 t0) (Just (minutes 22 t0)) False Nothing (Just First) Nothing 3 (pvpResult "resign" "first" "second" Null))
        , guestMarked "ola" (pvpE "q3" (minutes 22 t0) (Just (minutes 23 t0)) False Nothing (Just First) Nothing 5 (pvpResult "timeout" "second" "first" Null))
        , marked "ala" (pvpE "q4" (minutes 23 t0) Nothing False Nothing Nothing Nothing (-1) Null)
        , marked "ala" (pvpE "q5" (minutes (-90) t0) Nothing False Nothing Nothing Nothing (-1) (pvpResult "invite-expired" Null Null Null))
        , marked "eve" (guestMarked "eve" (pvpE "q6" (minutes 24 t0) (Just (minutes 26 t0)) False Nothing (Just Second) Nothing 1 Null))
        ]

ownPvpTests :: TestTree
ownPvpTests =
  testGroup
    "own history: person vs person (E54, H14-H16)"
    [ testCase "an old pvp file reads with no marks and is written back byte for byte; guestAccount is written only when set" $ do
        (eitherDecode pvpGoldenFile >>= decodeEntry) @?= Right pvpGoldenEntry
        encode (encodeEntry pvpGoldenEntry) @?= pvpGoldenFile
        forM_ (Map.elems pvpSet) $ \su ->
          assertBool "no mark keys on an unmarked pvp entry" (not (any (`KeyMap.member` asObject (encodeEntry (suEntry su))) ["account", "guestAccount"]))
        -- null is no mark
        (decodeEntry (setField "guestAccount" Null (encodeEntry pvpGoldenEntry)) >>= pure . eBody) @?= Right (eBody pvpGoldenEntry)
    , testCase "a pvp entry with both marks round-trips, format 1; the older reader drops them" $ do
        let e = marked "ala" (guestMarked "ola" pvpGoldenEntry)
            v = encodeEntry e
        (field "account" v, field "guestAccount" v, field "format" v) @?= (String "ala", String "ola", Number 1)
        (eitherDecode (encode v) >>= decodeEntry) @?= Right e
        let older (Object o) = decodeEntry (Object (KeyMap.delete "guestAccount" (KeyMap.delete "account" o)))
            older x = decodeEntry x
        (eitherDecode (encode v) >>= older) @?= Right pvpGoldenEntry
        -- only the guest marked
        let g = guestMarked "ola" pvpGoldenEntry
        (eitherDecode (encode (encodeEntry g)) >>= decodeEntry) @?= Right g
        assertBool "no account key" (not (KeyMap.member "account" (asObject (encodeEntry g))))
    , testCase "the own list holds a joined pvp game for the host and for the guest, each with their you; never an invite nobody took (H15, H16)" $ do
        let now = minutes 30 t0
            sums = Map.union pvpOwnSet ownSet
            list u = ownEntryList now u defaultListQuery sums
            ids u = map (str "id") (arrOf "entries" (list u))
            item u i = firstOf [x | x <- arrOf "entries" (list u), str "id" x == i]
        ids "ala" @?= ["q2", "q1", "o2", "o1"]
        ids "ola" @?= ["q3", "q1", "o5"]
        ids "eve" @?= ["q6"]
        ids "nobody" @?= []
        (field "you" (item "ala" "q1"), field "you" (item "ola" "q1")) @?= (String "second", String "first")
        field "you" (item "ala" "q2") @?= String "first"
        field "you" (item "ola" "q3") @?= String "second"
        field "players" (item "ala" "q1") @?= toJSONList [String "Ola", String "Ala"]
        -- the same account in both seats: the host's
        field "you" (item "eve" "q6") @?= String "second"
        -- each sees only its own username, never the other's; the nicknames stay
        forM_ [("ala", "q1", "ola"), ("ola", "q1", "ala"), ("ala", "q2", "ola"), ("ola", "q3", "ala")] $ \(u, i, other) -> do
          let x = item u i
          field "account" x @?= String u
          assertBool "no guestAccount in the own item" (not (KeyMap.member "guestAccount" (asObject x)))
          assertBool "the other account leaks" (other `notElem` [s' | String s' <- KeyMap.elems (asObject x)])
          -- the nicknames as the admin item has them
          field "players" x @?= field "players" (firstOf [y | y <- arrOf "entries" (entryList now defaultListQuery sums), str "id" y == i])
        -- a game or series item has no you and stays the admin item
        assertBool "no you on a game" (not (KeyMap.member "you" (asObject (item "ala" "o1"))))
        Map.toList (ownEntryCounts sums) @?= [("ala", 4), ("eve", 1), ("ola", 3)]
    , testCase "the admin list and detail of a pvp entry carry both marks, null when unmarked" $ do
        let now = minutes 30 t0
            l = entryList now defaultListQuery {lqKind = Just KPvp} pvpOwnSet
            byId i = firstOf [x | x <- arrOf "entries" l, str "id" x == i]
        (field "account" (byId "q1"), field "guestAccount" (byId "q1")) @?= (String "ala", String "ola")
        (field "account" (byId "q2"), field "guestAccount" (byId "q2")) @?= (String "ala", Null)
        (field "account" (byId "q3"), field "guestAccount" (byId "q3")) @?= (Null, String "ola")
        assertBool "no you in the admin item" (not (KeyMap.member "you" (asObject (byId "q1"))))
        forM_ (arrOf "entries" (entryList now defaultListQuery {lqKind = Just KPvp} pvpSet)) $ \x ->
          (field "account" x, field "guestAccount" x) @?= (Null, Null)
        let fulls = Map.map suEntry pvpOwnSet
            d = fromMaybe Null (entryDetail now pvpOwnSet fulls (KPvp, "q1"))
        (field "account" d, field "guestAccount" d) @?= (String "ala", String "ola")
    , testCase "the own detail of a pvp game: by either seat's mark once joined, with you; never another account's (H8, H15, R16)" $ do
        let now = minutes 30 t0
            fulls = Map.fromList [(entryKey e, e) | e <- pvpOwnEntries]
            detail u i = ownEntryDetail now u pvpOwnSet fulls (KPvp, i)
        dA <- maybe (assertFailure "no detail for the host") pure (detail "ala" "q1")
        dO <- maybe (assertFailure "no detail for the guest") pure (detail "ola" "q1")
        (field "you" dA, field "you" dO) @?= (String "second", String "first")
        (field "account" dA, field "account" dO) @?= (String "ala", String "ola")
        forM_ [dA, dO] $ \d -> do
          assertBool "no guestAccount" (not (KeyMap.member "guestAccount" (asObject d)))
          field "hostSeat" d @?= String "second"
          arrOf "passes" d @?= seatPassesTo 9
        detail "ola" "q2" @?= Nothing
        detail "ala" "q3" @?= Nothing
        detail "ala" "q4" @?= Nothing
        detail "ala" "q5" @?= Nothing
        detail "nobody" "q1" @?= Nothing
        fmap (field "you") (detail "eve" "q6") @?= Just (String "second")
    ]

ownTests :: TestTree
ownTests =
  testGroup
    "own history (E54)"
    [ testCase "R7 up: an old file of each kind reads with no mark and re-encodes to the same bytes" $ do
        forM_ (zip goldenFiles goldenEntries) $ \(bytes, e) -> do
          decoded <- either assertFailure pure (eitherDecode bytes >>= decodeEntry)
          decoded @?= e
          mAccount (eMeta decoded) @?= Nothing
          encode (encodeEntry decoded) @?= bytes
        -- null is no mark too
        (decodeEntry (setField "account" Null (encodeEntry (firstOf goldenEntries))) >>= pure . mAccount . eMeta) @?= Right Nothing
    , testCase "R7: a marked game and a marked series round-trip; account is written only when set; format stays 1" $ do
        forM_ [marked "ala" (firstOf goldenEntries), marked "ala" (goldenEntries !! 2)] $ \e -> do
          let v = encodeEntry e
          field "account" v @?= String "ala"
          field "format" v @?= Number 1
          (eitherDecode (encode v) >>= decodeEntry) @?= Right e
        forM_ goldenEntries $ \e -> assertBool "no account key" (not (KeyMap.member "account" (asObject (encodeEntry e))))
    , testCase "R7 down: the older reader (format 1 without account) reads a marked file as the entry minus the mark" $ do
        forM_ (map (marked "ala") goldenEntries) $ \e -> do
          let v = encodeEntry e
          (eitherDecode (encode v) >>= olderReader) @?= Right (unmark e)
          -- and a key it does not know is ignored, as aeson ignores unknown keys
          decodeEntry (setField "someLaterField" (Number 1) v) @?= Right e
    , testCase "#415: a mark saved after the fact keeps its time (accountAt, guestAccountAt), written only when set; the older reader ignores it" $ do
        let at = minutes 45 t0
            g = firstOf goldenEntries
            saved = (marked "ala" g) {eMeta = (eMeta (marked "ala" g)) {mAccountAt = Just at}}
            v = encodeEntry saved
        (field "account" v, field "accountAt" v, field "format" v) @?= (String "ala", String "2026-12-07T11:00:00.123Z", Number 1)
        (eitherDecode (encode v) >>= decodeEntry) @?= Right saved
        ownMarkedAt (eMeta saved) @?= at
        ownMarkedAt (eMeta (marked "ala" g)) @?= mStartedAt (eMeta g)
        forM_ (map (marked "ala") goldenEntries) $ \e -> assertBool "no accountAt on a mark set at the start" (not (KeyMap.member "accountAt" (asObject (encodeEntry e))))
        let older (Object o) = decodeEntry (Object (KeyMap.delete "accountAt" o))
            older x = decodeEntry x
        (eitherDecode (encode v) >>= older) @?= Right (marked "ala" g)
        -- the guest seat of a pvp game
        let p0 = guestMarked "ola" pvpGoldenEntry
            p1 = case eBody p0 of
              BPvp d -> p0 {eBody = BPvp d {pdGuestAccountAt = Just at}}
              _ -> p0
            pv = encodeEntry p1
        field "guestAccountAt" pv @?= String "2026-12-07T11:00:00.123Z"
        (eitherDecode (encode pv) >>= decodeEntry) @?= Right p1
        assertBool "no guestAccountAt on a seat marked at the join" (not (KeyMap.member "guestAccountAt" (asObject (encodeEntry p0))))
        case eBody p1 of
          BPvp d -> guestMarkedAt (eMeta p1) d @?= at
          _ -> assertFailure "not a pvp entry"
    , testCase "the admin list and detail carry account: the username when marked, null otherwise (H9)" $ do
        let now = minutes 30 t0
            l = entryList now defaultListQuery ownSet
            byId i = firstOf [x | x <- arrOf "entries" l, str "id" x == i]
        field "account" (byId "o1") @?= String "ala"
        field "account" (byId "o6") @?= Null
        field "account" (byId "s9") @?= Null
        forM_ (arrOf "entries" (entryList now defaultListQuery fixedSet)) $ \x -> field "account" x @?= Null
    , testCase "the own list: the account's top-level games and series only, newest first, paged (H5, H6)" $ do
        let now = minutes 30 t0
            ids u q = map (str "id") (arrOf "entries" (ownEntryList now u q ownSet))
        ids "ala" defaultListQuery @?= ["o2", "o1"]
        num "total" (ownEntryList now "ala" defaultListQuery ownSet) @?= 2
        ids "ola" defaultListQuery @?= ["o5"]
        ids "nobody" defaultListQuery @?= []
        ids "ala" defaultListQuery {lqOffset = 1} @?= ["o1"]
        ids "ala" defaultListQuery {lqLimit = 1} @?= ["o2"]
        num "total" (ownEntryList now "ala" defaultListQuery {lqLimit = 1} ownSet) @?= 2
        -- the item is the admin's EntryList item
        let item = firstOf (arrOf "entries" (ownEntryList now "ala" defaultListQuery ownSet))
            adminItem = firstOf [x | x <- arrOf "entries" (entryList now defaultListQuery ownSet), str "id" x == "o2"]
        item @?= adminItem
        num "games" item @?= 2
        Map.toList (ownEntryCounts ownSet) @?= [("ala", 2), ("ola", 1)]
    , testCase "the own query: offset and limit as the admin list, other parameters ignored" $ do
        parseOwnQuery [] @?= Right defaultListQuery
        parseOwnQuery [("offset", Just "2"), ("limit", Just "900"), ("kind", Just "pvp"), ("hideAdmin", Just "x")] @?= Right defaultListQuery {lqOffset = 2, lqLimit = 500}
        assertBool "bad offset" (isLeft (parseOwnQuery [("offset", Just "-1")]))
        assertBool "bad limit" (isLeft (parseOwnQuery [("limit", Just "x")]))
    , testCase "the own detail: only the account's game or series; a series keeps only the account's games (H7, H8)" $ do
        let now = minutes 30 t0
            fulls = Map.map suEntry ownSet
            detail u k = ownEntryDetail now u ownSet fulls k
        d <- maybe (assertFailure "no detail") pure (detail "ala" (KSeries, "o2"))
        map (str "id") (arrOf "items" d) @?= ["o3"]
        field "account" d @?= String "ala"
        -- the admin detail keeps both games
        map (str "id") (arrOf "items" (fromMaybe Null (entryDetail now ownSet fulls (KSeries, "o2")))) @?= ["o3", "o4"]
        fmap (str "id") (detail "ala" (KGame, "o1")) @?= Just "o1"
        detail "ola" (KGame, "o1") @?= Nothing
        detail "ala" (KGame, "o5") @?= Nothing
        detail "ala" (KGame, "o6") @?= Nothing
        detail "ala" (KSeries, "s9") @?= Nothing
        detail "ala" (KMatch, "m9") @?= Nothing
        detail "ala" (KPvp, "v9") @?= Nothing
        detail "ala" (KGame, "unknown") @?= Nothing
    ]

-- Deleting an account (#408) -------------------------------------------------------------

-- | The pvp entry @p@ hosted by @ala@ (browser a…) and joined by @ola@
-- (browser b…), each seat marked with its account.
markedPvp :: Text -> UTCTime -> Entry
markedPvp i start =
  let e = pvpE i start (Just start) False (Just (T.replicate 32 "a")) (Just First) (Just (T.replicate 32 "b")) 3 Null
   in case eBody e of
        BPvp d -> e {eMeta = (eMeta e) {mAccount = Just "ala"}, eBody = BPvp d {pdGuestAccount = Just "ola"}}
        _ -> e

forgetTests :: TestTree
forgetTests =
  testGroup
    "deleting an account forgets it (#408)"
    [ testCase "forgetEntry: the host's or the guest's seat loses its mark, nickname and browser id; the play and the other seat stay" $ do
        let e = markedPvp "p1" t0
            host = forgetEntry (Forget True False) e
            guest = forgetEntry (Forget False True) e
        case (eBody host, eBody guest) of
          (BPvp h, BPvp g) -> do
            (mAccount (eMeta host), mBrowser (eMeta host), pdHost h) @?= (Nothing, Nothing, deletedNickname)
            (pdGuest h, pdGuestAccount h, pdGuestBrowser h) @?= (Just "Ola", Just "ola", Just (T.replicate 32 "b"))
            (pdGuest g, pdGuestAccount g, pdGuestBrowser g) @?= (Just deletedNickname, Nothing, Nothing)
            (mAccount (eMeta guest), pdHost g) @?= (Just "ala", "Ala")
            (pdPasses h, pdResult h) @?= (seatPassesTo 3, Null)
          _ -> assertFailure "not pvp"
        let gm = (gameE "g1" t0 Nothing False (Just "b1") "ab2" First 2 Null Nothing) {eMeta = Meta t0 Nothing False (Just "b1") (Just "ala") Nothing Nothing}
            gf = forgetEntry (Forget True False) gm
        (mAccount (eMeta gf), mBrowser (eMeta gf), eBody gf) @?= (Nothing, Nothing, eBody gm)
        assertBool "the neutral text is not a possible nickname" (T.any (`elem` ("()" :: String)) deletedNickname)
    , testCase "forgetAccount rewrites the files, and every later snapshot of those entries, a series' new game and a rematch is forgotten too" $ do
        dir <- freshDir "forget"
        prepareDataDir dir >>= either assertFailure pure
        clock <- newIORef t0
        h <- openHistory (Just dir) (readIORef clock)
        let sr = Entry "s1" (Meta t0 Nothing False (Just "b1") (Just "ala") Nothing Nothing) (BSeries (SeriesDoc 3 Size8x8 "ab2" True ["g1"]))
            g1 = (gameE "g1" t0 Nothing False (Just "b1") "ab2" First 2 Null (Just ("s1", 0))) {eMeta = Meta t0 Nothing False (Just "b1") (Just "ala") Nothing Nothing}
            other = (gameE "g9" t0 Nothing False (Just "b9") "ab2" First 2 Null Nothing) {eMeta = Meta t0 Nothing False (Just "b9") (Just "ola") Nothing Nothing}
            p1 = markedPvp "p1" t0
        mapM_ (record h) [sr, g1, other, p1]
        flush h
        n <- forgetAccount h "ala"
        n @?= 3
        forgetAccount h "nobody" >>= (@?= 0)
        -- the live game records its next snapshot with the marks: they stay out
        record h p1 {eMeta = (eMeta p1) {mLastMoveAt = Just (minutes 1 t0)}}
        -- the series starts a game after the deletion, with the series' browser id
        record h (gameE "g2" t0 Nothing False (Just "b1") "ab2" Second 0 Null (Just ("s1", 1)))
        -- the rematch of p1 (#395): the same people in the same seats
        inheritForget h (KPvp, "p1") (KPvp, "p2")
        record h (markedPvp "p2" (minutes 2 t0))
        flush h
        files <- listDirectory (dir </> "entries")
        raws <- mapM (\f -> (,) f <$> BS.readFile (dir </> "entries" </> f)) files
        forM_ raws $ \(f, raw) -> forM_ ["\"ala\"", "\"Ala\"", "\"b1\"", BC.pack (replicate 32 'a')] $ \needle ->
          assertBool (f <> " still holds " <> BC.unpack needle) (not (needle `BS.isInfixOf` raw))
        let holds f needle = maybe False (BS.isInfixOf needle) (lookup f raws)
        assertBool "ola's game is untouched" (holds "game-g9.json" "\"ola\"" && holds "game-g9.json" "\"b9\"")
        assertBool "ola keeps her pvp seat" (all (\f -> holds f "\"ola\"" && holds f "\"Ola\"") ["pvp-p1.json", "pvp-p2.json"])
        assertBool "the neutral text is saved" (holds "pvp-p1.json" (encodeUtf8 deletedNickname))
        -- after a restart, the same in memory
        h2 <- openHistory (Just dir) (readIORef clock)
        sums <- summaries h2
        [mAccount (eMeta (suEntry x)) | x <- Map.elems sums, mAccount (eMeta (suEntry x)) == Just "ala"] @?= []
        Map.size sums @?= 6
        closeHistory h2
        closeHistory h
    , testCase "without a data directory the full entries in memory are forgotten too" $ do
        clock <- newIORef t0
        h <- openHistory Nothing (readIORef clock)
        record h (markedPvp "p1" t0)
        forgetAccount h "ola" >>= (@?= 1)
        d <- fetchDetail h (KPvp, "p1")
        fmap (field "guest") d @?= Just (String deletedNickname)
        fmap (field "guestAccount") d @?= Just Null
        fmap (field "account") d @?= Just (String "ala")
    , testCase "a write the disk refuses fails forgetAccount; the file keeps its marks, and a repeat once the disk works saves them (#408)" $ do
        dir <- freshDir "forget-fail"
        prepareDataDir dir >>= either assertFailure pure
        clock <- newIORef t0
        h <- openHistory (Just dir) (readIORef clock)
        let g = (gameE "g1" t0 Nothing False (Just "b1") "ab2" First 2 Null Nothing) {eMeta = Meta t0 Nothing False (Just "b1") (Just "ala") Nothing Nothing}
        record h g
        flush h
        refused <- readOnly (dir </> "entries")
        if not refused
          then writable (dir </> "entries") -- run as root: the disk cannot be made to refuse
          else do
            r <- try (forgetAccount h "ala")
            writable (dir </> "entries")
            case r of
              Left (_ :: IOException) -> pure ()
              Right n -> assertFailure ("forgetAccount succeeded with " <> show n <> " entries the disk refused")
            raw <- BS.readFile (dir </> "entries" </> "game-g1.json")
            assertBool "the file still holds the mark" ("\"ala\"" `BS.isInfixOf` raw)
            -- the snapshot the writer could not save is still served, forgotten
            fmap (field "account") <$> fetchDetail h (KGame, "g1") >>= (@?= Just Null)
            forgetAccount h "ala" >>= (@?= 1)
            raw' <- BS.readFile (dir </> "entries" </> "game-g1.json")
            assertBool "the repeat saved the forgotten entry" (not ("\"ala\"" `BS.isInfixOf` raw' || "\"b1\"" `BS.isInfixOf` raw'))
        closeHistory h
    , testCase "a mark taken before the deletion but recorded after it is forgotten, with every later snapshot; a mark after it stays (#408)" $ do
        clock <- newIORef (minutes 5 t0)
        h <- openHistory Nothing (readIORef clock)
        forgetAccount h "ala" >>= (@?= 0)
        -- a bot-first game whose session was read at t0+4, recorded after the deletion at t0+5
        let late = (gameE "g1" (minutes 4 t0) Nothing False (Just "b1") "ab2" Second 2 Null Nothing) {eMeta = Meta (minutes 4 t0) Nothing False (Just "b1") (Just "ala") Nothing Nothing}
        record h late
        writeIORef clock (minutes 6 t0)
        record h late {eMeta = (eMeta late) {mLastMoveAt = Just (minutes 6 t0)}}
        sums <- summaries h
        fmap (\x -> (mAccount (eMeta (suEntry x)), mBrowser (eMeta (suEntry x)))) (Map.lookup (KGame, "g1") sums) @?= Just (Nothing, Nothing)
        -- a pvp game created at t0+4 (host and guest marked then): both seats of ala forgotten
        let p = markedPvp "p1" (minutes 4 t0)
            guestAla = case eBody p of
              BPvp d -> p {eMeta = (eMeta p) {mAccount = Just "ola"}, eBody = BPvp d {pdGuestAccount = Just "ala"}}
              _ -> p
        record h guestAla
        d <- fetchDetail h (KPvp, "p1")
        (field "account" <$> d, field "guestAccount" <$> d, field "guest" <$> d) @?= (Just (String "ola"), Just Null, Just (String deletedNickname))
        -- a rematch accepted after the deletion: its seats were marked at the proposal and the acceptance
        recordMarkedAt h (minutes 4 t0, minutes 6 t0) (markedPvp "p2" (minutes 6 t0))
        d2 <- fetchDetail h (KPvp, "p2")
        (field "account" <$> d2, field "host" <$> d2, field "guestAccount" <$> d2) @?= (Just Null, Just (String deletedNickname), Just (String "ola"))
        -- a new account named ala marks after the deletion: untouched
        record h (gameE "g2" (minutes 6 t0) Nothing False (Just "b2") "ab2" First 2 Null Nothing) {eMeta = Meta (minutes 6 t0) Nothing False (Just "b2") (Just "ala") Nothing Nothing}
        fetchDetail h (KGame, "g2") >>= (@?= Just (String "ala")) . fmap (field "account")
    , testCase "an entry marked with a username before its account was created is not in that account's own history (#408)" $ do
        let old = (gameE "g1" t0 Nothing False (Just "b1") "ab2" First 2 Null Nothing) {eMeta = Meta t0 Nothing False (Just "b1") (Just "ala") Nothing Nothing}
            new = (gameE "g2" (minutes 10 t0) Nothing False (Just "b2") "ab2" First 2 Null Nothing) {eMeta = Meta (minutes 10 t0) Nothing False (Just "b2") (Just "ala") Nothing Nothing}
            -- an invite made before ala's account, joined after it: ala's seat counts from the join
            joined = case eBody (pvpE "p1" t0 (Just (minutes 11 t0)) False Nothing (Just First) Nothing 3 Null) of
              BPvp d -> Entry "p1" (Meta t0 Nothing False Nothing (Just "ola") Nothing Nothing) (BPvp d {pdJoinedAt = Just (minutes 11 t0), pdGuestAccount = Just "ala"})
              _ -> old
            sums = Map.fromList [(entryKey e, summarize False e) | e <- [old, new, joined]]
            created = minutes 5 t0
            ids q = map (str "id") (arrOf "entries" (ownEntryList t0 "ala" q (sinceCreated "ala" created sums)))
        sort (ids defaultListQuery) @?= ["g2", "p1"]
        sort (map (str "id") (arrOf "entries" (ownEntryList t0 "ala" defaultListQuery (sinceCreated "ala" t0 sums)))) @?= ["g1", "g2", "p1"]
        fmap sort (Map.lookup "ala" (ownEntryTimes sums)) @?= Just [t0, minutes 10 t0, minutes 11 t0]
        ownEntryDetail t0 "ala" (sinceCreated "ala" created sums) Map.empty (KGame, "g1") @?= Nothing
        -- another account's marks are untouched
        Map.lookup "ola" (ownEntryCounts (sinceCreated "ala" created sums)) @?= Just 1
    ]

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
