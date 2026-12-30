{-# LANGUAGE OverloadedStrings #-}

-- | Accounts, sessions and the saved account store (spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@: L1, L5-L17, S1-S16).
--
-- One lock guards everything: the accounts, the pending setups (L17), the
-- failed-code counts (L7) and the session index. A change to an account is
-- written to its file before the lock is let go, and a failed write leaves
-- the memory as it was. The clock and the random source are passed in, so
-- the tests drive time and randomness.
module PaperSoccer.Account
  ( -- * The store
    Accounts
  , AccountsConfig (..)
  , openAccounts
  , accountsDir
  , trustProxies
  , trustsProxy
    -- * Results
  , AccError (..)
  , PublicAccount (..)
  , SetupInfo (..)
  , AccountRow (..)
  , ResetInfo (..)
    -- * Operations
  , normalizeUsername
  , setupAccount
  , confirmSetup
  , loginAccount
  , visitSession
  , logoutSession
  , listAccounts
  , resetAccount
  , deleteAccount
  , adminDeleteAccount
    -- * Deletion requests (#417)
  , requestDeletion
  , rejectDeleteRequest
  , dismissDeleteNotice
  , deleteWaitSeconds
  , maxRequestsPerAddress
  , maxRequestsPerDay
    -- * Own history (E54)
  , sessionUser
  , setStoreGames
  , storesGames
  , countOpen
    -- * Limits
  , sessionSeconds
  , maxSessions
  , maxPending
  , pendingSeconds
  , maxSetupTries
  , freeFailures
  , lockSecondsAfter
  , maxFailCounts
  , resetSeconds
  , resetCodeLength
  ) where

import Control.Concurrent.MVar (MVar, modifyMVar, newMVar, readMVar)
import Control.Exception qualified as X
import Control.Monad (forM, when)
import Data.Aeson (Value (..), eitherDecodeStrict, encode, object, (.:), (.:?), (.=))
import Data.Aeson.Types (Parser, parseEither, withObject)
import Data.ByteArray.Encoding (Base (Base64), convertFromBase, convertToBase)
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.Char (isAsciiLower, isAsciiUpper, isDigit)
import Data.List (sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (fromMaybe, isJust, isNothing)
import Data.Sequence (Seq, (|>))
import Data.Sequence qualified as Seq
import Data.Set (Set)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (decodeUtf8Lenient, encodeUtf8)
import Data.Time (NominalDiffTime, UTCTime, addUTCTime, diffUTCTime)
import Data.Word (Word64)
import Numeric (showHex)
import PaperSoccer.History (formatTimeMs, parseTimeMs, truncateMs)
import PaperSoccer.Totp
import System.Directory (createDirectoryIfMissing, listDirectory, removeFile, renameFile)
import System.FilePath (dropExtension, takeExtension, (</>))
import System.IO.Error (isDoesNotExistError)
import System.IO (hPutStrLn, stderr)
import System.Posix.Files (setFileMode)

-- Limits ----------------------------------------------------------------------------

-- | A login lasts 30 days from the last visit (L11, R21).
sessionSeconds :: NominalDiffTime
sessionSeconds = 30 * 86400

-- | At most 20 sessions per account; a 21st login drops the one seen longest
-- ago (L12).
maxSessions :: Int
maxSessions = 20

-- | Pending setups: at most 1000, each for 10 minutes, dropped after 5 wrong
-- codes (L17).
maxPending :: Int
maxPending = 1000

pendingSeconds :: NominalDiffTime
pendingSeconds = 600

maxSetupTries :: Int
maxSetupTries = 5

-- | Failures before a username locks, and the lock after failure @n@ (L7).
freeFailures :: Int
freeFailures = 5

lockSecondsAfter :: Int -> Maybe NominalDiffTime
lockSecondsAfter n
  | n < freeFailures = Nothing
  | otherwise = Just (min 86400 (900 * 2 ^ min 20 (n - freeFailures)))

-- | Usernames counted at once (L7); beyond that the oldest count is dropped.
maxFailCounts :: Int
maxFailCounts = 10000

-- | A reset code works for 7 days (L15) and has 10 characters.
resetSeconds :: NominalDiffTime
resetSeconds = 7 * 86400

resetCodeLength :: Int
resetCodeLength = 10

-- | A deletion request waits 30 days before the administrator decides
-- (#417), and after a cancellation or a rejection a new request for the same
-- account is taken only 30 days later.
deleteWaitSeconds :: NominalDiffTime
deleteWaitSeconds = 30 * 86400

-- | Deletion requests a network address may send in 24 hours, counted
-- whether or not they name an account (#417).
maxRequestsPerAddress :: Int
maxRequestsPerAddress = 3

-- | Deletion requests the whole site saves in 24 hours (#417).
maxRequestsPerDay :: Int
maxRequestsPerDay = 50

-- | Network addresses counted at once; beyond that a new address is held
-- back (its request saves nothing) until the counts of a day ago go.
maxAddresses :: Int
maxAddresses = 10000

-- | How often a session's last visit is rewritten on disk (L11).
saveSeenSeconds :: NominalDiffTime
saveSeenSeconds = 3600

-- Types -----------------------------------------------------------------------------

data Session = Session
  { sHash :: !Text
  , sCreated :: !UTCTime
  , sSeen :: !UTCTime
  , sSaved :: !UTCTime
  -- ^ the last visit as written on disk (not saved itself)
  }

data Reset = Reset
  { rHash :: !Text
  , rExpires :: !UTCTime
  }

data Account = Account
  { aUser :: !Text
  , aCreated :: !UTCTime
  , aSecret :: !(Maybe Sealed)
  -- ^ 'Nothing' while the account waits for its reset code (L15)
  , aLastStep :: !Word64
  , aSessions :: ![Session]
  , aReset :: !(Maybe Reset)
  , aStoreGames :: !Bool
  -- ^ the box "I want to store my games for future review" (E54, H1)
  , aHistoryOpens :: !Int
  -- ^ own entries opened by this account (E54, H10); nothing else is kept
  , aDeleteRequest :: !(Maybe UTCTime)
  -- ^ when a deletion request is waiting, the time it was made (#417)
  , aDeleteClosed :: !(Maybe UTCTime)
  -- ^ when the last request was cancelled or rejected (#417): a new one is
  -- taken only 'deleteWaitSeconds' later
  , aDeleteNotice :: !Bool
  -- ^ a request was cancelled by a use and the player has not been told yet
  }

data Pending = Pending
  { pUser :: !Text
  , pSecret :: !ByteString
  , pExpires :: !UTCTime
  , pTries :: !Int
  , pReset :: !(Maybe Text)
  -- ^ for a reset-code setup, the reset's hash it was opened with
  }

data Fails = Fails
  { fCount :: !Int
  , fUntil :: !(Maybe UTCTime)
  , fTouched :: !UTCTime
  }

data St = St
  { stAccounts :: !(Map Text Account)
  , stBroken :: !(Set Text)
  -- ^ files that could not be read: their names stay taken (store, L16)
  , stBySession :: !(Map Text Text)
  -- ^ session hash to username
  , stPending :: !(Map Text Pending)
  , stPendingOrder :: !(Seq Text)
  , stFails :: !(Map Text Fails)
  , stOpensSaved :: !(Map Text UTCTime)
  -- ^ when each account's open counter was last written by 'countOpen' (H10)
  , stReqByAddr :: !(Map Text [UTCTime])
  -- ^ deletion requests of the last 24 hours by network address (#417),
  -- keyed by a salted hash of the address; memory only
  , stReqSite :: !(Seq UTCTime)
  -- ^ deletion requests saved in the last 24 hours (#417)
  }

-- | What the store is made of: the data directory (the store lives in
-- @DIR/accounts@), the accounts key, the clock and the random source.
data AccountsConfig = AccountsConfig
  { acDataDir :: FilePath
  , acKey :: AccountsKey
  , acClock :: IO UTCTime
  , acRandom :: Int -> IO ByteString
  }

data Accounts = Accounts
  { axConfig :: AccountsConfig
  , axVar :: MVar St
  , axSalt :: ByteString
  -- ^ hashes the network addresses of deletion requests (#417); made at start
  , axTrusted :: [Text]
  -- ^ proxies, besides loopback, whose forwarded address is believed (#417)
  }

data AccError
  = BadUsername
  | BadCodeFormat
  | BadCode
  | UsernameTaken
  | TooManyAttempts Int
  -- ^ whole seconds until the next try (L7)
  | SetupNotFound
  | NoSuchAccount
  | NoSession
  -- ^ a deletion without a valid session (#408)
  | AccountUnreadable
  -- ^ an admin deletion of an account whose file could not be read (#408)
  | DeleteFailed
  -- ^ a deletion the disk refused (#408): the history's marks or the file
  -- could not be written or removed; the account stays, a repeat completes it
  | NoDeleteRequest
  -- ^ an admin rejection for an account with no waiting request (#417)
  deriving (Eq, Show)

data PublicAccount = PublicAccount
  { paUsername :: Text
  , paCreatedAt :: UTCTime
  , paStoreGames :: Bool
  -- ^ the own-history box (E54, H1)
  , paDeleteCancelled :: Bool
  -- ^ a deletion request was cancelled by a use, not yet shown (#417)
  }
  deriving (Eq, Show)

-- | A pending setup as the setup answer shows it (the only place the secret
-- appears, S6).
data SetupInfo = SetupInfo
  { siId :: Text
  , siUsername :: Text
  , siSecret :: ByteString
  , siExpires :: UTCTime
  }

data AccountRow = AccountRow
  { arUsername :: Text
  , arState :: Text
  , arCreatedAt :: UTCTime
  , arLastSeenAt :: Maybe UTCTime
  , arSessions :: Int
  , arStoreGames :: Bool
  , arHistoryGames :: Int
  -- ^ the top-level own entries (E54, H10)
  , arHistoryOpens :: Int
  , arDeleteRequestedAt :: Maybe UTCTime
  -- ^ a waiting deletion request (#417)
  , arDeleteReady :: Bool
  -- ^ the request has waited 'deleteWaitSeconds': the administrator decides
  }
  deriving (Eq, Show)

data ResetInfo = ResetInfo
  { riUsername :: Text
  , riCode :: Text
  , riExpires :: UTCTime
  }

-- Usernames -------------------------------------------------------------------------

-- | L9: trimmed and lowercased, 3-20 characters of @a-z 0-9 _ - .@,
-- starting with a letter or a digit.
normalizeUsername :: Text -> Maybe Text
normalizeUsername raw
  | n >= 3 && n <= 20 && T.all ok t && startOk = Just t
  | otherwise = Nothing
  where
    t = T.map lowerAscii (T.strip raw)
    n = T.length t
    lowerAscii c = if isAsciiUpper c then toEnum (fromEnum c + 32) else c
    ok c = isAsciiLower c || isAsciiDigitC c || c `elem` ("_-." :: String)
    isAsciiDigitC c = c >= '0' && c <= '9' && isDigit c
    startOk = maybe False (\(c, _) -> isAsciiLower c || isAsciiDigitC c) (T.uncons t)

-- The store -------------------------------------------------------------------------

accountsDir :: FilePath -> FilePath
accountsDir dir = dir </> "accounts"

accountPath :: FilePath -> Text -> FilePath
accountPath dir user = accountsDir dir </> (T.unpack user <> ".json")

-- | Creates @DIR/accounts@ (mode 700) and loads every account file. The log
-- lines name the files that were skipped (L16, store); they never show a
-- secret.
openAccounts :: AccountsConfig -> IO (Either String (Accounts, [String]))
openAccounts cfg = do
  let dir = accountsDir (acDataDir cfg)
  made <- X.try (createDirectoryIfMissing True dir >> setFileMode dir 0o700)
  case made of
    Left (err :: X.IOException) -> pure (Left ("cannot create " <> dir <> ": " <> show err))
    Right () -> do
      names <- filter (\f -> takeExtension f == ".json" && take 1 f /= ".") <$> listDirectory dir
      loaded <- forM names $ \f -> do
        let stem = T.pack (dropExtension f)
        r <- X.try (BS.readFile (dir </> f))
        pure $ case r of
          Left (err :: X.IOException) -> Left (stem, f <> ": cannot read: " <> show err)
          Right raw -> case decodeAccount (acKey cfg) raw of
            Left e -> Left (stem, f <> ": " <> e)
            Right a
              | aUser a /= stem -> Left (stem, f <> ": its username does not match the file name")
              | otherwise -> Right a
      let accounts = Map.fromList [(aUser a, a) | Right a <- loaded]
          broken = Set.fromList [s | Left (s, _) <- loaded]
          logs = ["skipped the account file " <> e <> "; the username stays taken" | Left (_, e) <- loaded]
          bySession = Map.fromList [(sHash s, aUser a) | a <- Map.elems accounts, s <- aSessions a]
      var <- newMVar (St accounts broken bySession Map.empty Seq.empty Map.empty Map.empty Map.empty Seq.empty)
      salt <- acRandom cfg 32
      pure (Right (Accounts cfg var salt [], logs <> [show (Map.size accounts) <> " accounts loaded from " <> dir]))

writeAccount :: Accounts -> Account -> IO ()
writeAccount ax a = do
  let dir = acDataDir (axConfig ax)
      path = accountPath dir (aUser a)
      tmp = accountsDir dir </> ("." <> T.unpack (aUser a) <> ".json.tmp")
  BL.writeFile tmp (encode (encodeAccount a))
  setFileMode tmp 0o600
  renameFile tmp path `X.onException` X.try @X.IOException (removeFile tmp)

b64 :: ByteString -> Text
b64 = decodeUtf8Lenient . convertToBase Base64

unb64 :: Text -> Parser ByteString
unb64 t = either fail pure (convertFromBase Base64 (encodeUtf8 t))

encodeAccount :: Account -> Value
encodeAccount a =
  object $
    [ "format" .= (1 :: Int)
    , "username" .= aUser a
    , "createdAt" .= formatTimeMs (aCreated a)
    , "state" .= stateOf a
    , "secret" .= fmap (\s -> object ["alg" .= ("A256GCM" :: Text), "nonce" .= b64 (sealedNonce s), "data" .= b64 (sealedData s)]) (aSecret a)
    , "lastStep" .= aLastStep a
    , "sessions" .= [object ["hash" .= sHash s, "createdAt" .= formatTimeMs (sCreated s), "lastSeenAt" .= formatTimeMs (sSeen s)] | s <- aSessions a]
    , "reset" .= fmap (\r -> object ["hash" .= rHash r, "expiresAt" .= formatTimeMs (rExpires r)]) (aReset a)
    , "storeGames" .= aStoreGames a
    , "historyOpens" .= aHistoryOpens a
    ]
      -- #417: only when there is one, so a file without a request is written as before
      <> ["deleteRequestedAt" .= formatTimeMs t | Just t <- [aDeleteRequest a]]
      <> ["deleteRequestClosedAt" .= formatTimeMs t | Just t <- [aDeleteClosed a]]
      <> ["deleteRequestCancelled" .= True | aDeleteNotice a]

stateOf :: Account -> Text
stateOf a = if isJust (aSecret a) then "active" else "reset"

decodeAccount :: AccountsKey -> ByteString -> Either String Account
decodeAccount key raw = do
  v <- eitherDecodeStrict raw
  a <- parseEither parser v
  case aSecret a of
    Just s | Nothing <- openSecret key (aUser a) s -> Left "its secret does not open under the accounts key"
    _ -> Right a
  where
    time t = maybe (fail "a bad time") pure (parseTimeMs t)
    parser = withObject "account" $ \o -> do
      fmt <- o .: "format"
      when (fmt /= (1 :: Int)) (fail ("unknown format " <> show fmt))
      user <- o .: "username"
      created <- o .: "createdAt" >>= time
      secret <- o .:? "secret" >>= traverse (withObject "secret" (\s -> do
        alg <- s .: "alg"
        when (alg /= ("A256GCM" :: Text)) (fail "unknown secret alg")
        Sealed <$> (s .: "nonce" >>= unb64) <*> (s .: "data" >>= unb64)))
      lastStep <- o .: "lastStep"
      sessions <- o .: "sessions" >>= mapM (withObject "session" (\s -> do
        seen <- s .: "lastSeenAt" >>= time
        Session <$> s .: "hash" <*> (s .: "createdAt" >>= time) <*> pure seen <*> pure seen))
      reset <- o .:? "reset" >>= traverse (withObject "reset" (\r -> Reset <$> r .: "hash" <*> (r .: "expiresAt" >>= time)))
      -- optional since E54: an E53 file reads as unticked, with no opens
      storeGames <- fromMaybe False <$> o .:? "storeGames"
      opens <- fromMaybe 0 <$> o .:? "historyOpens"
      -- optional since #417: a file without them has no request
      requested <- o .:? "deleteRequestedAt" >>= traverse time
      closed <- o .:? "deleteRequestClosedAt" >>= traverse time
      notice <- fromMaybe False <$> o .:? "deleteRequestCancelled"
      pure (Account user created secret lastStep sessions reset storeGames opens requested closed notice)

-- Helpers ---------------------------------------------------------------------------

now' :: Accounts -> IO UTCTime
now' ax = truncateMs <$> acClock (axConfig ax)

key' :: Accounts -> AccountsKey
key' = acKey . axConfig

randomHex16 :: Accounts -> IO Text
randomHex16 ax = T.pack . concatMap hex2 . BS.unpack <$> acRandom (axConfig ax) 16
  where
    hex2 b = let s = showHex b "" in if length s < 2 then '0' : s else s

-- | A session token: 32 random bytes as base64url (L10).
newToken :: Accounts -> IO Text
newToken ax = base64Url <$> acRandom (axConfig ax) 32

tokenHash :: Text -> Text
tokenHash = sha256Hex . encodeUtf8

resetAlphabet :: String
resetAlphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

-- | A reset code by rejection sampling, without modulo bias (L15).
newResetCode :: Accounts -> IO Text
newResetCode ax = go []
  where
    n = length resetAlphabet
    limit = (256 `div` n) * n
    go acc
      | length acc >= resetCodeLength = pure (T.pack (take resetCodeLength acc))
      | otherwise = do
          bytes <- acRandom (axConfig ax) 32
          go (acc <> [resetAlphabet !! (fromIntegral b `mod` n) | b <- BS.unpack bytes, fromIntegral b < limit])

normalizeResetCode :: Text -> Text
normalizeResetCode = T.toUpper . T.filter (\c -> c /= ' ' && c /= '-')

taken :: St -> Text -> Bool
taken st u = Map.member u (stAccounts st) || Set.member u (stBroken st)

-- | The seconds a username must wait (L7). A name not counted waits too
-- when the table is full and no count may be dropped ('evictable'), so
-- filling the table never lifts or skips a lock.
lockedFor :: St -> UTCTime -> Text -> Maybe Int
lockedFor st now u = case Map.lookup u (stFails st) of
  Just f | Just t <- fUntil f, t > now -> Just (ceiling (realToFrac (diffUTCTime t now) :: Double))
  Just _ -> Nothing
  Nothing
    | Map.size (stFails st) >= maxFailCounts && isNothing (oldestEvictable now (stFails st)) -> Just (round fullTableWait)
    | otherwise -> Nothing

-- | How long a new name waits while the table is full of locks.
fullTableWait :: NominalDiffTime
fullTableWait = 900

-- | A count that may be dropped to make room: one below the lock threshold
-- and not locked, or one whose lock ended more than a day ago. A locked
-- name, or one whose next failure would lock it again for longer, is kept.
evictable :: UTCTime -> Fails -> Bool
evictable now f = case fUntil f of
  Just t | t > now -> False
  Just t -> fCount f < freeFailures || diffUTCTime now t > 86400
  Nothing -> fCount f < freeFailures

oldestEvictable :: UTCTime -> Map Text Fails -> Maybe Text
oldestEvictable now m = case [(fTouched f, u) | (u, f) <- Map.toList m, evictable now f] of
  [] -> Nothing
  xs -> Just (snd (minimum xs))

registerFail :: UTCTime -> Text -> St -> St
registerFail now u st
  | Map.member u fails || Map.size fails < maxFailCounts = st {stFails = Map.insert u f fails}
  | Just old <- oldestEvictable now fails = st {stFails = Map.insert u f (Map.delete old fails)}
  | otherwise = st -- the table is full of locks; 'lockedFor' holds this name back
  where
    fails = stFails st
    n = maybe 0 fCount (Map.lookup u fails) + 1
    f = Fails n ((`addUTCTime` now) <$> lockSecondsAfter n) now

clearFails :: Text -> St -> St
clearFails u st = st {stFails = Map.delete u (stFails st)}

dropExpiredPending :: UTCTime -> St -> St
dropExpiredPending now st =
  let live = Map.filter (\p -> pExpires p > now) (stPending st)
   in st {stPending = live, stPendingOrder = Seq.filter (`Map.member` live) (stPendingOrder st)}

addPending :: Text -> Pending -> St -> St
addPending sid p st0 = st {stPending = Map.insert sid p (stPending st), stPendingOrder = stPendingOrder st |> sid}
  where
    st = trim st0
    trim s
      | Map.size (stPending s) < maxPending = s
      | otherwise = case Seq.viewl (stPendingOrder s) of
          Seq.EmptyL -> s
          oldest Seq.:< rest -> trim s {stPending = Map.delete oldest (stPending s), stPendingOrder = rest}

dropPending :: Text -> St -> St
dropPending sid st = st {stPending = Map.delete sid (stPending st), stPendingOrder = Seq.filter (/= sid) (stPendingOrder st)}

-- | Adds a session, dropping the one seen longest ago beyond 'maxSessions'.
addSession :: Session -> Account -> (Account, [Text])
addSession s a =
  let all' = aSessions a <> [s]
      excess = length all' - maxSessions
      dropped = take excess (map sHash (sortOn sSeen (aSessions a)))
   in (a {aSessions = filter ((`notElem` dropped) . sHash) all'}, dropped)

-- | Saves the account and puts it in memory, with its session index.
commit :: Accounts -> St -> Account -> [Text] -> [Text] -> IO St
commit ax st a added removed = do
  writeAccount ax a
  pure
    st
      { stAccounts = Map.insert (aUser a) a (stAccounts st)
      , stBySession = foldl' (\m h -> Map.insert h (aUser a) m) (foldl' (flip Map.delete) (stBySession st) removed) added
      }

publicOf :: Account -> PublicAccount
publicOf a = PublicAccount (aUser a) (aCreated a) (aStoreGames a) (aDeleteNotice a)

-- | A secret no account has, so an unknown username costs the same work
-- as a known one (L8).
dummySecret :: ByteString
dummySecret = BS.replicate secretBytes 0

-- | A sealed value no key opens, of a real secret's size.
dummySealed :: Sealed
dummySealed = Sealed (BS.replicate 12 0) (BS.replicate (secretBytes + 16) 0)

-- Operations ------------------------------------------------------------------------

-- | S2, S4, S15: a pending setup for a free username, or for an account in
-- state @reset@ with its reset code.
setupAccount :: Accounts -> Text -> Maybe Text -> IO (Either AccError SetupInfo)
setupAccount ax raw mCode = case normalizeUsername raw of
  Nothing -> pure (Left BadUsername)
  Just user -> modifyMVar (axVar ax) $ \st0 -> do
    now <- now' ax
    let st = dropExpiredPending now st0
    case mCode of
      Nothing
        | taken st user -> pure (st, Left UsernameTaken)
        | otherwise -> open st now user Nothing
      Just code
        -- a correct reset code works even while the name is locked: someone
        -- re-locking it after the reset cannot keep the player out, and a
        -- 10-character code is out of reach of guessing (L15)
        | Just a <- Map.lookup user (stAccounts st)
        , Just r <- aReset a
        , rExpires r > now
        , sha256Hex (encodeUtf8 (normalizeResetCode code)) == rHash r ->
            open (clearFails user st) now user (Just (rHash r))
        | Just secs <- lockedFor st now user -> pure (st, Left (TooManyAttempts secs))
        | otherwise -> pure (registerFail now user st, Left BadCode)
  where
    open st now user resetHash = do
      sid <- randomHex16 ax
      secret <- acRandom (axConfig ax) secretBytes
      let expires = addUTCTime pendingSeconds now
          p = Pending user secret expires 0 resetHash
      pure (addPending sid p st, Right (SetupInfo sid user secret expires))

-- | S3, S15: a correct code turns a pending setup into an account (or
-- gives a reset account its new secret) and logs in. A new account starts
-- with the box "I want to store my games" as given (#409), saved in the same
-- write as the account itself; a reset account keeps the box it had (H11)
-- whatever is given.
confirmSetup :: Accounts -> Text -> Text -> Bool -> IO (Either AccError (PublicAccount, Text))
confirmSetup ax sid codeText storeGames = case validCodeText codeText of
  Nothing -> pure (Left BadCodeFormat)
  Just code -> modifyMVar (axVar ax) $ \st0 -> do
    now <- now' ax
    let st = dropExpiredPending now st0
    case Map.lookup sid (stPending st) of
      Nothing -> pure (st, Left SetupNotFound)
      Just p -> case verifyCode (pSecret p) Nothing now code of
        Nothing
          | pTries p + 1 >= maxSetupTries -> pure (dropPending sid st, Left BadCode)
          | otherwise -> pure (st {stPending = Map.insert sid p {pTries = pTries p + 1} (stPending st)}, Left BadCode)
        Just step -> do
          let user = pUser p
              st' = dropPending sid st
          nonce <- acRandom (axConfig ax) 12
          case sealSecret (key' ax) nonce user (pSecret p) of
            Nothing -> X.throwIO (userError "cannot seal a secret")
            Just sealed -> case pReset p of
              Nothing
                | taken st' user -> pure (st', Left UsernameTaken)
                | otherwise -> login' st' (Account user now (Just sealed) step [] Nothing storeGames 0 Nothing Nothing False) []
              Just rh -> case Map.lookup user (stAccounts st') of
                Just a
                  | Just r <- aReset a
                  , rHash r == rh
                  , rExpires r > now ->
                      -- a confirmed reset is a use: it cancels a deletion request (#417)
                      login' st' (cancelRequest now a {aSecret = Just sealed, aLastStep = step, aReset = Nothing}) []
                _ -> pure (st', Left SetupNotFound)
  where
    login' st a removed = do
      now <- now' ax
      token <- newToken ax
      let h = tokenHash token
          (a', dropped) = addSession (Session h now now now) a
      st' <- commit ax (clearFails (aUser a) st) a' [h] (removed <> dropped)
      pure (st', Right (publicOf a', token))

-- | S8, S11: the username and a code log in; every failure counts toward
-- L7 and answers the same (L8).
loginAccount :: Accounts -> Text -> Text -> IO (Either AccError (PublicAccount, Text))
loginAccount ax raw codeText = case (normalizeUsername raw, validCodeText codeText) of
  (Nothing, _) -> pure (Left BadUsername)
  (_, Nothing) -> pure (Left BadCodeFormat)
  (Just user, Just code) -> modifyMVar (axVar ax) $ \st -> do
    now <- now' ax
    case lockedFor st now user of
      Just secs -> pure (st, Left (TooManyAttempts secs))
      Nothing -> do
        let account = Map.lookup user (stAccounts st)
            -- an unknown name opens a dummy secret, so it costs the same work (L8)
            sealed = maybe dummySealed id (account >>= aSecret)
            opened = openSecret (key' ax) user sealed
            secret = account >>= aSecret >> opened
            lastStep = maybe 0 aLastStep account
            accepted = verifyCode (fromMaybe dummySecret secret) (Just lastStep) now code
        case (account, secret, accepted) of
          (Just a, Just _, Just step) -> do
            token <- newToken ax
            let h = tokenHash token
                -- a login is a use: it cancels a deletion request (#417)
                (a', dropped) = addSession (Session h now now now) (cancelRequest now a {aLastStep = step})
            st' <- commit ax (clearFails user st) a' [h] dropped
            pure (st', Right (publicOf a', token))
          _ -> pure (registerFail now user st, Left BadCode)

-- | S9, L11: a visit with a session token. A valid session starts its 30
-- days again; the answer's 'Bool' says the cookie should be cleared (an
-- unknown or ended session).
visitSession :: Accounts -> Maybe Text -> IO (Maybe PublicAccount, Bool)
visitSession _ Nothing = pure (Nothing, False)
visitSession ax (Just token) = modifyMVar (axVar ax) $ \st -> do
  now <- now' ax
  let h = tokenHash token
  case Map.lookup h (stBySession st) >>= (`Map.lookup` stAccounts st) of
    Nothing -> pure (st, (Nothing, True))
    Just a -> case filter ((== h) . sHash) (aSessions a) of
      [] -> pure (st, (Nothing, True))
      (s : _)
        | diffUTCTime now (sSeen s) >= sessionSeconds -> do
            st' <- commit ax st a {aSessions = filter ((/= h) . sHash) (aSessions a)} [] [h]
            pure (st', (Nothing, True))
        | isJust (aDeleteRequest a) || diffUTCTime now (sSaved s) >= saveSeenSeconds -> do
            -- a visit is a use: a deletion request ends, written at once (#417)
            let a' = cancelRequest now (replace a h s {sSeen = now, sSaved = now})
            st' <- commit ax st a' [] []
            pure (st', (Just (publicOf a'), False))
        | otherwise ->
            -- in memory only; written at most once an hour (L11)
            pure (st {stAccounts = Map.insert (aUser a) (replace a h s {sSeen = now}) (stAccounts st)}, (Just (publicOf a), False))
  where
    replace a h s = a {aSessions = map (\x -> if sHash x == h then s else x) (aSessions a)}

-- | S10, L12: ends this session only.
logoutSession :: Accounts -> Maybe Text -> IO ()
logoutSession _ Nothing = pure ()
logoutSession ax (Just token) = modifyMVar (axVar ax) $ \st -> do
  let h = tokenHash token
  case Map.lookup h (stBySession st) >>= (`Map.lookup` stAccounts st) of
    Nothing -> pure (st, ())
    Just a -> do
      st' <- commit ax st a {aSessions = filter ((/= h) . sHash) (aSessions a)} [] [h]
      pure (st', ())

-- | S13: every account, sorted by username, with no secret or hash; only
-- live sessions count. The function gives an account's own entries (E54,
-- H10), which the history knows, by its username and creation time.
listAccounts :: Accounts -> (Text -> UTCTime -> Int) -> IO [AccountRow]
listAccounts ax ownEntries = do
  st <- readMVar (axVar ax)
  now <- now' ax
  pure
    [ AccountRow (aUser a) (stateOf a) (aCreated a) (if null ss then Nothing else Just (maximum (map sSeen ss))) (length ss) (aStoreGames a) (ownEntries (aUser a) (aCreated a)) (aHistoryOpens a) (aDeleteRequest a) (maybe False (\t -> diffUTCTime now t >= deleteWaitSeconds) (aDeleteRequest a))
    | a <- Map.elems (stAccounts st)
    , let ss = filter (\x -> diffUTCTime now (sSeen x) < sessionSeconds) (aSessions a)
    ]

-- | S14, L15: ends every session, drops the secret, lifts the username's
-- lock (L7) and answers a one-time reset code.
resetAccount :: Accounts -> Text -> IO (Either AccError ResetInfo)
resetAccount ax raw = case normalizeUsername raw of
  Nothing -> pure (Left NoSuchAccount)
  Just user -> modifyMVar (axVar ax) $ \st -> case Map.lookup user (stAccounts st) of
    Nothing -> pure (st, Left NoSuchAccount)
    Just a -> do
      now <- now' ax
      code <- newResetCode ax
      let expires = addUTCTime resetSeconds now
          a' = a {aSecret = Nothing, aSessions = [], aReset = Just (Reset (sha256Hex (encodeUtf8 code)) expires)}
      -- the reset also lifts a lock (L7): the player starts again with the new code
      st' <- commit ax (clearFails user st) a' [] (map sHash (aSessions a))
      pure (st', Right (ResetInfo user code expires))

-- Deleting an account (#408) ------------------------------------------------------------

-- | A player deletes their own account with a fresh code (#408): a valid
-- session, then a code as at login. A wrong or used code deletes nothing
-- and counts toward the username's lock (L7), and a locked name is refused,
-- as a login is. With a correct code @forget@ removes the account's marks
-- from the history first ('PaperSoccer.History.forgetAccount'), then the
-- account's file goes, last, with its secret and every session: a crash in
-- between leaves the account, and repeating the deletion completes it. If
-- @forget@ or the removal fails ('DeleteFailed'), nothing in memory changes
-- and the account file stays. Answers the username.
deleteAccount :: Accounts -> Maybe Text -> Text -> (Text -> IO ()) -> IO (Either AccError Text)
deleteAccount ax mToken codeText forget = modifyMVar (axVar ax) $ \st -> do
  now <- now' ax
  case mToken >>= liveAccount st now of
    Nothing -> pure (st, Left NoSession)
    Just a -> case validCodeText codeText of
      Nothing -> pure (st, Left BadCodeFormat)
      Just code
        | Just secs <- lockedFor st now (aUser a) -> pure (st, Left (TooManyAttempts secs))
        | Just secret <- aSecret a >>= openSecret (key' ax) (aUser a)
        , Just _ <- verifyCode secret (Just (aLastStep a)) now code -> do
            r <- removeAccount ax st a forget
            pure (either (\e -> (st, Left e)) (\st' -> (st', Right (aUser a))) r)
        | otherwise -> pure (registerFail now (aUser a) st, Left BadCode)

-- | The administrator deletes an account (#408), with the same result as
-- 'deleteAccount'. An account whose file could not be read at start
-- (@stBroken@) is refused with 'AccountUnreadable' and nothing is touched:
-- its file is never deleted unread; the administrator looks at it by hand.
adminDeleteAccount :: Accounts -> Text -> (Text -> IO ()) -> IO (Either AccError Text)
adminDeleteAccount ax raw forget = case normalizeUsername raw of
  Nothing -> pure (Left NoSuchAccount)
  Just user -> modifyMVar (axVar ax) $ \st -> case Map.lookup user (stAccounts st) of
    Just a -> do
      r <- removeAccount ax st a forget
      pure (either (\e -> (st, Left e)) (\st' -> (st', Right user)) r)
    Nothing
      | Set.member user (stBroken st) -> pure (st, Left AccountUnreadable)
      | otherwise -> pure (st, Left NoSuchAccount)

-- | The history's marks first, the file last; then the account, its
-- sessions, its lock count and its open counter's time leave memory, and
-- the username is free. When @forget@ throws (the history could not save
-- an entry) or the file cannot be removed, the error is logged, the file
-- and the state stay as they were and the answer is 'DeleteFailed'.
removeAccount :: Accounts -> St -> Account -> (Text -> IO ()) -> IO (Either AccError St)
removeAccount ax st a forget = do
  let user = aUser a
  forgot <- X.try (forget user)
  removed <- case forgot of
    Left (err :: X.IOException) -> pure (Left err)
    Right () -> do
      r <- X.try (removeFile (accountPath (acDataDir (axConfig ax)) user))
      pure $ case r of
        Left (err :: X.IOException) | not (isDoesNotExistError err) -> Left err
        _ -> Right ()
  case removed of
    Left err -> do
      hPutStrLn stderr ("accounts: the deletion of " <> T.unpack user <> " failed, the account stays: " <> show err)
      pure (Left DeleteFailed)
    Right () -> pure . Right $
      st
      { stAccounts = Map.delete user (stAccounts st)
      , stBySession = Map.filter (/= user) (stBySession st)
      , stFails = Map.delete user (stFails st)
      , stOpensSaved = Map.delete user (stOpensSaved st)
      }

-- Deletion requests (#417) ----------------------------------------------------------------

-- | Believes, besides loopback, the forwarded address of these proxies
-- (their addresses as the connection shows them).
trustProxies :: [Text] -> Accounts -> Accounts
trustProxies ps ax = ax {axTrusted = ps}

-- | Whether a connection from this address is a trusted proxy: loopback
-- (@127.0.0.0/8@, @::1@, @::ffff:127.x.x.x@) or one given to 'trustProxies'.
trustsProxy :: Accounts -> Text -> Bool
trustsProxy ax h = "127." `T.isPrefixOf` h || h == "::1" || "::ffff:127." `T.isPrefixOf` T.toLower h || h `elem` axTrusted ax

-- | Any use of the account (a login, a visit with a valid session, a
-- confirmed reset) cancels a waiting deletion request; the player is told
-- once ('aDeleteNotice') and a new request waits 30 days.
cancelRequest :: UTCTime -> Account -> Account
cancelRequest now a = case aDeleteRequest a of
  Nothing -> a
  Just _ -> a {aDeleteRequest = Nothing, aDeleteClosed = Just now, aDeleteNotice = True}

-- | Whether a new request for the account is taken: none is waiting and the
-- last one was not cancelled or rejected in the last 30 days.
takesRequest :: UTCTime -> Account -> Bool
takesRequest now a =
  isNothing (aDeleteRequest a) && maybe True (\t -> diffUTCTime now t >= deleteWaitSeconds) (aDeleteClosed a)

-- | Drops the counts older than 24 hours.
sweepRequests :: UTCTime -> St -> St
sweepRequests now st =
  st
    { stReqByAddr = Map.filter (not . null) (Map.map (filter fresh) (stReqByAddr st))
    , stReqSite = Seq.dropWhileL (not . fresh) (stReqSite st)
    }
  where
    fresh t = diffUTCTime now t < 86400

-- | A request, from anyone, to delete a named account (#417). The answer is
-- always the same, so it says nothing: only a real account's request is
-- saved, as its date in the account file, and only within the limits (one
-- waiting request per account, none within 30 days of a cancelled or
-- rejected one, 'maxRequestsPerAddress' per network address and
-- 'maxRequestsPerDay' for the site, both over the last 24 hours). The
-- address is kept only as a salted hash in memory, for 24 hours. Nothing is
-- ever deleted by this; the administrator decides. A write the disk refuses
-- is logged without the address and the answer stays the same.
requestDeletion :: Accounts -> Text -> Maybe Text -> IO ()
requestDeletion ax addr mRaw = modifyMVar (axVar ax) $ \st0 -> do
  now <- now' ax
  let st1 = sweepRequests now st0
      byAddr = stReqByAddr st1
      key = sha256Hex (axSalt ax <> encodeUtf8 addr)
      mine = maybe 0 length (Map.lookup key byAddr)
      room = Map.member key byAddr || Map.size byAddr < maxAddresses
  if mine >= maxRequestsPerAddress || not room
    then pure (st1, ())
    else do
      let st2 = st1 {stReqByAddr = Map.insertWith (<>) key [now] byAddr}
      case mRaw >>= normalizeUsername >>= (`Map.lookup` stAccounts st2) of
        Just a
          | takesRequest now a
          , Seq.length (stReqSite st2) < maxRequestsPerDay -> do
              r <- X.try (commit ax st2 a {aDeleteRequest = Just now} [] [])
              case r of
                Left (err :: X.IOException) -> do
                  hPutStrLn stderr ("accounts: a deletion request could not be saved: " <> show err)
                  pure (st2, ())
                Right st3 -> pure (st3 {stReqSite = stReqSite st3 |> now}, ())
        _ -> pure (st2, ())

-- | The administrator rejects a waiting request (#417): the request goes,
-- the account stays as it was, and a new request waits 30 days.
rejectDeleteRequest :: Accounts -> Text -> IO (Either AccError Text)
rejectDeleteRequest ax raw = case normalizeUsername raw of
  Nothing -> pure (Left NoSuchAccount)
  Just user -> modifyMVar (axVar ax) $ \st -> case Map.lookup user (stAccounts st) of
    Nothing -> pure (st, Left NoSuchAccount)
    Just a
      | isNothing (aDeleteRequest a) -> pure (st, Left NoDeleteRequest)
      | otherwise -> do
          now <- now' ax
          st' <- commit ax st a {aDeleteRequest = Nothing, aDeleteClosed = Just now} [] []
          pure (st', Right user)

-- | The player has seen that a request was cancelled (#417): the notice is
-- not shown again. Not a visit (H3). 'Nothing' without a valid session.
dismissDeleteNotice :: Accounts -> Maybe Text -> IO (Maybe PublicAccount)
dismissDeleteNotice _ Nothing = pure Nothing
dismissDeleteNotice ax (Just token) = modifyMVar (axVar ax) $ \st -> do
  now <- now' ax
  case liveAccount st now token of
    Nothing -> pure (st, Nothing)
    Just a
      | not (aDeleteNotice a) -> pure (st, Just (publicOf a))
      | otherwise -> do
          let a' = a {aDeleteNotice = False}
          st' <- commit ax st a' [] []
          pure (st', Just (publicOf a'))

-- Own history (E54) -------------------------------------------------------------------

-- | The account of a valid session, read only (E54, H3): it is not a visit,
-- so the 30 days do not start again and nothing is written. A missing,
-- unknown or ended session is 'Nothing'.
sessionUser :: Accounts -> Maybe Text -> IO (Maybe PublicAccount)
sessionUser _ Nothing = pure Nothing
sessionUser ax (Just token) = do
  st <- readMVar (axVar ax)
  now <- now' ax
  pure (publicOf <$> liveAccount st now token)

-- | The account of a session that has not ended.
liveAccount :: St -> UTCTime -> Text -> Maybe Account
liveAccount st now token = do
  let h = tokenHash token
  a <- Map.lookup h (stBySession st) >>= (`Map.lookup` stAccounts st)
  case filter ((== h) . sHash) (aSessions a) of
    (s : _) | diffUTCTime now (sSeen s) < sessionSeconds -> Just a
    _ -> Nothing

-- | Ticks or unticks the box of a valid session's account (E54, H1, R1) and
-- saves it; not a visit (H3). 'Nothing' without a valid session.
setStoreGames :: Accounts -> Maybe Text -> Bool -> IO (Maybe PublicAccount)
setStoreGames _ Nothing _ = pure Nothing
setStoreGames ax (Just token) on = modifyMVar (axVar ax) $ \st -> do
  now <- now' ax
  case liveAccount st now token of
    Nothing -> pure (st, Nothing)
    Just a
      | aStoreGames a == on -> pure (st, Just (publicOf a))
      | otherwise -> do
          let a' = a {aStoreGames = on}
          st' <- commit ax st a' [] []
          pure (st', Just (publicOf a'))

-- | Whether the account has the box ticked now (H2: a series' later games).
storesGames :: Accounts -> Text -> IO Bool
storesGames ax user = maybe False aStoreGames . Map.lookup user . stAccounts <$> readMVar (axVar ax)

-- | Counts one own entry opened by the account (H10). The count is written
-- at most once an hour per account, as a visit is (L11), so a client
-- opening entries in a loop does not rewrite the file each time; any other
-- write of the account carries the count in memory, and a crash loses at
-- most an hour of opens.
countOpen :: Accounts -> Text -> IO ()
countOpen ax user = modifyMVar (axVar ax) $ \st -> case Map.lookup user (stAccounts st) of
  Nothing -> pure (st, ())
  Just a -> do
    now <- now' ax
    let a' = a {aHistoryOpens = aHistoryOpens a + 1}
        due = maybe True (\t -> diffUTCTime now t >= saveSeenSeconds) (Map.lookup user (stOpensSaved st))
    if due
      then do
        st' <- commit ax st a' [] []
        pure (st' {stOpensSaved = Map.insert user now (stOpensSaved st')}, ())
      else pure (st {stAccounts = Map.insert user a' (stAccounts st)}, ())
