{-# LANGUAGE LambdaCase #-}
{-# LANGUAGE MultiWayIf #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The HTTP layer: the JSON API of @docs/api.md@ under @/api/v1@, and the
-- frontend files from a directory (@web/@ by default) for every other GET.
-- Games and matches live in memory; every change to one is also recorded in
-- the history ("PaperSoccer.History", spec
-- @.ai/specs/2026-12-07-admin-view.md@), which only the admin endpoints read.
-- Creator mode (@--creator@, spec
-- @.ai/specs/2026-11-29-creator-mode-bot-catalogue.md@) adds the bot
-- catalogue to the config and new games, and the Match resource; with it off
-- the match paths answer 404. The admin endpoints exist only with an admin
-- token (@--admin-token-file@); without one they answer 404 too (H12).
-- A training game (E61, spec @.ai/specs/2026-12-26-training-mode.md@) is the
-- one exception to the history: it lives in memory only and is never
-- recorded; it alone takes moves back (@takeback@).
module PaperSoccer.Server
  ( Store
  , StoreConfig (..)
  , newStore
  , newStoreWith
  , newCreatorStoreWith
  , newStoreFrom
  , serverThinker
    -- * The opening book (E50-S02)
  , usesBook
  , bookThinker
  , loadBook
  , startBook
  , storeHistory
  , app
  , maxGames
    -- * Person against person (E52)
  , sweepPvp
  , pvpSweepLoop
  , pvpSweepSeconds
    -- * Tournaments (E64-E66)
  , withLeagues
  , startTournaments
  , leagueSweep
  , leagueBotGames
  , leagueLoop
    -- * The admin token and the browser id (H10, H11, H13)
  , loadAdminToken
  , tokenMatches
  , validBrowserId
    -- * Accounts (E53)
  , withAccounts
  , loadAccountsKey
    -- * The privacy page's operator (#408)
  , Operator (..)
  , loadOperator
  , withOperator
  , sessionCookie
  , clearCookie
    -- * The browser engine (E59-S06)
  , engineFile
  , findEngine
  , withEngine
    -- * The installed version (#411)
  , Build (..)
  , buildFile
  , findBuild
  , parseBuild
  , withBuild
  , mimeType
  ) where

import Control.Concurrent (forkIO, threadDelay)
import Control.Concurrent.MVar (MVar, modifyMVar, modifyMVar_, newMVar, putMVar, readMVar, tryReadMVar, tryTakeMVar)
import Control.Monad (foldM, forM, forM_, forever, void, when)
import Control.Exception qualified as X
import Data.Aeson (Value (..), decode, encode, object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Bits ((.&.))
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Char (isAlphaNum)
import Data.Foldable (toList)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.List (sortOn)
import Data.Maybe (catMaybes, fromMaybe, isJust, isNothing, mapMaybe)
import Data.Ord (Down (..))
import Data.Sequence (Seq, (|>))
import Data.Sequence qualified as Seq
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (decodeUtf8Lenient, encodeUtf8)
import Data.Time (UTCTime, addUTCTime, getCurrentTime)
import Data.Word (Word64)
import GHC.Clock (getMonotonicTime)
import Network.HTTP.Types
import Network.Wai
import Numeric (showHex)
import PaperSoccer.Account hiding (AccError (..))
import PaperSoccer.Account qualified as A
import PaperSoccer.Api
import PaperSoccer.Board (Player (..), sizeName)
import PaperSoccer.Board qualified as Bd
import PaperSoccer.Book (Book (..), bookSize, parseBook, withBook)
import PaperSoccer.Bot (Level (..), chooseMoveTimed, levelById, newGameLevel)
import PaperSoccer.Sha256 (sha256Hex)
import PaperSoccer.Totp (AccountsKey, base32Encode, otpauthUri, parseAccountsKey)
import PaperSoccer.QrCode qualified as Qr
import PaperSoccer.Creator (creatorThink, creatorWallMs)
import PaperSoccer.History
import PaperSoccer.League qualified as L
import PaperSoccer.Ladder (catalogueLevel)
import PaperSoccer.Pending (Pending (..), confirmDeadline, pendingEnds)
import PaperSoccer.Pvp (PvpGame (..), Role (..), tokenMatches)
import PaperSoccer.Pvp qualified as P
import PaperSoccer.Readable qualified as R
import PaperSoccer.Series (firstBotOf, seriesOpening, seriesWinner, startsGame)
import Text.Read (readMaybe)
import System.Directory (doesFileExist)
import System.FilePath (takeExtension, (</>))
import System.IO (IOMode (ReadMode), withBinaryFile)
import System.Random.SplitMix (SMGen, initSMGen, nextInt, nextWord64)

-- | A live record with its history marks: start, latest pass, admin mark
-- and browser id (H1, H2).
data Live a = Live
  { lvRecord :: !a
  , lvMeta :: !Meta
  }

-- | Each game has its own lock, so the bot thinking in one game does not
-- hold up requests for any other (R11d). The store's lock is held only to
-- find, add or drop a game.
data Games = Games
  { games :: Map Text (MVar (Live GameRecord))
  , order :: Seq Text
  -- ^ oldest first, to drop games beyond 'maxGames'
  , matches :: Map Text (MVar (Live MatchRecord))
  , matchOrder :: Seq Text
  -- ^ oldest first, dropped on the same rule ('maxGames')
  , series :: Map Text (MVar (Live SeriesRecord))
  , seriesOrder :: Seq Text
  , matchSeries :: Map Text (MVar (Live MatchSeriesRecord))
  , matchSeriesOrder :: Seq Text
  -- ^ series of both kinds, dropped on the same rule (spec SR4)
  , pvps :: Map Text (MVar PvpCell)
  , pvpOrder :: Seq Text
  -- ^ PvP games, dropped on the same rule (P10)
  , pvpCodes :: Map Text Text
  -- ^ the join code of every live PvP game, to its id; dropped with the game
  , gen :: SMGen
  }

-- | The games and matches, the thinker, whether creator mode is on, the
-- history and the admin token (if any).
data Store = Store
  { stVar :: MVar Games
  , stThink :: Thinker
  , stCreator :: Bool
  , stHistory :: History
  , stToken :: Maybe ByteString
  , stAccounts :: Maybe Accounts
  -- ^ the account store, with @--accounts-key-file@ only (E53, L1)
  , stEngine :: Bool
  -- ^ whether the web directory held the browser engine at start
  -- ('findEngine', E59-S06): @Config.engine@
  , stOperator :: Maybe Operator
  -- ^ who runs the site, from @--operator-file@ (#408): @Config.operator@
  , stBuild :: Maybe Build
  -- ^ the installed version, from the web directory's 'buildFile' at start
  -- (#411): @Config.build@
  , stLeagues :: L.Leagues
  -- ^ the tournaments (E64-E66), in memory unless 'withLeagues' gave a
  -- data directory's
  }

-- | What a store is made of: creator mode, the thinker, the history (with
-- its clock and data directory) and the admin token, if the server has one.
data StoreConfig = StoreConfig
  { scCreator :: Bool
  , scThinker :: Thinker
  , scHistory :: History
  , scAdminToken :: Maybe ByteString
  }

storeHistory :: Store -> History
storeHistory = stHistory

-- | Live games kept in memory; the oldest are dropped beyond this.
maxGames :: Int
maxGames = 1000

-- | The server's thinker: the bot thinks with the clock. With creator mode
-- on, a catalogue bot that is not a public level plays by its counts under
-- the 60 s wall ('creatorThink').
serverThinker :: Bool -> Thinker
serverThinker creator
  | creator = creatorThink creatorWallMs
  | otherwise = chooseMoveTimed

-- | The level that consults the opening book: exactly the public level 5,
-- @search-learned-mlp@ (E50-S02). Every other level, and every catalogue bot
-- of creator mode, plays as without a book.
usesBook :: Level -> Bool
usesBook l = levelId l == bookLevelId && levelById bookLevelId == Just l

bookLevelId :: String
bookLevelId = "search-learned-mlp"

-- | A thinker with the opening book in front of it for level 5
-- ('usesBook'): in a book position the book's move, otherwise the thinker's.
-- Without a book it is the thinker itself.
bookThinker :: Maybe Book -> Thinker -> Thinker
bookThinker = withBook usesBook

-- | Reads a book file: the book and the file's sha256, or what is wrong (the
-- file is missing or unreadable, corrupt, or searched by another level).
loadBook :: FilePath -> IO (Either String (Book, String))
loadBook path = do
  r <- X.try (BS.readFile path)
  pure $ case r of
    Left (err :: X.IOException) -> Left ("cannot read the opening book " <> path <> ": " <> show err)
    Right raw -> case parseBook (BC.unpack raw) of
      Left e -> Left ("the opening book " <> path <> " is not usable: " <> e)
      Right b
        | bkLevel b /= bookLevelId -> Left ("the opening book " <> path <> " was searched by " <> bkLevel b <> ", not " <> bookLevelId)
        | otherwise -> Right (b, sha256Hex raw)

-- | The book of @--book FILE@ at the server's start and the log line to
-- print: loaded, with its entry count and the file's sha256; or a warning,
-- and level 5 plays without a book (a missing or corrupt file never stops
-- the server).
startBook :: Maybe FilePath -> IO (Maybe Book, Maybe String)
startBook Nothing = pure (Nothing, Nothing)
startBook (Just path) = do
  r <- loadBook path
  pure $ case r of
    Left e -> (Nothing, Just ("warning: " <> e <> "; level 5 plays without an opening book"))
    Right (b, sha) ->
      ( Just b
      , Just ("opening book " <> path <> ": " <> show (bookSize b) <> " entries, " <> bkLevel b <> " at " <> show (bkNodes b) <> " nodes on " <> sizeName (bkSize b) <> ", sha256 " <> sha)
      )

-- | The server's store with the history in memory and no admin token.
newStore :: Bool -> IO Store
newStore creator = newStoreMode creator (serverThinker creator)

-- | A store with creator mode off whose bot picks moves with the given
-- thinker (tests use 'pureThinker' for deterministic answers).
newStoreWith :: Thinker -> IO Store
newStoreWith = newStoreMode False

-- | 'newStoreWith' with creator mode on.
newCreatorStoreWith :: Thinker -> IO Store
newCreatorStoreWith = newStoreMode True

newStoreMode :: Bool -> Thinker -> IO Store
newStoreMode creator think = do
  h <- openHistory Nothing getCurrentTime
  newStoreFrom (StoreConfig creator think h Nothing)

newStoreFrom :: StoreConfig -> IO Store
newStoreFrom cfg = do
  g <- initSMGen
  var <- newMVar (Games Map.empty Seq.empty Map.empty Seq.empty Map.empty Seq.empty Map.empty Seq.empty Map.empty Seq.empty Map.empty g)
  leagues <- L.memoryLeagues
  pure (Store var (scThinker cfg) (scCreator cfg) (scHistory cfg) (scAdminToken cfg) Nothing False Nothing Nothing leagues)

-- | The store with the tournaments of a data directory ('L.openLeagues').
withLeagues :: L.Leagues -> Store -> Store
withLeagues ls st = st {stLeagues = ls}

-- | The server's tournaments at start (T9, T12): those saved in the data
-- directory (in memory without one), with 'leagueLoop' running.
startTournaments :: Maybe FilePath -> Store -> IO Store
startTournaments dir st = do
  ls <- L.openLeagues dir
  let st' = withLeagues ls st
  _ <- forkIO (leagueLoop st')
  pure st'

-- | The store with accounts on (E53, L1).
withAccounts :: Accounts -> Store -> Store
withAccounts ax st = st {stAccounts = Just ax}

-- | The store with the privacy page's operator set (#408).
withOperator :: Operator -> Store -> Store
withOperator o st = st {stOperator = Just o}

-- | The store with @Config.engine@ set (E59-S06): the answer of
-- 'findEngine' at the server's start.
withEngine :: Bool -> Store -> Store
withEngine on st = st {stEngine = on}

-- | The store with @Config.build@ set (#411): the answer of 'findBuild' at
-- the server's start.
withBuild :: Maybe Build -> Store -> Store
withBuild b st = st {stBuild = b}

-- | The installed version (#411): the release number, only when the code is
-- exactly a release's tag, and the commit it was built from.
data Build = Build
  { buildVersion :: Maybe Text
  -- ^ @X.Y.Z@ of the tag @vX.Y.Z@, when the commit is that tag's
  , buildCommit :: Text
  -- ^ 7 to 40 lowercase hex characters
  }
  deriving (Eq, Show)

-- | The version file under the web directory, written when packing a
-- release (@release.yml@) or deploying (@deploy/prodesk1.sh@), never
-- committed: @{"version": "0.4.0", "commit": "c31b491"}@, @version@ only for
-- a tagged commit (absent or @null@ otherwise).
buildFile :: FilePath
buildFile = "build.json"

-- | The version file's contents, or 'Nothing' when malformed: a commit of 7
-- to 40 hex characters and an optional version @X.Y.Z@ (digits only).
parseBuild :: BL.ByteString -> Maybe Build
parseBuild raw = case decode raw of
  Just (Object o) -> do
    commit <- case KeyMap.lookup "commit" o of
      Just (String c) | let n = T.length c, n >= 7, n <= 40, T.all isHex c -> Just (T.toLower c)
      _ -> Nothing
    version <- case KeyMap.lookup "version" o of
      Nothing -> Just Nothing
      Just Null -> Just Nothing
      Just (String v) | semver v -> Just (Just v)
      _ -> Nothing
    Just (Build version commit)
  _ -> Nothing
  where
    isHex c = c `elem` ("0123456789abcdefABCDEF" :: String)
    semver v = case T.splitOn "." v of
      [a, b, c] -> all (\x -> not (T.null x) && T.length x <= 9 && T.all (`elem` ("0123456789" :: String)) x) [a, b, c]
      _ -> False

-- | The installed version, read once at start from the web directory's
-- 'buildFile': @Right Nothing@ without the file (started by hand from a
-- working copy), @Left@ naming the file when it is malformed (the server
-- then starts without a version).
findBuild :: FilePath -> IO (Either String (Maybe Build))
findBuild webDir = do
  let path = webDir </> buildFile
  there <- doesFileExist path
  if not there
    then pure (Right Nothing)
    else do
      r <- X.try (BL.readFile path >>= \b -> BL.length b `seq` pure b)
      pure $ case r of
        Left (err :: X.IOException) -> Left ("cannot read the version file " <> path <> ": " <> show err)
        Right raw -> maybe (Left ("the version file " <> path <> " must be JSON {\"version\": \"X.Y.Z\" or null, \"commit\": \"7 to 40 hex characters\"}; no version shown")) (Right . Just) (parseBuild raw)

-- | Config's @build@ field (#411, additive): the installed version, or
-- @null@ when unknown.
configWithBuild :: Maybe Build -> Value -> Value
configWithBuild b (Object o) = Object (KeyMap.insert "build" (maybe Null json b) o)
  where
    json x = object ["version" .= buildVersion x, "commit" .= buildCommit x]
configWithBuild _ v = v

-- | The browser engine's module under the web directory (spec
-- @.ai/specs/2026-12-26-training-mode.md@, Serving and delivery). It is a
-- build output of @wasm/build.sh@, never committed.
engineFile :: FilePath
engineFile = "engine" </> "engine-wasm.wasm"

-- | Whether the web directory holds the browser engine ('engineFile'); the
-- server asks once, at start, so a file added later needs a restart.
findEngine :: FilePath -> IO Bool
findEngine webDir = doesFileExist (webDir </> engineFile)

isCreator :: Store -> Bool
isCreator = stCreator

-- The admin token and the browser id ----------------------------------------------

-- | The token in the file, surrounding whitespace trimmed; an error for a
-- missing or unreadable file or a token under 16 characters (H10). The
-- error never shows the token.
loadAdminToken :: FilePath -> IO (Either String ByteString)
loadAdminToken path = do
  r <- X.try (BS.readFile path)
  pure $ case r of
    Left (err :: X.IOException) -> Left ("cannot read the admin token file " <> path <> ": " <> show err)
    Right raw ->
      let t = T.strip (decodeUtf8Lenient raw)
       in if T.length t < 16
            then Left ("the admin token in " <> path <> " is shorter than 16 characters")
            else Right (encodeUtf8 t)

-- | A browser id is exactly 32 lowercase hex characters (H13).
validBrowserId :: ByteString -> Maybe Text
validBrowserId b
  | BS.length b == 32 && BC.all (`elem` ("0123456789abcdef" :: String)) b = Just (T.pack (BC.unpack b))
  | otherwise = Nothing

-- | Whether the request carries the admin token (H11); never when the
-- server has none.
isAdmin :: Store -> Request -> Bool
isAdmin store req = case (stToken store, lookup "X-Admin-Token" (requestHeaders req)) of
  (Just token, Just given) -> tokenMatches token given
  _ -> False

-- | The marks of a new entry from its start request (H13): the admin mark
-- and the browser id. Nothing else of the request is kept (H14).
newMarks :: Store -> Request -> IO Meta
newMarks store req = do
  now <- historyClock (stHistory store)
  pure (newMeta now (isAdmin store req) (lookup "X-Browser-Id" (requestHeaders req) >>= validBrowserId))

-- | The marks of a game or series against a bot started by a player (E54,
-- H2, H3): 'newMarks', and the account's username when the request carries
-- a valid session of an account with the box ticked. The session is only
-- read: no visit, no cookie, and without one the start is as before.
playerMarks :: Store -> Request -> IO Meta
playerMarks store req = do
  m <- newMarks store req
  u <- tickedUser store req
  pure m {mAccount = u}

-- | The username of the request's valid session when its account has the
-- box ticked (E54, H2, H3); 'Nothing' without accounts, a session or the
-- box. Only read: no visit, no cookie. A PvP seat token plays no part.
tickedUser :: Store -> Request -> IO (Maybe Text)
tickedUser store req = case stAccounts store of
  Nothing -> pure Nothing
  Just ax -> do
    found <- sessionUser ax (requestSession req)
    pure $ case found of
      Just a | paStoreGames a -> Just (paUsername a)
      _ -> Nothing

-- | The marks of a game or match a series starts: the series' admin mark
-- and browser id (H2), started now; never an account.
inherited :: Store -> Meta -> IO Meta
inherited store m = do
  now <- historyClock (stHistory store)
  pure (newMeta now (mAdmin m) (mBrowser m))

-- | The marks of a game of a series against a bot: 'inherited', and the
-- series' account only when the request carries a valid session of that
-- same account and its box is still ticked (E54, H2). A series left open on
-- a device after logging out, or played on by someone else, adds nothing
-- more to the history (N14). The session is only read (H3).
seriesGameMarks :: Store -> Request -> Meta -> IO Meta
seriesGameMarks store req m = do
  gm <- inherited store m
  case (stAccounts store, mAccount m) of
    (Just ax, Just u) -> do
      found <- sessionUser ax (requestSession req)
      pure $ case found of
        Just a | paUsername a == u, paStoreGames a -> gm {mAccount = Just u}
        _ -> gm
    _ -> pure gm

-- | The meta after an update: the latest pass's time when passes were added.
touched :: Store -> Int -> Int -> Meta -> IO Meta
touched store before after m
  | after > before = do
      now <- historyClock (stHistory store)
      pure m {mLastMoveAt = Just (truncateMs now)}
  | otherwise = pure m

-- History entries -------------------------------------------------------------------

jsonField :: Text -> Value -> Value
jsonField k (Object o) = maybe Null id (KeyMap.lookup (Key.fromText k) o)
jsonField _ _ = Null

jsonList :: Value -> [Value]
jsonList (Array xs) = toList xs
jsonList _ = []

gameEntry :: Live GameRecord -> Entry
gameEntry (Live g m) =
  Entry (grId g) m . BGame $
    GameDoc
      { gdSize = R.size (grPosition g)
      , gdLevel = T.pack (levelId (grLevel g))
      , gdHuman = grHuman g
      , gdPasses = jsonList (jsonField "passes" v)
      , gdResigned = grResigned g
      , gdResult = jsonField "result" v
      , gdSeries = grSeries g
      }
  where
    v = gameJson g []

matchEntry :: Live MatchRecord -> Entry
matchEntry (Live mr m) =
  Entry (mrId mr) m . BMatch $
    MatchDoc
      { mdSize = R.size (mrPosition mr)
      , mdFirst = T.pack (levelId (mrFirst mr))
      , mdSecond = T.pack (levelId (mrSecond mr))
      , mdSeed = mrSeed mr
      , mdOpening = mrOpening mr
      , mdPasses = jsonList (jsonField "passes" v)
      , mdResult = jsonField "result" v
      , mdSeries = mrSeries mr
      }
  where
    v = matchJson mr

seriesEntry :: Live SeriesRecord -> Entry
seriesEntry (Live sr m) =
  Entry (srId sr) m . BSeries $
    SeriesDoc (srBestOf sr) (srSize sr) (T.pack (levelId (srLevel sr))) (srHumanFirst sr) (srGames sr)

matchSeriesEntry :: Live MatchSeriesRecord -> Entry
matchSeriesEntry (Live ms m) =
  Entry (msId ms) m . BMatchSeries $
    MatchSeriesDoc (msBestOf ms) (msSize ms) (both (msBots ms)) (msSeed ms) (msFirstBot ms) (msGames ms)
  where
    both (a, b) = (T.pack (levelId a), T.pack (levelId b))

-- | A series' latest pass: the latest among its games.
latestMove :: [Meta] -> Maybe UTCTime
latestMove ms = case mapMaybe mLastMoveAt ms of
  [] -> Nothing
  ts -> Just (maximum ts)

remember :: Store -> Entry -> IO ()
remember store = record (stHistory store)

-- The application -------------------------------------------------------------------

-- | The application, serving the frontend from the given directory.
app :: Store -> FilePath -> Application
app store webDir req respond = case pathInfo req of
  "api" : "v1" : "account" : rest
    | Just ax <- stAccounts store ->
        accountApi store ax (requestMethod req) rest req >>= \(code, v, hs) -> respond (jsonResponseWith hs code v)
  "api" : "v1" : rest -> api store (requestMethod req) rest req >>= respond . uncurry jsonResponse
  "api" : _ -> respond (uncurry jsonResponse (notFound "unknown API path"))
  segments
    | requestMethod req `elem` [methodGet, methodHead] -> serveFile webDir segments >>= respond
    | otherwise -> respond (responseLBS status405 [(hContentType, "text/plain; charset=utf-8")] "method not allowed")

notFound :: Text -> (Int, Value)
notFound m = (404, errorJson (NotFound m))

fromError :: ApiError -> (Int, Value)
fromError e = (errorStatus e, errorJson e)

jsonResponse :: Int -> Value -> Response
jsonResponse = jsonResponseWith []

jsonResponseWith :: ResponseHeaders -> Int -> Value -> Response
jsonResponseWith extra code v =
  responseLBS
    (mkStatus code "")
    ([(hContentType, "application/json; charset=utf-8"), (hCacheControl, "no-store")] <> extra)
    (encode v)

api :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
api store m path req = case path of
  ["config"] | m == methodGet -> pure (200, configWithBuild (stBuild store) $ configWithOperator (stOperator store) (configWithEngine (stEngine store) (configWithAccounts (isJust (stAccounts store)) (configJsonWith (isCreator store)))))
  ["games"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewGameWith (levelResolver store) of
      Left e -> pure (fromError e)
      Right ng -> do
        -- a training game is never marked for an own history (R19, E61-S02)
        meta <- if ngTraining ng then newMarks store req else playerMarks store req
        (g, botMove) <- create store Nothing meta ng
        pure (201, gameJson (lvRecord g) botMove)
  "games" : gid : _ | m == methodGet || m == methodPost -> do
    -- a tournament game first applies its time limits (T8, #440, #441)
    expireTourGame store gid
    r <- gameApi store m path req
    tagGameClock store gid r
  "series" : _ -> seriesApi store m path req
  "matches" : _ | isCreator store -> matchApi store m path req
  "match-series" : _ | isCreator store -> matchSeriesApi store m path req
  "pvp" : rest -> pvpApi store m rest req
  "tournaments" : rest | Just ax <- stAccounts store -> leagueApi store ax m rest req
  "admin" : rest | Just token <- stToken store -> adminApi store token m rest req
  _ -> pure (notFound "unknown API path")

-- | The admin endpoints (spec E38), only with an admin token: @401@ without
-- the token in @X-Admin-Token@ (H11, H12).
adminApi :: Store -> ByteString -> Method -> [Text] -> Request -> IO (Int, Value)
adminApi store token m path req
  | not (maybe False (tokenMatches token) (lookup "X-Admin-Token" (requestHeaders req))) = pure (fromError Unauthorized)
  | "accounts" : rest <- path = case stAccounts store of
      Nothing -> pure (notFound "unknown API path")
      Just ax -> adminAccountsApi store ax m rest
  | m /= methodGet = pure (notFound "unknown API path")
  | otherwise = sweepPvp store >> case path of
      ["session"] -> pure (200, object ["admin" .= True, "dataDir" .= historyOnDisk h])
      ["entries"] -> case parseListQuery (queryString req) of
        Left e -> pure (fromError (BadRequest e))
        Right q -> do
          now <- historyClock h
          (\sums -> (200, entryList now q sums)) <$> summaries h
      ["entries", k, i] -> case parseKind k of
        Nothing -> pure (notFound "no such entry")
        Just kind -> maybe (notFound "no such entry") (\v -> (200, v)) <$> fetchDetail h (kind, i)
      ["stats"] -> case parseHideAdmin (queryString req) of
        Left e -> pure (fromError (BadRequest e))
        Right hide -> do
          now <- historyClock h
          (\sums -> (200, stats now hide sums)) <$> summaries h
      _ -> pure (notFound "unknown API path")
  where
    h = stHistory store

-- Accounts (E53) ----------------------------------------------------------------------

-- | The accounts key of @--accounts-key-file@: 64 hex characters (L1). The
-- error never shows the file's content.
loadAccountsKey :: FilePath -> IO (Either String AccountsKey)
loadAccountsKey path = do
  r <- X.try (BS.readFile path)
  pure $ case r of
    Left (err :: X.IOException) -> Left ("cannot read the accounts key file " <> path <> ": " <> show err)
    Right raw -> maybe (Left ("the accounts key file " <> path <> " does not hold 64 hex characters (make one with: openssl rand -hex 32)")) Right (parseAccountsKey raw)

-- | Config's @accounts@ field (additive).
configWithAccounts :: Bool -> Value -> Value
configWithAccounts on (Object o) = Object (KeyMap.insert "accounts" (Bool on) o)
configWithAccounts _ v = v

-- | Who runs the site, for the privacy page (#408): read from the file of
-- @--operator-file@, never kept in the repository (it is public).
data Operator = Operator
  { opName :: Text
  , opContact :: Text
  , opBackupDays :: Maybe Int
  -- ^ how many days backups of the data directory are kept, if the
  -- operator says
  }
  deriving (Eq, Show)

-- | The operator file: a JSON object with @name@ and @contact@ (each 1 to
-- 200 characters after trimming) and, optionally, @backupDays@ (0 to 3650).
-- An error names what is wrong.
loadOperator :: FilePath -> IO (Either String Operator)
loadOperator path = do
  r <- X.try (BS.readFile path)
  pure $ case r of
    Left (err :: X.IOException) -> Left ("cannot read the operator file " <> path <> ": " <> show err)
    Right raw -> case decode (BL.fromStrict raw) of
      Just (Object o)
        | Just name <- text o "name"
        , Just contact <- text o "contact"
        , Just days <- backup (KeyMap.lookup "backupDays" o) ->
            Right (Operator name contact days)
      _ -> Left ("the operator file " <> path <> " must be JSON {\"name\": \"…\", \"contact\": \"…\", \"backupDays\": N}: name and contact 1 to 200 characters, backupDays optional, 0 to 3650")
  where
    text o k = case KeyMap.lookup k o of
      Just (String t) | let t' = T.strip t, not (T.null t'), T.length t' <= 200 -> Just t'
      _ -> Nothing
    backup Nothing = Just Nothing
    backup (Just Null) = Just Nothing
    backup (Just (Number n)) = case properFraction n of
      (d, 0) | d >= 0, d <= (3650 :: Integer) -> Just (Just (fromIntegral d))
      _ -> Nothing
    backup _ = Nothing

-- | Config's @operator@ field (#408, additive): who runs the site, or
-- @null@ when the server was started without @--operator-file@.
configWithOperator :: Maybe Operator -> Value -> Value
configWithOperator op (Object o) = Object (KeyMap.insert "operator" (maybe Null json op) o)
  where
    json x = object ["name" .= opName x, "contact" .= opContact x, "backupDays" .= opBackupDays x]
configWithOperator _ v = v

-- | Config's @engine@ field (E59-S06, additive): whether the browser engine
-- is served.
configWithEngine :: Bool -> Value -> Value
configWithEngine on (Object o) = Object (KeyMap.insert "engine" (Bool on) o)
configWithEngine _ v = v

cookieName :: ByteString
cookieName = "ps_session"

-- | The session cookie (L10): @HttpOnly; Secure; SameSite=Lax@, 30 days.
sessionCookie :: Text -> Header
sessionCookie token =
  ("Set-Cookie", cookieName <> "=" <> encodeUtf8 token <> "; Max-Age=" <> BC.pack (show (round sessionSeconds :: Int)) <> "; Path=/; HttpOnly; Secure; SameSite=Lax")

clearCookie :: Header
clearCookie = ("Set-Cookie", cookieName <> "=; Max-Age=0; Path=/; HttpOnly; Secure; SameSite=Lax")

-- | The session token of the @Cookie@ header, if it has a well-formed one.
requestSession :: Request -> Maybe Text
requestSession req = case [v | (k, v) <- concatMap pairs cookieHeaders, k == cookieName] of
  (v : _) | BS.length v == 43 && BC.all tokenChar v -> Just (decodeUtf8Lenient v)
  _ -> Nothing
  where
    cookieHeaders = [v | (k, v) <- requestHeaders req, k == hCookie]
    pairs h = [(BC.strip k, BC.drop 1 v) | part <- BC.split ';' h, let (k, v) = BC.break (== '=') (BC.strip part)]
    tokenChar c = isAlphaNum c || c == '-' || c == '_'

hasSessionCookie :: Request -> Bool
hasSessionCookie req = any (BS.isInfixOf (cookieName <> "=")) [v | (k, v) <- requestHeaders req, k == hCookie]

jsonContent :: Request -> Bool
jsonContent req = case lookup hContentType (requestHeaders req) of
  Just v -> BC.map toLowerAscii (BC.takeWhile (/= ';') v) == "application/json"
  Nothing -> False
  where
    toLowerAscii c = if c >= 'A' && c <= 'Z' then toEnum (fromEnum c + 32) else c

accountJson :: PublicAccount -> Value
accountJson a =
  object
    [ "account"
        .= object
          [ "username" .= paUsername a
          , "createdAt" .= formatTimeMs (paCreatedAt a)
          , "storeGames" .= paStoreGames a
          , -- #417: a deletion request was cancelled by a use; true until delete-notice-seen
            "deleteRequestCancelled" .= paDeleteCancelled a
          ]
    ]

noAccount :: Value
noAccount = object ["account" .= Null]

fromAccError :: A.AccError -> (Int, Value)
fromAccError A.DeleteFailed =
  -- #408: the disk refused part of a deletion; the account stays, a repeat completes it
  ( 500
  , object
      [ "error"
          .= object
            [ "code" .= ("server-error" :: Text)
            , "message" .= ("the account could not be deleted now (the server could not save its games); it was kept, try again" :: Text)
            ]
      ]
  )
fromAccError e = fromError $ case e of
  A.BadUsername -> BadUsername
  A.BadCodeFormat -> BadCodeFormat
  A.BadCode -> BadCode
  A.UsernameTaken -> UsernameTaken
  A.TooManyAttempts s -> TooManyAttempts s
  A.SetupNotFound -> NotFound "no such setup, or it expired"
  A.NoSuchAccount -> NotFound "no such account"
  A.NoSession -> NotLoggedIn
  A.AccountUnreadable -> AccountUnreadable
  A.NoDeleteRequest -> NotFound "no deletion request for this account"

textField :: Text -> Maybe Value -> Maybe Text
textField k (Just v) = case jsonField k v of
  String t -> Just t
  _ -> Nothing
textField _ Nothing = Nothing

-- | The Account resource (spec E53, @/api/v1/account@), with accounts on,
-- and the own history (spec E54: @store-games@, @history@).
accountApi :: Store -> Accounts -> Method -> [Text] -> Request -> IO (Int, Value, ResponseHeaders)
accountApi store ax m path req = case path of
  [] | m == methodGet -> do
    (found, clear) <- visitSession ax (requestSession req)
    pure $ case found of
      Just a -> (200, accountJson a, maybe [] (\t -> [sessionCookie t]) (requestSession req))
      Nothing -> (200, noAccount, [clearCookie | clear || hasSessionCookie req])
  [op] | m == methodPost, op `elem` ["setup", "confirm", "login", "logout", "delete"] ->
    if not (jsonContent req)
      then pure (plain (fromError BadContentType))
      else do
        body <- readJson req
        case body of
          Left e -> pure (plain (fromError e))
          Right b -> post op b
  ["store-games"] | m == methodPost -> plain <$> ownStoreGames ax req
  ["games"] | m == methodPost -> plain <$> saveOwnGame store ax req
  ["delete-request"] | m == methodPost -> plain <$> deleteRequest ax req
  ["delete-notice-seen"] | m == methodPost ->
    if not (jsonContent req)
      then pure (plain (fromError BadContentType))
      else do
        _ <- consumeRequestBodyStrict req
        r <- dismissDeleteNotice ax (requestSession req)
        pure (plain (maybe (fromError NotLoggedIn) (\a -> (200, accountJson a)) r))
  "history" : rest | m == methodGet -> plain <$> ownHistoryApi store ax rest req
  _ -> pure (plain (notFound "unknown API path"))
  where
    plain (c, v) = (c, v, [])
    post :: Text -> Maybe Value -> IO (Int, Value, ResponseHeaders)
    post op b = case op of
      "setup" -> do
        r <- setupAccount ax (fromMaybe "" (textField "username" b)) (textField "resetCode" b)
        pure $ either (plain . fromAccError) (\si -> (200, setupJson si, [])) r
      "confirm" -> do
        -- #409: only a literal true ticks the new account's box; a reset ignores it
        let ticked = maybe False (\v -> jsonField "storeGames" v == Bool True) b
        r <- confirmSetup ax (fromMaybe "" (textField "setupId" b)) (fromMaybe "" (textField "code" b)) ticked
        pure $ either (plain . fromAccError) (\(a, t) -> (201, accountJson a, [sessionCookie t])) r
      "login" -> do
        r <- loginAccount ax (fromMaybe "" (textField "username" b)) (fromMaybe "" (textField "code" b))
        pure $ either (plain . fromAccError) (\(a, t) -> (200, accountJson a, [sessionCookie t])) r
      "delete" -> do
        -- #408: a fresh code; the history forgets the account before its file goes
        r <- deleteAccount ax (requestSession req) (fromMaybe "" (textField "code" b)) (forgetPlayer store)
        pure $ either (plain . fromAccError) (const (200, noAccount, [clearCookie])) r
      _ -> do
        logoutSession ax (requestSession req)
        pure (200, noAccount, [clearCookie])

-- | @POST /account/store-games@ (E54, R1): ticks or unticks the box. Not a
-- visit: no cookie is sent and the session's 30 days do not start again (H3).
ownStoreGames :: Accounts -> Request -> IO (Int, Value)
ownStoreGames ax req
  | not (jsonContent req) = pure (fromError BadContentType)
  | otherwise = do
      body <- readJson req
      case body of
        Right (Just (Object o)) | Just (Bool on) <- KeyMap.lookup "on" o -> do
          r <- setStoreGames ax (requestSession req) on
          pure (maybe (fromError NotLoggedIn) (\a -> (200, accountJson a)) r)
        _ -> do
          -- no session answers 401 before a bad body does
          known <- sessionUser ax (requestSession req)
          pure (fromError (maybe NotLoggedIn (const BadStoreGames) known))

-- | @POST /account/games@ (#415): saves one finished game to the session's
-- account, so it is in "Moje gry", for a player who played it as a guest
-- (or with the box unticked). The body is @{"kind": "game" | "pvp", "id":
-- "…"}@. The proof of who played: for a game against the bot the browser id
-- (@X-Browser-Id@) the game was started with, for a pvp game the seat token
-- (@X-Seat-Token@) of the seat to save; knowing the game's address is not
-- enough. Only a game still held in memory can be saved, and only one that
-- is over; a training game never is (R19). The seat is marked with the
-- account and the time of saving ('mAccountAt', 'pcGuestAccountAt'), which
-- the own history counts from ('sinceCreated', 'seatMarks'), so an account
-- created after the game sees it. A game of a series saves the series with
-- its finished games. Repeating it for the same account changes nothing.
-- Not a visit: no cookie, the session's 30 days do not start again (H3).
saveOwnGame :: Store -> Accounts -> Request -> IO (Int, Value)
saveOwnGame store ax req
  | not (jsonContent req) = pure (fromError BadContentType)
  | otherwise = do
      found <- sessionUser ax (requestSession req)
      body <- readJson req
      case (found, body) of
        (Nothing, _) -> pure (fromError NotLoggedIn)
        (Just a, Right b@(Just _))
          | Just gid <- textField "id" b, not (T.null gid) -> case textField "kind" b of
              Just "game" -> saveBotGame store a gid req
              Just "pvp" -> savePvpGame store a gid req
              _ -> pure bad
        _ -> pure bad
  where
    bad = fromError (BadRequest "expected {\"kind\": \"game\" or \"pvp\", \"id\": \"…\"}")

-- | The answer of a save: the own-history entry that now holds the game.
savedJson :: Text -> Text -> Value
savedJson kind i = object ["saved" .= object ["kind" .= kind, "id" .= i]]

-- | Whether a seat marked @mark@ at @at@ may be saved for account @a@:
-- @Right True@ to mark it, @Right False@ when it is that account's
-- already, 'SeatTaken' when another account holds it. A mark of the same
-- username set before the account was created is a deleted namesake's
-- ('sinceCreated') and counts as another account's.
seatFor :: PublicAccount -> Maybe Text -> UTCTime -> Either ApiError Bool
seatFor a mark at = case mark of
  Nothing -> Right True
  Just u
    | u == paUsername a && at >= truncateMs (paCreatedAt a) -> Right False
    | otherwise -> Left SeatTaken

-- | Saves a finished game against the bot ('saveOwnGame').
saveBotGame :: Store -> PublicAccount -> Text -> Request -> IO (Int, Value)
saveBotGame store a gid req = do
  now <- truncateMs <$> historyClock (stHistory store)
  st <- readMVar (stVar store)
  case Map.lookup gid (games st) of
    Nothing -> pure (fromError (NotFound "no such game"))
    Just cell -> do
      peek <- readMVar cell
      let seriesCell = grSeries (lvRecord peek) >>= \(sid, _) -> (,) sid <$> Map.lookup sid (series st)
      -- the series first (its lock, then each game's), as the series' own updates take them
      r <- case seriesCell of
        Nothing -> fmap (const (savedJson "game" gid)) <$> markGame now cell
        -- the proof first: without it nothing tells whether the series is in an account
        Just _ | not (proven (lvMeta peek)) -> pure (Left NotYourGame)
        Just (sid, scell) -> modifyMVar scell $ \ls -> do
          let sm = lvMeta ls
          case seriesSeat sm of
            Left e -> pure (ls, Left e)
            Right markSeries -> do
              g <- markGame now cell
              case g of
                Left e -> pure (ls, Left e)
                Right _ -> do
                  -- the series' other finished games, played by the same browser
                  forM_ (srGames (lvRecord ls)) $ \other -> when (other /= gid) $
                    forM_ (Map.lookup other (games st)) $ \c -> do
                      live <- readMVar c
                      when (isOver (lvRecord live) && mBrowser (lvMeta live) == mBrowser sm) (void (markGame now c))
                  let ls' = if markSeries then ls {lvMeta = sm {mAccount = Just user, mAccountAt = Just now}} else ls
                  when markSeries (recordMarkedAt (stHistory store) (now, now) (seriesEntry ls'))
                  pure (ls', Right (savedJson "series" sid))
      pure (either fromError (\v -> (200, v)) r)
  where
    user = paUsername a
    browser = lookup "X-Browser-Id" (requestHeaders req) >>= validBrowserId
    seriesSeat sm = seatFor a (mAccount sm) (ownMarkedAt sm)
    proven m = isJust browser && browser == mBrowser m
    -- one game under its lock: the checks, then the mark
    markGame now cell = modifyMVar cell $ \live@(Live g m) ->
      case check g m of
        Left e -> pure (live, Left e)
        Right False -> pure (live, Right ())
        Right True -> do
          let live' = Live g m {mAccount = Just user, mAccountAt = Just now}
          recordMarkedAt (stHistory store) (now, now) (gameEntry live')
          pure (live', Right ())
    check g m
      | grTraining g = Left TrainingNotSaved
      | not (isOver g) = Left ClaimNotOver
      | not (proven m) = Left NotYourGame
      | otherwise = seatFor a (mAccount m) (ownMarkedAt m)

-- | Saves one seat of a finished pvp game ('saveOwnGame'): the seat of the
-- request's seat token, never the other one.
savePvpGame :: Store -> PublicAccount -> Text -> Request -> IO (Int, Value)
savePvpGame store a gid req = do
  r <- withPvp store False gid $ \now0 c -> do
    let now = truncateMs now0
        g = pcGame c
        m = pcMeta c
        guestAt = fromMaybe (fromMaybe (mStartedAt m) (pgJoinedAt g)) (pcGuestAccountAt c)
    case P.roleOf (seatToken req) g of
      Nothing -> pure (Left NotYourGame)
      Just role
        | P.pvpResultJson g == Null -> pure (Left ClaimNotOver)
        | isNothing (pgGuest g) -> pure (Left (NotFound "this game was never played"))
        | otherwise -> do
            let (mark, at) = if role == Host then (mAccount m, ownMarkedAt m) else (pcGuestAccount c, guestAt)
            case seatFor a mark at of
              Left e -> pure (Left e)
              Right False -> pure (Right (c, ()))
              Right True -> do
                let c'
                      | role == Host = c {pcMeta = m {mAccount = Just (paUsername a), mAccountAt = Just now}}
                      | otherwise = c {pcGuestAccount = Just (paUsername a), pcGuestAccountAt = Just now}
                    m' = pcMeta c'
                    tGuest = fromMaybe (fromMaybe (mStartedAt m') (pgJoinedAt g)) (pcGuestAccountAt c')
                recordMarkedAt (stHistory store) (ownMarkedAt m', tGuest) (pvpEntry c')
                pure (Right (c', ()))
  pure (either fromError (const (200, savedJson "pvp" gid)) r)
-- | @POST /account/delete-request@ (#417): anyone asks for a named account
-- to be deleted. Content-Type must be JSON, as for the other account POSTs;
-- past that every request (a real account, an unknown or badly formed name,
-- a body that is not JSON, a request over a limit) answers the same @200@,
-- and not before 'deleteRequestFloor' has passed, so the time a disk write
-- takes does not tell a real account from an unknown one.
deleteRequest :: Accounts -> Request -> IO (Int, Value)
deleteRequest ax req
  | not (jsonContent req) = pure (fromError BadContentType)
  | otherwise = do
      started <- getMonotonicTime
      body <- readJson req
      requestDeletion ax (clientAddress ax req) (either (const Nothing) (textField "username") body)
      done <- getMonotonicTime
      let left = deleteRequestFloor - (done - started)
      when (left > 0) (threadDelay (ceiling (left * 1000000)))
      pure (200, object ["requested" .= True])

-- | The least time a deletion request's answer takes, in seconds (#417).
deleteRequestFloor :: Double
deleteRequestFloor = 0.05

-- | The network address of a request (#417), for the deletion requests'
-- limit only: never logged or saved. The connection's own address, unless
-- it comes from a trusted proxy ('trustsProxy': loopback, or
-- @--trusted-proxy@); then the last address of the last @X-Forwarded-For@
-- header, which that proxy added. An address a client wrote further left is
-- never believed.
clientAddress :: Accounts -> Request -> Text
clientAddress ax req
  | trustsProxy ax peer, Just fwd <- forwarded = fwd
  | otherwise = peer
  where
    peer = socketHost (show (remoteHost req))
    forwarded = case [v | (k, v) <- requestHeaders req, k == "X-Forwarded-For"] of
      [] -> Nothing
      vs -> case filter (not . T.null) (map T.strip (T.splitOn "," (decodeUtf8Lenient (last vs)))) of
        [] -> Nothing
        xs -> Just (T.take 64 (last xs))

-- | The host of a shown socket address: @1.2.3.4:5@ or @[::1]:5@.
socketHost :: String -> Text
socketHost s = T.pack $ case s of
  '[' : rest -> takeWhile (/= ']') rest
  _ -> takeWhile (/= ':') s

-- | @GET /account/history@ and @/account/history/{kind}/{id}@ (E54, H6-H8):
-- the session's own entries only; another account's, an unmarked or an
-- unknown entry, a pvp game the guest never joined, and any kind but
-- @game@, @series@ or @pvp@, answer the same @404@.
-- Not a visit (H3).
ownHistoryApi :: Store -> Accounts -> [Text] -> Request -> IO (Int, Value)
ownHistoryApi store ax rest req = do
  found <- sessionUser ax (requestSession req)
  case found of
    Nothing -> pure (fromError NotLoggedIn)
    Just a -> do
      let user = paUsername a
      case rest of
        [] -> case parseOwnQuery (queryString req) of
          Left e -> pure (fromError (BadRequest e))
          Right q -> do
            now <- historyClock h
            (\sums -> (200, ownEntryList now user q (sinceCreated user (paCreatedAt a) sums))) <$> summaries h
        [k, i]
          | Just kind <- parseKind k, kind `elem` ownKinds -> do
              d <- fetchOwnDetail h user (paCreatedAt a) (kind, i)
              case d of
                Nothing -> pure noEntry
                Just v -> do
                  countOpen ax user
                  pure (200, v)
        _ -> pure noEntry
  where
    h = stHistory store
    noEntry = notFound "no such entry"

setupJson :: SetupInfo -> Value
setupJson si =
  object
    [ "setupId" .= siId si
    , "username" .= siUsername si
    , "secret" .= base32Encode (siSecret si)
    , "otpauth" .= uri
    , "qr" .= maybe [] Qr.toRows (Qr.encode (encodeUtf8 uri))
    , "expiresAt" .= formatTimeMs (siExpires si)
    ]
  where
    uri = otpauthUri (siUsername si) (siSecret si)

-- | The admin's accounts (S13, S14), behind the admin token.
adminAccountsApi :: Store -> Accounts -> Method -> [Text] -> IO (Int, Value)
adminAccountsApi store ax m path = case path of
  [] | m == methodGet -> do
    -- #408: a username's entries from before its account was created are a deleted account's
    times <- ownEntryTimes <$> summaries (stHistory store)
    rows <- listAccounts ax (\u created -> length (filter (>= truncateMs created) (Map.findWithDefault [] u times)))
    pure (200, object ["accounts" .= map rowJson rows])
  [u, "reset"] | m == methodPost -> do
    r <- resetAccount ax u
    pure $ case r of
      Left e -> fromAccError e
      Right ri -> (200, object ["username" .= riUsername ri, "resetCode" .= riCode ri, "resetExpiresAt" .= formatTimeMs (riExpires ri)])
  [u, "delete"] | m == methodPost -> do
    -- #408: the same deletion as the player's; an unreadable account file is refused
    r <- adminDeleteAccount ax u (forgetPlayer store)
    pure $ either fromAccError (\name -> (200, object ["username" .= name, "deleted" .= True])) r
  [u, "reject-delete"] | m == methodPost -> do
    -- #417: the request goes, the account stays as it was
    r <- rejectDeleteRequest ax u
    pure $ either fromAccError (\name -> (200, object ["username" .= name, "deleteRequest" .= Null])) r
  _ -> pure (notFound "unknown API path")
  where
    rowJson r =
      object
        [ "username" .= arUsername r
        , "state" .= arState r
        , "createdAt" .= formatTimeMs (arCreatedAt r)
        , "lastSeenAt" .= fmap formatTimeMs (arLastSeenAt r)
        , "sessions" .= arSessions r
        , "storeGames" .= arStoreGames r
        , "historyGames" .= arHistoryGames r
        , "historyOpens" .= arHistoryOpens r
        , -- #417: a waiting deletion request, ready once it has waited 30 days
          "deleteRequest"
            .= fmap
              (\t -> object ["requestedAt" .= formatTimeMs t, "readyAt" .= formatTimeMs (addUTCTime deleteWaitSeconds t), "ready" .= arDeleteReady r])
              (arDeleteRequestedAt r)
        ]

-- | What deleting an account forgets outside the account file (#408):
-- a pending rematch proposal's marks of that account (so an acceptance
-- after the deletion marks nothing), then every mark, nickname and browser
-- id of it in the history, waiting for the disk ('forgetAccount').
forgetPlayer :: Store -> Text -> IO ()
forgetPlayer store user = do
  cells <- Map.elems . pvps <$> readMVar (stVar store)
  forM_ cells $ \cell -> modifyMVar_ cell $ \c -> pure c {pcProposer = strip <$> pcProposer c}
  -- E66-S03 (T13): the tournaments keep the results without the name
  now <- historyClock (stHistory store)
  leagues <- L.leagueCells (stLeagues store)
  forM_ leagues $ \cell -> modifyMVar_ cell $ \l -> do
    let l' = L.forgetUser now user l
    when (L.encodeLeague l' /= L.encodeLeague l) (L.saveLeague (stLeagues store) l')
    pure l'
  void (forgetAccount (stHistory store) user)
  where
    strip m
      | mAccount m == Just user = m {mAccount = Nothing, mBrowser = Nothing}
      | otherwise = m

-- | The Match resource (spec M1-M4), creator mode only.
matchApi :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
matchApi store m path req = case path of
  ["matches"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewMatch catalogueLevel of
      Left e -> pure (fromError e)
      Right nm -> do
        meta <- newMarks store req
        (\mr -> (201, matchJson (lvRecord mr))) <$> createMatch store meta nm
  ["matches", mid] | m == methodGet -> do
    r <- withMatch store False mid (\mr -> pure (Right (mr, mr)))
    pure (either fromError (\mr -> (200, matchJson mr)) r)
  ["matches", mid, "next"] | m == methodPost -> do
    r <- withMatch store True mid $ \mr -> fmap (\mr' -> (mr', mr')) <$> matchNextWith (thinker store) mr
    pure (either fromError (\mr -> (200, matchJson mr)) r)
  _ -> pure (notFound "unknown API path")

-- | The Series resource (spec H1-H3): a series of a player against a bot.
seriesApi :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
seriesApi store m path req = case path of
  ["series"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewSeries (levelResolver store) of
      Left e -> pure (fromError e)
      Right ns -> do
        meta <- playerMarks store req
        r <- createSeries store req meta ns
        pure (either fromError (\v -> (201, v)) r)
  ["series", sid] | m == methodGet -> do
    r <- withSeries store False sid $ \sr -> fmap (\gs -> (sr, seriesJson (lvRecord sr) (map lvRecord gs) [])) <$> seriesGames store (lvRecord sr)
    pure (either fromError (\v -> (200, v)) r)
  ["series", sid, "next"] | m == methodPost -> do
    r <- withSeries store True sid $ \lsr@(Live sr meta) -> do
      found <- seriesGames store sr
      case found of
        Left e -> pure (Left e)
        Right lgs
          | isJust (seriesWinner (srBestOf sr) (seriesWinners gs)) -> pure (Left SeriesOver)
          | any (isNothing . gameWinner) gs -> pure (Left GameNotOver)
          | otherwise -> do
              let i = length gs
              gm <- seriesGameMarks store req meta
              (g, b) <- create store (Just (srId sr, i)) gm (seriesGame sr i)
              let sr' = sr {srGames = srGames sr <> [grId (lvRecord g)]}
                  meta' = meta {mLastMoveAt = latestMove (map lvMeta (lgs <> [g]))}
              pure (Right (lsr {lvRecord = sr', lvMeta = meta'}, seriesJson sr' (gs <> [lvRecord g]) b))
          where
            gs = map lvRecord lgs
    pure (either fromError (\v -> (200, v)) r)
  _ -> pure (notFound "unknown API path")

-- | The NewGame of game @i@ of a series: the start alternates (R15).
seriesGame :: SeriesRecord -> Int -> NewGame
seriesGame sr i = NewGame (srSize sr) (srLevel sr) (if startsGame (srHumanFirst sr) i then Human else Bot) False

-- | Adds a series and starts its first game, the starting side drawn at
-- random (R15). The game inherits the series' marks (H2).
createSeries :: Store -> Request -> Meta -> NewSeries -> IO (Either ApiError Value)
createSeries store req meta ns = do
  let var = stVar store
  (sid, humanFirst) <- modifyMVar var $ \st -> do
    let (w, g1) = nextWord64 (gen st)
        (coin, g2) = nextWord64 g1
    pure (st {gen = g2}, (T.pack (pad16 (showHex w "")), coin .&. 1 == 0))
  let sr0 = SeriesRecord sid (nsBestOf ns) (nsSize ns) (nsLevel ns) humanFirst []
  gm <- seriesGameMarks store req meta
  (g, b) <- create store (Just (sid, 0)) gm (seriesGame sr0 0)
  let sr = sr0 {srGames = [grId (lvRecord g)]}
      live = Live sr meta {mLastMoveAt = mLastMoveAt (lvMeta g)}
  cell <- newMVar live
  modifyMVar_ var $ \st ->
    let (dropped, kept) = Seq.splitAt (max 0 (Seq.length (seriesOrder st) + 1 - maxGames)) (seriesOrder st)
     in pure st {series = Map.insert sid cell (foldr Map.delete (series st) dropped), seriesOrder = kept |> sid}
  remember store (seriesEntry live)
  pure (Right (seriesJson sr [lvRecord g] b))

-- | The games of a series, read from the game store; a dropped game makes
-- the whole series gone (spec SR4).
seriesGames :: Store -> SeriesRecord -> IO (Either ApiError [Live GameRecord])
seriesGames store sr = do
  st <- readMVar (stVar store)
  case traverse (`Map.lookup` games st) (srGames sr) of
    Nothing -> pure (Left (NotFound "the series is gone (a game of it was dropped)"))
    Just cells -> Right <$> mapM readMVar cells

-- | Runs an update on one series under its own lock; with @changes@ the
-- new state is recorded in the history.
withSeries :: Store -> Bool -> Text -> (Live SeriesRecord -> IO (Either ApiError (Live SeriesRecord, a))) -> IO (Either ApiError a)
withSeries store changes sid f = do
  found <- Map.lookup sid . series <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such series"))
    Just cell -> modifyMVar cell $ \sr -> do
      r <- f sr
      case r of
        Left e -> pure (sr, Left e)
        Right (sr', a) -> do
          if changes then remember store (seriesEntry sr') else pure ()
          pure (sr', Right a)

-- | The MatchSeries resource (spec B1-B2), creator mode only.
matchSeriesApi :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
matchSeriesApi store m path req = case path of
  ["match-series"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewMatchSeries catalogueLevel of
      Left e -> pure (fromError e)
      Right nms -> do
        meta <- newMarks store req
        (\v -> (201, v)) <$> createMatchSeries store meta nms
  ["match-series", sid] | m == methodGet -> do
    r <- withMatchSeries store False sid $ \ms -> fmap (\mrs -> (ms, matchSeriesJson (lvRecord ms) (map lvRecord mrs))) <$> seriesMatches store (lvRecord ms)
    pure (either fromError (\v -> (200, v)) r)
  ["match-series", sid, "next"] | m == methodPost -> do
    r <- withMatchSeries store True sid $ \(Live ms meta) -> do
      found <- seriesMatches store ms
      case found of
        Left e -> pure (Left e)
        Right lmrs
          | isJust (seriesWinner (msBestOf ms) (matchSeriesWinners ms mrs)) -> pure (Left SeriesOver)
          | any (not . matchOver) mrs -> pure (Left GameNotOver)
          | otherwise -> do
              (ms', mr) <- addSeriesMatch store meta ms
              let meta' = meta {mLastMoveAt = latestMove (map lvMeta (lmrs <> [mr]))}
              pure (Right (Live ms' meta', matchSeriesJson ms' (mrs <> [lvRecord mr])))
          where
            mrs = map lvRecord lmrs
    pure (either fromError (\v -> (200, v)) r)
  _ -> pure (notFound "unknown API path")

-- | Adds a bot series and its first match. Unless the body names a seed,
-- the seed is the series id read as hex (below 2^53), as for a match (B1).
createMatchSeries :: Store -> Meta -> NewMatchSeries -> IO Value
createMatchSeries store meta nms = do
  let var = stVar store
  w <- modifyMVar var $ \st -> let (w0, g1) = nextWord64 (gen st) in pure (st {gen = g1}, w0 .&. matchIdMask)
  let sid = T.pack (pad16 (showHex w ""))
      seed = maybe (fromIntegral w) id (nmsSeed nms)
      ms0 = MatchSeriesRecord sid (nmsBestOf nms) (nmsSize nms) (nmsBots nms) seed (firstBotOf seed) [] []
  (ms, mr) <- addSeriesMatch store meta ms0
  let live = Live ms meta
  cell <- newMVar live
  modifyMVar_ var $ \st ->
    let (dropped, kept) = Seq.splitAt (max 0 (Seq.length (matchSeriesOrder st) + 1 - maxGames)) (matchSeriesOrder st)
     in pure st {matchSeries = Map.insert sid cell (foldr Map.delete (matchSeries st) dropped), matchSeriesOrder = kept |> sid}
  remember store (matchSeriesEntry live)
  pure (matchSeriesJson ms [lvRecord mr])

-- | Starts the next match of a bot series: the seats alternate (R15), its
-- seed is @(seed + i) mod 2^53@ (B3), and it opens with the series' random
-- opening for game @i@ (R16, O1-O3). The match inherits the series' marks.
addSeriesMatch :: Store -> Meta -> MatchSeriesRecord -> IO (MatchSeriesRecord, Live MatchRecord)
addSeriesMatch store meta ms = do
  let i = length (msGames ms)
      (a, b) = msBots ms
      aFirst = startsGame (msFirstBot ms == 0) i
      nm = NewMatch (msSize ms) (if aFirst then a else b) (if aFirst then b else a) (Just ((msSeed ms + i) `mod` (fromIntegral matchIdMask + 1)))
      opening = seriesOpening (msSeed ms) i (msSize ms) (msOpenings ms)
  mm <- inherited store meta
  mr <- createMatchWith store mm nm (openMatch opening . (\m -> m {mrSeries = Just (msId ms, i)}))
  pure (ms {msGames = msGames ms <> [mrId (lvRecord mr)], msOpenings = msOpenings ms <> [opening]}, mr)

seriesMatches :: Store -> MatchSeriesRecord -> IO (Either ApiError [Live MatchRecord])
seriesMatches store ms = do
  st <- readMVar (stVar store)
  case traverse (`Map.lookup` matches st) (msGames ms) of
    Nothing -> pure (Left (NotFound "the series is gone (a match of it was dropped)"))
    Just cells -> Right <$> mapM readMVar cells

withMatchSeries :: Store -> Bool -> Text -> (Live MatchSeriesRecord -> IO (Either ApiError (Live MatchSeriesRecord, a))) -> IO (Either ApiError a)
withMatchSeries store changes sid f = do
  found <- Map.lookup sid . matchSeries <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such series"))
    Just cell -> modifyMVar cell $ \ms -> do
      r <- f ms
      case r of
        Left e -> pure (ms, Left e)
        Right (ms', a) -> do
          if changes then remember store (matchSeriesEntry ms') else pure ()
          pure (ms', Right a)

-- | The level of a NewGame or NewSeries body: the catalogue in creator mode,
-- otherwise a public level or a deprecated one (@Bot.newGameLevel@).
levelResolver :: Store -> String -> Maybe Level
levelResolver store = if isCreator store then catalogueLevel else newGameLevel

-- | Adds a match. Its id is a random 53-bit number in hex ('matchIdMask');
-- unless the body names a seed, the seed is that number, so the id alone
-- replays the match (M3). The oldest matches are dropped beyond 'maxGames'
-- (M4).
createMatch :: Store -> Meta -> NewMatch -> IO (Live MatchRecord)
createMatch store meta nm = createMatchWith store meta nm id

-- | 'createMatch', the new record passed through a function first (a
-- series match plays its random opening there).
createMatchWith :: Store -> Meta -> NewMatch -> (MatchRecord -> MatchRecord) -> IO (Live MatchRecord)
createMatchWith store meta nm f = do
  live <- modifyMVar (stVar store) $ \st -> do
    let (w0, g1) = nextWord64 (gen st)
        w = w0 .&. matchIdMask
        mid = T.pack (pad16 (showHex w ""))
        record' = Live (f (newMatch mid (maybe (fromIntegral w) id (nmSeed nm)) nm)) meta
        (dropped, kept) = Seq.splitAt (max 0 (Seq.length (matchOrder st) + 1 - maxGames)) (matchOrder st)
    cell <- newMVar record'
    let matches' = Map.insert mid cell (foldr Map.delete (matches st) dropped)
    pure (st {matches = matches', matchOrder = kept |> mid, gen = g1}, record')
  remember store (matchEntry live)
  pure live

-- | Runs an update on one match under its own lock: the bot thinks inside
-- it, so other games and matches keep answering (M2, R11d). With
-- @changes@ the new state is recorded in the history.
withMatch :: Store -> Bool -> Text -> (MatchRecord -> IO (Either ApiError (MatchRecord, a))) -> IO (Either ApiError a)
withMatch store changes mid f = do
  found <- Map.lookup mid . matches <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such match"))
    Just cell -> modifyMVar cell $ \(Live mr meta) -> do
      r <- f mr
      case r of
        Left e -> pure (Live mr meta, Left e)
        -- the move is played (and so thought) under the lock, not later
        Right (mr', a) -> length (mrPasses mr') `seq` length (mrLastMove mr') `seq` do
          meta' <- touched store (length (mrPasses mr)) (length (mrPasses mr')) meta
          let live = Live mr' meta'
          if changes then remember store (matchEntry live) else pure ()
          pure (live, Right a)

-- | A match id, and so its default seed, keeps 53 bits: the seed is exact
-- as a JSON number in a browser (2^53 - 1 is JavaScript's largest safe
-- integer) and non-negative, so the id read as hex is the seed (M3).
matchIdMask :: Word64
matchIdMask = 2 ^ (53 :: Int) - 1

pad16 :: String -> String
pad16 s = replicate (16 - length s) '0' <> s

-- | The JSON body; an empty body is 'Nothing'.
readJson :: Request -> IO (Either ApiError (Maybe Value))
readJson req = do
  raw <- consumeRequestBodyStrict req
  pure $
    if BL.null (BL.filter (`notElem` [9, 10, 13, 32]) raw)
      then Right Nothing
      else maybe (Left (BadRequest "the body is not valid JSON")) (Right . Just) (decode raw)

thinker :: Store -> Thinker
thinker = stThink

-- | The endpoints of one Game (@/api/v1/games/{id}…@).
gameApi :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
gameApi store m path req = case path of
  ["games", gid] | m == methodGet -> do
    found <- peekGame store gid
    pure (either fromError (\g -> (200, gameJson g [])) found)
  ["games", gid, "passes"] | m == methodPost -> do
    body <- readJson req
    now <- historyClock (stHistory store)
    case (,) <$> (body >>= parsePoint) <*> (body >>= parseHold) of
      Left e -> do
        exists <- peekGame store gid
        pure (either fromError (const (fromError e)) exists)
      Right (to, True) -> do
        -- a held pass (#440): the bot waits for the confirmation
        r <- withGame store gid (pure . fmap (\g' -> (g', g')) . holdPass now to)
        pure (either fromError (\g -> (200, gameJson g [])) r)
      Right (to, False) -> do
        r <- withGame store gid $ \g -> case humanPassOnly to g of
          Left e -> pure (Left e)
          Right g1 -> do
            (g2, b) <- botTurnWith (thinker store) g1
            pure (Right (g2, (g2, b)))
        pure (either fromError (\(g, b) -> (200, gameJson g b)) r)
  ["games", gid, "passes", "undo"] | m == methodPost -> do
    body <- readJson req
    case body >>= parsePendingCount of
      Left e -> pure (fromError e)
      Right n -> do
        r <- withGame store gid (pure . fmap (\g' -> (g', g')) . undoPass n)
        pure (either fromError (\g -> (200, gameJson g [])) r)
  ["games", gid, "confirm"] | m == methodPost -> do
    body <- readJson req
    case body >>= parsePendingCount of
      Left e -> pure (fromError e)
      Right n -> do
        r <- withGame store gid $ \g -> case confirmPass n g of
          Left e -> pure (Left e)
          Right g1 -> do
            (g2, b) <- botTurnWith (thinker store) g1
            pure (Right (g2, (g2, b)))
        pure (either fromError (\(g, b) -> (200, gameJson g b)) r)
  ["games", gid, "resign"] | m == methodPost -> do
    r <- withGame store gid (pure . fmap (\g' -> (g', g')) . resign)
    pure (either fromError (\g -> (200, gameJson g [])) r)
  ["games", gid, "takeback"] | m == methodPost -> do
    -- the body is ignored, as for resign (E61-S03)
    _ <- consumeRequestBodyStrict req
    r <- withGameNow store gid (pure . fmap (\g' -> (g', g')) . takeback)
    pure (either fromError (\g -> (200, gameJson g [])) r)
  _ -> pure (notFound "unknown API path")

-- | When a person's turn in a tournament game against a bot ends (T8): the
-- time limit counts from the start of the turn (the game's start, or the
-- bot's last move, or a held bounce further than any before, #440).
tourTurnDeadline :: Meta -> UTCTime
tourTurnDeadline meta = addUTCTime P.turnSeconds (fromMaybe (mStartedAt meta) (mLastMoveAt meta))

-- | Whether a game is a tournament game on the person's turn.
tourTurn :: Live GameRecord -> Bool
tourTurn (Live g meta) = isJust (mTournament meta) && not (isOver g) && R.toMove (grPosition g) == grHuman g

-- | The time limits of a tournament game against a bot (T8, #440): a held
-- finished move confirms itself one minute after it was finished (never
-- after the turn's end), and the bot answers it; a turn that runs out
-- otherwise loses the game, as a resignation. Anything else, and every game
-- outside a tournament, is left as it is.
expireTourGame :: Store -> Text -> IO ()
expireTourGame store gid = do
  found <- Map.lookup gid . games <$> readMVar (stVar store)
  forM_ found (expireTourCell store)

expireTourCell :: Store -> MVar (Live GameRecord) -> IO ()
expireTourCell store cell = do
  -- a cell held by a pass or the bot's thinking is skipped, never waited for:
  -- the request still answers 409 busy, and the 5 s loop moves on
  held <- tryReadMVar cell
  forM_ held $ \live -> when (tourTurn live) $ do
    now <- historyClock (stHistory store)
    let Live _ meta = live
        turnEnd = tourTurnDeadline meta
    _ <- withCell store True cell $ \g ->
      if
        | not (tourTurn (Live g meta)) -> pure (Left Busy)
        | pendingEnds (grHuman g) (grPending g), Just t <- confirmDeadline turnEnd (grPending g), now >= t -> case confirmPass Nothing g of
            Left e -> pure (Left e)
            Right g1 -> do
              (g2, _) <- botTurnWith (thinker store) g1
              pure (Right (g2, ()))
        | now >= turnEnd -> pure (fmap (\g' -> (g', ())) (resign g))
        | otherwise -> pure (Left Busy)
    pure ()

-- | Every tournament game against a bot: 'expireTourCell'. Runs with the
-- tournaments' bot games, every 5 s.
expireTourGames :: Store -> IO ()
expireTourGames store = do
  cells <- Map.elems . games <$> readMVar (stVar store)
  forM_ cells (expireTourCell store)

-- | The answer on a tournament game against a bot carries the server's
-- @now@, the person's @turnDeadline@ and the held move's @confirmDeadline@
-- (#441, #440; additive), so the page shows the same clock as in a game
-- between two people. Other games are answered as they are.
tagGameClock :: Store -> Text -> (Int, Value) -> IO (Int, Value)
tagGameClock store gid r@(code, v) = case v of
  Object o | code < 300 -> do
    found <- Map.lookup gid . games <$> readMVar (stVar store)
    case found of
      Nothing -> pure r
      Just cell -> tryReadMVar cell >>= \case
       Nothing -> pure r -- busy: answered without the clock, the next answer has it
       Just live@(Live g meta) ->
        if isNothing (mTournament meta)
          then pure r
          else do
            now <- historyClock (stHistory store)
            let on = tourTurn live
                turnEnd = tourTurnDeadline meta
                fields =
                  [ ("now", String (formatTimeMs now))
                  , ("turnDeadline", if on then String (formatTimeMs turnEnd) else Null)
                  , ("confirmDeadline", maybe Null (String . formatTimeMs) (if on then confirmDeadline turnEnd (grPending g) else Nothing))
                  ]
            pure (code, Object (foldr (\(k, x) -> KeyMap.insert k x) o fields))
  _ -> pure r

-- | Adds a game; when the bot moves first, it thinks under the new game's
-- own lock, after the store's lock is released. If its thinking fails, the
-- game is dropped again, so no game is left waiting for a bot that never
-- moves. The game enters the history once its first state is settled.
create :: Store -> Maybe (Text, Int) -> Meta -> NewGame -> IO (Live GameRecord, [PassRecord])
create store tag meta ng = do
  let var = stVar store
  (gid, cell) <- modifyMVar var $ \st -> do
    let (w, g1) = nextWord64 (gen st)
        (seed, g2) = nextInt g1
        gid = T.pack (pad16 (showHex w ""))
        record' = Live ((newRecord gid seed ng) {grSeries = tag}) meta
        (dropped, kept) = Seq.splitAt (max 0 (Seq.length (order st) + 1 - maxGames)) (order st)
    cell <- newMVar record'
    let games' = Map.insert gid cell (foldr Map.delete (games st) dropped)
    pure (st {games = games', order = kept |> gid, gen = g2}, (gid, cell))
  r <-
    withCell store True cell (\g -> do (g', b) <- botTurnWith (thinker store) g; pure (Right (g', b)))
      `X.onException` modifyMVar_ var (\st -> pure st {games = Map.delete gid (games st), order = Seq.filter (/= gid) (order st)})
  live <- readMVar cell
  pure (live, either (const []) id r)

-- | Runs an update on one game, atomically under that game's lock, and
-- records the new state in the history. The bot thinks inside it, so a
-- second request on the same game waits for the first, while other games
-- are answered at once (R11d).
withGame :: Store -> Text -> (GameRecord -> IO (Either ApiError (GameRecord, a))) -> IO (Either ApiError a)
withGame store gid f = do
  found <- Map.lookup gid . games <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such game"))
    Just cell -> withCell store True cell f

-- | 'withGame' without waiting: @409 busy@ when a request on the game holds
-- its lock (a pass the bot answers, E61-S03).
withGameNow :: Store -> Text -> (GameRecord -> IO (Either ApiError (GameRecord, a))) -> IO (Either ApiError a)
withGameNow store gid f = do
  found <- Map.lookup gid . games <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such game"))
    Just cell -> X.mask $ \restore -> do
      taken <- tryTakeMVar cell
      case taken of
        Nothing -> pure (Left Busy)
        Just live -> do
          (live', r) <- restore (updateCell store True f live) `X.onException` putMVar cell live
          putMVar cell live'
          pure r

-- | The game as it is, after any update in progress on it (under its lock).
peekGame :: Store -> Text -> IO (Either ApiError GameRecord)
peekGame store gid = do
  found <- Map.lookup gid . games <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such game"))
    Just cell -> withCell store False cell (\g -> pure (Right (g, g)))

withCell :: Store -> Bool -> MVar (Live GameRecord) -> (GameRecord -> IO (Either ApiError (GameRecord, a))) -> IO (Either ApiError a)
withCell store changes cell f = modifyMVar cell (updateCell store changes f)

-- | One update of a game held under its lock. A training game is never
-- recorded: it lives in memory only, never in the data directory, an own
-- history or the admin view (E61-S02, R19).
updateCell :: Store -> Bool -> (GameRecord -> IO (Either ApiError (GameRecord, a))) -> Live GameRecord -> IO (Live GameRecord, Either ApiError a)
updateCell store changes f (Live g meta) = do
  r <- f g
  case r of
    Left e -> pure (Live g meta, Left e)
    Right (g', a) -> a `seq` g' `seq` do
      -- A held bounce further than any before restarts a tournament turn, as in
      -- person vs person (P21, #440); take-back and redo never do.
      let further = isJust (mTournament meta) && pnReach (grPending g') > pnReach (grPending g) && not (pendingEnds (grHuman g') (grPending g'))
      meta' <- touched store (length (grPasses g)) (length (grPasses g') + fromEnum further) meta
      let live = Live g' meta'
      when (changes && not (grTraining g')) (remember store (gameEntry live))
      pure (live, Right a)

-- Static files ---------------------------------------------------------------------

serveFile :: FilePath -> [Text] -> IO Response
serveFile webDir segments
  | any unsafe segments = pure missing
  | otherwise = do
      let rel = case filter (not . T.null) segments of
            [] -> ["index.html"]
            s -> s
          path = foldl (</>) webDir (map T.unpack rel)
      ok <- doesFileExist path
      pure $
        if ok
          then responseFile status200 [(hContentType, mimeType path), (hCacheControl, "no-cache")] path Nothing
          else missing
  where
    unsafe s = T.isPrefixOf "." s || T.any (\c -> c == '/' || c == '\\' || c == '\0') s || not (T.all allowed s)
    allowed c = isAlphaNum c || c `elem` ("-_." :: String)
    missing = responseLBS status404 [(hContentType, "text/plain; charset=utf-8")] "not found"

-- | The @Content-Type@ of a served file, by its extension.
mimeType :: FilePath -> BC.ByteString
mimeType p = case takeExtension p of
  ".html" -> "text/html; charset=utf-8"
  ".js" -> "text/javascript; charset=utf-8"
  ".mjs" -> "text/javascript; charset=utf-8"
  ".css" -> "text/css; charset=utf-8"
  ".json" -> "application/json; charset=utf-8"
  ".svg" -> "image/svg+xml"
  ".png" -> "image/png"
  ".ico" -> "image/x-icon"
  ".woff2" -> "font/woff2"
  ".woff" -> "font/woff"
  ".ttf" -> "font/ttf"
  ".txt" -> "text/plain; charset=utf-8"
  -- the browser engine (E59-S06): streaming compilation needs this type
  ".wasm" -> "application/wasm"
  _ -> "application/octet-stream"

-- Person against person (E52) -------------------------------------------------------

-- | A live PvP game with its history marks: the host's start request in the
-- meta (with the host's account mark, E54 H14), the guest's browser id and
-- account mark from the join (H-PvP2, H14).
data PvpCell = PvpCell
  { pcGame :: !PvpGame
  , pcMeta :: !Meta
  , pcGuestBrowser :: !(Maybe Text)
  , pcGuestAccount :: !(Maybe Text)
  , pcGuestAccountAt :: !(Maybe UTCTime)
  -- ^ when the guest saved the finished game to their account (#415)
  , pcProposer :: !(Maybe Meta)
  -- ^ the marks of the pending rematch proposal's own request (#395, R-11):
  -- its browser id, admin mark and account mark go to the proposer's seat of
  -- the new game
  }

pvpEntry :: PvpCell -> Entry
pvpEntry (PvpCell g m gb ga gat _) =
  Entry (pgId g) m . BPvp $
    PvpDoc
      { pdSize = pgSize g
      , pdHost = pgHost g
      , pdGuest = pgGuest g
      , pdHostSeat = pgHostSeat g
      , pdGuestBrowser = gb
      , pdJoinedAt = pgJoinedAt g
      , pdPasses = P.pvpPassesJson g
      , pdResult = P.pvpResultJson g
      , pdGuestAccount = ga
      , pdGuestAccountAt = gat
      }

-- | 128 bits from the operating system's random source as 32 lowercase hex
-- characters: a game id or a seat token (P2, P3). Not the store's SplitMix
-- generator, which is predictable from its outputs.
randomHex :: IO ByteString
randomHex = do
  bytes <- withBinaryFile "/dev/urandom" ReadMode (`BS.hGet` 16)
  if BS.length bytes /= 16
    then ioError (userError "short read from /dev/urandom")
    else pure (BC.pack (concatMap hex2 (BS.unpack bytes)))
  where
    hex2 b = let s = showHex b "" in if length s < 2 then '0' : s else s

-- | A fresh join code candidate from the operating system's random source
-- ('P.codeFromBytes': rejection sampling, no modulo bias). 16 bytes give 6
-- characters except with a vanishing chance; then it reads again.
randomCode :: IO Text
randomCode = do
  bytes <- withBinaryFile "/dev/urandom" ReadMode (`BS.hGet` 16)
  if BS.length bytes /= 16
    then ioError (userError "short read from /dev/urandom")
    else maybe randomCode pure (P.codeFromBytes bytes)

seatToken :: Request -> Maybe ByteString
seatToken req = lookup "X-Seat-Token" (requestHeaders req)

-- | The PvpGame resource (spec E52, @/api/v1/pvp@), with creator mode on or
-- off. Every request on a game first ends it if a time limit has passed
-- (P23).
pvpApi :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
pvpApi store m path req = do
  r <- pvpApiWith store m path req
  case path of
    gid : _ | gid /= "code" -> tagTournament store gid r
    _ -> pure r

-- | A tournament's PvP game is joined from the tournament only, and has no
-- rematch (T7): the given error for it.
noTournament :: ApiError -> PvpCell -> Either ApiError ()
noTournament e c = if isJust (mTournament (pcMeta c)) then Left e else Right ()

-- | The answer on a tournament's PvP game carries @tournament@ (additive)
-- and never a join code or its QR code (T7).
tagTournament :: Store -> Text -> (Int, Value) -> IO (Int, Value)
tagTournament store gid r@(code, v) = case v of
  Object o | code < 300 -> do
    found <- Map.lookup gid . pvps <$> readMVar (stVar store)
    tag <- maybe (pure Nothing) (fmap (mTournament . pcMeta) . readMVar) found
    pure $ case tag of
      Nothing -> r
      Just (tid, n) -> (code, Object (KeyMap.insert "tournament" (object ["id" .= tid, "match" .= n]) (KeyMap.insert "code" Null (KeyMap.delete "qr" o))))
  _ -> pure r

pvpApiWith :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
pvpApiWith store m path req = case path of
  [] | m == methodPost -> do
    body <- readJson req
    case body >>= \b -> mapM_ (noTrainingField "a game between two people") b >> P.parseNewPvp b of
      Left e -> pure (fromError e)
      Right (size, nick, linkBase) -> do
        -- the host's seat is marked by the create's own session (H14)
        meta <- playerMarks store req
        now <- clock
        token <- randomHex
        g <- createPvp store meta (\gid jc -> P.newPvp gid jc token now size nick linkBase)
        pure (201, P.pvpJson now (Just Host) (Just token) g)
  ["code", raw] | m == methodGet -> do
    -- a typed join code resolves to its game while the invite is open
    found <- case P.normaliseCode raw of
      Nothing -> pure Nothing
      Just jc -> Map.lookup jc . pvpCodes <$> readMVar (stVar store)
    case found of
      Nothing -> pure (notFound "no game with this code")
      Just gid -> do
        r <- withPvp store False gid $ \now c -> pure $ do
          P.joinable (pcGame c)
          Right (c, P.pvpJson now Nothing Nothing (pcGame c))
        pure (either fromError (\v -> (200, v)) r)
  [gid] | m == methodGet -> do
    r <- withPvp store False gid $ \now c -> pure (Right (c, P.pvpJson now (P.roleOf (seatToken req) (pcGame c)) Nothing (pcGame c)))
    pure (either fromError (\v -> (200, v)) r)
  [gid, "join"] | m == methodPost -> do
    body <- readJson req
    -- the guest's seat is marked by the join's own session (H14)
    guestAccount <- tickedUser store req
    token <- randomHex
    coin <- modifyMVar (stVar store) $ \st -> let (w, g1) = nextWord64 (gen st) in pure (st {gen = g1}, w .&. 1 == 0)
    r <- withPvp store True gid $ \now c -> case noTournament NotYourSeat c >> P.joinable (pcGame c) >> body >>= P.parseJoin >>= \nick -> P.joinPvp now coin token nick (pcGame c) of
      Left e -> pure (Left e)
      Right g' -> do
        let meta = pcMeta c
            c' =
              c
                { pcGame = g'
                , pcMeta = meta {mAdmin = mAdmin meta || isAdmin store req}
                , pcGuestBrowser = lookup "X-Browser-Id" (requestHeaders req) >>= validBrowserId
                , pcGuestAccount = guestAccount
                , pcGuestAccountAt = Nothing
                }
        pure (Right (c', P.pvpJson now (Just Guest) (Just token) g'))
    pure (either fromError (\v -> (200, v)) r)
  [gid, "passes"] | m == methodPost -> do
    body <- readJson req
    r <- withPvp store True gid $ \now c -> case P.roleOf (seatToken req) (pcGame c) of
      Nothing -> pure (Left NotYourSeat)
      you -> case (,) <$> (body >>= parsePoint) <*> (body >>= parseHold) of
        Left e -> pure (Left e)
        Right (to, hold) -> case (if hold then P.pvpHold else P.pvpPass) now (seatToken req) to (pcGame c) of
          Left e -> pure (Left e)
          Right g' -> pure (Right (pvpMoved now c g', P.pvpJson now you Nothing g'))
    pure (either fromError (\v -> (200, v)) r)
  [gid, "passes", "undo"] | m == methodPost -> do
    body <- readJson req
    r <- withPvp store False gid $ \now c -> case body >>= parsePendingCount of
      Left e -> pure (Left e)
      Right n -> case P.pvpUndo (seatToken req) n (pcGame c) of
        Left e -> pure (Left e)
        Right g' -> pure (Right (c {pcGame = g'}, P.pvpJson now (P.roleOf (seatToken req) g') Nothing g'))
    pure (either fromError (\v -> (200, v)) r)
  [gid, "confirm"] | m == methodPost -> do
    body <- readJson req
    r <- withPvp store True gid $ \now c -> case body >>= parsePendingCount of
      Left e -> pure (Left e)
      Right n -> case P.pvpConfirm now (seatToken req) n (pcGame c) of
        Left e -> pure (Left e)
        Right g' -> pure (Right (pvpMoved now c g', P.pvpJson now (P.roleOf (seatToken req) g') Nothing g'))
    pure (either fromError (\v -> (200, v)) r)
  [gid, "rematch"] | m == methodPost -> do
    -- this seat's marks come from this request only (E54 H14, R-11)
    marks <- playerMarks store req
    r <- withPvp store False gid $ \now c -> case noTournament NoRematch c >> P.rematchMove (seatToken req) (pcGame c) of
      Left e -> pure (Left e)
      Right (role, P.Again) -> pure (Right (c, P.pvpRematchJson now role (pcGame c)))
      Right (role, P.Propose) -> do
        let g' = P.proposeRematch now role (pcGame c)
        pure (Right (c {pcGame = g', pcProposer = Just marks}, P.pvpRematchJson now role g'))
      Right (role, P.Accept) -> do
        -- under this game's lock, so two answers at once start one game (R-5)
        started <- startRematch store now role marks c
        pure $ case started of
          Nothing -> Left (NotFound "no such game")
          Just g' -> Right (c {pcGame = g', pcProposer = Nothing}, P.pvpRematchJson now role g')
    pure (either fromError (\v -> (200, v)) r)
  [gid, "rematch", "cancel"] | m == methodPost -> do
    r <- withPvp store False gid $ \now c -> case P.cancelRematch (seatToken req) (pcGame c) of
      Left e -> pure (Left e)
      Right g' -> pure (Right (c {pcGame = g', pcProposer = Nothing}, P.pvpJson now (P.roleOf (seatToken req) g') Nothing g'))
    pure (either fromError (\v -> (200, v)) r)
  [gid, "resign"] | m == methodPost -> do
    r <- withPvp store True gid $ \now c -> case P.pvpResign (seatToken req) (pcGame c) of
      Left e -> pure (Left e)
      Right g' -> pure (Right (c {pcGame = g'}, P.pvpJson now (P.roleOf (seatToken req) g') Nothing g'))
    pure (either fromError (\v -> (200, v)) r)
  _ -> pure (notFound "unknown API path")
  where
    clock = historyClock (stHistory store)

-- | Starts the agreed rematch of the finished game in @c@ (#395, R-3, R-8):
-- a new live game with new seat tokens and no join code, entered in the
-- history at once. The accepter's seat is marked by @marks@, its own
-- request, and the proposer's by the proposal's ('pcProposer'), never one by
-- the other's (R-11). The finished game is kept from the 'maxGames' drop, so
-- the proposer can still read the agreement. Returns the finished game with
-- the rematch agreed, or 'Nothing' (nothing started) when the finished game
-- was dropped from the store meanwhile: the proposer could never read the
-- agreement, so the accepter is told the game is gone (404).
startRematch :: Store -> UTCTime -> Role -> Meta -> PvpCell -> IO (Maybe PvpGame)
startRematch store now accepter marks c = do
  newId <- decodeUtf8Lenient <$> randomHex
  hostTok <- randomHex
  guestTok <- randomHex
  let old = pcGame c
      proposer = fromMaybe (newMeta now False Nothing) (pcProposer c)
      (hostM, guestM) = if accepter == Host then (marks, proposer) else (proposer, marks)
      meta =
        (newMeta now (mAdmin (pcMeta c) || mAdmin hostM || mAdmin guestM) (mBrowser hostM))
          {mAccount = mAccount hostM}
      cell0 = PvpCell (P.rematchGame newId now hostTok guestTok old) meta (mBrowser guestM) (mAccount guestM) Nothing Nothing
  cell <- newMVar cell0
  added <- addPvp store [pgId old] newId Nothing cell
  if not added
    then pure Nothing
    else do
      -- a seat of a deleted account stays forgotten in the next game (#408)
      inheritForget (stHistory store) (KPvp, pgId old) (KPvp, newId)
      -- each seat as marked by its own request, read before now (#408)
      recordMarkedAt (stHistory store) (mStartedAt hostM, mStartedAt guestM) (pvpEntry cell0)
      pure (Just (P.agreeRematch accepter newId hostTok guestTok old))

-- | Puts a live PvP game in the store, with its join code if any; the oldest
-- games but @keep@ are dropped beyond 'maxGames' (P10), their codes with
-- them. 'False' (and nothing changed) when a live game holds the code, or
-- a game in @keep@ is no longer live.
addPvp :: Store -> [Text] -> Text -> Maybe Text -> MVar PvpCell -> IO Bool
addPvp store keep gid code cell = modifyMVar (stVar store) $ \st ->
  if maybe False (`Map.member` pvpCodes st) code || any (`Map.notMember` pvps st) keep
    then pure (st, False)
    else
      let order = pvpOrder st
          excess = max 0 (Seq.length order + 1 - maxGames)
          gone = take excess (filter (`notElem` keep) (toList order))
       in pure
            ( st
                { pvps = Map.insert gid cell (foldr Map.delete (pvps st) gone)
                , pvpOrder = Seq.filter (`notElem` gone) order |> gid
                , pvpCodes = maybe id (`Map.insert` gid) code (Map.filter (`notElem` gone) (pvpCodes st))
                }
            , True
            )

-- | Adds a PvP game with a fresh id and a join code no live game holds
-- (drawn again on a collision); the oldest games are dropped beyond
-- 'maxGames' (P10), their codes with them. It enters the history at once
-- (H-PvP1).
createPvp :: Store -> Meta -> (Text -> Text -> PvpGame) -> IO PvpGame
createPvp store meta mk = do
  gid <- decodeUtf8Lenient <$> randomHex
  let attempt = do
        jc <- randomCode
        let cell0 = PvpCell (mk gid jc) meta Nothing Nothing Nothing Nothing
        cell <- newMVar cell0
        added <- addPvp store [] gid (Just jc) cell
        if added then pure cell0 else attempt
  cell0 <- attempt
  remember store (pvpEntry cell0)
  pure (pcGame cell0)

-- | Runs a request on one PvP game under its own lock (R11d), at the
-- history clock's @now@. The game is first ended if a time limit has passed
-- (P23); that end is recorded even when the request is then refused. An
-- accepted change is recorded too when @changes@ is set (a GET, polled every
-- 2 s, records nothing of its own).
withPvp :: Store -> Bool -> Text -> (UTCTime -> PvpCell -> IO (Either ApiError (PvpCell, a))) -> IO (Either ApiError a)
withPvp store changes gid f = do
  found <- Map.lookup gid . pvps <$> readMVar (stVar store)
  case found of
    Nothing -> pure (Left (NotFound "no such game"))
    Just cell -> modifyMVar cell $ \c0 -> do
      now <- historyClock (stHistory store)
      c1 <- expireCell store now c0
      r <- f now c1
      case r of
        Left e -> pure (c1, Left e)
        Right (c2, a) -> do
          when changes (remember store (pvpEntry c2))
          pure (c2, Right a)

-- | The cell after a change of the game at @now@: a pass that entered the
-- game marks the last move (a held one does not, #440).
pvpMoved :: UTCTime -> PvpCell -> PvpGame -> PvpCell
pvpMoved now c g'
  | length (pgPasses g') /= length (pgPasses (pcGame c)) = c {pcGame = g', pcMeta = (pcMeta c) {mLastMoveAt = Just (truncateMs now)}}
  | otherwise = c {pcGame = g'}

-- | Ends the game if a limit has passed by @now@, recording the end; a held
-- finished move that confirms itself (#440) is recorded too.
expireCell :: Store -> UTCTime -> PvpCell -> IO PvpCell
expireCell store now c = do
  let g' = P.expire now (pcGame c)
      c' = pvpMoved now c g'
  if pgEnd g' /= pgEnd (pcGame c) || length (pgPasses g') /= length (pgPasses (pcGame c))
    then remember store (pvpEntry c') >> pure c'
    else -- a lapsed rematch proposal (R-6) changes nothing saved
      pure c'

-- | Ends every live PvP game whose limit has passed (P23). It runs before
-- every admin request and every 'pvpSweepSeconds'.
sweepPvp :: Store -> IO ()
sweepPvp store = do
  cells <- Map.elems . pvps <$> readMVar (stVar store)
  now <- historyClock (stHistory store)
  forM_ cells $ \cell -> modifyMVar_ cell (expireCell store now)

pvpSweepSeconds :: Int
pvpSweepSeconds = 30

-- | Runs 'sweepPvp' every 'pvpSweepSeconds', for ever (P23).
pvpSweepLoop :: Store -> IO ()
pvpSweepLoop store = forever $ do
  threadDelay (pvpSweepSeconds * 1000000)
  void (X.try (sweepPvp store) :: IO (Either X.IOException ()))

-- Tournaments (E64-E66) -------------------------------------------------------------

-- | The tournament account of a session's account (T13): the username and
-- the account's creation time.
accountOf :: PublicAccount -> L.Account
accountOf a = (paUsername a, truncateMs (paCreatedAt a))

-- | The Tournament resource (@docs/api.md@ › Tournaments), with accounts on.
-- Every @POST@ needs JSON and a session; a read is never a visit (H3).
leagueApi :: Store -> Accounts -> Method -> [Text] -> Request -> IO (Int, Value)
leagueApi store ax m path req = case path of
  [] | m == methodGet -> do
    found <- viewer
    case found of
      Nothing -> pure (fromError NotLoggedIn)
      Just acc -> do
        cells <- L.leagueCells ls
        now <- clock
        mine <- fmap catMaybes . forM cells $ \cell -> do
          l0 <- readMVar cell
          if L.involves acc l0 then Just <$> refreshCell store now cell else pure Nothing
        pure (200, object ["tournaments" .= map (L.summaryJson acc) (sortOn (Down . L.leCreatedAt) mine)])
  [] | m == methodPost -> posting $ \acc body -> case L.parseNewLeague (isJust . levelById . T.unpack) body of
    Left e -> pure (fromError e)
    Right nl -> do
      lid <- decodeUtf8Lenient <$> randomHex
      now <- clock
      let l = L.newLeague lid now acc nl
      -- the count and the insert under one lock, so two creates at once cannot both pass
      ok <- L.insertLeagueIf ls (\others -> length (filter (\o -> L.createdBy acc o && L.isActive o) others) < L.maxActiveCreated) l
      pure (if ok then (201, L.leagueJson now (Just acc) l) else fromError TooManyTournaments)
  [lid] | m == methodGet -> do
    acc <- viewer
    r <- withLeague store lid $ \now l -> pure (Right (l, L.leagueJson now acc l))
    pure (either fromError (\v -> (200, v)) r)
  [lid, "join"] | m == methodPost -> posting $ \acc body -> do
    r <- withLeague store lid $ \now l -> pure $ do
      name <- case body of
        Just (Object o) | Just (String t) <- KeyMap.lookup "name" o, Just n <- P.validNickname t -> Right n
        _ -> Left BadNickname
      l' <- L.signUp acc name l
      Right (l', L.leagueJson now (Just acc) l')
    pure (either fromError (\v -> (200, v)) r)
  [lid, "start"] | m == methodPost -> posting $ \acc _ -> do
    seed <- modifyMVar (stVar store) $ \st -> let (w, g1) = nextInt (gen st) in pure (st {gen = g1}, w)
    r <- withLeague store lid $ \now l -> pure ((\l' -> (l', L.leagueJson now (Just acc) l')) <$> L.startLeague now seed acc l)
    pure (either fromError (\v -> (200, v)) r)
  [lid, "matches", k, "play"]
    | m == methodPost
    , Just n <- readMaybe (T.unpack k) -> posting $ \acc _ -> do
        -- the account store is read before the tournament's lock is taken: an
        -- account deletion holds the accounts' lock while it takes every
        -- tournament's ('forgetPlayer'), so the other order would deadlock
        marks <- playerMarks store req
        r <- withLeague store lid $ \now l -> playMatch store req marks now acc n l
        pure (either fromError (\v -> (200, v)) r)
  _ -> pure (notFound "unknown API path")
  where
    ls = stLeagues store
    clock = historyClock (stHistory store)
    viewer = fmap accountOf <$> sessionUser ax (requestSession req)
    posting :: (L.Account -> Maybe Value -> IO (Int, Value)) -> IO (Int, Value)
    posting f
      | not (jsonContent req) = pure (fromError BadContentType)
      | otherwise = do
          body <- readJson req
          found <- viewer
          case (found, body) of
            (Nothing, _) -> pure (fromError NotLoggedIn)
            (_, Left e) -> pure (fromError e)
            (Just acc, Right b) -> f acc b

-- | Runs a request on one tournament under its own lock, after bringing it
-- up to date ('refreshLeague'); a changed tournament is saved.
withLeague :: Store -> Text -> (UTCTime -> L.League -> IO (Either ApiError (L.League, a))) -> IO (Either ApiError a)
withLeague store lid f = do
  found <- L.lookupLeague (stLeagues store) lid
  case found of
    Nothing -> pure (Left (NotFound "no such tournament"))
    Just cell -> modifyMVar cell $ \l0 -> do
      now <- historyClock (stHistory store)
      l1 <- refreshLeague store now l0
      r <- f now l1
      let (l2, out) = either (\e -> (l1, Left e)) (\(l', a) -> (l', Right a)) r
      when (L.encodeLeague l2 /= L.encodeLeague l0) (L.saveLeague (stLeagues store) l2)
      pure (l2, out)

-- | 'refreshLeague' on a tournament's cell, saved when changed.
refreshCell :: Store -> UTCTime -> MVar L.League -> IO L.League
refreshCell store now cell = modifyMVar cell $ \l0 -> do
  l1 <- refreshLeague store now l0
  when (L.encodeLeague l1 /= L.encodeLeague l0) (L.saveLeague (stLeagues store) l1)
  pure (l1, l1)

-- | Brings each game on into the tournament (E65): a finished game counts
-- (R25), a game no longer in memory or an expired invite is cut (T7, T12),
-- a person who left a game against a bot for 'P.turnSeconds' on their turn
-- loses it (T8). Then 'L.settle'.
refreshLeague :: Store -> UTCTime -> L.League -> IO L.League
refreshLeague store now l0 = L.settle now <$> foldM step l0 (zip [0 ..] (L.leMatches l0))
  where
    step l (k, mt) = case L.maLive mt of
      Nothing -> pure l
      Just g -> do
        st <- readMVar (stVar store)
        let person = fromMaybe (L.maA mt) (L.lgBy g)
        case L.lgKind g of
          L.LGame -> case Map.lookup (L.lgGame g) (games st) of
            Nothing -> pure (L.cutGame k l)
            Just cell -> do
              gr <- modifyMVar cell $ \lv@(Live gr meta) ->
                -- a held finished move is confirmed by 'expireTourCell' instead (#440)
                if not (isOver gr) && R.toMove (grPosition gr) == grHuman gr && idle meta && not (pendingEnds (grHuman gr) (grPending gr))
                  then case resign gr of
                    Right gr' -> do
                      let lv' = Live gr' meta
                      remember store (gameEntry lv')
                      pure (lv', gr')
                    Left _ -> pure (lv, gr)
                  else pure (lv, gr)
              pure $ case gameWinner gr of
                Nothing -> l
                Just Human -> L.endGame k person l
                Just Bot -> L.endGame k (L.opponentOf mt person) l
          L.LPvp -> case Map.lookup (L.lgGame g) (pvps st) of
            Nothing -> pure (L.cutGame k l)
            Just cell -> do
              c <- modifyMVar cell $ \c0 -> do
                c1 <- expireCell store now c0
                pure (c1, c1)
              let pg = pcGame c
              pure $ case P.pvpState pg of
                P.Expired -> L.cutGame k l
                P.Waiting -> L.setWaiting k True l
                P.On -> L.setWaiting k False l
                P.Over -> case pvpWinner pg of
                  Nothing -> L.cutGame k l
                  Just seat
                    | Just seat == P.seatOfRole pg Host -> L.endGame k person l
                    | otherwise -> L.endGame k (L.opponentOf mt person) l
          -- an empty id: the worker reserved it and is creating the match
          L.LMatch -> pure (if T.null (L.lgGame g) || Map.member (L.lgGame g) (matches st) then l else L.cutGame k l)
    idle meta = now >= addUTCTime P.turnSeconds (fromMaybe (mStartedAt meta) (mLastMoveAt meta))

-- | The seat that won a finished PvP game.
pvpWinner :: PvpGame -> Maybe Player
pvpWinner pg = case pgEnd pg of
  Just (P.Resigned s) -> Just (Bd.other s)
  Just (P.TimedOut s) -> Just (Bd.other s)
  Just P.InviteExpired -> Nothing
  Nothing -> Bd.winner <$> R.ending (pgPosition pg)

-- | @POST …/matches/{no}/play@ (E65-S01, S02, S04): the game of the match to
-- play now, started or joined when there is none for this person yet.
playMatch :: Store -> Request -> Meta -> UTCTime -> L.Account -> Int -> L.League -> IO (Either ApiError (L.League, Value))
playMatch store req marks now acc k l = case L.playable now acc k l of
  Left e -> pure (Left e)
  Right (p, mt) -> do
    let o = L.opponentOf mt p
        size = L.sSize (L.leSettings l)
        tag = Just (L.leId l, k)
        nameOf i = case L.leContestants l !! i of
          L.Person _ _ (Just n) -> n
          _ -> deletedNickname
        answer l' game = Right (l', object ["tournament" .= L.leagueJson now (Just acc) l', "game" .= game])
        gameRef gid = object ["kind" .= ("game" :: Text), "id" .= gid]
        pvpRef gid tok = object ["kind" .= ("pvp" :: Text), "id" .= gid, "seatToken" .= decodeUtf8Lenient tok]
    case L.maLive mt of
      Just g | L.lgKind g == L.LGame -> pure (answer l (gameRef (L.lgGame g)))
      Just g | L.lgKind g == L.LPvp -> do
        found <- Map.lookup (L.lgGame g) . pvps <$> readMVar (stVar store)
        case found of
          Nothing -> pure (Left (NotFound "no such game"))
          Just cell -> do
            token <- randomHex
            -- 'playerMarks' read the account only when its box is ticked (H14)
            let guestAccount = mAccount marks
            r <- modifyMVar cell $ \c -> do
              let pg = pcGame c
              if L.lgBy g == Just p
                then pure (c, Right (pgHostToken pg))
                else case pgGuestToken pg of
                  Just t -> pure (c, Right t)
                  Nothing -> case P.joinPvp now (L.lgBy g == Just (L.starterOf mt)) token (nameOf p) pg of
                    Left e -> pure (c, Left e)
                    Right pg' -> do
                      let meta = pcMeta c
                          c' =
                            c
                              { pcGame = pg'
                              , pcMeta = meta {mAdmin = mAdmin meta || isAdmin store req}
                              , pcGuestBrowser = lookup "X-Browser-Id" (requestHeaders req) >>= validBrowserId
                              , pcGuestAccount = guestAccount
                              , pcGuestAccountAt = Nothing
                              }
                      remember store (pvpEntry c')
                      pure (c', Right token)
            pure $ case r of
              Left e -> Left e
              Right t -> answer (L.setWaiting k False l) (pvpRef (L.lgGame g) t)
      Just _ -> pure (Left MatchClosed)
      Nothing -> do
        let meta = marks {mTournament = tag}
        case L.leContestants l !! o of
          L.BotC lv -> case levelById (T.unpack lv) of
            Nothing -> pure (Left (NotFound "the bot's level is gone"))
            Just level -> do
              (g, _) <- create store Nothing meta (NewGame size level (if L.starterOf mt == p then Human else Bot) False)
              let gid = grId (lvRecord g)
              pure (answer (L.beginGame k (L.LiveGame L.LGame gid (Just p) False) l) (gameRef gid))
          _ -> do
            token <- randomHex
            gid <- decodeUtf8Lenient <$> randomHex
            let cell0 = PvpCell (P.newPvp gid "" token now size (nameOf p) Nothing) meta Nothing Nothing Nothing Nothing
            cell <- newMVar cell0
            added <- addPvp store [] gid Nothing cell
            if not added
              then pure (Left (NotFound "no such game"))
              else do
                remember store (pvpEntry cell0)
                pure (answer (L.beginGame k (L.LiveGame L.LPvp gid (Just p) True) l) (pvpRef gid token))

-- | Brings every tournament up to date ('refreshLeague'), and deletes one
-- three years after it ended (T16). It runs every 'pvpSweepSeconds'.
leagueSweep :: Store -> IO ()
leagueSweep store = do
  cells <- L.leagueCells (stLeagues store)
  now <- historyClock (stHistory store)
  forM_ cells $ \cell -> do
    l <- refreshCell store now cell
    let gone = case L.lePhase l of
          L.Ended _ _ at -> expired now at
          L.Cancelled at -> expired now at
          _ -> False
    when gone (L.dropLeague (stLeagues store) (L.leId l))

-- | Plays every bot-against-bot game due now, one at a time (T9): a
-- running tournament before its end, a match of two bots with no result and
-- no game on. Each game is an ordinary match in the history, opened with
-- the seeded random passes of a bot series (R16). No tournament's lock is
-- held while the bots think.
leagueBotGames :: Store -> IO ()
leagueBotGames store = do
  cells <- L.leagueCells (stLeagues store)
  now <- historyClock (stHistory store)
  due <- fmap concat . forM cells $ \cell -> do
    l <- readMVar cell
    pure [(cell, k) | (k, mt) <- zip [0 ..] (L.leMatches l), botDue now l mt]
  -- each due match once a round, so one that keeps failing starves no other
  played <- or <$> mapM (uncurry (playBotGame store)) due
  when played (leagueBotGames store)

botDue :: UTCTime -> L.League -> L.Match -> Bool
botDue now l mt = case L.lePhase l of
  L.Running _ end -> now < end && L.isBotMatch l mt && isNothing (L.maResult mt) && isNothing (L.maLive mt)
  _ -> False

-- | One bot-against-bot game of match @k@; 'False' when it could not be
-- played (the next round tries again). The match is reserved under the
-- tournament's lock before anything is created; a failure or an exception
-- cuts the game, so the match is due again.
playBotGame :: Store -> MVar L.League -> Int -> IO Bool
playBotGame store cell k = do
  now <- historyClock (stHistory store)
  reserved <- modifyMVar cell $ \l ->
    let mt = L.leMatches l !! k
     in if botDue now l mt
          then pure (L.beginGame k (L.LiveGame L.LMatch "" Nothing False) l, Just (l, mt))
          else pure (l, Nothing)
  case reserved of
    Nothing -> pure False
    Just (l, mt) -> do
      let size = L.sSize (L.leSettings l)
          i = L.gameIndex mt
          first = L.starterOf mt
          second = L.opponentOf mt first
          levelOf c = case L.leContestants l !! c of
            L.BotC lv -> levelById (T.unpack lv)
            _ -> Nothing
      final <- X.try $ case (levelOf first, levelOf second) of
        (Just a, Just b) -> do
          let meta = (newMeta now False Nothing) {mTournament = Just (L.leId l, k)}
              nm = NewMatch size a b (Just ((L.maSeed mt + i) `mod` (fromIntegral matchIdMask + 1)))
          mr <- createMatchWith store meta nm (openMatch (seriesOpening (L.maSeed mt) i size []))
          let mid = mrId (lvRecord mr)
          modifyMVar_ cell (pure . L.setLiveGame k mid)
          playOut mid
        _ -> pure Nothing
      let w = either (\(_ :: X.SomeException) -> Nothing) id final
      modifyMVar_ cell $ \l1 -> do
        now' <- historyClock (stHistory store)
        let ours = fmap L.lgKind (L.maLive (L.leMatches l1 !! k)) == Just L.LMatch
            l2 = case w of
              Just win | ours -> L.endGame k (if win == First then first else second) l1
              _ | ours -> L.cutGame k l1
              _ -> l1
            l3 = L.settle now' l2
        when (L.encodeLeague l3 /= L.encodeLeague l1) (L.saveLeague (stLeagues store) l3)
        pure l3
      pure (isJust w)
  where
    playOut mid = do
      r <- withMatch store True mid $ \mr ->
        if matchOver mr
          then pure (Right (mr, mr))
          else fmap (\mr' -> (mr', mr')) <$> matchNextWith (thinker store) mr
      case r of
        Left _ -> pure Nothing
        Right mr
          | matchOver mr -> pure (matchWinner mr)
          | otherwise -> playOut mid

-- | The tournaments' background work, for ever: the bot games every 5 s in
-- their own thread, the sweep every 'pvpSweepSeconds'.
leagueLoop :: Store -> IO ()
leagueLoop store = do
  _ <- forkIO . forever $ do
    threadDelay 5000000
    void (X.try (expireTourGames store) :: IO (Either X.SomeException ()))
    void (X.try (leagueBotGames store) :: IO (Either X.SomeException ()))
  forever $ do
    threadDelay (pvpSweepSeconds * 1000000)
    void (X.try (leagueSweep store) :: IO (Either X.SomeException ()))
