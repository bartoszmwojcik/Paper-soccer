{-# LANGUAGE OverloadedStrings #-}

-- | The HTTP layer: the JSON API of @docs/api.md@ under @/api/v1@, and the
-- frontend files from a directory (@web/@ by default) for every other GET.
-- Games and matches live in memory only. Creator mode (@--creator@, spec
-- @.ai/specs/2026-11-29-creator-mode-bot-catalogue.md@) adds the bot
-- catalogue to the config and new games, and the Match resource; with it off
-- the match paths answer 404.
module PaperSoccer.Server
  ( Store
  , newStore
  , newStoreWith
  , newCreatorStoreWith
  , app
  , maxGames
  ) where

import Control.Concurrent.MVar (MVar, modifyMVar, modifyMVar_, newMVar, readMVar)
import Control.Exception qualified as X
import Data.Aeson (Value, decode, encode)
import Data.Bits ((.&.))
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Char (isAlphaNum)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Sequence (Seq, (|>))
import Data.Sequence qualified as Seq
import Data.Text (Text)
import Data.Text qualified as T
import Data.Word (Word64)
import Network.HTTP.Types
import Network.Wai
import Numeric (showHex)
import PaperSoccer.Api
import PaperSoccer.Bot (chooseMoveTimed, levelById)
import PaperSoccer.Creator (creatorThink, creatorWallMs)
import PaperSoccer.Ladder (catalogueLevel)
import System.Directory (doesFileExist)
import System.FilePath (takeExtension, (</>))
import System.Random.SplitMix (SMGen, initSMGen, nextInt, nextWord64)

-- | Each game has its own lock, so the bot thinking in one game does not
-- hold up requests for any other (R11d). The store's lock is held only to
-- find, add or drop a game.
data Games = Games
  { games :: Map Text (MVar GameRecord)
  , order :: Seq Text
  -- ^ oldest first, to drop games beyond 'maxGames'
  , matches :: Map Text (MVar MatchRecord)
  , matchOrder :: Seq Text
  -- ^ oldest first, dropped on the same rule ('maxGames')
  , gen :: SMGen
  }

-- | The games and matches, the thinker, and whether creator mode is on.
data Store = Store (MVar Games) Thinker Bool

-- | Live games kept in memory; the oldest are dropped beyond this.
maxGames :: Int
maxGames = 1000

-- | The server's store: the bot thinks with the clock. With creator mode on
-- (the flag), a catalogue bot that is not a public level plays by its counts
-- under the 60 s wall ('creatorThink').
newStore :: Bool -> IO Store
newStore creator
  | creator = newCreatorStoreWith (creatorThink creatorWallMs)
  | otherwise = newStoreWith chooseMoveTimed

-- | A store with creator mode off whose bot picks moves with the given
-- thinker (tests use 'pureThinker' for deterministic answers).
newStoreWith :: Thinker -> IO Store
newStoreWith = newStoreMode False

-- | 'newStoreWith' with creator mode on.
newCreatorStoreWith :: Thinker -> IO Store
newCreatorStoreWith = newStoreMode True

newStoreMode :: Bool -> Thinker -> IO Store
newStoreMode creator think = do
  g <- initSMGen
  var <- newMVar (Games Map.empty Seq.empty Map.empty Seq.empty g)
  pure (Store var think creator)

isCreator :: Store -> Bool
isCreator (Store _ _ c) = c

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
  ["config"] | m == methodGet -> pure (200, configJsonWith (isCreator store))
  ["games"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewGameWith (if isCreator store then catalogueLevel else levelById) of
      Left e -> pure (fromError e)
      Right ng -> do
        (g, botMove) <- create store ng
        pure (201, gameJson g botMove)
  ["games", gid] | m == methodGet -> do
    found <- withGame store gid (\g -> pure (Right (g, (g, []))))
    pure (either fromError (\(g, b) -> (200, gameJson g b)) found)
  ["games", gid, "passes"] | m == methodPost -> do
    body <- readJson req
    case body >>= parsePoint of
      Left e -> do
        exists <- withGame store gid (\g -> pure (Right (g, ())))
        pure (either fromError (const (fromError e)) exists)
      Right to -> do
        r <- withGame store gid $ \g -> case humanPassOnly to g of
          Left e -> pure (Left e)
          Right g1 -> do
            (g2, b) <- botTurnWith (thinker store) g1
            pure (Right (g2, (g2, b)))
        pure (either fromError (\(g, b) -> (200, gameJson g b)) r)
  ["games", gid, "resign"] | m == methodPost -> do
    r <- withGame store gid (pure . fmap (\g' -> (g', g')) . resign)
    pure (either fromError (\g -> (200, gameJson g [])) r)
  "matches" : _ | isCreator store -> matchApi store m path req
  _ -> pure (notFound "unknown API path")

-- | The Match resource (spec M1-M4), creator mode only.
matchApi :: Store -> Method -> [Text] -> Request -> IO (Int, Value)
matchApi store m path req = case path of
  ["matches"] | m == methodPost -> do
    body <- readJson req
    case body >>= parseNewMatch catalogueLevel of
      Left e -> pure (fromError e)
      Right nm -> (\mr -> (201, matchJson mr)) <$> createMatch store nm
  ["matches", mid] | m == methodGet -> do
    r <- withMatch store mid (\mr -> pure (Right (mr, mr)))
    pure (either fromError (\mr -> (200, matchJson mr)) r)
  ["matches", mid, "next"] | m == methodPost -> do
    r <- withMatch store mid $ \mr -> fmap (\mr' -> (mr', mr')) <$> matchNextWith (thinker store) mr
    pure (either fromError (\mr -> (200, matchJson mr)) r)
  _ -> pure (notFound "unknown API path")

-- | Adds a match. Its id is a random 53-bit number in hex ('matchIdMask');
-- unless the body names a seed, the seed is that number, so the id alone
-- replays the match (M3). The oldest matches are dropped beyond 'maxGames'
-- (M4).
createMatch :: Store -> NewMatch -> IO MatchRecord
createMatch (Store var _ _) nm = modifyMVar var $ \st -> do
  let (w0, g1) = nextWord64 (gen st)
      w = w0 .&. matchIdMask
      mid = T.pack (pad16 (showHex w ""))
      record = newMatch mid (maybe (fromIntegral w) id (nmSeed nm)) nm
      (dropped, kept) = Seq.splitAt (max 0 (Seq.length (matchOrder st) + 1 - maxGames)) (matchOrder st)
  cell <- newMVar record
  let matches' = Map.insert mid cell (foldr Map.delete (matches st) dropped)
  pure (st {matches = matches', matchOrder = kept |> mid, gen = g1}, record)

-- | Runs an update on one match under its own lock: the bot thinks inside
-- it, so other games and matches keep answering (M2, R11d).
withMatch :: Store -> Text -> (MatchRecord -> IO (Either ApiError (MatchRecord, a))) -> IO (Either ApiError a)
withMatch (Store var _ _) mid f = do
  found <- Map.lookup mid . matches <$> readMVar var
  case found of
    Nothing -> pure (Left (NotFound "no such match"))
    Just cell -> modifyMVar cell $ \mr -> do
      r <- f mr
      case r of
        Left e -> pure (mr, Left e)
        -- the move is played (and so thought) under the lock, not later
        Right (mr', a) -> length (mrPasses mr') `seq` length (mrLastMove mr') `seq` pure (mr', Right a)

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
thinker (Store _ t _) = t

-- | Adds a game; when the bot moves first, it thinks under the new game's
-- own lock, after the store's lock is released. If its thinking fails, the
-- game is dropped again, so no game is left waiting for a bot that never
-- moves.
create :: Store -> NewGame -> IO (GameRecord, [PassRecord])
create store@(Store var _ _) ng = do
  (gid, cell) <- modifyMVar var $ \st -> do
    let (w, g1) = nextWord64 (gen st)
        (seed, g2) = nextInt g1
        gid = T.pack (pad16 (showHex w ""))
        record = newRecord gid seed ng
        (dropped, kept) = Seq.splitAt (max 0 (Seq.length (order st) + 1 - maxGames)) (order st)
    cell <- newMVar record
    let games' = Map.insert gid cell (foldr Map.delete (games st) dropped)
    pure (st {games = games', order = kept |> gid, gen = g2}, (gid, cell))
  r <-
    withCell cell (\g -> do (g', b) <- botTurnWith (thinker store) g; pure (Right (g', (g', b))))
      `X.onException` modifyMVar_ var (\st -> pure st {games = Map.delete gid (games st), order = Seq.filter (/= gid) (order st)})
  either (const (fmap (\g -> (g, [])) (readMVar cell))) pure r

-- | Runs an update on one game, atomically under that game's lock. The bot
-- thinks inside it, so a second request on the same game waits for the
-- first, while other games are answered at once (R11d).
withGame :: Store -> Text -> (GameRecord -> IO (Either ApiError (GameRecord, a))) -> IO (Either ApiError a)
withGame (Store var _ _) gid f = do
  found <- Map.lookup gid . games <$> readMVar var
  case found of
    Nothing -> pure (Left (NotFound "no such game"))
    Just cell -> withCell cell f

withCell :: MVar GameRecord -> (GameRecord -> IO (Either ApiError (GameRecord, a))) -> IO (Either ApiError a)
withCell cell f = modifyMVar cell $ \g -> do
  r <- f g
  case r of
    Left e -> pure (g, Left e)
    Right (g', a) -> a `seq` g' `seq` pure (g', Right a)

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
