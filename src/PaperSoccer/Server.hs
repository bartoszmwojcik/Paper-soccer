{-# LANGUAGE OverloadedStrings #-}

-- | The HTTP layer: the JSON API of @docs/api.md@ under @/api/v1@, and the
-- frontend files from a directory (@web/@ by default) for every other GET.
-- Games live in memory only.
module PaperSoccer.Server
  ( Store
  , newStore
  , app
  , maxGames
  ) where

import Control.Concurrent.MVar (MVar, modifyMVar, newMVar)
import Data.Aeson (Value, decode, encode)
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Char (isAlphaNum)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Sequence (Seq, (|>))
import Data.Sequence qualified as Seq
import Data.Text (Text)
import Data.Text qualified as T
import Network.HTTP.Types
import Network.Wai
import Numeric (showHex)
import PaperSoccer.Api
import System.Directory (doesFileExist)
import System.FilePath (takeExtension, (</>))
import System.Random.SplitMix (SMGen, initSMGen, nextInt, nextWord64)

data Games = Games
  { games :: Map Text GameRecord
  , order :: Seq Text
  -- ^ oldest first, to drop games beyond 'maxGames'
  , gen :: SMGen
  }

newtype Store = Store (MVar Games)

-- | Live games kept in memory; the oldest are dropped beyond this.
maxGames :: Int
maxGames = 1000

newStore :: IO Store
newStore = do
  g <- initSMGen
  Store <$> newMVar (Games Map.empty Seq.empty g)

-- | The application, serving the frontend from the given directory.
app :: Store -> FilePath -> Application
app store webDir req respond = case pathInfo req of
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
jsonResponse code v =
  responseLBS
    (mkStatus code "")
    [(hContentType, "application/json; charset=utf-8"), (hCacheControl, "no-store")]
    (encode v)

api :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
api store m path req = case path of
  ["config"] | m == methodGet -> pure (200, configJson)
  ["games"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewGame of
      Left e -> pure (fromError e)
      Right ng -> do
        (g, botMove) <- create store ng
        pure (201, gameJson g botMove)
  ["games", gid] | m == methodGet -> do
    found <- withGame store gid (\g -> Right (g, (g, [])))
    pure (either fromError (\(g, b) -> (200, gameJson g b)) found)
  ["games", gid, "passes"] | m == methodPost -> do
    body <- readJson req
    case body >>= parsePoint of
      Left e -> do
        exists <- withGame store gid (\g -> Right (g, ()))
        pure (either fromError (const (fromError e)) exists)
      Right to -> do
        r <- withGame store gid (\g -> fmap (\(g', b) -> (g', (g', b))) (humanPass to g))
        pure (either fromError (\(g, b) -> (200, gameJson g b)) r)
  ["games", gid, "resign"] | m == methodPost -> do
    r <- withGame store gid (fmap (\g' -> (g', g')) . resign)
    pure (either fromError (\g -> (200, gameJson g [])) r)
  _ -> pure (notFound "unknown API path")

-- | The JSON body; an empty body is 'Nothing'.
readJson :: Request -> IO (Either ApiError (Maybe Value))
readJson req = do
  raw <- consumeRequestBodyStrict req
  pure $
    if BL.null (BL.filter (`notElem` [9, 10, 13, 32]) raw)
      then Right Nothing
      else maybe (Left (BadRequest "the body is not valid JSON")) (Right . Just) (decode raw)

create :: Store -> NewGame -> IO (GameRecord, [PassRecord])
create (Store var) ng = modifyMVar var $ \st -> do
  let (w, g1) = nextWord64 (gen st)
      (seed, g2) = nextInt g1
      gid = T.pack (pad (showHex w ""))
      (record, botMove) = startGame gid seed ng
      (dropped, kept) = Seq.splitAt (max 0 (Seq.length (order st) + 1 - maxGames)) (order st)
      games' = Map.insert gid record (foldr Map.delete (games st) dropped)
  pure (st {games = games', order = kept |> gid, gen = g2}, (record, botMove))
  where
    pad s = replicate (16 - length s) '0' <> s

-- | Runs an update on one game, atomically. The bot thinks inside it, so a
-- second request on the same game waits for the first.
withGame :: Store -> Text -> (GameRecord -> Either ApiError (GameRecord, a)) -> IO (Either ApiError a)
withGame (Store var) gid f = modifyMVar var $ \st -> case Map.lookup gid (games st) of
  Nothing -> pure (st, Left (NotFound "no such game"))
  Just g -> case f g of
    Left e -> pure (st, Left e)
    Right (g', a) -> do
      let st' = st {games = Map.insert gid g' (games st)}
      a `seq` g' `seq` pure (st', Right a)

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
  _ -> "application/octet-stream"
