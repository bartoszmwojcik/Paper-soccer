{-# LANGUAGE OverloadedStrings #-}

-- | TOTP codes and the protected code secret (spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@, L2-L6, L10, L19).
--
-- Every cryptographic primitive comes from @crypton@ (L4): HMAC-SHA1 for
-- the codes (RFC 4226, RFC 6238), AES-256-GCM for the saved secret, SHA-256
-- for session tokens and reset codes. Pure, apart from 'randomBytes'.
module PaperSoccer.Totp
  ( -- * Codes (L2, L6)
    stepSeconds
  , timeStep
  , hotp
  , totpAt
  , verifyCode
  , validCodeText
    -- * Secrets (L3, L19)
  , secretBytes
  , base32Encode
  , base32Decode
  , groupKey
  , otpauthUri
    -- * The accounts key and the sealed secret (L1, L5)
  , AccountsKey
  , parseAccountsKey
  , Sealed (..)
  , sealSecret
  , openSecret
    -- * Tokens (L10, L15)
  , sha256Hex
  , base64Url
  , randomBytes
  ) where

import Crypto.Cipher.AES (AES256)
import Crypto.Cipher.Types (AEADMode (AEAD_GCM), AuthTag (..), aeadInit, aeadSimpleDecrypt, aeadSimpleEncrypt, cipherInit)
import Crypto.Error (maybeCryptoError)
import Crypto.Hash (Digest, SHA256, hash)
import Crypto.Hash.Algorithms (SHA1)
import Crypto.MAC.HMAC (HMAC, hmac, hmacGetDigest)
import Data.Bits (shiftL, shiftR, (.&.), (.|.))
import Data.ByteArray qualified as BA
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.Char (isDigit, toUpper)
import Data.List (elemIndex)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Text.Encoding (encodeUtf8)
import Data.Time (UTCTime)
import Data.Time.Clock.POSIX (utcTimeToPOSIXSeconds)
import Data.Word (Word64, Word8)
import System.IO (IOMode (ReadMode), withBinaryFile)

-- Codes ---------------------------------------------------------------------------

-- | A code lives for 30 s (L2).
stepSeconds :: Integer
stepSeconds = 30

-- | The RFC 6238 time step of a moment: whole 30 s periods since the epoch.
timeStep :: UTCTime -> Word64
timeStep t = fromIntegral (floor (utcTimeToPOSIXSeconds t) `div` stepSeconds :: Integer)

-- | The 6-digit HOTP value of a counter (RFC 4226 §5.3), HMAC-SHA1.
hotp :: ByteString -> Word64 -> Int
hotp secret counter = binCode `mod` 1000000
  where
    mac :: HMAC SHA1
    mac = hmac secret (counterBytes counter)
    digest = BA.convert (hmacGetDigest mac) :: ByteString
    offset = fromIntegral (BS.last digest .&. 0x0f)
    byte i = fromIntegral (BS.index digest (offset + i)) :: Int
    binCode =
      ((byte 0 .&. 0x7f) `shiftL` 24)
        .|. (byte 1 `shiftL` 16)
        .|. (byte 2 `shiftL` 8)
        .|. byte 3

counterBytes :: Word64 -> ByteString
counterBytes c = BS.pack [fromIntegral (c `shiftR` (8 * i)) | i <- [7, 6 .. 0]]

-- | The 6-digit TOTP code for a moment.
totpAt :: ByteString -> UTCTime -> Int
totpAt secret = hotp secret . timeStep

-- | Exactly 6 ASCII digits after trimming (the API's @code@ field).
validCodeText :: Text -> Maybe Int
validCodeText raw
  | T.length t == 6 && T.all isAsciiDigit t = Just (read (T.unpack t))
  | otherwise = Nothing
  where
    t = T.strip raw
    isAsciiDigit c = c >= '0' && c <= '9' && isDigit c

-- | The step a code is accepted for: the current step or one either side
-- (L2), and only after @lastStep@ (L6, RFC 6238 §5.2). Every candidate step is
-- checked, so the answer takes the same work whichever step matches. When
-- two steps share the code, the latest wins.
verifyCode :: ByteString -> Maybe Word64 -> UTCTime -> Int -> Maybe Word64
verifyCode secret lastStep now code =
  case [s | (s, ok) <- checks, ok, maybe True (s >) lastStep] of
    [] -> Nothing
    ss -> Just (maximum ss)
  where
    s0 = timeStep now
    candidates = [s0 - 1 | s0 > 0] <> [s0, s0 + 1]
    checks = [(s, hotp secret s == code) | s <- candidates]

-- Secrets -------------------------------------------------------------------------

-- | A secret is 20 bytes, 160 bits (L3, RFC 4226 §4).
secretBytes :: Int
secretBytes = 20

base32Alphabet :: String
base32Alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

-- | RFC 4648 base32 without padding.
base32Encode :: ByteString -> Text
base32Encode = T.pack . go . BS.unpack
  where
    go [] = []
    go bs =
      let (chunk, rest) = splitAt 5 bs
          n = length chunk
          padded = chunk <> replicate (5 - n) 0
          w = foldl (\acc b -> (acc `shiftL` 8) .|. fromIntegral b) (0 :: Word64) padded
          chars = [base32Alphabet !! fromIntegral ((w `shiftR` (35 - 5 * i)) .&. 31) | i <- [0 .. 7]]
          keep = case n of
            1 -> 2
            2 -> 4
            3 -> 5
            4 -> 7
            _ -> 8
       in take keep chars <> go rest

-- | Reads base32, ignoring case, spaces and @=@ padding.
base32Decode :: Text -> Maybe ByteString
base32Decode raw = BS.pack <$> (mapM val (filter keep (T.unpack raw)) >>= Just . bits 0 0)
  where
    keep c = c /= ' ' && c /= '='
    val c = fromIntegral <$> elemIndex (toUpper c) base32Alphabet :: Maybe Word64
    bits :: Word64 -> Int -> [Word64] -> [Word8]
    bits _ _ [] = []
    bits acc n (v : vs)
      | n + 5 >= 8 =
          let n' = n + 5 - 8
              acc' = (acc `shiftL` 5) .|. v
           in fromIntegral (acc' `shiftR` n') : bits (acc' .&. ((1 `shiftL` n') - 1)) n' vs
      | otherwise = bits ((acc `shiftL` 5) .|. v) (n + 5) vs

