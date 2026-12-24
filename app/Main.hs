-- | @paper-soccer-server [--port N] [--host H] [--web DIR] [--creator]
-- [--data-dir DIR] [--admin-token-file FILE] [--book FILE] [--version]@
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
-- plays without it. @--version@ prints the package version and exits.
module Main (main) where

import Control.Concurrent (forkIO)
import Data.String (fromString)
import Data.Time (getCurrentTime)
import Data.Version (showVersion)
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setHost, setPort, setTimeout)
import PaperSoccer.History (openHistory, prepareDataDir, retentionLoop)
import PaperSoccer.Server (StoreConfig (..), app, bookThinker, loadAdminToken, newStoreFrom, pvpSweepLoop, serverThinker, startBook)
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
  a : _ -> Left ("unknown or incomplete option: " <> a)

usage :: String
usage = "usage: paper-soccer-server [--port N] [--host H] [--web DIR] [--creator] [--data-dir DIR] [--admin-token-file FILE] [--book FILE] [--version]"

-- | Stops the server before it listens (H5, H10).
orDie :: Either String a -> IO a
orDie = either (\err -> hPutStrLn stderr ("paper-soccer-server: " <> err) >> exitFailure) pure

main :: IO ()
main = do
  envPort <- lookupEnv "PORT"
  let defaults = Options (maybe 8080 id (envPort >>= readMaybe)) "127.0.0.1" "web" False Nothing Nothing Nothing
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
      store <- newStoreFrom (StoreConfig (optCreator o) (bookThinker book (serverThinker (optCreator o))) history token)
      -- PvP games past their time limits end within 30 s (E52, P23)
      _ <- forkIO (pvpSweepLoop store)
      hPutStrLn stderr $
        "paper-soccer-server on http://" <> optHost o <> ":" <> show (optPort o) <> " serving " <> optWeb o
          <> (if optCreator o then ", creator mode on" else "")
          <> maybe "" (", history saved in " <>) (optDataDir o)
          <> maybe "" (const ", admin endpoints on") token
      -- a catalogue bot may think up to 60 s, past warp's default 30 s
      let timeoutS = if optCreator o then 90 else 30
      runSettings (setTimeout timeoutS (setHost (fromString (optHost o)) (setPort (optPort o) defaultSettings))) (app store (optWeb o))
