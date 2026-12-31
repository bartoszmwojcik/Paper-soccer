{-# LANGUAGE MultiWayIf #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The history of games, series, matches and bot series (spec
-- @.ai/specs/2026-12-07-admin-view.md@, E36-E38): what the admin view lists,
-- reviews and counts.
--
-- Every change to an entry is 'record'ed here as a full snapshot ('Entry').
-- The index keeps a small 'Summary' per entry in memory (H4). With a data
-- directory each snapshot also goes to a queue (the latest snapshot per entry
-- wins) that one background thread writes to @DIR/entries/{kind}-{id}.json@
-- through a temporary file and a rename (V2, V3); at start every saved file
-- is loaded back as history, never playable (V4). Without a data directory
-- nothing touches the disk and the full entries stay in memory, at most
-- 'maxEntries' of each kind (H3, H8).
--
-- The list, the detail and the statistics are pure functions over a snapshot
-- of the summaries, so they are tested with fixed clocks.
module PaperSoccer.History
  ( -- * Entries
    Kind (..)
  , kindText
  , parseKind
  , Key
  , Meta (..)
  , ownMarkedAt
  , guestMarkedAt
  , newMeta
  , Entry (..)
  , Body (..)
  , GameDoc (..)
  , MatchDoc (..)
  , SeriesDoc (..)
  , MatchSeriesDoc (..)
  , PvpDoc (..)
  , entryKind
  , entryKey
    -- * The saved document (H6)
  , savedFormat
  , encodeEntry
  , decodeEntry
  , formatTimeMs
  , parseTimeMs
  , truncateMs
    -- * The store
  , History
  , maxEntries
  , prepareDataDir
  , openHistory
  , historyOnDisk
  , historyClock
  , record
  , recordMarkedAt
  , flush
  , closeHistory
  , summaries
  , fetchDetail
    -- * Deleting an account (#408)
  , Forget (..)
  , deletedNickname
  , forgetEntry
  , forgetAccount
  , inheritForget
    -- * Retention (H9, V10)
  , expired
  , retentionPass
  , retentionLoop
  , retentionIntervalSeconds
    -- * Summaries, list, detail, statistics (pure)
  , Summary (..)
  , summarize
  , EntryState (..)
  , stateText
  , abandonAfterMinutes
  , entryState
  , lastActivity
  , ListQuery (..)
  , defaultListQuery
  , parseListQuery
  , parseHideAdmin
  , entryList
  , entryDetail
    -- * Own history (E54, pure)
  , ownKinds
  , parseOwnQuery
  , ownEntryList
  , ownEntryDetail
  , ownEntryCounts
  , ownEntryTimes
  , sinceCreated
  , fetchOwnDetail
  , stats
  ) where

import Control.Applicative ((<|>))
import Control.Concurrent (ThreadId, forkIO, killThread, threadDelay)
import Control.Concurrent.STM
import Control.Exception (IOException, throwIO, try)
import Control.Monad (forM, forM_, forever, unless, void, when)
import Data.Aeson (Value (..), eitherDecode, encode, object, (.:), (.:?), (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Aeson.Types (Pair, Parser, parseEither, withObject)
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Foldable (toList)
import Data.List (isSuffixOf, sort, sortBy, sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (catMaybes, fromMaybe, isJust, isNothing, mapMaybe)
import Data.Ord (Down (..), comparing)
import Data.Scientific (toBoundedInteger)
import Data.Sequence (Seq, (|>))
import Data.Sequence qualified as Seq
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Time
import Data.Time.Format.ISO8601 (iso8601ParseM)
import PaperSoccer.Board (Player (..), Size, parseSize, sizeLength, sizeName, sizeWidth)
import PaperSoccer.Series (seriesWinner, tally)
import System.Directory (createDirectoryIfMissing, listDirectory, removeFile, renameFile)
import System.FilePath (takeExtension, (</>))
import System.IO (IOMode (WriteMode), hFlush, hPutStrLn, stderr, withBinaryFile)

-- Entries ---------------------------------------------------------------------------

-- | The kinds of entry (H1); @pvp@ since E52 (H-PvP1), additive.
data Kind = KGame | KSeries | KMatch | KMatchSeries | KPvp
  deriving (Eq, Ord, Show, Enum, Bounded)

kindText :: Kind -> Text
kindText k = case k of
  KGame -> "game"
  KSeries -> "series"
  KMatch -> "match"
  KMatchSeries -> "match-series"
  KPvp -> "pvp"

parseKind :: Text -> Maybe Kind
parseKind t = lookup t [(kindText k, k) | k <- [minBound .. maxBound]]

type Key = (Kind, Text)

-- | What every entry carries besides its play (H1, H2, H13): the start, the
-- latest pass, the admin mark, the browser id and, since E54, the account
-- whose own history it is in (spec @.ai/specs/2026-12-25-own-game-history.md@,
-- H2: set only when the player ticked the box). Times are kept to the
-- millisecond, as they are saved.
data Meta = Meta
  { mStartedAt :: UTCTime
  , mLastMoveAt :: Maybe UTCTime
  , mAdmin :: Bool
  , mBrowser :: Maybe Text
  , mAccount :: Maybe Text
  -- ^ the username of the own history the entry is in (E54, H2), if any
  , mAccountAt :: Maybe UTCTime
  -- ^ when 'mAccount' was set after the start: a finished game saved to an
  -- account by its player (#415); 'Nothing' for a mark set at the start
  , mTournament :: Maybe (Text, Int)
  -- ^ the tournament and its match number of a tournament game (E66-S02,
  -- spec @.ai/specs/2026-12-30-tournament.md@ T15); 'Nothing' otherwise
  }
  deriving (Eq, Show)

-- | A new entry's marks, started now, in nobody's own history.
newMeta :: UTCTime -> Bool -> Maybe Text -> Meta
newMeta now admin browser = Meta (truncateMs now) Nothing admin browser Nothing Nothing Nothing

-- | When the entry's own seat was marked with its account: at the start, or
-- when its player saved it later (#415, 'mAccountAt').
ownMarkedAt :: Meta -> UTCTime
ownMarkedAt m = fromMaybe (mStartedAt m) (mAccountAt m)

-- | When a pvp game's guest seat was marked with its account: at the join,
-- or when the guest saved it later (#415, 'pdGuestAccountAt').
guestMarkedAt :: Meta -> PvpDoc -> UTCTime
guestMarkedAt m d = fromMaybe (fromMaybe (mStartedAt m) (pdJoinedAt d)) (pdGuestAccountAt d)

-- | A full snapshot of one entry: the saved document (H6).
data Entry = Entry
  { eId :: Text
  , eMeta :: Meta
  , eBody :: Body
  }
  deriving (Eq, Show)

data Body
  = BGame GameDoc
  | BMatch MatchDoc
  | BSeries SeriesDoc
  | BMatchSeries MatchSeriesDoc
  | BPvp PvpDoc
  deriving (Eq, Show)

-- | A game against a bot. The passes and the result are the Game shapes of
-- @docs/api.md@, kept as they are on the wire.
data GameDoc = GameDoc
  { gdSize :: Size
  , gdLevel :: Text
  , gdHuman :: Player
  , gdPasses :: [Value]
  , gdResigned :: Bool
  , gdResult :: Value
  , gdSeries :: Maybe (Text, Int)
  }
  deriving (Eq, Show)

-- | A match between two catalogue bots; passes and result in the Match shapes.
data MatchDoc = MatchDoc
  { mdSize :: Size
  , mdFirst :: Text
  , mdSecond :: Text
  , mdSeed :: Int
  , mdOpening :: Int
  , mdPasses :: [Value]
  , mdResult :: Value
  , mdSeries :: Maybe (Text, Int)
  }
  deriving (Eq, Show)

data SeriesDoc = SeriesDoc
  { sdBestOf :: Int
  , sdSize :: Size
  , sdLevel :: Text
  , sdHumanFirst :: Bool
  , sdGames :: [Text]
  }
  deriving (Eq, Show)

data MatchSeriesDoc = MatchSeriesDoc
  { msdBestOf :: Int
  , msdSize :: Size
  , msdBots :: (Text, Text)
  , msdSeed :: Int
  , msdFirstBot :: Int
  , msdGames :: [Text]
  }
  deriving (Eq, Show)

-- | A game between two people (E52, H-PvP1). The host's browser id is the
-- entry's 'mBrowser'; the admin mark is set when the create or the join
-- carried the admin token (H-PvP2). Passes and result are the PvpGame
-- shapes. No seat token or other request data is kept (N15). The host's
-- account mark is the entry's 'mAccount'; the guest's is 'pdGuestAccount'
-- (E54, H14), each set only when that seat ticked the box.
data PvpDoc = PvpDoc
  { pdSize :: Size
  , pdHost :: Text
  , pdGuest :: Maybe Text
  , pdHostSeat :: Maybe Player
  , pdGuestBrowser :: Maybe Text
  , pdJoinedAt :: Maybe UTCTime
  , pdPasses :: [Value]
  , pdResult :: Value
  , pdGuestAccount :: Maybe Text
  -- ^ the guest's username when the join carried a ticked session (E54, H14)
  , pdGuestAccountAt :: Maybe UTCTime
  -- ^ when 'pdGuestAccount' was set after the join: the guest saved the
  -- finished game (#415)
  }
  deriving (Eq, Show)

entryKind :: Entry -> Kind
entryKind e = case eBody e of
  BGame _ -> KGame
  BMatch _ -> KMatch
  BSeries _ -> KSeries
  BMatchSeries _ -> KMatchSeries
  BPvp _ -> KPvp

entryKey :: Entry -> Key
entryKey e = (entryKind e, eId e)

-- The saved document -----------------------------------------------------------------

-- | The version of the saved document; a file with a greater one is skipped.
savedFormat :: Int
savedFormat = 1

-- | UTC, ISO 8601 with milliseconds and @Z@ (H1).
formatTimeMs :: UTCTime -> Text
formatTimeMs t = T.pack (formatTime defaultTimeLocale "%Y-%m-%dT%H:%M:%S" t <> "." <> pad3 ms <> "Z")
  where
    ms = (diffTimeToPicoseconds (utctDayTime t) `div` 1000000000) `mod` 1000
    pad3 n = let s = show n in replicate (3 - length s) '0' <> s

parseTimeMs :: Text -> Maybe UTCTime
parseTimeMs = iso8601ParseM . T.unpack

-- | The time cut to whole milliseconds, as it is saved.
truncateMs :: UTCTime -> UTCTime
truncateMs t = t {utctDayTime = picosecondsToDiffTime ((diffTimeToPicoseconds (utctDayTime t) `div` 1000000000) * 1000000000)}

timeJson :: Maybe UTCTime -> Value
timeJson = maybe Null (String . formatTimeMs)

seatText :: Player -> Text
seatText First = "first"
seatText Second = "second"

-- | The tournament tag of a tournament game (E66-S02).
tournamentTagJson :: (Text, Int) -> Value
tournamentTagJson (tid, n) = object ["id" .= tid, "match" .= n]

seriesTagJson :: Maybe (Text, Int) -> Value
seriesTagJson = maybe Null (\(sid, i) -> object ["id" .= sid, "index" .= i])

sizeId :: Size -> Text
sizeId = T.pack . sizeName

sizeObject :: Size -> Value
sizeObject s = object ["id" .= sizeId s, "length" .= sizeLength s, "width" .= sizeWidth s]

-- | The saved document. @account@ is written only for a marked entry (E54),
-- so an unmarked one keeps exactly the bytes it had before.
encodeEntry :: Entry -> Value
encodeEntry e = object (common <> owner <> specific)
  where
    m = eMeta e
    owner =
      maybe [] (\u -> ["account" .= u]) (mAccount m)
        <> maybe [] (\t -> ["accountAt" .= formatTimeMs t]) (mAccountAt m)
        -- E66-S02: written only for a tournament game, so every other file keeps its bytes
        <> maybe [] (\t -> ["tournament" .= tournamentTagJson t]) (mTournament m)
    common =
      [ "format" .= savedFormat
      , "kind" .= kindText (entryKind e)
      , "id" .= eId e
      , "startedAt" .= timeJson (Just (mStartedAt m))
      , "lastMoveAt" .= timeJson (mLastMoveAt m)
      , "admin" .= mAdmin m
      , "browser" .= mBrowser m
      ]
    specific = case eBody e of
      BGame g ->
        [ "size" .= sizeId (gdSize g)
        , "level" .= gdLevel g
        , "human" .= seatText (gdHuman g)
        , "passes" .= gdPasses g
        , "resigned" .= gdResigned g
        , "result" .= gdResult g
        , "series" .= seriesTagJson (gdSeries g)
        ]
      BMatch d ->
        [ "size" .= sizeId (mdSize d)
        , "first" .= mdFirst d
        , "second" .= mdSecond d
        , "seed" .= mdSeed d
        , "opening" .= mdOpening d
        , "passes" .= mdPasses d
        , "result" .= mdResult d
        , "series" .= seriesTagJson (mdSeries d)
        ]
      BSeries s ->
        [ "bestOf" .= sdBestOf s
        , "size" .= sizeId (sdSize s)
        , "level" .= sdLevel s
        , "humanFirst" .= sdHumanFirst s
        , "games" .= sdGames s
        ]
      BMatchSeries s ->
        [ "bestOf" .= msdBestOf s
        , "size" .= sizeId (msdSize s)
        , "bots" .= [fst (msdBots s), snd (msdBots s)]
        , "seed" .= msdSeed s
        , "firstBot" .= msdFirstBot s
        , "games" .= msdGames s
        ]
      BPvp d ->
        [ "size" .= sizeId (pdSize d)
        , "host" .= pdHost d
        , "guest" .= pdGuest d
        , "hostSeat" .= fmap seatText (pdHostSeat d)
        , "guestBrowser" .= pdGuestBrowser d
        , "joinedAt" .= timeJson (pdJoinedAt d)
        , "passes" .= pdPasses d
        , "result" .= pdResult d
        ]
          -- written only when set (E54, H14), so an unmarked pvp file keeps its bytes
          <> maybe [] (\u -> ["guestAccount" .= u]) (pdGuestAccount d)
          -- #415: written only for a seat saved after the game, as above
          <> maybe [] (\t -> ["guestAccountAt" .= formatTimeMs t]) (pdGuestAccountAt d)

-- | Reads a saved document; an unknown format or kind, or a missing field,
-- is an error.
decodeEntry :: Value -> Either String Entry
decodeEntry = parseEither $ withObject "entry" $ \o -> do
  fmt <- o .: "format"
  when (fmt /= savedFormat) (fail ("unknown format " <> show fmt))
  kindT <- o .: "kind"
  kind <- maybe (fail ("unknown kind " <> T.unpack kindT)) pure (parseKind kindT)
  eid <- o .: "id"
  started <- o .: "startedAt" >>= time
  lastMove <- o .: "lastMoveAt" >>= maybe (pure Nothing) (fmap Just . time)
  admin <- o .: "admin"
  browser <- o .: "browser"
  -- optional since E54: missing or null is no mark
  account <- o .:? "account"
  -- optional since #415: when a finished game was saved to the account
  accountAt <- o .:? "accountAt" >>= traverse time
  -- optional since E66: the tournament of a tournament game
  tournament <- o .:? "tournament" >>= traverse tourTag
  let meta = Meta started lastMove admin browser account accountAt tournament
  body <- case kind of
    KGame ->
      fmap BGame $
        GameDoc
          <$> (o .: "size" >>= size)
          <*> o .: "level"
          <*> (o .: "human" >>= seat)
          <*> o .: "passes"
          <*> o .: "resigned"
          <*> o .: "result"
          <*> (o .: "series" >>= tag)
    KMatch ->
      fmap BMatch $
        MatchDoc
          <$> (o .: "size" >>= size)
          <*> o .: "first"
          <*> o .: "second"
          <*> o .: "seed"
          <*> o .: "opening"
          <*> o .: "passes"
          <*> o .: "result"
          <*> (o .: "series" >>= tag)
    KSeries ->
      fmap BSeries $
        SeriesDoc
          <$> o .: "bestOf"
          <*> (o .: "size" >>= size)
          <*> o .: "level"
          <*> o .: "humanFirst"
          <*> o .: "games"
    KMatchSeries -> do
      bots <- o .: "bots"
      pair <- case bots of
        [a, b] -> pure (a, b)
        _ -> fail "bots must be two ids"
      fmap BMatchSeries $
        MatchSeriesDoc
          <$> o .: "bestOf"
          <*> (o .: "size" >>= size)
          <*> pure pair
          <*> o .: "seed"
          <*> o .: "firstBot"
          <*> o .: "games"
    KPvp ->
      fmap BPvp $
        PvpDoc
          <$> (o .: "size" >>= size)
          <*> o .: "host"
          <*> o .: "guest"
          <*> (o .: "hostSeat" >>= traverse seat)
          <*> o .: "guestBrowser"
          <*> (o .: "joinedAt" >>= traverse time)
          <*> o .: "passes"
          <*> o .: "result"
          <*> o .:? "guestAccount"
          <*> (o .:? "guestAccountAt" >>= traverse time)
  pure (Entry eid meta body)
  where
    time :: Text -> Parser UTCTime
    time t = maybe (fail ("bad time " <> T.unpack t)) pure (parseTimeMs t)
    size :: Text -> Parser Size
    size t = maybe (fail ("bad size " <> T.unpack t)) pure (parseSize (T.unpack t))
    seat :: Text -> Parser Player
    seat t = case t of
      "first" -> pure First
      "second" -> pure Second
      _ -> fail "a seat must be first or second"
    tourTag :: Value -> Parser (Text, Int)
    tourTag = withObject "tournament" (\t -> (,) <$> t .: "id" <*> t .: "match")
    tag :: Maybe Value -> Parser (Maybe (Text, Int))
    tag Nothing = pure Nothing
    tag (Just Null) = pure Nothing
    tag (Just v) = withObject "series" (\s -> (\a b -> Just (a, b)) <$> s .: "id" <*> s .: "index") v

-- The store -----------------------------------------------------------------------

-- | Without a data directory the index keeps at most this many entries of
-- each kind, the oldest dropped, as the live stores do (H3).
maxEntries :: Int
maxEntries = 1000

data Index = Index
  { ixSummaries :: Map Key Summary
  , ixFull :: Map Key Entry
  -- ^ the full entries, only without a data directory
  , ixOrder :: Map Kind (Seq Text)
  -- ^ oldest first, only without a data directory
  }

data History = History
  { hDir :: Maybe FilePath
  , hClock :: IO UTCTime
  , hIndex :: TVar Index
  , hPending :: TVar (Map Key (Int, Entry))
  -- ^ snapshots waiting for the writer, each with its version
  , hVersion :: TVar Int
  , hWriter :: Maybe ThreadId
  , hForget :: TVar (Map Key Forget)
  -- ^ what every later snapshot of an entry forgets (#408): set by
  -- 'forgetAccount' for the entries of a deleted account, so a game still in
  -- progress never brings a mark, a nickname or a browser id back
  , hFailed :: TVar (Map Key (Int, Entry))
  -- ^ the snapshots the writer could not save (#408), the newest of each
  -- entry, until a later write of it succeeds: 'fetchEntry' still serves
  -- them, and 'forgetAccount' fails while one of its entries is here
  , hDeleted :: TVar (Map Text Deleted)
  -- ^ the deleted usernames of this run (#408): when each was deleted, and
  -- the entries its deletion changes ('recordSTM' forgets a mark taken
  -- before the deletion but recorded after it)
  }

-- | A deletion of this run (#408): its time and the entries it forgets.
data Deleted = Deleted
  { dAt :: UTCTime
  , dKeys :: Map Key Forget
  }

historyOnDisk :: History -> Bool
historyOnDisk = isJust . hDir

historyClock :: History -> IO UTCTime
historyClock = hClock

entriesDir :: FilePath -> FilePath
entriesDir dir = dir </> "entries"

entryPath :: FilePath -> Key -> FilePath
entryPath dir (k, i) = entriesDir dir </> (T.unpack (kindText k) <> "-" <> T.unpack i <> ".json")

-- | Creates @DIR@ and @DIR/entries@ when missing and checks that a file can
-- be written there and removed (H5).
prepareDataDir :: FilePath -> IO (Either String ())
prepareDataDir dir = do
  r <- try $ do
    createDirectoryIfMissing True (entriesDir dir)
    let probe = entriesDir dir </> ".write-probe"
    BL.writeFile probe "probe"
    removeFile probe
  pure $ case r of
    Left (err :: IOException) -> Left ("the data directory " <> dir <> " cannot be created or written: " <> show err)
    Right () -> Right ()

-- | The history with the given clock. With a directory (already prepared,
-- 'prepareDataDir') it deletes leftover @*.tmp@ files, loads every saved
-- entry as history, runs the retention pass and starts the writer; without
-- one it is an empty index in memory.
openHistory :: Maybe FilePath -> IO UTCTime -> IO History
openHistory mdir clock = do
  loaded <- maybe (pure []) loadDir mdir
  let ix =
        Index
          { ixSummaries = Map.fromList [(entryKey e, summarize False e) | e <- loaded]
          , ixFull = Map.empty
          , ixOrder = Map.empty
          }
  index <- newTVarIO ix
  pending <- newTVarIO Map.empty
  version <- newTVarIO 0
  forgets <- newTVarIO Map.empty
  failed <- newTVarIO Map.empty
  deleted <- newTVarIO Map.empty
  writer <- case mdir of
    Nothing -> pure Nothing
    Just dir -> Just <$> forkIO (writerLoop dir pending failed)
  let h = History mdir clock index pending version writer forgets failed deleted
  _ <- retentionPass h
  pure h

-- | Every @DIR/entries/*.json@ that parses; @*.tmp@ leftovers deleted, and a
-- file that does not parse logged to stderr and left on disk (V3, H7).
loadDir :: FilePath -> IO [Entry]
loadDir dir = do
  names <- sort <$> listDirectory (entriesDir dir)
  fmap catMaybes . forM names $ \n -> do
    let path = entriesDir dir </> n
    if
      | ".tmp" `isSuffixOf` n -> do
          r <- try (removeFile path)
          case r of
            Left (err :: IOException) -> logLine ("history: cannot delete " <> path <> ": " <> show err)
            Right () -> logLine ("history: deleted the leftover " <> path)
          pure Nothing
      | takeExtension n == ".json" -> do
          r <- try (BL.readFile path >>= \bs -> BL.length bs `seq` pure bs)
          case r of
            Left (err :: IOException) -> Nothing <$ logLine ("history: skipping " <> path <> ": " <> show err)
            Right bs -> case eitherDecode bs >>= decodeEntry of
              Left err -> Nothing <$ logLine ("history: skipping " <> path <> ": " <> err)
              Right e -> pure (Just e)
      | otherwise -> pure Nothing

logLine :: String -> IO ()
logLine = hPutStrLn stderr

-- | One writer drains the queue: it writes the oldest snapshot waiting and
-- takes it off the queue only when no newer one arrived meanwhile, so a
-- review never misses a snapshot and 'flush' waits for the disk. A snapshot
-- it cannot write is logged and kept in @failed@ (#408) until a later write
-- of the same entry succeeds, so a failure is never silent to
-- 'forgetAccount'.
writerLoop :: FilePath -> TVar (Map Key (Int, Entry)) -> TVar (Map Key (Int, Entry)) -> IO ()
writerLoop dir pending failed = forever $ do
  (key, (v, e)) <- atomically $ do
    m <- readTVar pending
    case sortOn (fst . snd) (Map.toList m) of
      [] -> retry
      x : _ -> pure x
  r <- try (writeEntry dir e)
  ok <- case r of
    Left (err :: IOException) -> False <$ logLine ("history: cannot write " <> entryPath dir key <> ": " <> show err)
    Right () -> pure True
  atomically $ do
    m <- readTVar pending
    let newer = maybe False ((/= v) . fst) (Map.lookup key m)
    unless newer $ do
      writeTVar pending (Map.delete key m)
      modifyTVar' failed (if ok then Map.delete key else Map.insert key (v, e))

writeEntry :: FilePath -> Entry -> IO ()
writeEntry dir e = do
  let path = entryPath dir (entryKey e)
      tmp = path <> ".tmp"
  withBinaryFile tmp WriteMode $ \hd -> BL.hPut hd (encode (encodeEntry e)) >> hFlush hd
  renameFile tmp path

-- | Records a change to an entry (H3): its summary in the index and, with a
-- data directory, the snapshot for the writer; otherwise the full entry in
-- memory. It never waits for the disk (V2). An entry of a deleted account
-- is recorded with what the deletion forgets taken out ('hForget', #408).
record :: History -> Entry -> IO ()
record h e = atomically (recordSTM h e)

recordSTM :: History -> Entry -> STM ()
recordSTM h e0 = recordAtSTM h (ownMarkedAt m, guest) e0
  where
    m = eMeta e0
    -- a seat saved after the game (#415) was marked then, not at the start
    guest = case eBody e0 of
      BPvp d | Just t <- pdGuestAccountAt d -> t
      _ -> mStartedAt m

-- | 'record' of an entry whose seats were marked at other times than its
-- start: the host's (or the entry's own) mark and the guest's. A rematch's
-- next game starts at the acceptance, but its seats were marked by the
-- proposal and the acceptance requests, each read before (#395, #408).
recordMarkedAt :: History -> (UTCTime, UTCTime) -> Entry -> IO ()
recordMarkedAt h ts e = atomically (recordAtSTM h ts e)

-- | Records with what the entry forgets taken out: what 'hForget' holds for
-- it, and any seat marked with an account deleted in this run at or after
-- the time that seat was marked (#408). The session behind a mark is read
-- before the game is recorded (a bot moving first thinks in between), so a
-- deletion can come between; such a seat is forgotten, and so is every later
-- snapshot of the entry. A new account with the same name marks later than
-- the deletion and is not touched.
recordAtSTM :: History -> (UTCTime, UTCTime) -> Entry -> STM ()
recordAtSTM h (tOwn, tGuest) e0 = do
  dm <- readTVar (hDeleted h)
  let deletedBy u t = maybe False ((t <=) . dAt) (Map.lookup u dm)
      ownLate = maybe False (`deletedBy` tOwn) (mAccount (eMeta e0))
      guestLate = case eBody e0 of
        BPvp d -> maybe False (`deletedBy` tGuest) (pdGuestAccount d)
        _ -> False
  when (ownLate || guestLate) $
    modifyTVar' (hForget h) (Map.insertWith (<>) (entryKey e0) (Forget ownLate guestLate))
  fm <- readTVar (hForget h)
  let e = maybe e0 (`forgetEntry` e0) (forgetFor fm e0)
      key = entryKey e
  modifyTVar' (hIndex h) $ \ix ->
    let sums = Map.insert key (summarize True e) (ixSummaries ix)
     in case hDir h of
          Just _ -> ix {ixSummaries = sums}
          Nothing ->
            let full = Map.insert key e (ixFull ix)
                order = Map.findWithDefault Seq.empty (fst key) (ixOrder ix)
                order'
                  | Map.member key (ixSummaries ix) = order
                  | otherwise = order |> snd key
                (dropped, kept) = Seq.splitAt (max 0 (Seq.length order' - maxEntries)) order'
                gone = [(fst key, i) | i <- toList dropped]
             in Index
                  { ixSummaries = foldr Map.delete sums gone
                  , ixFull = foldr Map.delete full gone
                  , ixOrder = Map.insert (fst key) kept (ixOrder ix)
                  }
  when (isJust (hDir h)) $ do
    v <- stateTVar (hVersion h) (\n -> (n, n + 1))
    modifyTVar' (hPending h) (Map.insert key (v, e))

-- Deleting an account (#408) -------------------------------------------------------

-- | What a deleted account's entry forgets: the entry's own seat (its
-- @account@ mark and its browser id; for a pvp game the host's seat, with
-- its nickname) and, for a pvp game, the guest's seat (@guestAccount@, the
-- guest's browser id and nickname). Each is set when that seat was marked
-- with the account.
data Forget = Forget
  { fgOwn :: Bool
  , fgGuest :: Bool
  }
  deriving (Eq, Show)

instance Semigroup Forget where
  Forget a b <> Forget c d = Forget (a || c) (b || d)

-- | The nickname a deleted account's pvp seat shows from then on. A real
-- nickname never has parentheses (P6), so it cannot be someone's; the web
-- client shows it in the page's language.
deletedNickname :: Text
deletedNickname = "(deleted account)"

-- | The entry without what a deletion forgets: no link to the person is
-- left, the play and the result stay for the statistics.
forgetEntry :: Forget -> Entry -> Entry
forgetEntry f e = e {eMeta = meta, eBody = body}
  where
    m = eMeta e
    meta = if fgOwn f then m {mAccount = Nothing, mAccountAt = Nothing, mBrowser = Nothing} else m
    body = case eBody e of
      BPvp d ->
        BPvp
          d
            { pdHost = if fgOwn f then deletedNickname else pdHost d
            , pdGuest = if fgGuest f then deletedNickname <$ pdGuest d else pdGuest d
            , pdGuestBrowser = if fgGuest f then Nothing else pdGuestBrowser d
            , pdGuestAccount = if fgGuest f then Nothing else pdGuestAccount d
            , pdGuestAccountAt = if fgGuest f then Nothing else pdGuestAccountAt d
            }
      b -> b

-- | What an entry forgets: its own, and for a game of a series the series'
-- (a series' later game carries the series player's browser id).
forgetFor :: Map Key Forget -> Entry -> Maybe Forget
forgetFor fm e = Map.lookup (entryKey e) fm <> parent
  where
    parent = case eBody e of
      BGame g | Just (sid, _) <- gdSeries g -> (\f -> f {fgGuest = False}) <$> Map.lookup (KSeries, sid) fm
      _ -> Nothing

-- | The seats of an entry marked with the account, if any.
marksOf :: Text -> Summary -> Maybe Forget
marksOf user s = case eBody (suEntry s) of
  BPvp d | own || pdGuestAccount d == Just user -> Just (Forget own (pdGuestAccount d == Just user))
  _ | own -> Just (Forget True False)
  _ -> Nothing
  where
    own = mAccount (summaryMeta s) == Just user

-- | Removes every link to a deleted account from the history (#408): on
-- every entry marked with it (single games, series and their games, pvp
-- games in either seat) the mark, the browser id and, in a pvp seat, the
-- nickname go ('forgetEntry'), in memory and, through the writer, on disk.
-- From then on every snapshot of those entries is recorded the same way,
-- so a game still in progress ends without them, and so is any entry marked
-- with the account before now but recorded later ('recordAtSTM'). It waits
-- until the disk has them ('flush') and throws an 'IOException' when the
-- writer could not save one of them ('hFailed'): the caller must then keep
-- the account, and a repeat writes what is left. A repeat after a crash
-- finishes what is left too. Returns the number of entries changed now.
forgetAccount :: History -> Text -> IO Int
forgetAccount h user = do
  now <- truncateMs <$> hClock h
  targets <- atomically $ do
    sums <- ixSummaries <$> readTVar (hIndex h)
    earlier <- maybe Map.empty dKeys . Map.lookup user <$> readTVar (hDeleted h)
    let marked = Map.fromListWith (<>) [(summaryKey s, f) | s <- Map.elems sums, Just f <- [marksOf user s]]
        -- a series' games lose the series player's browser id too, marked or not
        kids =
          Map.fromListWith (<>)
            [ (summaryKey c, Forget True False)
            | (k@(KSeries, _), _) <- Map.toList marked
            , Just s <- [Map.lookup k sums]
            , c <- children sums s
            ]
        -- an earlier attempt of this run whose writes failed is part of it
        fs = Map.unionWith (<>) earlier (Map.unionWith (<>) marked kids)
    modifyTVar' (hForget h) (Map.unionWith (<>) fs)
    modifyTVar' (hDeleted h) (Map.insert user (Deleted now fs))
    pure (Map.toList fs)
  changed <- forM targets $ \(key, f) -> do
    full <- fetchEntry h key
    atomically $ do
      sums <- ixSummaries <$> readTVar (hIndex h)
      waiting <- Map.member key <$> readTVar (hPending h)
      failed <- readTVar (hFailed h)
      case (Map.lookup key sums, if waiting then Nothing else Map.lookup key failed) of
        -- the writer could not save it before and nothing newer waits:
        -- queued again, forgotten
        (Just _, Just (_, e)) -> True <$ recordSTM h e
        -- Still holding what it forgets: nothing was recorded since 'hForget'
        -- was set (that snapshot would have forgotten it), so the snapshot
        -- read above is the latest. Without its full entry (a lost file) the
        -- summary is all there is.
        (Just s, Nothing)
          | forgetEntry f (suEntry s) /= suEntry s -> True <$ recordSTM h (fromMaybe (suEntry s) full)
        _ -> pure False
  flush h
  unsaved <- atomically $ do
    failed <- readTVar (hFailed h)
    let bad = [k | (k, _) <- targets, Map.member k failed]
    when (null bad) $ modifyTVar' (hDeleted h) (Map.adjust (\d -> d {dKeys = Map.empty}) user)
    pure bad
  unless (null unsaved) . throwIO . userError $
    "history: " <> show (length unsaved) <> " entries of the deleted account " <> T.unpack user <> " could not be saved"
  pure (length (filter id changed))

-- | The next game of a rematch (#395) forgets what its finished game
-- forgets: the same people sit in the same seats.
inheritForget :: History -> Key -> Key -> IO ()
inheritForget h from to =
  atomically $ modifyTVar' (hForget h) $ \m -> maybe m (\f -> Map.insertWith (<>) to f m) (Map.lookup from m)

-- | Waits until every recorded snapshot is on disk (tests, shutdown).
flush :: History -> IO ()
flush h = atomically (readTVar (hPending h) >>= check . Map.null)

-- | Flushes and stops the writer.
closeHistory :: History -> IO ()
closeHistory h = flush h >> mapM_ killThread (hWriter h)

-- | The summaries now.
summaries :: History -> IO (Map Key Summary)
summaries h = ixSummaries <$> readTVarIO (hIndex h)

-- | The full entry: the snapshot waiting for the writer (or one it could
-- not write), else the file
-- (with a data directory) or memory (without). 'Nothing' when it is not in
-- the index, or its file is missing or does not parse.
fetchEntry :: History -> Key -> IO (Maybe Entry)
fetchEntry h key = do
  (known, waiting, inMemory) <- atomically $ do
    ix <- readTVar (hIndex h)
    p <- readTVar (hPending h)
    failed <- readTVar (hFailed h)
    pure (Map.member key (ixSummaries ix), snd <$> (Map.lookup key p <|> Map.lookup key failed), Map.lookup key (ixFull ix))
  case (known, waiting, hDir h) of
    (False, _, _) -> pure Nothing
    (_, Just e, _) -> pure (Just e)
    (_, _, Nothing) -> pure inMemory
    (_, _, Just dir) -> do
      r <- try (BL.readFile (entryPath dir key) >>= \bs -> BL.length bs `seq` pure bs)
      pure $ case r of
        Left (_ :: IOException) -> Nothing
        Right bs -> either (const Nothing) Just (eitherDecode bs >>= decodeEntry)

-- | The EntryDetail of an entry, 'Nothing' for an unknown one.
fetchDetail :: History -> Key -> IO (Maybe Value)
fetchDetail h key = do
  sums <- summaries h
  case Map.lookup key sums of
    Nothing -> pure Nothing
    Just s -> do
      let keys = key : map summaryKey (children sums s)
      fulls <- Map.fromList . catMaybes <$> mapM (\k -> fmap (\e -> (k, e)) <$> fetchEntry h k) keys
      now <- hClock h
      pure (entryDetail now sums fulls key)

-- | The own EntryDetail of an entry ('ownEntryDetail') for the account of
-- that username created at the given time ('sinceCreated'); 'Nothing' for
-- an unknown entry or one that is not in that account's own history.
fetchOwnDetail :: History -> Text -> UTCTime -> Key -> IO (Maybe Value)
fetchOwnDetail h user created key = do
  sums <- sinceCreated user created <$> summaries h
  case Map.lookup key sums of
    Just s | fst key `elem` ownKinds, ownedBy user s -> do
      let keys = key : map summaryKey (filter (ownedBy user) (children sums s))
      fulls <- Map.fromList . catMaybes <$> mapM (\k -> fmap (\e -> (k, e)) <$> fetchEntry h k) keys
      now <- hClock h
      pure (ownEntryDetail now user sums fulls key)
    _ -> pure Nothing

-- Retention ------------------------------------------------------------------------

-- | An entry is expired when its last activity is three calendar years old
-- or more (V10, H9): @expired now lastActivity@.
expired :: UTCTime -> UTCTime -> Bool
expired now t = UTCTime (addGregorianYearsClip 3 (utctDay t)) (utctDayTime t) <= now

retentionIntervalSeconds :: Int
retentionIntervalSeconds = 6 * 3600

-- | Removes every expired entry from the index and the disk; a series or bot
-- series goes with all its games, judged by the latest activity among them
-- (V10). Returns the keys removed.
retentionPass :: History -> IO [Key]
retentionPass h = do
  now <- hClock h
  gone <- atomically $ do
    ix <- readTVar (hIndex h)
    let ks = expiredKeys now (ixSummaries ix)
    unless (null ks) $ modifyTVar' (hForget h) (\m -> foldr Map.delete m ks)
    unless (null ks) $ modifyTVar' (hFailed h) (\m -> foldr Map.delete m ks)
    unless (null ks) $
      writeTVar (hIndex h) ix
        { ixSummaries = foldr Map.delete (ixSummaries ix) ks
        , ixFull = foldr Map.delete (ixFull ix) ks
        , ixOrder = Map.mapWithKey (\k o -> Seq.filter (\i -> (k, i) `notElem` ks) o) (ixOrder ix)
        }
    pure ks
  forM_ (hDir h) $ \dir -> forM_ gone $ \k -> do
    r <- try (removeFile (entryPath dir k))
    case r of
      Left (_ :: IOException) -> pure ()
      Right () -> pure ()
  unless (null gone) (logLine ("history: retention removed " <> show (length gone) <> " entries"))
  pure gone

expiredKeys :: UTCTime -> Map Key Summary -> [Key]
expiredKeys now sums = concat [ks | ks <- Map.elems groups, expired now (maximum (map activity ks))]
  where
    groups = Map.fromListWith (<>) [(rootOf s, [summaryKey s]) | s <- Map.elems sums]
    activity k = maybe (mStartedAt (meta k)) id (mLastMoveAt (meta k))
    meta k = maybe (Meta now Nothing False Nothing Nothing Nothing Nothing) (eMeta . suEntry) (Map.lookup k sums)
    rootOf s = case parentKey s of
      Just p | Map.member p sums -> p
      _ -> summaryKey s

-- | Runs 'retentionPass' every 6 hours (A9), for ever.
retentionLoop :: History -> IO ()
retentionLoop h = forever $ do
  threadDelay (retentionIntervalSeconds * 1000000)
  void (try (retentionPass h) :: IO (Either IOException [Key]))

-- Summaries ------------------------------------------------------------------------

-- | What the list and the statistics need of one entry (H4): the entry
-- without its passes, the complete moves played, and whether it was recorded
-- by this server process (loaded history is not).
data Summary = Summary
  { suEntry :: Entry
  , suMoves :: Int
  , suLive :: Bool
  }
  deriving (Eq, Show)

summarize :: Bool -> Entry -> Summary
summarize live e = case eBody e of
  BGame g -> Summary e {eBody = BGame g {gdPasses = []}} (movesOf (gdPasses g)) live
  BMatch d -> Summary e {eBody = BMatch d {mdPasses = []}} (movesOf (mdPasses d)) live
  BPvp d -> Summary e {eBody = BPvp d {pdPasses = []}} (movesOf (pdPasses d)) live
  _ -> Summary e 0 live

-- | The last pass's @move@ + 1; 0 without passes.
movesOf :: [Value] -> Int
movesOf [] = 0
movesOf ps = case last ps of
  Object o | Just (Number n) <- KeyMap.lookup "move" o -> maybe 0 (+ 1) (toBoundedInteger n)
  _ -> 0

summaryKey :: Summary -> Key
summaryKey = entryKey . suEntry

summaryMeta :: Summary -> Meta
summaryMeta = eMeta . suEntry

parentKey :: Summary -> Maybe Key
parentKey s = case eBody (suEntry s) of
  BGame g -> (\(i, _) -> (KSeries, i)) <$> gdSeries g
  BMatch d -> (\(i, _) -> (KMatchSeries, i)) <$> mdSeries d
  _ -> Nothing

-- | A single game or match, a series or a bot series: what the list shows.
topLevel :: Summary -> Bool
topLevel = isNothing . parentKey

-- | The games (or matches) of a series in the index, oldest first.
children :: Map Key Summary -> Summary -> [Summary]
children sums s = case eBody (suEntry s) of
  BSeries d -> mapMaybe (\i -> Map.lookup (KGame, i) sums) (sdGames d)
  BMatchSeries d -> mapMaybe (\i -> Map.lookup (KMatch, i) sums) (msdGames d)
  _ -> []

data EntryState = On | Over | Abandoned
  deriving (Eq, Show)

stateText :: EntryState -> Text
stateText s = case s of
  On -> "on"
  Over -> "over"
  Abandoned -> "abandoned"

-- | An unfinished entry is abandoned this long after its last activity (V5).
abandonAfterMinutes :: Int
abandonAfterMinutes = 60

ownActivity :: Summary -> UTCTime
ownActivity s = fromMaybe (mStartedAt m) (mLastMoveAt m)
  where
    m = summaryMeta s

-- | 'mLastMoveAt', or the start without one; for a series the latest among
-- its games (H1).
lastActivity :: Map Key Summary -> Summary -> UTCTime
lastActivity sums s = case children sums s of
  [] -> ownActivity s
  cs -> maximum (map ownActivity cs)

-- | The latest pass of an entry; for a series the latest among its games.
lastMoveOf :: Map Key Summary -> Summary -> Maybe UTCTime
lastMoveOf sums s = case children sums s of
  [] -> mLastMoveAt (summaryMeta s)
  cs -> case mapMaybe (mLastMoveAt . summaryMeta) cs of
    [] -> Nothing
    ts -> Just (maximum ts)

resultOf :: Summary -> Value
resultOf s = case eBody (suEntry s) of
  BGame g -> gdResult g
  BMatch d -> mdResult d
  BPvp d -> pdResult d
  _ -> Null

resultField :: Text -> Value -> Maybe Text
resultField k (Object o) = case KeyMap.lookup (Key.fromText k) o of
  Just (String t) -> Just t
  _ -> Nothing
resultField _ _ = Nothing

-- | The series score and its winner: by side (0 the human, 1 the bot) for a
-- series, by index into @bots@ for a bot series.
seriesScore :: Map Key Summary -> Summary -> Maybe (Int, (Int, Int), Maybe Int)
seriesScore sums s = case eBody (suEntry s) of
  BSeries d -> Just (sdBestOf d, tally ws, seriesWinner (sdBestOf d) ws)
    where
      ws = [side <$> resultField "winner" (resultOf c) | c <- children sums s]
      side w = if w == "human" then 0 else 1
  BMatchSeries d -> Just (msdBestOf d, tally ws, seriesWinner (msdBestOf d) ws)
    where
      ws = [fmap (botOf i) (resultField "winner" (resultOf c)) | (i, c) <- zip [0 :: Int ..] (children sums s)]
      firstBot i = if even i then msdFirstBot d else 1 - msdFirstBot d
      botOf i w = if w == "first" then firstBot i else 1 - firstBot i
  _ -> Nothing

-- | @over@ with a result or a decided series; @on@ when recorded by this
-- process and active within 'abandonAfterMinutes'; @abandoned@ otherwise. A
-- @pvp@ entry of this process is @on@ until it has a result, whatever its
-- last activity: a live PvP game always ends by its time limits (H-PvP3,
-- P23).
entryState :: UTCTime -> Map Key Summary -> Summary -> EntryState
entryState now sums s
  | over = Over
  | KPvp <- entryKind (suEntry s) = if suLive s then On else Abandoned
  | suLive s && diffUTCTime now (lastActivity sums s) < fromIntegral (abandonAfterMinutes * 60) = On
  | otherwise = Abandoned
  where
    over = case seriesScore sums s of
      Just (_, _, w) -> isJust w
      Nothing -> resultOf s /= Null

-- The list ---------------------------------------------------------------------------

data ListQuery = ListQuery
  { lqKind :: Maybe Kind
  , lqState :: Maybe EntryState
  , lqHideAdmin :: Bool
  , lqOffset :: Int
  , lqLimit :: Int
  }
  deriving (Eq, Show)

defaultListQuery :: ListQuery
defaultListQuery = ListQuery Nothing Nothing False 0 100

-- | The EntryList query parameters; a malformed one is an error message
-- (@400@). @limit@ above 500 is cut to 500.
parseListQuery :: [(ByteString, Maybe ByteString)] -> Either Text ListQuery
parseListQuery q = do
  k <- opt "kind" (\t -> maybe (Left "kind must be game, series, match, match-series or pvp") Right (parseKind t))
  s <- opt "state" $ \t -> case t of
    "on" -> Right On
    "over" -> Right Over
    "abandoned" -> Right Abandoned
    _ -> Left "state must be on, over or abandoned"
  hide <- parseHideAdmin q
  off <- opt "offset" (nat "offset")
  lim <- opt "limit" (nat "limit")
  pure (ListQuery k s hide (fromMaybe 0 off) (min 500 (fromMaybe 100 lim)))
  where
    opt name f = case lookup name q of
      Nothing -> Right Nothing
      Just v -> Just <$> f (maybe "" (T.pack . BC.unpack) v)
    nat name t = case reads (T.unpack t) of
      [(n, "")] | n >= (0 :: Int) -> Right n
      _ -> Left (T.pack (BC.unpack name) <> " must be a non-negative integer")

-- | @hideAdmin@: @1@ leaves out the admin's entries, @0@ (or none) keeps them.
parseHideAdmin :: [(ByteString, Maybe ByteString)] -> Either Text Bool
parseHideAdmin q = case lookup "hideAdmin" q of
  Nothing -> Right False
  Just (Just "1") -> Right True
  Just (Just "0") -> Right False
  _ -> Left "hideAdmin must be 1 or 0"

-- | Who reads a list item or a detail: the admin, or one account in its own
-- history (E54). The two differ only on a pvp entry: the admin sees both
-- marks (@account@, @guestAccount@); an own view shows the reader's own
-- username as @account@, never the other seat's, and @you@, the reader's
-- seat (H15, H16).
data View = AdminView | OwnView Text
  deriving (Eq, Show)

viewPairs :: View -> UTCTime -> Map Key Summary -> Summary -> [Pair]
viewPairs view now sums s = case (eBody e, view) of
  (BPvp d, AdminView) -> common <> ["account" .= mAccount m, "guestAccount" .= pdGuestAccount d]
  (BPvp d, OwnView u) -> common <> ["account" .= u, "you" .= fmap seatText (ownSeat u d m)]
  _ -> common <> ["account" .= mAccount m]
  where
    common =
      [ "kind" .= kindText (entryKind e)
      , "id" .= eId e
      , "startedAt" .= timeJson (Just (mStartedAt m))
      , "lastMoveAt" .= timeJson (lastMoveOf sums s)
      , "size" .= sizeId size
      , "level" .= level
      , "bots" .= bots
      , "starter" .= starter
      , "state" .= stateText (entryState now sums s)
      , "result" .= resultOf s
      , "winner" .= winner
      , "moves" .= moves
      , "bestOf" .= fmap (\(b, _, _) -> b) score
      , "score" .= scoreJson
      , "games" .= gamesCount
      , "admin" .= mAdmin m
      , "players" .= players
      , -- E66-S02 (additive): the tournament of a tournament game, or null
        "tournament" .= fmap tournamentTagJson (mTournament m)
      ]
    players = case eBody e of
      BPvp d -> Just (pvpPlayers d)
      _ -> Nothing
    e = suEntry s
    m = eMeta e
    score = seriesScore sums s
    cs = children sums s
    (size, level, bots, starter, winner, moves, gamesCount, scoreJson) = case eBody e of
      BGame g ->
        ( gdSize g
        , Just (gdLevel g)
        , Nothing
        , Just (if gdHuman g == First then "human" else "bot" :: Text)
        , resultField "winner" (gdResult g)
        , suMoves s
        , 1 :: Int
        , Null
        )
      BMatch d ->
        ( mdSize d
        , Nothing
        , Just [mdFirst d, mdSecond d]
        , Just (mdFirst d)
        , fmap (\w -> if w == "first" then mdFirst d else mdSecond d) (resultField "winner" (mdResult d))
        , suMoves s
        , 1
        , Null
        )
      BSeries d ->
        ( sdSize d
        , Just (sdLevel d)
        , Nothing
        , Just (if sdHumanFirst d then "human" else "bot")
        , score >>= \(_, _, w) -> fmap (\i -> if i == 0 then "human" else "bot") w
        , sum (map suMoves cs)
        , length (sdGames d)
        , maybe Null (\(_, (a, b), _) -> object ["human" .= a, "bot" .= b]) score
        )
      BMatchSeries d ->
        let (a, b) = msdBots d
            botAt i = if i == 0 then a else b
         in ( msdSize d
            , Nothing
            , Just [a, b]
            , Just (botAt (msdFirstBot d))
            , score >>= \(_, _, w) -> fmap botAt w
            , sum (map suMoves cs)
            , length (msdGames d)
            , maybe Null (\(_, (x, y), _) -> toJSONList [x, y]) score
            )
      BPvp d ->
        ( pdSize d
        , Nothing
        , Nothing
        , fst (pvpPlayers' d)
        , resultField "winner" (pdResult d) >>= nicknameAt d
        , suMoves s
        , 1
        , Null
        )
    toJSONList xs = Array (foldr (\x acc -> pure (Number (fromIntegral x)) <> acc) mempty xs)

-- | The nickname in a seat, once the guest joined.
nicknameAt :: PvpDoc -> Text -> Maybe Text
nicknameAt d seat = case pdHostSeat d of
  Nothing -> Nothing
  Just hs
    | seatText hs == seat -> Just (pdHost d)
    | otherwise -> pdGuest d

-- | @(first, second)@ by nickname; @(host, null)@ while waiting.
pvpPlayers' :: PvpDoc -> (Maybe Text, Maybe Text)
pvpPlayers' d = case pdHostSeat d of
  Nothing -> (Nothing, Nothing)
  Just _ -> (nicknameAt d "first", nicknameAt d "second")

-- | The list item's @players@ (H-PvP3): @[first, second]@, or @[host, null]@
-- while there is no guest.
pvpPlayers :: PvpDoc -> [Maybe Text]
pvpPlayers d = case pdHostSeat d of
  Nothing -> [Just (pdHost d), Nothing]
  Just _ -> let (a, b) = pvpPlayers' d in [a, b]

visible :: Bool -> Summary -> Bool
visible hideAdmin s = not (hideAdmin && mAdmin (summaryMeta s))

-- | The EntryList (top-level entries only, newest start first, ties by id).
entryList :: UTCTime -> ListQuery -> Map Key Summary -> Value
entryList now q sums =
  listOf now q sums $ \s ->
    topLevel s
      && visible (lqHideAdmin q) s
      && maybe True (== entryKind (suEntry s)) (lqKind q)
      && maybe True (== entryState now sums s) (lqState q)

-- | The EntryList of the summaries that pass the filter, newest start
-- first (ties by id), paged by the query's offset and limit.
listOf :: UTCTime -> ListQuery -> Map Key Summary -> (Summary -> Bool) -> Value
listOf = listOfView AdminView

listOfView :: View -> UTCTime -> ListQuery -> Map Key Summary -> (Summary -> Bool) -> Value
listOfView view now q sums keep =
  object
    [ "total" .= length matching
    , "entries" .= map (object . viewPairs view now sums) (take (lqLimit q) (drop (lqOffset q) matching))
    ]
  where
    matching =
      sortBy (comparing (Down . mStartedAt . summaryMeta) <> comparing (eId . suEntry))
        (filter keep (Map.elems sums))

-- | The EntryDetail of an entry, from the summaries and the full entries
-- fetched for it and its games. A game whose full entry is missing is left
-- out of its series.
entryDetail :: UTCTime -> Map Key Summary -> Map Key Entry -> Key -> Maybe Value
entryDetail now sums fulls = detailWith AdminView now sums fulls (const True)

-- | 'entryDetail' with a series' (or bot series') items limited to the games
-- that pass the filter.
detailWith :: View -> UTCTime -> Map Key Summary -> Map Key Entry -> (Summary -> Bool) -> Key -> Maybe Value
detailWith view now sums fulls keepItem key = do
  s <- Map.lookup key sums
  full <- Map.lookup key fulls
  pure (detailOf s full)
  where
    detailOf s full = object (filter ((/= "size") . fst) (viewPairs view now sums s) <> extra full)
    extra full = case eBody full of
      BGame g ->
        [ "size" .= sizeObject (gdSize g)
        , "human" .= seatText (gdHuman g)
        , "passes" .= gdPasses g
        , "series" .= seriesTagJson (gdSeries g)
        ]
      BMatch d ->
        [ "size" .= sizeObject (mdSize d)
        , "first" .= mdFirst d
        , "second" .= mdSecond d
        , "seed" .= mdSeed d
        , "opening" .= mdOpening d
        , "passes" .= mdPasses d
        , "series" .= seriesTagJson (mdSeries d)
        ]
      BSeries d -> ["size" .= sizeObject (sdSize d), "items" .= items KGame (sdGames d)]
      BMatchSeries d -> ["size" .= sizeObject (msdSize d), "items" .= items KMatch (msdGames d)]
      BPvp d ->
        [ "size" .= sizeObject (pdSize d)
        , "host" .= pdHost d
        , "guest" .= pdGuest d
        , "hostSeat" .= fmap seatText (pdHostSeat d)
        , "passes" .= pdPasses d
        ]
    items k ids =
      [ detailOf c full
      | i <- ids
      , Just c <- [Map.lookup (k, i) sums]
      , keepItem c
      , Just full <- [Map.lookup (k, i) fulls]
      ]

-- Own history (E54) --------------------------------------------------------------------

-- | The kinds an own history holds (H5): games and series against a bot,
-- and person-vs-person games (the owner, 2026-12-25).
ownKinds :: [Kind]
ownKinds = [KGame, KSeries, KPvp]

-- | The own-history query (H6): only @offset@ and @limit@, read as the admin
-- list reads them (default 100, at most 500); every other parameter is
-- ignored.
parseOwnQuery :: [(ByteString, Maybe ByteString)] -> Either Text ListQuery
parseOwnQuery q = parseListQuery [p | p@(k, _) <- q, k `elem` ["offset", "limit"]]

-- | The reader's seat in a pvp game (H16): the host's when the entry's
-- @account@ is the reader (also when the same account holds both seats),
-- the guest's when its @guestAccount@ is; 'Nothing' before the guest joined
-- or for anyone else.
ownSeat :: Text -> PvpDoc -> Meta -> Maybe Player
ownSeat user d m = do
  hs <- pdHostSeat d
  if
    | mAccount m == Just user -> Just hs
    | pdGuestAccount d == Just user -> Just (otherSeat hs)
    | otherwise -> Nothing
  where
    otherSeat First = Second
    otherSeat Second = First

-- | Whether the entry is in the account's own history: marked with it, and
-- for a pvp game by either seat's mark and only once the guest has joined
-- (H15: an invite nobody took, @invite-expired@ included, never shows).
ownedBy :: Text -> Summary -> Bool
ownedBy user s = case eBody (suEntry s) of
  BPvp d -> isJust (ownSeat user d (summaryMeta s))
  _ -> mAccount (summaryMeta s) == Just user

-- | An own history's top-level entry: a single game, a series or a pvp
-- game, marked with the account.
ownTop :: Text -> Summary -> Bool
ownTop user s = ownedBy user s && topLevel s && entryKind (suEntry s) `elem` ownKinds

-- | The EntryList of one account's own history (H6): its top-level games,
-- series and pvp games, newest start first, paged as the admin list. A pvp
-- item carries @you@ and never the other seat's account (H15, H16).
ownEntryList :: UTCTime -> Text -> ListQuery -> Map Key Summary -> Value
ownEntryList now user q sums = listOfView (OwnView user) now q sums (ownTop user)

-- | The EntryDetail of an own entry (H7, H8): 'Nothing' unless the entry is
-- a game, a series or a joined pvp game marked with the account. A series'
-- items are only its games marked with the same account.
ownEntryDetail :: UTCTime -> Text -> Map Key Summary -> Map Key Entry -> Key -> Maybe Value
ownEntryDetail now user sums fulls key = do
  s <- Map.lookup key sums
  if fst key `elem` ownKinds && ownedBy user s
    then detailWith (OwnView user) now sums fulls (ownedBy user) key
    else Nothing

-- | The count of top-level own entries per username (H10, @historyGames@);
-- a pvp game counts for each account that holds a seat in it.
ownEntryCounts :: Map Key Summary -> Map Text Int
ownEntryCounts = Map.map length . ownEntryTimes

-- | The top-level own entries per username, each by the time its seat was
-- marked ('seatMarks'): an account counts those at or after its creation
-- ('sinceCreated').
ownEntryTimes :: Map Key Summary -> Map Text [UTCTime]
ownEntryTimes sums =
  Map.fromListWith (<>)
    [ (u, [t])
    | s <- Map.elems sums
    , (u, t) <- nubOn fst (seatMarks s)
    , ownTop u s
    ]
  where
    nubOn f = foldr (\x acc -> x : filter ((/= f x) . f) acc) []

-- | The accounts an entry is marked with, each with the time its seat was
-- marked: the entry's own mark at its start, a pvp guest's at the join, or
-- either when its player saved the finished game (#415).
seatMarks :: Summary -> [(Text, UTCTime)]
seatMarks s =
  [(u, ownMarkedAt m) | Just u <- [mAccount m]] <> case eBody (suEntry s) of
    BPvp d -> [(u, guestMarkedAt m d) | Just u <- [pdGuestAccount d]]
    _ -> []
  where
    m = summaryMeta s

-- | The summaries as the account of @user@ created at @created@ owns them
-- (#408): a mark of that username set before the account was created is
-- another, deleted account's with the same name, and is left out. Marks
-- are cleared on deletion; this keeps an older one that survived (a lost
-- write, a crash) out of a new account's own history.
sinceCreated :: Text -> UTCTime -> Map Key Summary -> Map Key Summary
sinceCreated user created = Map.map unmark
  where
    t0 = truncateMs created
    stale t = t < t0
    unmark s =
      let e = suEntry s
          m = eMeta e
          -- a seat saved after the game (#415) counts from when it was saved
          m' = if mAccount m == Just user && stale (ownMarkedAt m) then m {mAccount = Nothing, mAccountAt = Nothing} else m
          body = case eBody e of
            BPvp d
              | pdGuestAccount d == Just user
              , stale (guestMarkedAt m d) ->
                  BPvp d {pdGuestAccount = Nothing, pdGuestAccountAt = Nothing}
            b -> b
       in if m' == m && body == eBody e then s else s {suEntry = e {eMeta = m', eBody = body}}

-- Statistics -------------------------------------------------------------------------

-- | The Stats object over every entry in the index; with @hideAdmin@ the
-- admin's entries are left out of every figure.
stats :: UTCTime -> Bool -> Map Key Summary -> Value
stats now hideAdmin sums =
  object
    [ "generatedAt" .= formatTimeMs now
    , "abandonAfterMinutes" .= abandonAfterMinutes
    , "totals"
        .= object
          [ "games" .= length games
          , "series" .= length (ofKind KSeries)
          , "matches" .= length matches
          , "matchSeries" .= length (ofKind KMatchSeries)
          , "pvp" .= length pvps
          ]
    , "byKind"
        .= object
          [ "single" .= length (filter topLevel games)
          , "inSeries" .= length (filter (not . topLevel) games)
          , "match" .= length matches
          , "pvp" .= length pvps
          ]
    , "byLevel" .= [object ["level" .= l, "games" .= n] | (l, n) <- byLevel]
    , "endings"
        .= object
          [ "humanWon" .= count (== EHumanWon)
          , "botWon" .= count (== EBotWon)
          , "resign" .= count (== EResign)
          , "unfinished" .= count (== EUnfinished)
          , "abandoned" .= count (== EAbandoned)
          ]
    , "pvpEndings"
        .= object
          [ "won" .= pvpCount (== PWon)
          , "resign" .= pvpCount (== PResign)
          , "timeout" .= pvpCount (== PTimeout)
          , "inviteExpired" .= pvpCount (== PInviteExpired)
          , "unfinished" .= pvpCount (== PUnfinished)
          , "abandoned" .= pvpCount (== PAbandoned)
          ]
    , "stuck" .= object ["human" .= stuckBy "human", "bot" .= stuckBy "bot"]
    , "averageMoves" .= object ["game" .= average games, "match" .= average matches, "pvp" .= average (filter ((/= Just "invite-expired") . resultField "kind" . resultOf) pvps)]
    , "perHour" .= [object ["hour" .= T.pack (formatTime defaultTimeLocale "%Y-%m-%dT%H:00Z" h), "games" .= startedIn h (addUTCTime 3600 h)] | h <- hours]
    , "perDay" .= [object ["day" .= T.pack (showGregorian d), "games" .= length (filter ((== d) . utctDay) starts)] | d <- days]
    , "browsers" .= Set.size (Set.fromList (mapMaybe (mBrowser . summaryMeta) counted <> mapMaybe guestBrowser counted))
    ]
  where
    counted = filter (visible hideAdmin) (Map.elems sums)
    ofKind k = filter ((== k) . entryKind . suEntry) counted
    games = ofKind KGame
    matches = ofKind KMatch
    pvps = ofKind KPvp
    guestBrowser s = case eBody (suEntry s) of
      BPvp d -> pdGuestBrowser d
      _ -> Nothing
    pvpEndings = map pvpEnding pvps
    pvpCount p = length (filter p pvpEndings)
    pvpEnding s = case entryState now sums s of
      On -> PUnfinished
      Abandoned -> PAbandoned
      Over -> case resultField "kind" (resultOf s) of
        Just "resign" -> PResign
        Just "timeout" -> PTimeout
        Just "invite-expired" -> PInviteExpired
        _ -> PWon
    byLevel =
      sortBy (comparing (Down . snd) <> comparing fst) . Map.toList $
        Map.fromListWith (+) [(l, 1 :: Int) | s <- games, BGame g <- [eBody (suEntry s)], let l = gdLevel g]
    endings = map ending games
    count p = length (filter p endings)
    ending s = case entryState now sums s of
      On -> EUnfinished
      Abandoned -> EAbandoned
      Over -> case (resultField "kind" (resultOf s), resultField "winner" (resultOf s)) of
        (Just "resign", _) -> EResign
        (_, Just "human") -> EHumanWon
        _ -> EBotWon
    stuckBy side =
      length
        [ ()
        | s <- games
        , entryState now sums s == Over
        , resultField "kind" (resultOf s) == Just "stuck"
        , resultField "by" (resultOf s) == Just side
        ]
    average xs = case [fromIntegral (suMoves s) :: Double | s <- xs, entryState now sums s == Over] of
      [] -> Nothing
      ms -> Just (sum ms / fromIntegral (length ms))
    starts = map (mStartedAt . summaryMeta) (games <> matches <> pvps)
    startedIn a b = length (filter (\t -> t >= a && t < b) starts)
    hourNow = UTCTime (utctDay now) (fromIntegral ((floor (utctDayTime now) :: Int) `div` 3600 * 3600))
    hours = [addUTCTime (fromIntegral (-3600 * k)) hourNow | k <- [47, 46 .. 0 :: Int]]
    days = case map (utctDay . mStartedAt . summaryMeta) counted of
      [] -> []
      ds -> [minimum ds .. utctDay now]

data Ending = EHumanWon | EBotWon | EResign | EUnfinished | EAbandoned
  deriving (Eq, Show)

-- | How a PvP game ended (H-PvP5): @won@ is a goal, an own goal or stuck.
data PvpEnding = PWon | PResign | PTimeout | PInviteExpired | PUnfinished | PAbandoned
  deriving (Eq, Show)
