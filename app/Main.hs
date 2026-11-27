-- | @paper-soccer-server [--port N] [--host H] [--web DIR]@
--
-- Serves the frontend in DIR (default @web@) and the game API
-- (@docs/api.md@). The port also comes from the @PORT@ environment variable;
-- the default is 8080 on 127.0.0.1.
module Main (main) where

import Data.String (fromString)
import Network.Wai.Handler.Warp (defaultSettings, runSettings, setHost, setPort)
import PaperSoccer.Server (app, newStore)
import System.Environment (getArgs, lookupEnv)
import System.Exit (exitFailure)
import System.IO (hPutStrLn, stderr)
import Text.Read (readMaybe)

data Options = Options
  { optPort :: Int
  , optHost :: String
  , optWeb :: FilePath
  }

parseArgs :: Options -> [String] -> Either String Options
parseArgs o args = case args of
  [] -> Right o
  "--port" : v : rest | Just p <- readMaybe v -> parseArgs o {optPort = p} rest
  "--host" : v : rest -> parseArgs o {optHost = v} rest
  "--web" : v : rest -> parseArgs o {optWeb = v} rest
  a : _ -> Left ("unknown or incomplete option: " <> a)

main :: IO ()
main = do
  envPort <- lookupEnv "PORT"
  let defaults = Options (maybe 8080 id (envPort >>= readMaybe)) "127.0.0.1" "web"
  args <- getArgs
  case parseArgs defaults args of
    Left err -> do
      hPutStrLn stderr (err <> "\nusage: paper-soccer-server [--port N] [--host H] [--web DIR]")
      exitFailure
    Right o -> do
      store <- newStore
      hPutStrLn stderr ("paper-soccer-server on http://" <> optHost o <> ":" <> show (optPort o) <> " serving " <> optWeb o)
      runSettings (setHost (fromString (optHost o)) (setPort (optPort o) defaultSettings)) (app store (optWeb o))
