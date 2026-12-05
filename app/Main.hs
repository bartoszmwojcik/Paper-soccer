-- | @paper-soccer-server [--port N] [--host H] [--web DIR] [--creator] [--version]@
--
-- Serves the frontend in DIR (default @web@) and the game API
-- (@docs/api.md@). The port also comes from the @PORT@ environment variable;
-- the default is 8080 on 127.0.0.1. @--creator@ turns on creator mode: the
-- bot catalogue in new games and bot-against-bot matches (off by default;
-- a catalogue bot may think up to 60 s per move). @--version@ prints the
-- package version and exits.
module Main (main) where

import Data.String (fromString)
import Data.Version (showVersion)
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setHost, setPort, setTimeout)
import PaperSoccer.Server (app, newStore)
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
  }

parseArgs :: Options -> [String] -> Either String Options
parseArgs o args = case args of
  [] -> Right o
  "--port" : v : rest | Just p <- readMaybe v -> parseArgs o {optPort = p} rest
  "--host" : v : rest -> parseArgs o {optHost = v} rest
  "--web" : v : rest -> parseArgs o {optWeb = v} rest
  "--creator" : rest -> parseArgs o {optCreator = True} rest
  a : _ -> Left ("unknown or incomplete option: " <> a)

main :: IO ()
main = do
  envPort <- lookupEnv "PORT"
  let defaults = Options (maybe 8080 id (envPort >>= readMaybe)) "127.0.0.1" "web" False
  args <- getArgs
  if "--version" `elem` args
    then putStrLn ("paper-soccer-server " <> showVersion version) >> exitSuccess
    else pure ()
  case parseArgs defaults args of
    Left err -> do
      hPutStrLn stderr (err <> "\nusage: paper-soccer-server [--port N] [--host H] [--web DIR] [--creator] [--version]")
      exitFailure
    Right o -> do
      store <- newStore (optCreator o)
      hPutStrLn stderr ("paper-soccer-server on http://" <> optHost o <> ":" <> show (optPort o) <> " serving " <> optWeb o <> (if optCreator o then ", creator mode on" else ""))
      -- a catalogue bot may think up to 60 s, past warp's default 30 s
      let timeoutS = if optCreator o then 90 else 30
      runSettings (setTimeout timeoutS (setHost (fromString (optHost o)) (setPort (optPort o) defaultSettings))) (app store (optWeb o))