-- | The setup key as shown: groups of 4 characters (L3).
groupKey :: Text -> Text
groupKey = T.unwords . T.chunksOf 4

-- | The @otpauth://@ URI of an account's secret (L19).
otpauthUri :: Text -> ByteString -> Text
otpauthUri username secret =
  "otpauth://totp/Paper%20soccer:"
    <> username
    <> "?secret="
    <> base32Encode secret
    <> "&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30"

-- The accounts key and the sealed secret -----------------------------------------

-- | The 32-byte key of @--accounts-key-file@ (L1). Its 'Show' never shows it.
newtype AccountsKey = AccountsKey ByteString

instance Show AccountsKey where
  show _ = "AccountsKey <hidden>"

-- | The key file's content: 64 hex characters after trimming whitespace.
parseAccountsKey :: ByteString -> Maybe AccountsKey
parseAccountsKey raw
  | BS.length t == 64, Just bytes <- unhex (BC.unpack t) = Just (AccountsKey (BS.pack bytes))
  | otherwise = Nothing
  where
    t = BC.strip raw
    unhex (a : b : rest) = (:) <$> ((\x y -> fromIntegral (x * 16 + y)) <$> hexVal a <*> hexVal b) <*> unhex rest
    unhex [] = Just []
    unhex _ = Nothing
    hexVal c = elemIndex (toUpper c) "0123456789ABCDEF"

-- | A secret encrypted by AES-256-GCM: the 12-byte nonce, and the ciphertext
-- followed by the 16-byte tag.
data Sealed = Sealed
  { sealedNonce :: ByteString
  , sealedData :: ByteString
  }
  deriving (Eq, Show)

-- | Encrypts a secret under the key with a fresh 12-byte nonce; the username
-- is the associated data, so the result opens for that account only (L5).
sealSecret :: AccountsKey -> ByteString -> Text -> ByteString -> Maybe Sealed
sealSecret (AccountsKey key) nonce username secret = do
  aes <- maybeCryptoError (cipherInit key) :: Maybe AES256
  aead <- maybeCryptoError (aeadInit AEAD_GCM aes nonce)
  let (AuthTag tag, ct) = aeadSimpleEncrypt aead (encodeUtf8 username) secret 16
  pure (Sealed nonce (ct <> BA.convert tag))

-- | The secret, or 'Nothing' for a wrong key, a wrong username or any changed
-- byte.
openSecret :: AccountsKey -> Text -> Sealed -> Maybe ByteString
openSecret (AccountsKey key) username (Sealed nonce body)
  | BS.length body < 16 || BS.length nonce /= 12 = Nothing
  | otherwise = do
      aes <- maybeCryptoError (cipherInit key) :: Maybe AES256
      aead <- maybeCryptoError (aeadInit AEAD_GCM aes nonce)
      let (ct, tag) = BS.splitAt (BS.length body - 16) body
      aeadSimpleDecrypt aead (encodeUtf8 username) ct (AuthTag (BA.convert tag))

-- Tokens --------------------------------------------------------------------------

-- | SHA-256 as 64 lowercase hex characters.
sha256Hex :: ByteString -> Text
sha256Hex b = T.pack (show (hash b :: Digest SHA256))

-- | RFC 4648 §5 base64url without padding (a session token, L10).
base64Url :: ByteString -> Text
base64Url = T.pack . go . BS.unpack
  where
    alphabet = ['A' .. 'Z'] <> ['a' .. 'z'] <> ['0' .. '9'] <> "-_"
    go [] = []
    go bs =
      let (chunk, rest) = splitAt 3 bs
          n = length chunk
          padded = chunk <> replicate (3 - n) 0
          w = foldl (\acc b -> (acc `shiftL` 8) .|. fromIntegral b) (0 :: Word64) padded
          chars = [alphabet !! fromIntegral ((w `shiftR` (18 - 6 * i)) .&. 63) | i <- [0 .. 3]]
       in take (n + 1) chars <> go rest

-- | Bytes from the operating system's random source.
randomBytes :: Int -> IO ByteString
randomBytes n = do
  bytes <- withBinaryFile "/dev/urandom" ReadMode (`BS.hGet` n)
  if BS.length bytes /= n
    then ioError (userError "short read from /dev/urandom")
    else pure bytes
