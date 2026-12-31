{-# LANGUAGE OverloadedStrings #-}

-- | Person against person (spec @.ai/specs/2026-12-24-person-vs-person.md@,
-- E52): two people on their own devices play one game by an invite link or
-- its six-character join code.
-- This module is pure: the PvpGame record, the operations the endpoints
-- perform on it, the time limits (Q23, P20-P23) and its JSON. The HTTP layer,
-- the random ids and seat tokens, the locks and the sweep are in
-- "PaperSoccer.Server".
--
-- Every pass is checked by the readable engine, the reference (D04), exactly
-- as in a game against a bot (J5). The bitboard engine is not used: nobody
-- searches here.
module PaperSoccer.Pvp
  ( -- * The record
    PvpGame (..)
  , Role (..)
  , PvpEnd (..)
  , PvpState (..)
  , newPvp
  , pvpState
  , pvpStateText
  , seatOfRole
    -- * Join codes
  , codeAlphabet
  , codeLength
  , codeFromBytes
  , normaliseCode
    -- * Seat tokens (P2)
  , tokenMatches
  , roleOf
    -- * Operations (S01-S03)
  , joinPvp
  , joinable
  , pvpPass
  , pvpResign
    -- * Held passes: take back and confirm (#440)
  , pvpHold
  , pvpUndo
  , pvpConfirm
  , pvpConfirmDeadline
    -- * Rematch (#395)
  , Rematch (..)
  , RematchMove (..)
  , rematchSeconds
  , rematchMove
  , proposeRematch
  , agreeRematch
  , rematchGame
  , cancelRematch
    -- * Time limits (Q23, P20-P23)
  , inviteSeconds
  , turnSeconds
  , inviteExpiresAt
  , turnDeadline
  , expire
    -- * Nicknames and bodies (P6)
  , validNickname
  , parseNewPvp
  , validLinkBase
  , inviteLink
  , parseJoin
    -- * JSON
  , pvpJson
  , pvpRematchJson
  , pvpPassesJson
  , pvpResultJson
  , roleText
  ) where

import Data.Aeson (Value (..), object, (.=))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Bits (xor, (.|.))
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.Char (isAlphaNum, isControl, isSpace)
import Data.Maybe (isJust, isNothing)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time (NominalDiffTime, UTCTime, addUTCTime)
import PaperSoccer.Api (ApiError (..), SeatPass (..), parseSizeField)
import PaperSoccer.Board
import PaperSoccer.History (formatTimeMs, truncateMs)
import PaperSoccer.Pending
import PaperSoccer.QrCode qualified as Qr
import PaperSoccer.Readable qualified as R

-- | Who holds a seat: the person who created the game, or the one who joined.
data Role = Host | Guest
  deriving (Eq, Show)

-- | How a PvP game ended besides the position's own ending (goal, own goal,
-- stuck: 'R.ending').
data PvpEnd
  = Resigned Player
  -- ^ that seat resigned (J4)
  | TimedOut Player
  -- ^ that seat did not pass within 'turnSeconds' (P21, P22)
  | InviteExpired
  -- ^ nobody joined within 'inviteSeconds' (P20, T1)
  deriving (Eq, Show)

data PvpState = Waiting | On | Over | Expired
  deriving (Eq, Show)

-- | The rematch of a finished game (#395, spec addendum R-1..R-12): one of
-- the two players proposes the next game and the other accepts, declines or
-- lets it lapse. Every constructor names the proposer.
data Rematch
  = Proposed Role UTCTime
  -- ^ waiting for the other player's answer until the given time
  | Agreed Role Text ByteString ByteString
  -- ^ the new game's id and its host and guest seat tokens: each seat's
  -- token goes only to that seat's own @POST …/rematch@ (R-4)
  | Declined Role
  | Withdrawn Role
  | Lapsed Role
  deriving (Eq, Show)

-- | One PvP game. The seat tokens live here and nowhere else: they are never
-- in a GET answer, never saved and never logged (P2).
data PvpGame = PvpGame
  { pgId :: Text
  , pgCode :: Text
  -- ^ the join code ('codeAlphabet', 'codeLength'): shown and resolved only
  -- while the game is @waiting@, never saved
  , pgSize :: Size
  , pgHost :: Text
  -- ^ the host's nickname
  , pgHostToken :: ByteString
  , pgGuest :: Maybe Text
  , pgGuestToken :: Maybe ByteString
  , pgHostSeat :: Maybe Player
  -- ^ drawn at the join (P4); 'First' moves first and attacks the top goal
  , pgPosition :: R.Position
  , pgPasses :: [SeatPass]
  -- ^ newest first
  , pgMove :: Int
  -- ^ the index of the move in progress
  , pgEnd :: Maybe PvpEnd
  , pgCreatedAt :: UTCTime
  , pgJoinedAt :: Maybe UTCTime
  , pgTurnSince :: UTCTime
  -- ^ when the clock of the side to move started: the join, or the latest
  -- accepted pass (a bounce restarts it, P21)
  , pgLinkBase :: Maybe Text
  -- ^ the page address the host's client sent ('validLinkBase', E58): the
  -- invite link is @linkBase#k/code@. Kept with the live game only: never
  -- saved and never shown to the guest or the admin
  , pgRematch :: Maybe Rematch
  -- ^ the rematch after the end (#395); live only, never saved
  , pgPending :: Pending
  -- ^ the held passes of the side to move, not yet confirmed (#440): both
  -- players see them, but they are not in 'pgPasses', so never saved
  }
  deriving (Eq, Show)

-- | A new game in state @waiting@, created now by the host, with the
-- host's optional @linkBase@ (E58).
newPvp :: Text -> Text -> ByteString -> UTCTime -> Size -> Text -> Maybe Text -> PvpGame
newPvp gid jc token now s nick lb =
  PvpGame
    { pgId = gid
    , pgCode = jc
    , pgSize = s
    , pgHost = nick
    , pgHostToken = token
    , pgGuest = Nothing
    , pgGuestToken = Nothing
    , pgHostSeat = Nothing
    , pgPosition = R.newGame s
    , pgPasses = []
    , pgMove = 0
    , pgEnd = Nothing
    , pgCreatedAt = truncateMs now
    , pgJoinedAt = Nothing
    , pgTurnSince = truncateMs now
    , pgLinkBase = lb
    , pgRematch = Nothing
    , pgPending = noPending
    }

pvpState :: PvpGame -> PvpState
pvpState g
  | pgEnd g == Just InviteExpired = Expired
  | isJust (pgEnd g) || isJust (R.ending (pgPosition g)) = Over
  | isNothing (pgGuest g) = Waiting
  | otherwise = On

pvpStateText :: PvpState -> Text
pvpStateText s = case s of
  Waiting -> "waiting"
  On -> "on"
  Over -> "over"
  Expired -> "expired"

-- | The seat a role sits in, once the guest joined.
seatOfRole :: PvpGame -> Role -> Maybe Player
seatOfRole g r = case (r, pgHostSeat g) of
  (_, Nothing) -> Nothing
  (Host, Just s) -> Just s
  (Guest, Just s) -> Just (other s)

-- Join codes ------------------------------------------------------------------------

-- | The characters of a join code: capital Latin letters and digits without
-- the look-alikes I, L, O, 0 and 1 (31 characters).
codeAlphabet :: String
codeAlphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

-- | A join code has this many characters (31^6, about 887 million codes).
codeLength :: Int
codeLength = 6

-- | A join code from random bytes, by rejection sampling: a byte of 248 or
-- more (8 * 31) is skipped, any other picks @codeAlphabet !! (b `mod` 31)@,
-- so every character is equally likely. 'Nothing' when the bytes give fewer
-- than 'codeLength' characters.
codeFromBytes :: ByteString -> Maybe Text
codeFromBytes bytes
  | length picked >= codeLength = Just (T.pack (take codeLength picked))
  | otherwise = Nothing
  where
    n = length codeAlphabet
    limit = 256 - 256 `mod` n
    picked = [codeAlphabet !! (fromIntegral b `mod` n) | b <- BS.unpack bytes, fromIntegral b < limit]

-- | A typed join code in its canonical form: whitespace and @-@ dropped
-- (anywhere, so @k7m 2qx@ and @K7M-2QX@ work), upper-cased, then exactly
-- 'codeLength' characters of 'codeAlphabet'; otherwise 'Nothing'.
normaliseCode :: Text -> Maybe Text
normaliseCode raw
  | T.length t == codeLength && T.all (`elem` codeAlphabet) t = Just t
  | otherwise = Nothing
  where
    t = T.toUpper (T.filter (\c -> not (isSpace c) && c /= '-') raw)

-- Seat tokens -------------------------------------------------------------------------

-- | Whether the given value is the token: lengths compared first, then every
-- byte, with no early exit (H11). Used for the admin token and the seat
-- tokens alike.
tokenMatches :: ByteString -> ByteString -> Bool
tokenMatches token given =
  BS.length token == BS.length given
    && foldl' (.|.) 0 (BS.zipWith xor token given) == 0

-- | The role whose token the request carried, if any. Both seats are always
-- compared.
roleOf :: Maybe ByteString -> PvpGame -> Maybe Role
roleOf Nothing _ = Nothing
roleOf (Just given) g
  | host = Just Host
  | guest = Just Guest
  | otherwise = Nothing
  where
    host = tokenMatches (pgHostToken g) given
    guest = maybe False (`tokenMatches` given) (pgGuestToken g)

-- Operations ----------------------------------------------------------------------------

-- | The guest takes the free seat (J1, J2): @hostFirst@ is the server's coin
-- (P4). An expired invite is @409 invite-expired@; a game with a guest, or
-- over for another reason, @409 game-taken@. Call 'expire' first.
joinPvp :: UTCTime -> Bool -> ByteString -> Text -> PvpGame -> Either ApiError PvpGame
joinPvp now hostFirst token nick g = do
  joinable g
  Right
    g
      { pgGuest = Just nick
      , pgGuestToken = Just token
      , pgHostSeat = Just (if hostFirst then First else Second)
      , pgJoinedAt = Just (truncateMs now)
      , pgTurnSince = truncateMs now
      }

-- | Whether the guest seat is free: the errors of 'joinPvp' (J2).
joinable :: PvpGame -> Either ApiError ()
joinable g = case pvpState g of
  Waiting -> Right ()
  Expired -> Left InviteExpiredError
  _ -> Left GameTaken

-- | Checks the request's seat for a pass or a resignation: @403@ without a
-- seat's token, @409 game-over@ after the end, @409 not-started@ before the
-- join. Returns the seat.
actingSeat :: Maybe ByteString -> PvpGame -> Either ApiError Player
actingSeat tok g = case roleOf tok g of
  Nothing -> Left NotYourSeat
  Just r -> case pvpState g of
    Over -> Left (Rejected GameOver)
    Expired -> Left (Rejected GameOver)
    Waiting -> Left NotStarted
    On -> maybe (Left NotStarted) Right (seatOfRole g r)

-- | A pass by the seat whose token the request carried (J3), checked by the
-- readable engine (J5). A rejected pass changes nothing. An accepted one
-- restarts the clock, a bounce included (P21). Call 'expire' first.
pvpPass :: UTCTime -> Maybe ByteString -> Point -> PvpGame -> Either ApiError PvpGame
pvpPass now tok to g0 = do
  seat <- actingSeat tok g0
  if R.toMove (pgPosition g0) /= seat then Left (Rejected NotYourTurn) else pure ()
  if pendingEnds seat (pgPending g0) then Left AwaitingConfirmation else pure ()
  -- a pass without @hold@ confirms the passes held before it (#440)
  let g = flushPvp now g0
      pos = pgPosition g
  d <- maybe (Left NotANeighbour) Right (directionTo (R.ball pos) to)
  pos' <- either (Left . Rejected) Right (R.passAs seat d pos)
  pure (enterPass now seat pos' g)

-- | One checked pass entering the game: it restarts the clock (P21).
enterPass :: UTCTime -> Player -> R.Position -> PvpGame -> PvpGame
enterPass now seat pos' g =
  g
    { pgPosition = pos'
    , pgPasses = SeatPass (R.ball pos) (R.ball pos') seat (pgMove g) bounce False : pgPasses g
    , pgMove = if moveEnded then pgMove g + 1 else pgMove g
    , pgTurnSince = truncateMs now
    }
  where
    pos = pgPosition g
    over = isJust (R.ending pos')
    bounce = not over && R.toMove pos' == seat
    moveEnded = not over && not bounce

-- | The held passes entering the game at @now@, as they were checked.
flushPvp :: UTCTime -> PvpGame -> PvpGame
flushPvp now g = (foldl enter g (reverse (pnSteps (pgPending g)))) {pgPending = noPending}
  where
    seat = R.toMove (pgPosition g)
    enter acc (_, pos') = enterPass now seat pos' acc

-- | A held pass (@"hold": true@, #440) by the seat whose token the request
-- carried: checked by the readable engine from the position after the
-- passes already held. It does not enter the game until 'pvpConfirm'; the
-- other player sees it as provisional. A held bounce restarts the clock
-- only when it holds more passes than this turn ever held before, so a pass
-- taken back and made again gives no extra time. Call 'expire' first.
pvpHold :: UTCTime -> Maybe ByteString -> Point -> PvpGame -> Either ApiError PvpGame
pvpHold now tok to g = do
  seat <- actingSeat tok g
  let base = pgPosition g
      p = pgPending g
  if R.toMove base /= seat then Left (Rejected NotYourTurn) else pure ()
  d <- maybe (Left NotANeighbour) Right (directionTo (R.ball (pendingPosition base p)) to)
  p' <- case holdStep now seat base d p of
    Left Nothing -> Left AwaitingConfirmation
    Left (Just e) -> Left (Rejected e)
    Right q -> Right q
  let further = pnReach p' > pnReach p && not (pendingEnds seat p')
  pure g {pgPending = p', pgTurnSince = if further then truncateMs now else pgTurnSince g}

-- | The seat's own held passes: @403@ without a seat's token, @409
-- not-your-turn@ for the waiting seat, @409 pending-changed@ when the
-- request's count is stale (a double press, #440).
heldBy :: Maybe ByteString -> Maybe Int -> PvpGame -> Either ApiError Player
heldBy tok expected g = do
  seat <- actingSeat tok g
  if R.toMove (pgPosition g) /= seat then Left (Rejected NotYourTurn) else pure ()
  case expected of
    Just n | n /= pendingCount (pgPending g) -> Left PendingChanged
    _ -> Right seat

-- | Takes back the seat's newest held pass (#440).
pvpUndo :: Maybe ByteString -> Maybe Int -> PvpGame -> Either ApiError PvpGame
pvpUndo tok expected g = do
  _ <- heldBy tok expected g
  maybe (Left NothingPending) (\p -> Right g {pgPending = p}) (undoStep (pgPending g))

-- | Confirms the seat's held move at @now@ (#440): its passes enter the
-- game and the other seat's turn starts.
pvpConfirm :: UTCTime -> Maybe ByteString -> Maybe Int -> PvpGame -> Either ApiError PvpGame
pvpConfirm now tok expected g = do
  seat <- heldBy tok expected g
  if pendingCount (pgPending g) == 0
    then Left NothingPending
    else
      if not (pendingEnds seat (pgPending g))
        then Left MoveNotFinished
        else Right (flushPvp now g)

-- | When the held move confirms itself (#440): one minute after it was
-- finished, never after the turn's deadline. 'Nothing' unless a finished
-- move is held in a game that is on.
pvpConfirmDeadline :: PvpGame -> Maybe UTCTime
pvpConfirmDeadline g
  | pvpState g == On = confirmDeadline (turnDeadline g) (pgPending g)
  | otherwise = Nothing

-- | Either seat resigns while the game is on (J4).
pvpResign :: Maybe ByteString -> PvpGame -> Either ApiError PvpGame
pvpResign tok g = do
  seat <- actingSeat tok g
  pure g {pgEnd = Just (Resigned seat), pgPending = noPending}

-- Rematch (#395) ---------------------------------------------------------------------------

-- | A rematch proposal lapses this long after it was made (R-6), the same as
-- the time for a turn (P21).
rematchSeconds :: NominalDiffTime
rematchSeconds = 600

-- | What a seat's @POST …/rematch@ does (R-2, R-3).
data RematchMove
  = Propose
  -- ^ nothing pending: this seat proposes
  | Accept
  -- ^ the other seat proposed: this agrees, so the new game starts (both
  -- proposing at once comes to this too, R-5)
  | Again
  -- ^ this seat's own pending proposal, or the agreed rematch: nothing
  -- changes, the answer repeats (with this seat's new token once agreed)
  deriving (Eq, Show)

-- | The request's seat and what its @POST …/rematch@ does: @403
-- not-your-seat@ without a seat's token, @409 game-not-over@ while the game
-- is waiting or on, @409 no-rematch@ for an expired invite (R-7). Call
-- 'expire' first.
rematchMove :: Maybe ByteString -> PvpGame -> Either ApiError (Role, RematchMove)
rematchMove tok g = case roleOf tok g of
  Nothing -> Left NotYourSeat
  Just r -> case pvpState g of
    Waiting -> Left PvpNotOver
    On -> Left PvpNotOver
    Expired -> Left NoRematch
    Over -> Right . (,) r $ case pgRematch g of
      Just (Proposed p _) | p == r -> Again | otherwise -> Accept
      Just Agreed {} -> Again
      _ -> Propose

-- | The seat @r@ proposes at @now@ (R-2): the proposal lapses after
-- 'rematchSeconds'.
proposeRematch :: UTCTime -> Role -> PvpGame -> PvpGame
proposeRematch now r g = g {pgRematch = Just (Proposed r (addUTCTime rematchSeconds (truncateMs now)))}

-- | The rematch is agreed: the new game's id and seat tokens (R-3). The
-- proposer stays the pending proposal's, or @accepter@'s other seat.
agreeRematch :: Role -> Text -> ByteString -> ByteString -> PvpGame -> PvpGame
agreeRematch accepter gid hostTok guestTok g = g {pgRematch = Just (Agreed proposer gid hostTok guestTok)}
  where
    proposer = case pgRematch g of
      Just (Proposed p _) -> p
      _ -> if accepter == Host then Guest else Host

-- | The next game of a finished one (R-8, R-9): the same board and
-- nicknames, each person in the same role with a new seat token, already
-- @on@ at @now@ (the first turn's clock starts at the agreement). The seat
-- that did not start the finished game starts this one. It has no join code
-- and no invite link, and its guest seat is taken, so nobody can join it.
rematchGame :: Text -> UTCTime -> ByteString -> ByteString -> PvpGame -> PvpGame
rematchGame gid now hostTok guestTok old =
  (newPvp gid "" hostTok now (pgSize old) (pgHost old) Nothing)
    { pgGuest = pgGuest old
    , pgGuestToken = Just guestTok
    , pgHostSeat = Just (maybe First other (pgHostSeat old))
    , pgJoinedAt = Just (truncateMs now)
    }

-- | Declines (the other seat) or withdraws (the proposer) a pending
-- proposal (R-6): @403 not-your-seat@ without a seat's token, @409
-- no-proposal@ when none is pending.
cancelRematch :: Maybe ByteString -> PvpGame -> Either ApiError PvpGame
cancelRematch tok g = case roleOf tok g of
  Nothing -> Left NotYourSeat
  Just r -> case pgRematch g of
    Just (Proposed p _)
      | pvpState g == Over -> Right g {pgRematch = Just (if p == r then Withdrawn p else Declined p)}
    _ -> Left NoProposal

-- Time limits ---------------------------------------------------------------------------

-- | An invite with no guest expires this long after it was created (P20,
-- approved by the owner on 2026-12-24).
inviteSeconds :: NominalDiffTime
inviteSeconds = 3600

-- | The side to move must pass within this (P21).
turnSeconds :: NominalDiffTime
turnSeconds = 600

inviteExpiresAt :: PvpGame -> UTCTime
inviteExpiresAt g = addUTCTime inviteSeconds (pgCreatedAt g)

turnDeadline :: PvpGame -> UTCTime
turnDeadline g = addUTCTime turnSeconds (pgTurnSince g)

-- | Ends the game when a limit has passed by @now@ (P23): a @waiting@ game
-- at 'inviteExpiresAt' or later is expired, an @on@ game at 'turnDeadline'
-- or later is lost by the side to move. Anything else is returned as it is.
expire :: UTCTime -> PvpGame -> PvpGame
expire now g = case pvpState g of
  Waiting | now >= inviteExpiresAt g -> g {pgEnd = Just InviteExpired}
  -- a finished held move confirms itself first (#440), at its deadline
  On | Just t <- pvpConfirmDeadline g, now >= t -> expire now (flushPvp t g)
  On | now >= turnDeadline g -> g {pgEnd = Just (TimedOut (R.toMove (pgPosition g))), pgPending = noPending}
  Over | Just (Proposed r t) <- pgRematch g, now >= t -> g {pgRematch = Just (Lapsed r)}
  _ -> g

-- Nicknames and bodies --------------------------------------------------------------------

-- | A nickname by P6: surrounding whitespace trimmed, then 1-20 code points,
-- letters and digits of any script, space, @-@, @_@, @.@ and @'@, and no two
-- spaces in a row.
validNickname :: Text -> Maybe Text
validNickname raw
  | T.length t >= 1 && T.length t <= 20 && T.all allowed t && not ("  " `T.isInfixOf` t) = Just t
  | otherwise = Nothing
  where
    t = T.strip raw
    allowed c = isAlphaNum c || c `elem` (" -_.'" :: String)

field :: Text -> Value -> Maybe Value
field k (Object o) = KeyMap.lookup (Key.fromText k) o
field _ _ = Nothing

nicknameOf :: Value -> Either ApiError Text
nicknameOf v = case field "nickname" v of
  Just (String t) | Just n <- validNickname t -> Right n
  _ -> Left BadNickname

-- | A @linkBase@ by E58: at most 200 code points, starting @http://@ or
-- @https://@, with no @#@, no whitespace and no control characters.
validLinkBase :: Text -> Maybe Text
validLinkBase t
  | T.length t <= 200
      && ("http://" `T.isPrefixOf` t || "https://" `T.isPrefixOf` t)
      && T.all (\c -> c /= '#' && not (isSpace c) && not (isControl c)) t =
      Just t
  | otherwise = Nothing

linkBaseOf :: Value -> Either ApiError (Maybe Text)
linkBaseOf v = case field "linkBase" v of
  Nothing -> Right Nothing
  Just (String t) | Just lb <- validLinkBase t -> Right (Just lb)
  Just _ -> Left BadLinkBase

-- | The NewPvp body (C1, C3, E58): @size@ optional, @nickname@ required,
-- @linkBase@ optional.
parseNewPvp :: Maybe Value -> Either ApiError (Size, Text, Maybe Text)
parseNewPvp (Just v@(Object _)) = (,,) <$> parseSizeField v <*> nicknameOf v <*> linkBaseOf v
parseNewPvp Nothing = Left BadNickname
parseNewPvp (Just _) = Left (BadRequest "the body must be a JSON object")

-- | The join body, @{"nickname": "…"}@ (J1).
parseJoin :: Maybe Value -> Either ApiError Text
parseJoin (Just v@(Object _)) = nicknameOf v
parseJoin Nothing = Left BadNickname
parseJoin (Just _) = Left (BadRequest "the body must be a JSON object")

-- JSON -------------------------------------------------------------------------------------

pointJson :: Point -> Value
pointJson (x, y) = object ["x" .= x, "y" .= y]

sizeJson :: Size -> Value
sizeJson s = object ["id" .= sizeName s, "length" .= sizeLength s, "width" .= sizeWidth s]

seatText :: Player -> Text
seatText First = "first"
seatText Second = "second"

roleText :: Role -> Text
roleText Host = "host"
roleText Guest = "guest"

passJson :: SeatPass -> Value
passJson p =
  object
    [ "from" .= pointJson (spFrom p)
    , "to" .= pointJson (spTo p)
    , "by" .= seatText (spBy p)
    , "move" .= spMove p
    , "bounce" .= spBounce p
    ]

-- | Every pass, oldest first, in the Match pass shape (@by@ is a seat).
pvpPassesJson :: PvpGame -> [Value]
pvpPassesJson = map passJson . reverse . pgPasses

-- | The Result with seats, or @null@ while the game is on or waiting.
pvpResultJson :: PvpGame -> Value
pvpResultJson g = case pgEnd g of
  Just (Resigned s) -> result "resign" (seat s) (seat (other s)) Null
  Just (TimedOut s) -> result "timeout" (seat s) (seat (other s)) Null
  Just InviteExpired -> result "invite-expired" Null Null Null
  Nothing -> case R.ending (pgPosition g) of
    Nothing -> Null
    Just e@(Goal p) -> result "goal" (seat p) (seat (winner e)) (String "R04")
    Just e@(OwnGoal p) -> result "own-goal" (seat p) (seat (winner e)) (String "R04")
    Just e@(Stuck p) -> result "stuck" (seat p) (seat (winner e)) (String "R07")
  where
    seat = String . seatText
    result :: Text -> Value -> Value -> Value -> Value
    result kind by win rule = object ["kind" .= kind, "by" .= by, "winner" .= win, "rule" .= rule]

-- | The short invite link of a game with a @linkBase@: @linkBase#k/code@
-- (E58).
inviteLink :: PvpGame -> Maybe Text
inviteLink g = (\lb -> lb <> "#k/" <> pgCode g) <$> pgLinkBase g

-- | The PvpGame object as seen at @now@ by @you@ (the role whose token the
-- request carried, or 'Nothing' for a viewer). @token@ is the seat token to
-- send back, only in the answers of create and join (P2).
pvpJson :: UTCTime -> Maybe Role -> Maybe ByteString -> PvpGame -> Value
pvpJson now you token = pvpJsonWith False now you token

-- | The PvpGame as the answer to a seat's own @POST …/rematch@ (R-4): once
-- the rematch is agreed, @rematch.seatToken@ carries that seat's token of
-- the new game. No other answer ever carries it.
pvpRematchJson :: UTCTime -> Role -> PvpGame -> Value
pvpRematchJson now you = pvpJsonWith True now (Just you) Nothing

tokenText :: ByteString -> Text
tokenText = T.pack . map (toEnum . fromIntegral) . BS.unpack

-- | The @rematch@ field (R-10): @null@ for a viewer and before any proposal.
rematchJson :: Bool -> Maybe Role -> PvpGame -> Value
rematchJson withToken you g = case (you, pgRematch g) of
  (Just r, Just rm) -> object $ case rm of
    Proposed p t -> fields "proposed" p (String (formatTimeMs t)) Null
    Agreed p gid ht gt ->
      fields "agreed" p Null (String gid)
        <> ["seatToken" .= tokenText (if r == Host then ht else gt) | withToken]
    Declined p -> fields "declined" p Null Null
    Withdrawn p -> fields "withdrawn" p Null Null
    Lapsed p -> fields "lapsed" p Null Null
  _ -> Null
  where
    fields :: Text -> Role -> Value -> Value -> [(Key.Key, Value)]
    fields st p deadline gid = ["state" .= st, "by" .= roleText p, "until" .= deadline, "game" .= gid]

pvpJsonWith :: Bool -> UTCTime -> Maybe Role -> Maybe ByteString -> PvpGame -> Value
pvpJsonWith withToken now you token g =
  object $
    [ "id" .= pgId g
    , "size" .= sizeJson (pgSize g)
    , "state" .= pvpStateText st
    , "host" .= object ["nickname" .= pgHost g, "seat" .= fmap seatText (seatOfRole g Host)]
    , "guest" .= fmap (\n -> object ["nickname" .= n, "seat" .= fmap seatText (seatOfRole g Guest)]) (pgGuest g)
    , "you" .= fmap roleText you
    , "turn" .= (if st == On then String (seatText (R.toMove pos)) else Null)
    , "inMove" .= (st == On && inMove)
    , "ball" .= pointJson (R.ball pos)
    , "legal" .= (if yourTurn && not ends then map (pointJson . (`step` R.ball held)) (R.legalPasses held) else [])
    , "passes" .= pvpPassesJson g
    , "pending" .= (if st == On then [passJson (SeatPass f t (R.toMove pos) (pgMove g) b False) | (f, t, b) <- pendingSteps (R.toMove pos) pos (pgPending g)] else [])
    , "awaitingConfirm" .= (st == On && ends)
    , "pendingResult" .= (if st == On then heldResult else Null)
    , "confirmDeadline" .= maybe Null (String . formatTimeMs) (pvpConfirmDeadline g)
    , "result" .= pvpResultJson g
    , "now" .= formatTimeMs now
    , "code" .= (if st == Waiting then String (pgCode g) else Null)
    , "inviteExpiresAt" .= (if st == Waiting then String (formatTimeMs (inviteExpiresAt g)) else Null)
    , "turnDeadline" .= (if st == On then String (formatTimeMs (turnDeadline g)) else Null)
    , "rematch" .= rematchJson withToken you g
    ]
      <> ["seatToken" .= tokenText t | Just t <- [token]]
      -- the QR code of the invite link, only for the host while waiting (E58)
      <> ["qr" .= Qr.toRows rows | st == Waiting, you == Just Host, Just l <- [inviteLink g], Just rows <- [Qr.encode (encodeUtf8 l)]]
  where
    st = pvpState g
    pos = pgPosition g
    held = pendingPosition pos (pgPending g)
    ends = pendingEnds (R.toMove pos) (pgPending g)
    heldResult = case R.ending held of
      Nothing -> Null
      Just e@(Goal p) -> heldEnd "goal" p e "R04"
      Just e@(OwnGoal p) -> heldEnd "own-goal" p e "R04"
      Just e@(Stuck p) -> heldEnd "stuck" p e "R07"
    heldEnd :: Text -> Player -> Ending -> Text -> Value
    heldEnd kind p e rule = object ["kind" .= kind, "by" .= seatText p, "winner" .= seatText (winner e), "rule" .= rule]
    yourTurn = st == On && (you >>= seatOfRole g) == Just (R.toMove pos)
    inMove = case pgPasses g of
      (p : _) -> spBounce p
      [] -> False
