{-# LANGUAGE OverloadedStrings #-}

-- | Person against person, the server side (spec
-- @.ai/specs/2026-12-24-person-vs-person.md@, E52-S01-S04, Acceptance):
-- create and invite, join, seat-checked passes and resignations, the time
-- limits on a fake clock (Q23: 1 h invite, 10 min per turn, loss by
-- timeout), the sweep, and the @pvp@ history entry. Every test drives the
-- real WAI application with its own clock.
module PvpSpec (tests) where

import Control.Concurrent (forkIO)
import Control.Concurrent.MVar (newEmptyMVar, putMVar, takeMVar)
import Control.Monad (forM, forM_, replicateM)
import Data.Aeson (Value (..), decode, eitherDecode, encode, object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.Foldable (toList)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.List (nub, sort, sortOn)
import Data.Maybe (fromMaybe)
import Data.Scientific (toBoundedInteger)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time
import Network.HTTP.Types (HeaderName, Method, methodGet, methodPost)
import Network.Wai (Application, requestHeaders, requestMethod)
import Network.Wai.Test (SRequest (..), SResponse (..), defaultRequest, runSession, setPath, srequest)
import PaperSoccer.Api (pureThinker)
import PaperSoccer.History (History, flush, openHistory, prepareDataDir)
import PaperSoccer.Pvp (codeAlphabet, codeFromBytes, codeLength, normaliseCode, validLinkBase, validNickname)
import PaperSoccer.QrCode qualified as Qr
import PaperSoccer.Server (Store, StoreConfig (..), app, maxGames, newStoreFrom, sweepPvp)
import System.Directory (createDirectoryIfMissing, doesDirectoryExist, getTemporaryDirectory, removeDirectoryRecursive)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "person vs person (E52)"
    [ createTests
    , joinTests
    , codeTests
    , playTests
    , clockTests
    , historyTests
    , compatTests
    , inviteQrTests
    , rematchTests
    , heldTests
    ]

-- Fixed times and marks -----------------------------------------------------------------

t0 :: UTCTime
t0 = UTCTime (fromGregorian 2026 12 24) (fromIntegral (10 * 3600 + 15 * 60 :: Int) + 0.123)

secondsAfter :: Double -> UTCTime -> UTCTime
secondsAfter s = addUTCTime (realToFrac s)

adminToken :: ByteString
adminToken = "0123456789abcdef-admin"

browserA, browserB :: ByteString
browserA = "0123456789abcdef0123456789abcdef"
browserB = "fedcba9876543210fedcba9876543210"

-- Create and invite (E52-S01) ------------------------------------------------------------

createTests :: TestTree
createTests =
  testGroup
    "create and invite (S01)"
    [ testCase "create: 201, a 32-hex id and seat token, waiting, the host's view; a GET shows no token (C1, P2, P3, T4)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (c, g) <- create a "Ala" [] (Just "8x8")
        c @?= 201
        assertBool "id is 32 lowercase hex" (isHex32 (str "id" g))
        assertBool "token is 32 lowercase hex" (isHex32 (str "seatToken" g))
        assertBool "id and token differ" (str "id" g /= str "seatToken" g)
        str "state" g @?= "waiting"
        field "host" g @?= object ["nickname" .= ("Ala" :: Text), "seat" .= Null]
        field "guest" g @?= Null
        str "you" g @?= "host"
        field "turn" g @?= Null
        field "inMove" g @?= Bool False
        field "size" g @?= object ["id" .= ("8x8" :: Text), "length" .= (8 :: Int), "width" .= (8 :: Int)]
        point (field "ball" g) @?= (4, 4)
        arr "legal" g @?= []
        arr "passes" g @?= []
        field "result" g @?= Null
        field "now" g @?= String "2026-12-24T10:15:00.123Z"
        field "inviteExpiresAt" g @?= String "2026-12-24T11:15:00.123Z"
        field "turnDeadline" g @?= Null
        (cg, v) <- get a g Nothing
        cg @?= 200
        assertBool "no seatToken on GET" (not (KeyMap.member "seatToken" (asObject v)))
        field "you" v @?= Null
        (_, vh) <- get a g (Just (tokenOf g))
        str "you" vh @?= "host"
        assertBool "no seatToken on GET with the token" (not (KeyMap.member "seatToken" (asObject vh)))
        -- the size is optional: the Config default
        (_, d) <- create a "Ola" [] Nothing
        str "id" (field "size" d) @?= "10x8"
    , testCase "two games get different ids and tokens (P2, P3)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        gs <- replicateM 20 (snd <$> create a "Ala" [] Nothing)
        length (nub (map (str "id") gs)) @?= 20
        length (nub (map (str "seatToken") gs)) @?= 20
    , testCase "a bad nickname or size is 400 and creates nothing (C3, P6, negative)" $ do
        (a, _, _, _) <- server True Nothing (Just adminToken)
        forM_ badNicknames $ \body -> do
          (c, e) <- request a methodPost "/api/v1/pvp" [] (Just body)
          (c, str "code" (field "error" e), str "reason" (field "error" e)) @?= (400, "bad-request", "nickname")
        (c0, e0) <- request a methodPost "/api/v1/pvp" [] Nothing
        (c0, str "reason" (field "error" e0)) @?= (400, "nickname")
        (c1, e1) <- request a methodPost "/api/v1/pvp" [] (Just (object ["size" .= ("9x9" :: Text), "nickname" .= ("Ala" :: Text)]))
        (c1, str "code" (field "error" e1)) @?= (400, "bad-request")
        (c2, _) <- requestRaw a methodPost "/api/v1/pvp" [] "not json"
        c2 @?= 400
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        num "total" l @?= 0
    , testCase "nicknames: trimmed, 1-20 code points of any script, space - _ . ' (P6)" $ do
        validNickname "  Ala  " @?= Just "Ala"
        validNickname "Łukasz O'Neil-2_x." @?= Just "Łukasz O'Neil-2_x."
        validNickname "Zoë" @?= Just "Zoë"
        validNickname "東京" @?= Just "東京"
        validNickname (T.replicate 20 "ż") @?= Just (T.replicate 20 "ż")
        validNickname (T.replicate 21 "a") @?= Nothing
        validNickname "" @?= Nothing
        validNickname "   " @?= Nothing
        validNickname "a  b" @?= Nothing
        validNickname "<b>" @?= Nothing
        validNickname "a\tb" @?= Nothing
        (a, _, _, _) <- server False Nothing Nothing
        (c, g) <- create a "  Ola K.  " [] Nothing
        c @?= 201
        str "nickname" (field "host" g) @?= "Ola K."
    , testCase "unknown or malformed ids are 404 on every path" $ do
        (a, _, _, _) <- server False Nothing Nothing
        forM_ ["00000000000000000000000000000000", "nope", "ZZ"] $ \i -> do
          (c1, e1) <- request a methodGet ("/api/v1/pvp/" <> i) [] Nothing
          (c1, str "code" (field "error" e1)) @?= (404, "not-found")
          (c2, _) <- request a methodPost ("/api/v1/pvp/" <> i <> "/join") [] (Just (object ["nickname" .= ("Ola" :: Text)]))
          c2 @?= 404
          (c3, _) <- request a methodPost ("/api/v1/pvp/" <> i <> "/passes") [("X-Seat-Token", "x")] (Just (toBody (4, 4)))
          c3 @?= 404
          (c4, _) <- request a methodPost ("/api/v1/pvp/" <> i <> "/resign") [] Nothing
          c4 @?= 404
    , testCase "the PvP endpoints exist with creator mode on and off" $ do
        forM_ [False, True] $ \creator -> do
          (a, _, _, _) <- server creator Nothing Nothing
          (c, _) <- create a "Ala" [] Nothing
          c @?= 201
    , testCase "at most 1000 live PvP games: the oldest is dropped (P10)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (_, oldest) <- create a "Ala" [] Nothing
        (_, second') <- create a "Ala" [] Nothing
        forM_ [1 .. maxGames - 1] $ \_ -> create a "Ala" [] Nothing
        (c, _) <- get a oldest Nothing
        c @?= 404
        (c2, _) <- get a second' Nothing
        c2 @?= 200
    ]

badNicknames :: [Value]
badNicknames =
  [ object []
  , object ["nickname" .= ("" :: Text)]
  , object ["nickname" .= ("    " :: Text)]
  , object ["nickname" .= T.replicate 21 "a"]
  , object ["nickname" .= ("a  b" :: Text)]
  , object ["nickname" .= ("<script>" :: Text)]
  , object ["nickname" .= ("Ala\n" <> "Ola" :: Text)]
  , object ["nickname" .= (5 :: Int)]
  , object ["nickname" .= Null]
  ]

-- Join (E52-S02) ---------------------------------------------------------------------------

joinTests :: TestTree
joinTests =
  testGroup
    "join (S02)"
    [ testCase "join: on, both nicknames, opposite seats, the guest's own token; the host's poll sees it (J1, T4)" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        writeIORef clock (secondsAfter 30 t0)
        (c, g) <- join a h "Ola" []
        c @?= 200
        str "state" g @?= "on"
        str "you" g @?= "guest"
        assertBool "guest token is 32 hex" (isHex32 (str "seatToken" g))
        assertBool "guest token differs from the host's" (str "seatToken" g /= str "seatToken" h)
        str "nickname" (field "host" g) @?= "Ala"
        str "nickname" (field "guest" g) @?= "Ola"
        sort [str "seat" (field "host" g), str "seat" (field "guest" g)] @?= ["first", "second"]
        str "turn" g @?= "first"
        field "inviteExpiresAt" g @?= Null
        field "turnDeadline" g @?= String "2026-12-24T10:25:30.123Z"
        (_, hv) <- get a h (Just (tokenOf h))
        str "state" hv @?= "on"
        str "you" hv @?= "host"
        field "host" hv @?= field "host" g
        field "guest" hv @?= field "guest" g
        str "turn" hv @?= "first"
        assertBool "no seatToken on the host's poll" (not (KeyMap.member "seatToken" (asObject hv)))
    , testCase "the first seat is drawn at random (P4)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        seats <- forM [1 .. 40 :: Int] $ \_ -> do
          (_, h) <- create a "Ala" [] Nothing
          (_, g) <- join a h "Ola" []
          pure (str "seat" (field "host" g))
        sort (nub seats) @?= ["first", "second"]
    , testCase "a second join is 409 game-taken and changes nothing; a bad nickname is 400 (J2, J9, negative)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        (c0, e0) <- request a methodPost (pvpUrl h <> "/join") [] (Just (object ["nickname" .= ("a  b" :: Text)]))
        (c0, str "reason" (field "error" e0)) @?= (400, "nickname")
        (_, still) <- get a h Nothing
        str "state" still @?= "waiting"
        (_, g) <- join a h "Ola" []
        (_, before) <- get a h Nothing
        (c, e) <- join a h "Ela" []
        (c, str "code" (field "error" e)) @?= (409, "game-taken")
        (_, after') <- get a h Nothing
        after' @?= before
        str "nickname" (field "guest" after') @?= "Ola"
        -- a game over for another reason is taken too
        _ <- resign a g (Just (tokenOf g))
        (c2, e2) <- join a h "Ela" []
        (c2, str "code" (field "error" e2)) @?= (409, "game-taken")
    ]

-- Join codes -------------------------------------------------------------------------------

codeTests :: TestTree
codeTests =
  testGroup
    "join codes"
    [ testCase "the alphabet: 31 capitals and digits without I, L, O, 0, 1; codes are 6 long" $ do
        length codeAlphabet @?= 31
        length (nub codeAlphabet) @?= 31
        forM_ ("ILO01" :: String) $ \c -> assertBool ("no " <> [c]) (c `notElem` codeAlphabet)
        codeLength @?= 6
    , testCase "codeFromBytes: rejection sampling skips bytes 248-255, the rest pick b mod 31" $ do
        codeFromBytes (BS.pack [0, 1, 2, 3, 4, 5]) @?= Just "ABCDEF"
        codeFromBytes (BS.pack [248, 255, 30, 31, 61, 62, 247, 250, 93]) @?= Just "9A9A9A"
        codeFromBytes (BS.pack [0, 1, 2, 3, 4]) @?= Nothing
        codeFromBytes (BS.pack (replicate 20 250)) @?= Nothing
        -- every byte below 248 is accepted, each character exactly 8 times
        let all' = map (\b -> codeFromBytes (BS.pack (replicate 6 b))) [0 .. 247]
        length (filter (== Just "AAAAAA") all') @?= 8
        sort (nub [T.head c | Just c <- all']) @?= sort codeAlphabet
    , testCase "normaliseCode: whitespace and dashes dropped, upper-cased, 6 alphabet characters" $ do
        normaliseCode "K7M2QX" @?= Just "K7M2QX"
        normaliseCode "  k7m 2qx " @?= Just "K7M2QX"
        normaliseCode "K7M-2QX" @?= Just "K7M2QX"
        normaliseCode "k 7 m - 2 q x" @?= Just "K7M2QX"
        normaliseCode "K7M2Q" @?= Nothing
        normaliseCode "K7M2QXA" @?= Nothing
        normaliseCode "K7M2Q0" @?= Nothing
        normaliseCode "K7M2QI" @?= Nothing
        normaliseCode "K7M2Q_" @?= Nothing
        normaliseCode "" @?= Nothing
    , testCase "create: a 6-character code while waiting, null once on; codes differ between games" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        let jc = str "code" h
        T.length jc @?= 6
        assertBool "alphabet" (T.all (`elem` codeAlphabet) jc)
        (_, v) <- get a h Nothing
        field "code" v @?= String jc
        (_, g) <- join a h "Ola" []
        field "code" g @?= Null
        (_, v2) <- get a h Nothing
        field "code" v2 @?= Null
        gs <- replicateM 30 (snd <$> create a "Ala" [] Nothing)
        length (nub (jc : map (str "code") gs)) @?= 31
    , testCase "GET /pvp/code/{code}: the viewer's PvpGame, however the code is typed" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] (Just "8x8")
        let jc = str "code" h
        (_, view') <- get a h Nothing
        forM_ [jc, T.toLower jc, T.take 3 jc <> "%20" <> T.drop 3 jc, T.take 3 jc <> "-" <> T.drop 3 jc] $ \typed -> do
          (c, v) <- request a methodGet ("/api/v1/pvp/code/" <> typed) [] Nothing
          (typed, c) @?= (typed, 200)
          v @?= view'
        (c, v) <- request a methodGet ("/api/v1/pvp/code/" <> jc) (seatHeader (Just (tokenOf h))) Nothing
        (c, field "you" v, field "seatToken" v) @?= (200, Null, Null)
        -- the code still leads to the usual join
        (cj, g) <- join a v "Ola" []
        (cj, str "state" g) @?= (200, "on")
    , testCase "GET /pvp/code/{code}: unknown or malformed 404, joined or over 409 game-taken, expired 409 invite-expired" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        let unknown = if str "code" h == "AAAAAA" then "BBBBBB" else "AAAAAA"
        forM_ [unknown, "nope", "K7M2Q0", "AAAAAAA"] $ \i -> do
          (c, e) <- request a methodGet ("/api/v1/pvp/code/" <> i) [] Nothing
          (i, c, code e) @?= (i, 404, "not-found")
        let byCode jc = request a methodGet ("/api/v1/pvp/code/" <> jc) [] Nothing
        _ <- join a h "Ola" []
        (c1, e1) <- byCode (str "code" h)
        (c1, code e1) @?= (409, "game-taken")
        (_, r) <- create a "Ala" [] Nothing
        (mover, _, h2) <- started a
        _ <- resign a h2 (Just mover)
        (c2, e2) <- byCode (str "code" h2)
        (c2, code e2) @?= (409, "game-taken")
        writeIORef clock (secondsAfter 3600 t0)
        (c3, e3) <- byCode (str "code" r)
        (c3, code e3) @?= (409, "invite-expired")
    , testCase "a dropped game's code no longer resolves (P10)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (_, oldest) <- create a "Ala" [] Nothing
        forM_ [1 .. maxGames] $ \_ -> create a "Ala" [] Nothing
        (c, e) <- request a methodGet ("/api/v1/pvp/code/" <> str "code" oldest) [] Nothing
        (c, code e) @?= (404, "not-found")
    ]

-- Play (E52-S02) ---------------------------------------------------------------------------

playTests :: TestTree
playTests =
  testGroup
    "passes and resignations (J3-J6)"
    [ testCase "before the join: the host's pass is 409 not-started, no token or a wrong one 403; nothing changes" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        (_, before) <- get a h Nothing
        (c1, e1) <- passAs a h (Just (tokenOf h)) (4, 4)
        (c1, code e1) @?= (409, "not-started")
        (c2, e2) <- passAs a h Nothing (4, 4)
        (c2, code e2) @?= (403, "not-your-seat")
        (c3, e3) <- passAs a h (Just "0123456789abcdef0123456789abcdef") (4, 4)
        (c3, code e3) @?= (403, "not-your-seat")
        (c4, e4) <- resign a h (Just (tokenOf h))
        (c4, code e4) @?= (409, "not-started")
        (c5, e5) <- resign a h Nothing
        (c5, code e5) @?= (403, "not-your-seat")
        (_, after') <- get a h Nothing
        after' @?= before
    , testCase "on: no token or a wrong one is 403, the other seat's token 409 not-your-turn, an illegal pass 409 illegal-pass; each leaves the game unchanged (J3)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (mover, waiter, h) <- started a
        (_, before) <- get a h Nothing
        let tryPass tok to = passAs a h tok to
        (c1, e1) <- tryPass Nothing (4, 4)
        (c1, code e1) @?= (403, "not-your-seat")
        (c2, e2) <- tryPass (Just (T.toUpper mover)) (4, 4)
        (c2, code e2) @?= (403, "not-your-seat")
        (c3, e3) <- tryPass (Just (mover <> "0")) (4, 4)
        (c3, code e3) @?= (403, "not-your-seat")
        (c4, e4) <- tryPass (Just waiter) (4, 4)
        (c4, code e4) @?= (409, "not-your-turn")
        (c5, e5) <- tryPass (Just mover) (7, 7)
        (c5, code e5, str "reason" (field "error" e5)) @?= (409, "illegal-pass", "not-neighbour")
        (c6, _) <- requestRaw a methodPost (pvpUrl h <> "/passes") [("X-Seat-Token", encodeUtf8 mover)] "not json"
        c6 @?= 400
        (c7, _) <- request a methodPost (pvpUrl h <> "/passes") [("X-Seat-Token", encodeUtf8 mover)] (Just (object ["to" .= ("x" :: Text)]))
        c7 @?= 400
        (_, after') <- get a h Nothing
        after' @?= before
    , testCase "legal is filled only for the seat to move (J6)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (mover, waiter, h) <- started a
        (_, vm) <- get a h (Just mover)
        length (arr "legal" vm) @?= 8
        (_, vw) <- get a h (Just waiter)
        arr "legal" vw @?= []
        (_, vv) <- get a h Nothing
        arr "legal" vv @?= []
        field "you" vv @?= Null
        (_, vx) <- get a h (Just "0123456789abcdef0123456789abcdef")
        arr "legal" vx @?= []
        field "you" vx @?= Null
        -- after the mover's pass ends the move, the other seat gets them
        (c, p) <- passAs a h (Just mover) (4, 4)
        c @?= 200
        arr "legal" p @?= []
        str "turn" p @?= "second"
        (_, vw') <- get a h (Just waiter)
        assertBool "legal for the new mover" (not (null (arr "legal" vw')))
    , testCase "a pass is drawn for both sides; a bounce keeps the turn and shows inMove (R03, J5)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        (_, p1) <- passAs a h (Just first') (4, 4)
        (_, p2) <- passAs a h (Just second') (3, 4)
        str "turn" p2 @?= "first"
        (c, p3) <- passAs a h (Just first') (4, 5)
        c @?= 200
        str "turn" p3 @?= "first"
        field "inMove" p3 @?= Bool True
        assertBool "legal after the bounce" (not (null (arr "legal" p3)))
        arr "passes" p3
          @?= [ passV (4, 5) (4, 4) "first" 0 False
              , passV (4, 4) (3, 4) "second" 1 False
              , passV (3, 4) (4, 5) "first" 2 True
              ]
        arr "passes" p1 @?= take 1 (arr "passes" p3)
        -- the viewer sees the same passes
        (_, v) <- get a h Nothing
        arr "passes" v @?= arr "passes" p3
    , testCase "a full game to a goal: a result with seats, then no turn, no legal points, and 409 game-over (R04, R06, J5)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        final <- playToEnd a h first' second'
        str "state" final @?= "over"
        let r = field "result" final
        assertBool ("a goal: " <> show r) (str "kind" r `elem` ["goal", "own-goal"])
        str "winner" r @?= "first"
        str "rule" r @?= "R04"
        field "turn" final @?= Null
        field "turnDeadline" final @?= Null
        arr "legal" final @?= []
        (c, e) <- passAs a h (Just first') (4, 4)
        (c, code e) @?= (409, "game-over")
        (c2, e2) <- resign a h (Just second')
        (c2, code e2) @?= (409, "game-over")
    , testCase "either seat may resign at any time while on: the result names it and the other seat wins (J4)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        forM_ [True, False] $ \hostResigns -> do
          (_, h) <- create a "Ala" [] Nothing
          (_, g) <- join a h "Ola" []
          let (tok, seatOf') = if hostResigns then (tokenOf h, str "seat" (field "host" g)) else (tokenOf g, str "seat" (field "guest" g))
              otherSeat = if seatOf' == "first" then "second" else "first" :: Text
          (c, r) <- resign a h (Just tok)
          c @?= 200
          str "state" r @?= "over"
          str "you" r @?= (if hostResigns then "host" else "guest")
          field "result" r @?= object ["kind" .= ("resign" :: Text), "by" .= seatOf', "winner" .= otherSeat, "rule" .= Null]
        -- also in the middle of a move, by the side not to move
        (first', second', h) <- started a
        _ <- passAs a h (Just first') (4, 4)
        _ <- passAs a h (Just second') (3, 4)
        _ <- passAs a h (Just first') (4, 5)
        (c, r) <- resign a h (Just second')
        c @?= 200
        str "kind" (field "result" r) @?= "resign"
        str "by" (field "result" r) @?= "second"
    ]

-- The time limits on a fake clock (E52-S03) --------------------------------------------------

clockTests :: TestTree
clockTests =
  testGroup
    "time limits (S03, Q23 approved: 1 h, 10 min, loss by timeout)"
    [ testCase "an invite expires at 1 h and not before; the join is then 409 invite-expired (P20, T1)" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        writeIORef clock (secondsAfter (3600 - 0.001) t0)
        (_, v1) <- get a h Nothing
        str "state" v1 @?= "waiting"
        field "inviteExpiresAt" v1 @?= String "2026-12-24T11:15:00.123Z"
        writeIORef clock (secondsAfter 3600 t0)
        (_, v2) <- get a h Nothing
        str "state" v2 @?= "expired"
        field "result" v2 @?= object ["kind" .= ("invite-expired" :: Text), "by" .= Null, "winner" .= Null, "rule" .= Null]
        field "inviteExpiresAt" v2 @?= Null
        field "turn" v2 @?= Null
        (c, e) <- join a h "Ola" []
        (c, code e) @?= (409, "invite-expired")
        (c2, e2) <- passAs a h (Just (tokenOf h)) (4, 4)
        (c2, code e2) @?= (409, "game-over")
        -- a join that would have come just in time succeeds
        writeIORef clock t0
        (_, h2) <- create a "Ala" [] Nothing
        writeIORef clock (secondsAfter (3600 - 0.001) t0)
        (cj, _) <- join a h2 "Ola" []
        cj @?= 200
    , testCase "a turn times out at 10 min and not at 9:59; the idle seat loses by timeout (P21, P22, T2)" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (_, h) <- create a "Ala" [] Nothing
        (_, g) <- join a h "Ola" []
        let firstIsHost = str "seat" (field "host" g) == "first"
        writeIORef clock (secondsAfter 599 t0)
        (_, v1) <- get a h Nothing
        str "state" v1 @?= "on"
        writeIORef clock (secondsAfter 599.999 t0)
        (_, v1') <- get a h Nothing
        str "state" v1' @?= "on"
        writeIORef clock (secondsAfter 600 t0)
        (_, v2) <- get a h Nothing
        str "state" v2 @?= "over"
        field "result" v2 @?= object ["kind" .= ("timeout" :: Text), "by" .= ("first" :: Text), "winner" .= ("second" :: Text), "rule" .= Null]
        field "turnDeadline" v2 @?= Null
        -- the late pass is refused
        (c, e) <- passAs a h (Just (if firstIsHost then tokenOf h else tokenOf g)) (4, 4)
        (c, code e) @?= (409, "game-over")
    , testCase "every pass restarts the clock, a bounce too (P21, T3)" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        let at m = writeIORef clock (secondsAfter (m * 60) t0)
        at 5
        (_, p1) <- passAs a h (Just first') (4, 4)
        field "turnDeadline" p1 @?= String "2026-12-24T10:30:00.123Z"
        at 14
        _ <- passAs a h (Just second') (3, 4)
        at 23
        (_, p3) <- passAs a h (Just first') (4, 5)
        field "inMove" p3 @?= Bool True
        field "turnDeadline" p3 @?= String "2026-12-24T10:48:00.123Z"
        -- 18:59 after the turn came to the first seat, 9:59 after its bounce
        at (32 + 59 / 60)
        (_, v1) <- get a h Nothing
        str "state" v1 @?= "on"
        at 33
        (_, v2) <- get a h Nothing
        str "kind" (field "result" v2) @?= "timeout"
        str "by" (field "result" v2) @?= "first"
    , testCase "the sweep ends overdue games nobody asks about: before an admin request and in sweepPvp (P23)" $ do
        (a, store, clock, _) <- server False Nothing (Just adminToken)
        (_, w) <- create a "Ala" [] Nothing
        (_, h) <- create a "Ela" [] Nothing
        (_, _) <- join a h "Ola" []
        writeIORef clock (secondsAfter 600 t0)
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        map (\e -> (str "id" e, str "state" e)) (sortOn (str "id") (arr "entries" l))
          @?= sortOn fst [(str "id" w, "on"), (str "id" h, "over")]
        writeIORef clock (secondsAfter 3600 t0)
        sweepPvp store
        (_, l2) <- admin a "/api/v1/admin/entries?kind=pvp&state=over"
        num "total" l2 @?= 2
        let expiredOne = firstOf [e | e <- arr "entries" l2, str "id" e == str "id" w]
        str "kind" (field "result" expiredOne) @?= "invite-expired"
    ]

-- The history (E52-S04) ----------------------------------------------------------------------

historyTests :: TestTree
historyTests =
  testGroup
    "the pvp history entry (S04, H-PvP1, H-PvP2)"
    [ testCase "saved as kind pvp with both nicknames, both browser ids, no seat token or other request data (H-PvP1, N15)" $ do
        dir <- freshDir "saved"
        (a, _, clock, h) <- server False (Just dir) (Just adminToken)
        (_, host) <- create a "Ala" [("X-Browser-Id", browserA)] (Just "8x8")
        writeIORef clock (secondsAfter 10 t0)
        (_, guest) <- join a host "Ola" [("X-Browser-Id", browserB), ("X-Seat-Token", encodeUtf8 (tokenOf host))]
        let firstTok = if str "seat" (field "host" guest) == "first" then tokenOf host else tokenOf guest
        writeIORef clock (secondsAfter 20 t0)
        (cp, played) <- passAs a host (Just firstTok) (4, 3)
        cp @?= 200
        flush h
        let path = dir </> "entries" </> ("pvp-" <> T.unpack (str "id" host) <> ".json")
        raw <- BL.readFile path
        assertBool "no host token in the file" (not (encodeUtf8 (tokenOf host) `BS.isInfixOf` BL.toStrict raw))
        assertBool "no guest token in the file" (not (encodeUtf8 (tokenOf guest) `BS.isInfixOf` BL.toStrict raw))
        saved <- either assertFailure pure (eitherDecode raw)
        sort (map Key.toText (KeyMap.keys (asObject saved)))
          @?= sort ["format", "kind", "id", "startedAt", "lastMoveAt", "admin", "browser", "size", "host", "guest", "hostSeat", "guestBrowser", "joinedAt", "passes", "result"]
        field "format" saved @?= Number 1
        field "kind" saved @?= String "pvp"
        field "size" saved @?= String "8x8"
        field "host" saved @?= String "Ala"
        field "guest" saved @?= String "Ola"
        field "hostSeat" saved @?= field "seat" (field "host" guest)
        field "browser" saved @?= String "0123456789abcdef0123456789abcdef"
        field "guestBrowser" saved @?= String "fedcba9876543210fedcba9876543210"
        field "admin" saved @?= Bool False
        field "startedAt" saved @?= String "2026-12-24T10:15:00.123Z"
        field "joinedAt" saved @?= String "2026-12-24T10:15:10.123Z"
        field "lastMoveAt" saved @?= String "2026-12-24T10:15:20.123Z"
        field "passes" saved @?= field "passes" played
        field "result" saved @?= Null
        -- the review: nicknames by seat, the passes, the full size
        (_, d) <- admin a ("/api/v1/admin/entries/pvp/" <> str "id" host)
        field "host" d @?= String "Ala"
        field "guest" d @?= String "Ola"
        field "hostSeat" d @?= field "hostSeat" saved
        field "passes" d @?= field "passes" played
        field "size" d @?= object ["id" .= ("8x8" :: Text), "length" .= (8 :: Int), "width" .= (8 :: Int)]
        field "level" d @?= Null
        field "bots" d @?= Null
        field "state" d @?= String "on"
        assertBool "no browser ids in the review" (all (\k -> not (KeyMap.member k (asObject d))) ["browser", "guestBrowser"])
        -- the end is recorded too
        _ <- resign a host (Just (tokenOf guest))
        flush h
        final <- BL.readFile path >>= either assertFailure pure . eitherDecode
        str "kind" (field "result" final) @?= "resign"
        -- after a restart the game is history only: 404 to players, abandoned when unfinished
        (_, host2) <- create a "Ela" [] Nothing
        flush h
        (b, _, _, _) <- server False (Just dir) (Just adminToken)
        (c404, _) <- get b host Nothing
        c404 @?= 404
        (_, l) <- admin b "/api/v1/admin/entries?kind=pvp"
        map (\e -> (str "id" e, str "state" e)) (sortOn (str "id") (arr "entries" l))
          @?= sortOn fst [(str "id" host, "over"), (str "id" host2, "abandoned")]
    , testCase "the admin mark comes from the create or the join; hideAdmin=1 leaves those out (H-PvP2)" $ do
        (a, _, _, _) <- server False Nothing (Just adminToken)
        let adm = [("X-Admin-Token", adminToken)]
        (_, g1) <- create a "Ala" adm Nothing
        _ <- join a g1 "Ola" []
        (_, g2) <- create a "Ala" [] Nothing
        _ <- join a g2 "Ola" adm
        (_, g3) <- create a "Ala" [("X-Admin-Token", "0123456789abcdef-wrong!")] Nothing
        _ <- join a g3 "Ola" [("X-Admin-Token", "0123456789abcdef-wrong!")]
        (_, g4) <- create a "Ala" adm Nothing
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        let marks = [(str "id" e, field "admin" e) | e <- arr "entries" l]
        sort marks @?= sort [(str "id" g1, Bool True), (str "id" g2, Bool True), (str "id" g3, Bool False), (str "id" g4, Bool True)]
        (_, hidden) <- admin a "/api/v1/admin/entries?kind=pvp&hideAdmin=1"
        map (str "id") (arr "entries" hidden) @?= [str "id" g3]
        -- the list item: players, starter, winner by nickname
        let item = firstOf [e | e <- arr "entries" l, str "id" e == str "id" g4]
        field "players" item @?= toJSONList [String "Ala", Null]
        field "starter" item @?= Null
        field "games" item @?= Number 1
    , testCase "the history counts PvP games in their own Stats fields, the games against a bot unchanged (H-PvP5)" $ do
        (a, _, _, _) <- server False Nothing (Just adminToken)
        (_, before) <- admin a "/api/v1/admin/stats"
        (_, g) <- request a methodPost "/api/v1/games" [] Nothing
        _ <- request a methodPost ("/api/v1/games/" <> str "id" g <> "/resign") [] Nothing
        (_, botOnly) <- admin a "/api/v1/admin/stats"
        (_, h) <- create a "Ala" [("X-Browser-Id", browserA)] Nothing
        _ <- join a h "Ola" [("X-Browser-Id", browserB)]
        _ <- resign a h (Just (tokenOf h))
        _ <- create a "Ela" [] Nothing
        (_, st) <- admin a "/api/v1/admin/stats"
        num "pvp" (field "totals" before) @?= 0
        num "pvp" (field "totals" st) @?= 2
        num "pvp" (field "byKind" st) @?= 2
        field "pvpEndings" st @?= object ["won" .= (0 :: Int), "resign" .= (1 :: Int), "timeout" .= (0 :: Int), "inviteExpired" .= (0 :: Int), "unfinished" .= (1 :: Int), "abandoned" .= (0 :: Int)]
        field "averageMoves" st @?= object ["game" .= field "game" (field "averageMoves" botOnly), "match" .= Null, "pvp" .= (0 :: Double)]
        forM_ ["games", "series", "matches", "matchSeries"] $ \k -> field k (field "totals" st) @?= field k (field "totals" botOnly)
        forM_ ["endings", "stuck", "byLevel"] $ \k -> field k st @?= field k botOnly
        field "browsers" st @?= Number 2
        sum (map (num "games") (arr "perHour" st)) @?= 3
    ]

-- The existing endpoints (C5) ------------------------------------------------------------------

compatTests :: TestTree
compatTests =
  testGroup
    "the existing start endpoints are unchanged (C5)"
    [ testCase "POST /games, /series, /matches and /match-series answer the same fields as before" $ do
        (a, _, _, _) <- server True Nothing Nothing
        (c1, g) <- request a methodPost "/api/v1/games" [("X-Seat-Token", "x")] (Just (object ["size" .= ("8x8" :: Text)]))
        c1 @?= 201
        -- E61-S02 added Game.training (additive, always present)
        -- #440 added pending, awaitingConfirm and pendingResult (additive, always present)
        keys g @?= sort ["id", "size", "level", "human", "turn", "inMove", "ball", "legal", "passes", "botMove", "result", "training", "pending", "awaitingConfirm", "pendingResult"]
        (c2, s) <- request a methodPost "/api/v1/series" [] (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text)]))
        c2 @?= 201
        keys s @?= sort ["id", "bestOf", "size", "level", "score", "games", "winner", "game"]
        keys (field "game" s) @?= sort ["id", "size", "level", "human", "turn", "inMove", "ball", "legal", "passes", "botMove", "result", "series", "training", "pending", "awaitingConfirm", "pendingResult"]
        (c3, m) <- request a methodPost "/api/v1/matches" [] (Just (object ["size" .= ("8x8" :: Text), "first" .= ("ab2" :: Text), "second" .= ("ab2" :: Text)]))
        c3 @?= 201
        keys m @?= sort ["id", "size", "first", "second", "seed", "ball", "passes", "lastMove", "turn", "result"]
        (c4, ms) <- request a methodPost "/api/v1/match-series" [] (Just (object ["bestOf" .= (3 :: Int), "size" .= ("8x8" :: Text), "bots" .= ["ab2" :: Text, "ab2"], "seed" .= (5 :: Int)]))
        c4 @?= 201
        keys ms @?= sort ["id", "bestOf", "size", "bots", "seed", "score", "games", "winner", "match"]
    ]

-- The invite QR code (E58-S03-T01) ------------------------------------------------------------

inviteQrTests :: TestTree
inviteQrTests =
  testGroup
    "invite QR code: linkBase on NewPvp, qr on the host's waiting game (E58)"
    [ testCase "the host's 201 and the host's GET carry qr: the QR code of linkBase#k/code, rows of 0/1, no quiet zone" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (c, h) <- createWith a [("nickname", String "Ala"), ("linkBase", String base)]
        c @?= 201
        let expected = fmap (map String . Qr.toRows) (Qr.encode (encodeUtf8 (base <> "#k/" <> str "code" h)))
        assertBool "the expected text encodes" (expected /= Nothing)
        Just (field "qr" h) @?= fmap toJSONList expected
        let rows = [r | String r <- arr "qr" h]
        assertBool "only 0 and 1" (all (T.all (`elem` ("01" :: String))) rows)
        -- a square matrix of a version 1-10 symbol (21..57 modules), with the
        -- finder pattern's dark corner at the top left (no quiet zone)
        assertBool "square" (all ((== length rows) . T.length) rows && length rows >= 21 && length rows <= 57)
        T.take 7 (firstText rows) @?= "1111111"
        -- the host's GET returns it again (a reload keeps the QR code)
        (_, vh) <- get a h (Just (tokenOf h))
        field "qr" vh @?= field "qr" h
        -- a different code, a different QR code
        (_, h2) <- createWith a [("nickname", String "Ala"), ("linkBase", String base)]
        assertBool "differs per code" (field "qr" h2 /= field "qr" h)
    , testCase "no qr without linkBase, for a viewer, by code, for the guest, after the join, after the expiry" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (_, plain) <- create a "Ala" [] Nothing
        noQr "create without linkBase" plain
        (_, plainGet) <- get a plain (Just (tokenOf plain))
        noQr "host GET without linkBase" plainGet
        (_, h) <- createWith a [("nickname", String "Ala"), ("linkBase", String base)]
        assertBool "host has qr" (KeyMap.member "qr" (asObject h))
        (_, viewer) <- get a h Nothing
        noQr "viewer" viewer
        (_, wrong) <- get a h (Just "0123456789abcdef0123456789abcdef")
        noQr "a token that is no seat's" wrong
        (_, byCode) <- request a methodGet ("/api/v1/pvp/code/" <> str "code" h) (seatHeader (Just (tokenOf h))) Nothing
        noQr "GET /pvp/code with the host's token" byCode
        (cj, g) <- join a h "Ola" []
        cj @?= 200
        noQr "the guest's join answer" g
        (_, gg) <- get a h (Just (tokenOf g))
        noQr "the guest's GET" gg
        (_, hg) <- get a h (Just (tokenOf h))
        str "state" hg @?= "on"
        noQr "the host after the join" hg
        -- an invite nobody took expires: no qr either
        (_, h3) <- createWith a [("nickname", String "Ala"), ("linkBase", String base)]
        writeIORef clock (secondsAfter 3600 t0)
        (_, e3) <- get a h3 (Just (tokenOf h3))
        str "state" e3 @?= "expired"
        noQr "expired" e3
    , testCase "the admin never sees linkBase or qr" $ do
        (a, _, _, _) <- server True Nothing (Just adminToken)
        (_, h) <- createWith a [("nickname", String "Ala"), ("linkBase", String base)]
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        (_, d) <- admin a ("/api/v1/admin/entries/pvp/" <> str "id" h)
        forM_ [l, d] $ \v -> do
          let shown = encode v
          assertBool "no linkBase" (not (BS.isInfixOf "linkBase" (BL.toStrict shown)))
          assertBool "no base address" (not (BS.isInfixOf (encodeUtf8 base) (BL.toStrict shown)))
          assertBool "no qr" (not (BS.isInfixOf "\"qr\"" (BL.toStrict shown)))
    , testCase "a linkBase that breaks the rules is 400 bad-request, reason linkBase, and creates nothing" $ do
        (a, _, _, _) <- server True Nothing (Just adminToken)
        forM_ badLinkBases $ \lb -> do
          (c, e) <- createWith a [("nickname", String "Ala"), ("linkBase", lb)]
          (lb, c, str "code" (field "error" e), str "reason" (field "error" e)) @?= (lb, 400, "bad-request", "linkBase")
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        num "total" l @?= 0
        -- the limits themselves are allowed
        let longest = "https://" <> T.replicate 192 "a"
        T.length longest @?= 200
        (c, h) <- createWith a [("nickname", String "Ala"), ("linkBase", String longest)]
        c @?= 201
        assertBool "a 200-character linkBase still gets a qr" (KeyMap.member "qr" (asObject h))
        (c2, _) <- createWith a [("nickname", String "Ala"), ("linkBase", String "http://localhost:8090/")]
        c2 @?= 201
    , testCase "validLinkBase: the rules" $ do
        validLinkBase base @?= Just base
        validLinkBase "http://x" @?= Just "http://x"
        validLinkBase "https://example.com/gra/?a=1" @?= Just "https://example.com/gra/?a=1"
        forM_ [t | String t <- badLinkBases] $ \t -> (t, validLinkBase t) @?= (t, Nothing)
    ]
  where
    base = "https://pilkarzyki.example/" :: Text
    createWith a kvs = request a methodPost "/api/v1/pvp" [] (Just (Object (KeyMap.fromList [(Key.fromText k, v) | (k, v) <- kvs])))
    noQr what v = assertBool ("no qr: " <> what) (not (KeyMap.member "qr" (asObject v)))
    firstText (r : _) = r
    firstText [] = ""
    badLinkBases =
      [ String "pilkarzyki.example/"
      , String "ftp://pilkarzyki.example/"
      , String "HTTPS://pilkarzyki.example/"
      , String ""
      , String "https://pilkarzyki.example/#k/"
      , String "https://pilkarzyki .example/"
      , String "https://pilkarzyki.example/\t"
      , String "https://pilkarzyki.example/\n"
      , String "https://pilkarzyki.example/\DEL"
      , String "https://pilkarzyki.example/\x85"
      , String ("https://" <> T.replicate 193 "a")
      , Number 1
      , Bool True
      , Null
      , toJSONList [String "https://pilkarzyki.example/"]
      ]

-- Rematch (#395, spec addendum R-1..R-12) -----------------------------------------------------

rematchTests :: TestTree
rematchTests =
  testGroup
    "rematch (#395)"
    [ testCase "propose and accept: the other seat sees it by a GET, the accepter gets its new token, the proposer its own by its own POST; a new game on the same board with the seats swapped (R-2..R-4, R-8, R-9)" $ do
        (a, _, clock, _) <- server False Nothing (Just adminToken)
        (h, g, firstTok, _) <- finished a
        (_, endBefore) <- get a h Nothing
        writeIORef clock (secondsAfter 100 t0)
        (cp, p) <- rematch a h (Just (tokenOf h))
        cp @?= 200
        field "rematch" p @?= object ["state" .= ("proposed" :: Text), "by" .= ("host" :: Text), "until" .= ("2026-12-24T10:26:40.123Z" :: Text), "game" .= Null]
        -- the guest sees it by polling; a viewer sees nothing
        (_, gv) <- get a h (Just (tokenOf g))
        field "rematch" gv @?= field "rematch" p
        (_, vv) <- get a h Nothing
        field "rematch" vv @?= Null
        -- proposing again changes nothing
        (_, p2) <- rematch a h (Just (tokenOf h))
        field "rematch" p2 @?= field "rematch" p
        writeIORef clock (secondsAfter 160 t0)
        (ca, acc) <- rematch a h (Just (tokenOf g))
        ca @?= 200
        let rm = field "rematch" acc
            newId = str "game" rm
            guestTok = str "seatToken" rm
        (str "state" rm, str "by" rm, field "until" rm) @?= ("agreed", "host", Null)
        assertBool "a new game id" (isHex32 newId && newId /= str "id" h)
        assertBool "a new guest token" (isHex32 guestTok && guestTok `notElem` [tokenOf h, tokenOf g])
        -- the proposer's poll shows the agreement without any token
        (_, hv) <- get a h (Just (tokenOf h))
        field "rematch" hv @?= object ["state" .= ("agreed" :: Text), "by" .= ("host" :: Text), "until" .= Null, "game" .= newId]
        (_, hp) <- rematch a h (Just (tokenOf h))
        let hostTok = str "seatToken" (field "rematch" hp)
        assertBool "the host's own new token" (isHex32 hostTok && hostTok /= guestTok)
        (_, gp) <- rematch a h (Just (tokenOf g))
        str "seatToken" (field "rematch" gp) @?= guestTok
        -- the finished game and its result stay as they are
        (_, endAfter) <- get a h Nothing
        (field "result" endAfter, field "passes" endAfter, str "state" endAfter) @?= (field "result" endBefore, field "passes" endBefore, "over")
        -- the new game: on, the same board and nicknames, the other seat starts, the clock from the agreement
        let ng = object ["id" .= newId]
        (cn, n) <- get a ng (Just hostTok)
        cn @?= 200
        (str "state" n, str "you" n, field "size" n, field "passes" n, field "result" n) @?= ("on", "host", field "size" h, toJSONList [], Null)
        (str "nickname" (field "host" n), str "nickname" (field "guest" n)) @?= ("Ala", "Ola")
        str "seat" (field "host" n) @?= (if tokenOf h == firstTok then "second" else "first")
        str "turn" n @?= "first"
        field "turnDeadline" n @?= String "2026-12-24T10:27:40.123Z"
        (field "code" n, field "rematch" n) @?= (Null, Null)
        (_, gn) <- get a ng (Just guestTok)
        str "you" gn @?= "guest"
        -- the new tokens act on the new game, the old ones do not
        let newFirst = if str "seat" (field "host" n) == "first" then hostTok else guestTok
        (cOld, eOld) <- passAs a ng (Just (if newFirst == hostTok then tokenOf h else tokenOf g)) (4, 4)
        (cOld, code eOld) @?= (403, "not-your-seat")
        (cNew, _) <- passAs a ng (Just newFirst) (4, 4)
        cNew @?= 200
        -- nobody can join it
        (cj, ej) <- join a ng "Eve" []
        (cj, code ej) @?= (409, "game-taken")
    , testCase "a seat token of the new game appears in no GET answer, of either game, for anyone (R-4)" $ do
        (a, _, _, _) <- server False Nothing (Just adminToken)
        (h, g, _, _) <- finished a
        _ <- rematch a h (Just (tokenOf g))
        (_, acc) <- rematch a h (Just (tokenOf h))
        (_, hp) <- rematch a h (Just (tokenOf g))
        let t1 = str "seatToken" (field "rematch" acc)
            t2 = str "seatToken" (field "rematch" hp)
            toks = [t1, t2]
            ng = object ["id" .= str "game" (field "rematch" acc)]
        assertBool "two different tokens" (t1 /= t2)
        bodies <- forM [(h, Nothing), (h, Just (tokenOf h)), (h, Just (tokenOf g)), (ng, Nothing), (ng, Just t1), (ng, Just t2)] $ \(x, t) -> snd <$> get a x t
        forM_ bodies $ \b -> forM_ toks $ \t ->
          assertBool "a token in a GET answer" (not (encodeUtf8 t `BS.isInfixOf` BL.toStrict (encode b)))
    , testCase "decline, withdraw and a new proposal; cancelling with nothing pending is 409 no-proposal (R-6)" $ do
        (a, _, _, _) <- server False Nothing (Just adminToken)
        (h, g, _, _) <- finished a
        (c0, e0) <- cancel a h (Just (tokenOf h))
        (c0, code e0) @?= (409, "no-proposal")
        _ <- rematch a h (Just (tokenOf h))
        (cd, d) <- cancel a h (Just (tokenOf g))
        cd @?= 200
        field "rematch" d @?= object ["state" .= ("declined" :: Text), "by" .= ("host" :: Text), "until" .= Null, "game" .= Null]
        (_, hv) <- get a h (Just (tokenOf h))
        str "state" (field "rematch" hv) @?= "declined"
        (c1, e1) <- cancel a h (Just (tokenOf g))
        (c1, code e1) @?= (409, "no-proposal")
        -- a new proposal, this time by the guest, then withdrawn
        (_, p) <- rematch a h (Just (tokenOf g))
        (str "state" (field "rematch" p), str "by" (field "rematch" p)) @?= ("proposed", "guest")
        (_, w) <- cancel a h (Just (tokenOf g))
        (str "state" (field "rematch" w), str "by" (field "rematch" w)) @?= ("withdrawn", "guest")
        (_, hv2) <- get a h (Just (tokenOf h))
        str "state" (field "rematch" hv2) @?= "withdrawn"
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        length (arr "entries" l) @?= 1
    , testCase "a proposal lapses at 10 minutes and not before; then a POST proposes anew (R-6, fake clock)" $ do
        (a, _, clock, _) <- server False Nothing (Just adminToken)
        (h, g, _, _) <- finished a
        _ <- rematch a h (Just (tokenOf h))
        writeIORef clock (secondsAfter (600 - 0.001) t0)
        (_, v1) <- get a h (Just (tokenOf g))
        str "state" (field "rematch" v1) @?= "proposed"
        writeIORef clock (secondsAfter 600 t0)
        (_, v2) <- get a h (Just (tokenOf g))
        field "rematch" v2 @?= object ["state" .= ("lapsed" :: Text), "by" .= ("host" :: Text), "until" .= Null, "game" .= Null]
        (_, v3) <- rematch a h (Just (tokenOf g))
        (str "state" (field "rematch" v3), str "by" (field "rematch" v3)) @?= ("proposed", "guest")
        writeIORef clock (secondsAfter 1200 t0)
        (_, v4) <- get a h (Just (tokenOf h))
        str "state" (field "rematch" v4) @?= "lapsed"
    , testCase "both propose at once: one new game, the same for both (R-5)" $ do
        forM_ [1 .. 20 :: Int] $ \_ -> do
          (a, _, _, _) <- server False Nothing (Just adminToken)
          (h, g, _, _) <- finished a
          mh <- newEmptyMVar
          mg <- newEmptyMVar
          _ <- forkIO (rematch a h (Just (tokenOf h)) >>= putMVar mh)
          _ <- forkIO (rematch a h (Just (tokenOf g)) >>= putMVar mg)
          (ch, rh) <- takeMVar mh
          (cg, rg) <- takeMVar mg
          (ch, cg) @?= (200, 200)
          (_, hv) <- rematch a h (Just (tokenOf h))
          (_, gv) <- rematch a h (Just (tokenOf g))
          str "state" (field "rematch" hv) @?= "agreed"
          str "game" (field "rematch" hv) @?= str "game" (field "rematch" gv)
          -- one of the two answers is the proposal, the other the agreement
          sort [str "state" (field "rematch" rh), str "state" (field "rematch" rg)] @?= ["agreed", "proposed"]
          (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
          length (arr "entries" l) @?= 2
    , testCase "refused: no token, a viewer's or another game's token 403; a game waiting or on 409 game-not-over; an expired invite 409 no-rematch; nothing changes (R-7)" $ do
        (a, _, clock, _) <- server False Nothing (Just adminToken)
        (h, g, _, _) <- finished a
        (_, other') <- create a "Eve" [] Nothing
        forM_ [Nothing, Just "0123456789abcdef0123456789abcdef", Just (tokenOf other')] $ \t -> do
          (c, e) <- rematch a h t
          (c, code e) @?= (403, "not-your-seat")
          (c', e') <- cancel a h t
          (c', code e') @?= (403, "not-your-seat")
        (_, v) <- get a h (Just (tokenOf g))
        field "rematch" v @?= Null
        (cw, ew) <- rematch a other' (Just (tokenOf other'))
        (cw, code ew) @?= (409, "game-not-over")
        (_, h2) <- create a "Ala" [] Nothing
        (_, g2) <- join a h2 "Ola" []
        forM_ [tokenOf h2, tokenOf g2] $ \t -> do
          (c, e) <- rematch a h2 (Just t)
          (c, code e) @?= (409, "game-not-over")
        writeIORef clock (secondsAfter 3600 t0)
        (cx, ex) <- rematch a other' (Just (tokenOf other'))
        (cx, code ex) @?= (409, "no-rematch")
        (c404, _) <- rematch a (object ["id" .= ("0123456789abcdef0123456789abcdef" :: Text)]) (Just (tokenOf h))
        c404 @?= 404
    , testCase "after every played ending: a goal and a timeout too; a rematch follows a rematch (R-1, R-9)" $ do
        (a, _, clock, _) <- server False Nothing (Just adminToken)
        (f1, s1, h1) <- started a
        end1 <- playToEnd a h1 f1 s1
        str "state" end1 @?= "over"
        (_, acc1) <- rematch a h1 (Just f1) >> rematch a h1 (Just s1)
        let n1 = object ["id" .= str "game" (field "rematch" acc1)]
        -- the new game ends by a timeout, then its own rematch
        writeIORef clock (secondsAfter 600 t0)
        (_, t1) <- get a n1 Nothing
        str "kind" (field "result" t1) @?= "timeout"
        (_, s1') <- rematch a h1 (Just s1)
        (_, f1') <- rematch a h1 (Just f1)
        let tokFor v = str "seatToken" (field "rematch" v)
        (_, p2) <- rematch a n1 (Just (tokFor f1'))
        str "state" (field "rematch" p2) @?= "proposed"
        (c2, acc2) <- rematch a n1 (Just (tokFor s1'))
        c2 @?= 200
        str "state" (field "rematch" acc2) @?= "agreed"
        (_, l) <- admin a "/api/v1/admin/entries?kind=pvp"
        length (arr "entries" l) @?= 3
    , testCase "the finished game is kept from the store limit while its rematch starts (P10)" $ do
        (a, _, _, _) <- server False Nothing (Just adminToken)
        (h, g, _, _) <- finished a
        forM_ [1 .. maxGames - 1] $ \_ -> create a "Eve" [] Nothing
        _ <- rematch a h (Just (tokenOf h))
        (c, _) <- rematch a h (Just (tokenOf g))
        c @?= 200
        (cv, v) <- get a h (Just (tokenOf h))
        (cv, str "state" (field "rematch" v)) @?= (200, "agreed")
    ]

-- | A game resigned by the first seat: the host's create answer, the
-- guest's join answer, the first and the second seat's tokens.
-- Held passes (#440) ---------------------------------------------------------------------

heldTests :: TestTree
heldTests =
  testGroup
    "held passes: take back and confirm (#440)"
    [ testCase "a held pass: both players see it as pending, the other seat cannot move, the turn does not change" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        (c, p1) <- holdAs a h (Just first') (4, 4)
        c @?= 200
        arr "passes" p1 @?= []
        arr "pending" p1 @?= [passV (4, 5) (4, 4) "first" 0 False]
        field "awaitingConfirm" p1 @?= Bool True
        str "turn" p1 @?= "first"
        arr "legal" p1 @?= []
        (_, v) <- get a h (Just second')
        arr "pending" v @?= arr "pending" p1
        field "awaitingConfirm" v @?= Bool True
        assertBool "a confirmDeadline" (field "confirmDeadline" v /= Null)
        (c2, e2) <- passAs a h (Just second') (3, 4)
        (c2, code e2) @?= (409, "not-your-turn")
        (c3, e3) <- request a methodPost (pvpUrl h <> "/confirm") (seatHeader (Just second')) Nothing
        (c3, code e3) @?= (409, "not-your-turn")
        (c4, e4) <- request a methodPost (pvpUrl h <> "/passes/undo") (seatHeader (Just second')) Nothing
        (c4, code e4) @?= (409, "not-your-turn")
        (c5, e5) <- request a methodPost (pvpUrl h <> "/confirm") [] Nothing
        (c5, code e5) @?= (403, "not-your-seat")
    , testCase "take back and confirm; a double press never takes back or confirms twice (pending-changed)" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        _ <- holdAs a h (Just first') (4, 4)
        (c1, u) <- undo a h first' (Just 1)
        c1 @?= 200
        arr "pending" u @?= []
        assertBool "legal again" (not (null (arr "legal" u)))
        (c2, e2) <- undo a h first' (Just 1)
        (c2, code e2) @?= (409, "pending-changed")
        _ <- holdAs a h (Just first') (5, 4)
        (c3, k) <- confirm a h first' (Just 1)
        c3 @?= 200
        arr "passes" k @?= [passV (4, 5) (5, 4) "first" 0 False]
        arr "pending" k @?= []
        str "turn" k @?= "second"
        (c4, e4) <- confirm a h first' (Just 1)
        (c4, code e4) @?= (409, "not-your-turn")
        (_, v) <- get a h (Just second')
        assertBool "the other seat may pass now" (not (null (arr "legal" v)))
    , testCase "a held bounce keeps the move open; a pass without hold confirms the held passes before it" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        _ <- passAs a h (Just first') (4, 4)
        _ <- passAs a h (Just second') (3, 4)
        (_, b) <- holdAs a h (Just first') (4, 5)
        arr "pending" b @?= [passV (3, 4) (4, 5) "first" 2 True]
        field "awaitingConfirm" b @?= Bool False
        assertBool "legal from the held ball" (not (null (arr "legal" b)))
        (c, e) <- confirm a h first' Nothing
        (c, code e) @?= (409, "move-not-finished")
        let t = point (firstOf (arr "legal" b))
        (c2, p) <- passAs a h (Just first') t
        c2 @?= 200
        arr "pending" p @?= []
        length (arr "passes" p) @?= 4
    , testCase "a provisional goal does not end the game: state on, result null, pendingResult names it" $ do
        (a, _, _, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        final <- playHeldToGoal a h first' second'
        str "state" final @?= "on"
        field "result" final @?= Null
        assertBool "pendingResult" (str "kind" (field "pendingResult" final) `elem` ["goal", "own-goal"])
        let tok = if str "turn" final == "first" then first' else second'
        (_, k) <- confirm a h tok Nothing
        str "state" k @?= "over"
        assertBool "the result" (field "result" k /= Null)
    , testCase "the confirmation minute: a finished held move confirms itself 60 s after, also for nobody asking (sweep)" $ do
        (a, store, clock, _) <- server False Nothing Nothing
        (first', _, h) <- started a
        let at s = writeIORef clock (secondsAfter s t0)
        at 120
        (_, p) <- holdAs a h (Just first') (4, 4)
        field "confirmDeadline" p @?= String "2026-12-24T10:18:00.123Z"
        at 179.999
        (_, v1) <- get a h Nothing
        arr "passes" v1 @?= []
        at 180
        sweepPvp store
        (_, v2) <- get a h Nothing
        arr "passes" v2 @?= [passV (4, 5) (4, 4) "first" 0 False]
        str "turn" v2 @?= "second"
        field "turnDeadline" v2 @?= String "2026-12-24T10:28:00.123Z"
        field "confirmDeadline" v2 @?= Null
    , testCase "the confirmation minute never outlasts the turn: at the turn's end the finished move is confirmed, not lost on time" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (first', _, h) <- started a
        let at s = writeIORef clock (secondsAfter s t0)
        at 570
        (_, p) <- holdAs a h (Just first') (4, 4)
        field "confirmDeadline" p @?= String "2026-12-24T10:25:00.123Z"
        at 600
        (_, v) <- get a h Nothing
        str "state" v @?= "on"
        str "turn" v @?= "second"
    , testCase "an unfinished held move still loses on time; take-backs give no extra time" $ do
        (a, _, clock, _) <- server False Nothing Nothing
        (first', second', h) <- started a
        let at s = writeIORef clock (secondsAfter s t0)
        _ <- passAs a h (Just first') (4, 4)
        _ <- passAs a h (Just second') (3, 4)
        at 60
        (_, b) <- holdAs a h (Just first') (4, 5)
        -- a held bounce beyond what this turn held restarts the clock (P21)
        field "turnDeadline" b @?= String "2026-12-24T10:26:00.123Z"
        at 120
        _ <- undo a h first' Nothing
        (_, b2) <- holdAs a h (Just first') (4, 5)
        field "turnDeadline" b2 @?= String "2026-12-24T10:26:00.123Z"
        at 660
        (_, v) <- get a h Nothing
        str "kind" (field "result" v) @?= "timeout"
        arr "pending" v @?= []
    , testCase "held passes are not saved: the history has only confirmed passes" $ do
        dir <- freshDir "held"
        (a, _, _, hist) <- server False (Just dir) (Just adminToken)
        (first', _, h) <- started a
        _ <- holdAs a h (Just first') (4, 4)
        flush hist
        (_, l) <- admin a ("/api/v1/admin/entries/pvp/" <> str "id" h)
        arr "passes" l @?= []
    ]
  where
    holdAs :: Application -> Value -> Maybe Text -> (Int, Int) -> IO (Int, Value)
    holdAs a g tok (x, y) = request a methodPost (pvpUrl g <> "/passes") (seatHeader tok) (Just (object ["to" .= object ["x" .= x, "y" .= y], "hold" .= True]))
    undo :: Application -> Value -> Text -> Maybe Int -> IO (Int, Value)
    undo a g tok n = request a methodPost (pvpUrl g <> "/passes/undo") (seatHeader (Just tok)) (fmap (\k -> object ["pending" .= k]) n)
    confirm :: Application -> Value -> Text -> Maybe Int -> IO (Int, Value)
    confirm a g tok n = request a methodPost (pvpUrl g <> "/confirm") (seatHeader (Just tok)) (fmap (\k -> object ["pending" .= (k :: Int)]) n)
    -- both seats hold and confirm toward the top goal until a held pass ends the game
    playHeldToGoal :: Application -> Value -> Text -> Text -> IO Value
    playHeldToGoal a h first' second' = go (300 :: Int)
      where
        go 0 = snd <$> get a h Nothing
        go n = do
          (_, v) <- get a h Nothing
          let tok = if str "turn" v == "first" then first' else second'
          (_, mine) <- get a h (Just tok)
          if field "pendingResult" mine /= Null
            then pure mine
            else
              if field "awaitingConfirm" mine == Bool True
                then confirm a h tok Nothing >> go (n - 1)
                else case sortOn (\p -> (snd (point p), abs (fst (point p) - 4))) (arr "legal" mine) of
                  (t : _) -> holdAs a h (Just tok) (point t) >> go (n - 1)
                  [] -> assertFailure "no legal pass while on" >> pure v

finished :: Application -> IO (Value, Value, Text, Text)
finished a = do
  (_, h) <- create a "Ala" [] Nothing
  (_, g) <- join a h "Ola" []
  let (f, s) = if str "seat" (field "host" g) == "first" then (tokenOf h, tokenOf g) else (tokenOf g, tokenOf h)
  (c, _) <- resign a h (Just f)
  c @?= 200
  pure (h, g, f, s)

rematch :: Application -> Value -> Maybe Text -> IO (Int, Value)
rematch a g tok = request a methodPost (pvpUrl g <> "/rematch") (seatHeader tok) Nothing

cancel :: Application -> Value -> Maybe Text -> IO (Int, Value)
cancel a g tok = request a methodPost (pvpUrl g <> "/rematch/cancel") (seatHeader tok) Nothing

keys :: Value -> [Text]
keys = sort . map Key.toText . KeyMap.keys . asObject

-- Setup ------------------------------------------------------------------------------------

-- | A server over the given data directory (or none), with the given admin
-- token and a clock in an IORef, starting at 't0'.
server :: Bool -> Maybe FilePath -> Maybe ByteString -> IO (Application, Store, IORef UTCTime, History)
server creator dir tok = do
  mapM_ (\d -> prepareDataDir d >>= either assertFailure pure) dir
  clock <- newIORef t0
  h <- openHistory dir (readIORef clock)
  store <- newStoreFrom (StoreConfig creator pureThinker h tok)
  web <- (</> "paper-soccer-pvp-test-web") <$> getTemporaryDirectory
  createDirectoryIfMissing True web
  pure (app store web, store, clock, h)

freshDir :: String -> IO FilePath
freshDir name = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> ("paper-soccer-pvp-test-" <> name)
  exists <- doesDirectoryExist dir
  if exists then removeDirectoryRecursive dir else pure ()
  createDirectoryIfMissing True dir
  pure dir

-- PvP helpers ---------------------------------------------------------------------------------

pvpUrl :: Value -> Text
pvpUrl g = "/api/v1/pvp/" <> str "id" g

tokenOf :: Value -> Text
tokenOf = str "seatToken"

create :: Application -> Text -> [(HeaderName, ByteString)] -> Maybe Text -> IO (Int, Value)
create a nick hs size =
  request a methodPost "/api/v1/pvp" hs (Just (object (["nickname" .= nick] <> maybe [] (\s -> ["size" .= s]) size)))

join :: Application -> Value -> Text -> [(HeaderName, ByteString)] -> IO (Int, Value)
join a g nick hs = request a methodPost (pvpUrl g <> "/join") hs (Just (object ["nickname" .= nick]))

get :: Application -> Value -> Maybe Text -> IO (Int, Value)
get a g tok = request a methodGet (pvpUrl g) (seatHeader tok) Nothing

passAs :: Application -> Value -> Maybe Text -> (Int, Int) -> IO (Int, Value)
passAs a g tok to = request a methodPost (pvpUrl g <> "/passes") (seatHeader tok) (Just (toBody to))

resign :: Application -> Value -> Maybe Text -> IO (Int, Value)
resign a g tok = request a methodPost (pvpUrl g <> "/resign") (seatHeader tok) Nothing

seatHeader :: Maybe Text -> [(HeaderName, ByteString)]
seatHeader = maybe [] (\t -> [("X-Seat-Token", encodeUtf8 t)])

toBody :: (Int, Int) -> Value
toBody (x, y) = object ["to" .= object ["x" .= x, "y" .= y]]

-- | A game on 10x8 with both seats taken: the first seat's token, the
-- second seat's token, and the host's create answer (for its id).
started :: Application -> IO (Text, Text, Value)
started a = do
  (_, h) <- create a "Ala" [] Nothing
  (c, g) <- join a h "Ola" []
  c @?= 200
  pure $
    if str "seat" (field "host" g) == "first"
      then (tokenOf h, tokenOf g, h)
      else (tokenOf g, tokenOf h, h)

-- | Both seats pass to the legal point nearest the top goal (ties: nearest
-- the middle column), so the ball runs into the top goal.
playToEnd :: Application -> Value -> Text -> Text -> IO Value
playToEnd a h first' second' = go (300 :: Int)
  where
    go 0 = snd <$> get a h Nothing
    go n = do
      (_, v) <- get a h Nothing
      case (str "state" v, str "turn" v) of
        ("on", turn) -> do
          let tok = if turn == "first" then first' else second'
          (_, mine) <- get a h (Just tok)
          case sortOn (\p -> (snd (point p), abs (fst (point p) - 4))) (arr "legal" mine) of
            (t : _) -> do
              (c, _) <- passAs a h (Just tok) (point t)
              c @?= 200
              go (n - 1)
            [] -> assertFailure "no legal pass while on" >> pure v
        _ -> pure v

passV :: (Int, Int) -> (Int, Int) -> Text -> Int -> Bool -> Value
passV (fx, fy) (tx, ty) by mv b =
  object
    [ "from" .= object ["x" .= fx, "y" .= fy]
    , "to" .= object ["x" .= tx, "y" .= ty]
    , "by" .= by
    , "move" .= mv
    , "bounce" .= b
    ]

isHex32 :: Text -> Bool
isHex32 t = T.length t == 32 && T.all (`elem` ("0123456789abcdef" :: String)) t

code :: Value -> Text
code = str "code" . field "error"

-- HTTP helpers ----------------------------------------------------------------------------------

requestRaw :: Application -> Method -> Text -> [(HeaderName, ByteString)] -> BL.ByteString -> IO (Int, Value)
requestRaw a m path hs body = do
  let req = setPath defaultRequest {requestMethod = m, requestHeaders = hs} (encodeUtf8 path)
  r <- runSession (srequest (SRequest req body)) a
  pure (fromEnum (simpleStatus r), fromMaybe Null (decode (simpleBody r)))

request :: Application -> Method -> Text -> [(HeaderName, ByteString)] -> Maybe Value -> IO (Int, Value)
request a m path hs body = requestRaw a m path hs (maybe "" encode body)

admin :: Application -> Text -> IO (Int, Value)
admin a path = request a methodGet path [("X-Admin-Token", adminToken)] Nothing

-- JSON helpers ----------------------------------------------------------------------------------

asObject :: Value -> KeyMap.KeyMap Value
asObject (Object o) = o
asObject _ = KeyMap.empty

field :: Text -> Value -> Value
field k v = fromMaybe Null (KeyMap.lookup (Key.fromText k) (asObject v))

arr :: Text -> Value -> [Value]
arr k v = case field k v of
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

point :: Value -> (Int, Int)
point v = (num "x" v, num "y" v)

firstOf :: [Value] -> Value
firstOf (x : _) = x
firstOf [] = Null
