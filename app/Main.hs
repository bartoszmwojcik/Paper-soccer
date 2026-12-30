-- | @paper-soccer-server [--port N] [--host H] [--web DIR] [--creator]
-- [--data-dir DIR] [--admin-token-file FILE] [--accounts-key-file FILE]
-- [--operator-file FILE] [--trusted-proxy ADDR]... [--book FILE] [--version]@
--
-- Serves the frontend in DIR (default @web@) and the game API
-- (@docs/api.md@). The port also comes from the @PORT@ environment variable;
-- the default is 8080 on 127.0.0.1. @--creator@ turns on creator mode: the
-- bot catalogue in new games and bot-against-bot matches (off by default;
-- a catalogue bot may think up to 60 s per move). @--data-dir DIR@ saves
-- every game, series and match under @DIR/entries@ and loads them back as
-- history at start (spec @.ai/specs/2026-12-07-admin-view.md@, H5-H9).
-- @--admin-token-file FILE@ reads the admin token, which opens the admin
-- endpoints (H10-H12). @--book FILE@ reads level 5's opening book
-- ("PaperSoccer.Book", E50-S02) at start: in a book position level 5 plays
-- the book's move. A missing or corrupt file logs a warning and level 5
-- plays without it. @--accounts-key-file FILE@ (with @--data-dir@) turns
-- accounts and login on (E53, spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@, L1): the file holds the
-- 64-hex-character key that encrypts the code secrets in @DIR/accounts@.
-- @--operator-file FILE@ reads who runs the site for the privacy page
-- (#408): JSON @{"name": "…", "contact": "…", "backupDays": N}@
-- (@backupDays@ optional), kept out of the repository. A bad file stops the
-- server; with accounts on and no such file the server warns at start and
-- the page says the operator has given no contact.
-- @--trusted-proxy ADDR@ (repeatable) names a reverse proxy, besides
-- loopback, whose @X-Forwarded-For@ is believed for the deletion requests'
-- per-address limit (#417); connections from anywhere else count by their
-- own address.
-- @--version@ prints the package version and exits. When DIR holds
-- @engine/engine-wasm.wasm@ at start (built by @wasm/build.sh@), the config
-- reports the browser engine as served (@Config.engine@, E59-S06). When DIR
-- holds @build.json@ at start (written when packing a release or deploying,
-- #411), the config reports the installed version (@Config.build@); a
-- malformed file is a warning and no version is shown.
module Main (main) where

import Control.Concurrent (forkIO)
import Data.String (fromString)
import Data.Text qualified as T
import Data.Time (getCurrentTime)
import Data.Version (showVersion)
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setHost, setPort, setTimeout)
import PaperSoccer.Account (AccountsConfig (..), openAccounts, trustProxies)
import PaperSoccer.History (openHistory, prepareDataDir, retentionLoop)
import PaperSoccer.Server (Build (..), StoreConfig (..), app, bookThinker, startTournaments, findBuild, findEngine, loadAccountsKey, loadAdminToken, loadOperator, newStoreFrom, pvpSweepLoop, serverThinker, startBook, withAccounts, withBuild, withEngine, withOperator)
import PaperSoccer.Totp (randomBytes)
import Paths_paper_soccer (version)
import System.Environment (getArgs, lookupEnv)
import System.Exit (exitFailure, exitSuccess)
import System.IO (hPutStrLn, stderr)
import Text.Read (readMaybe)

data Options = Options
  { optPort :: Int
  , optHost :: String
  , optWeb :: FilePath
  , optCreator :: Bool
  , optDataDir :: Maybe FilePath
  , optTokenFile :: Maybe FilePath
  , optBook :: Maybe FilePath
  , optAccountsKey :: Maybe FilePath
  , optOperator :: Maybe FilePath
  , optTrusted :: [T.Text]
  }

parseArgs :: Options -> [String] -> Either String Options
parseArgs o args = case args of
  [] -> Right o
  "--port" : v : rest | Just p <- readMaybe v -> parseArgs o {optPort = p} rest
  "--host" : v : rest -> parseArgs o {optHost = v} rest
  "--web" : v : rest -> parseArgs o {optWeb = v} rest
  "--creator" : rest -> parseArgs o {optCreator = True} rest
  "--data-dir" : v : rest -> parseArgs o {optDataDir = Just v} rest
  "--admin-token-file" : v : rest -> parseArgs o {optTokenFile = Just v} rest
  "--book" : v : rest -> parseArgs o {optBook = Just v} rest
  "--accounts-key-file" : v : rest -> parseArgs o {optAccountsKey = Just v} rest
  "--operator-file" : v : rest -> parseArgs o {optOperator = Just v} rest
  "--trusted-proxy" : v : rest -> parseArgs o {optTrusted = optTrusted o <> [T.pack v]} rest
  a : _ -> Left ("unknown or incomplete option: " <> a)

usage :: String
usage = "usage: paper-soccer-server [--port N] [--host H] [--web DIR] [--creator] [--data-dir DIR] [--admin-token-file FILE] [--accounts-key-file FILE] [--operator-file FILE] [--trusted-proxy ADDR]... [--book FILE] [--version]"

-- | Stops the server before it listens (H5, H10).
orDie :: Either String a -> IO a
orDie = either (\err -> hPutStrLn stderr ("paper-soccer-server: " <> err) >> exitFailure) pure

main :: IO ()
main = do
  envPort <- lookupEnv "PORT"
  let defaults = Options (maybe 8080 id (envPort >>= readMaybe)) "127.0.0.1" "web" False Nothing Nothing Nothing Nothing Nothing []
  args <- getArgs
  if "--version" `elem` args
    then putStrLn ("paper-soccer-server " <> showVersion version) >> exitSuccess
    else pure ()
  case parseArgs defaults args of
    Left err -> do
      hPutStrLn stderr (err <> "\n" <> usage)
      exitFailure
    Right o -> do
      token <- maybe (pure Nothing) (fmap Just . (orDie =<<) . loadAdminToken) (optTokenFile o)
      mapM_ (\dir -> prepareDataDir dir >>= orDie) (optDataDir o)
      history <- openHistory (optDataDir o) getCurrentTime
      -- the retention pass ran after loading; then every 6 hours (V10)
      mapM_ (const (forkIO (retentionLoop history))) (optDataDir o)
      (book, bookLog) <- startBook (optBook o)
      mapM_ (hPutStrLn stderr . ("paper-soccer-server: " <>)) bookLog
      -- accounts need the data directory and the key (E53, L1)
      accounts <- case (optAccountsKey o, optDataDir o) of
        (Nothing, _) -> pure Nothing
        (Just _, Nothing) -> orDie (Left "--accounts-key-file needs --data-dir")
        (Just keyFile, Just dir) -> do
          key <- loadAccountsKey keyFile >>= orDie
          (ax, logs) <- openAccounts (AccountsConfig dir key getCurrentTime randomBytes) >>= orDie
          mapM_ (hPutStrLn stderr . ("paper-soccer-server: " <>)) logs
          pure (Just (trustProxies (optTrusted o) ax))
      -- the privacy page's operator (#408): never in the repository
      operator <- maybe (pure Nothing) (fmap Just . (orDie =<<) . loadOperator) (optOperator o)
      case (accounts, operator) of
        (Just _, Nothing) -> hPutStrLn stderr "paper-soccer-server: warning: accounts are on but no --operator-file was given; the privacy page says the operator has given no contact"
        _ -> pure ()
      store0 <- newStoreFrom (StoreConfig (optCreator o) (bookThinker book (serverThinker (optCreator o))) history token)
      -- the browser engine is looked for once, at start (E59-S06)
      engine <- findEngine (optWeb o)
      -- the installed version (#411): DIR/build.json, written when packing or deploying
      build <- findBuild (optWeb o) >>= either (\e -> hPutStrLn stderr ("paper-soccer-server: warning: " <> e) >> pure Nothing) pure
      -- E64-E66: the tournaments of the data directory (T12), with their worker and sweep (T9)
      store <- startTournaments (optDataDir o) (withBuild build (maybe id withOperator operator (withEngine engine (maybe store0 (`withAccounts` store0) accounts))))
      -- PvP games past their time limits end within 30 s (E52, P23)
      _ <- forkIO (pvpSweepLoop store)
      hPutStrLn stderr $
        "paper-soccer-server on http://" <> optHost o <> ":" <> show (optPort o) <> " serving " <> optWeb o
          <> (if optCreator o then ", creator mode on" else "")
          <> maybe "" (", history saved in " <>) (optDataDir o)
          <> maybe "" (const ", admin endpoints on") token
          <> maybe "" (const ", accounts on") accounts
          <> (if engine then ", browser engine served" else ", no browser engine (web/engine/engine-wasm.wasm not built)")
          <> maybe ", version unknown (no build.json)" (\b -> ", version " <> maybe ("commit " <> T.unpack (buildCommit b)) (("v" <>) . T.unpack) (buildVersion b)) build
      -- a catalogue bot may think up to 60 s, past warp's default 30 s
      let timeoutS = if optCreator o then 90 else 30
      runSettings (setTimeout timeoutS (setHost (fromString (optHost o)) (setPort (optPort o) defaultSettings))) (app store (optWeb o))
