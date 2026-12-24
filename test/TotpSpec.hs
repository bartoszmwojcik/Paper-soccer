{-# LANGUAGE OverloadedStrings #-}

-- | TOTP, base32 and the sealed secret (spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@, L2-L6; Acceptance).
module TotpSpec (tests) where

import Data.Bits (xor)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BC
import Data.Maybe (isJust, isNothing)
import Data.Text qualified as T
import Data.Time (UTCTime, addUTCTime)
import Data.Time.Clock.POSIX (posixSecondsToUTCTime)
import PaperSoccer.Totp
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck

rfcSecret :: BS.ByteString
rfcSecret = BC.pack "12345678901234567890"

at :: Integer -> UTCTime
at = posixSecondsToUTCTime . fromInteger

key :: AccountsKey
key = maybe (error "key") id (parseAccountsKey (BC.pack (replicate 64 'a')))

otherKey :: AccountsKey
otherKey = maybe (error "key") id (parseAccountsKey (BC.pack (replicate 63 'a' <> "b")))

sealed0 :: Sealed
sealed0 = maybe (error "seal") id (sealSecret key nonce "ala" rfcSecret)

nonce :: BS.ByteString
nonce = BS.replicate 12 7

tests :: TestTree
tests =
  testGroup
    "Totp"
    [ testCase "RFC 4226 Appendix D: HOTP values for counters 0-9" $
        map (hotp rfcSecret) [0 .. 9]
          @?= [755224, 287082, 359152, 969429, 338314, 254676, 287922, 162583, 399871, 520489]
    , testCase "RFC 6238 Appendix B (SHA-1), the last 6 digits" $
        map (totpAt rfcSecret . at) [59, 1111111109, 1111111111, 1234567890, 2000000000, 20000000000]
          @?= [287082, 081804, 050471, 005924, 279037, 353130]
    , testCase "base32 of the RFC secret" $
        base32Encode rfcSecret @?= "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
    , testCase "RFC 4648 base32 vectors, without padding" $
        map (base32Encode . BC.pack) ["", "f", "fo", "foo", "foob", "fooba", "foobar"]
          @?= ["", "MY", "MZXQ", "MZXW6", "MZXW6YQ", "MZXW6YTB", "MZXW6YTBOI"]
    , testProperty "base32 round trip" $ \ws ->
        let b = BS.pack ws in base32Decode (base32Encode b) == Just b
    , testCase "base32 decode ignores case, spaces and padding" $
        base32Decode "mzxw 6ytb oi==" @?= Just (BC.pack "foobar")
    , testCase "the setup key in groups of 4" $
        groupKey "GEZDGNBVGY3TQOJQ" @?= "GEZD GNBV GY3T QOJQ"
    , testCase "RFC 4648 base64url vectors, without padding" $
        map (base64Url . BC.pack) ["f", "fo", "foo", "\251\255"] @?= ["Zg", "Zm8", "Zm9v", "-_8"]
    , testCase "a 32-byte token is 43 base64url characters" $
        T.length (base64Url (BS.replicate 32 0)) @?= 43
    , testCase "codes: 6 ASCII digits after trimming" $ do
        validCodeText " 012345 " @?= Just 12345
        validCodeText "12345" @?= Nothing
        validCodeText "1234567" @?= Nothing
        validCodeText "12a456" @?= Nothing
        validCodeText "١٢٣٤٥٦" @?= Nothing
    , testGroup
        "verifyCode (L2, L6)"
        [ testCase "the current step and one either side" $ do
            let now = at 1111111111
                s = timeStep now
                codeAt k = hotp rfcSecret k
            verifyCode rfcSecret Nothing now (codeAt s) @?= Just s
            verifyCode rfcSecret Nothing now (codeAt (s - 1)) @?= Just (s - 1)
            verifyCode rfcSecret Nothing now (codeAt (s + 1)) @?= Just (s + 1)
            verifyCode rfcSecret Nothing now (codeAt (s - 2)) @?= Nothing
            verifyCode rfcSecret Nothing now (codeAt (s + 2)) @?= Nothing
        , testCase "a code is accepted once: the same step and older ones are refused" $ do
            let now = at 1111111111
                s = timeStep now
            verifyCode rfcSecret (Just s) now (hotp rfcSecret s) @?= Nothing
            verifyCode rfcSecret (Just s) now (hotp rfcSecret (s - 1)) @?= Nothing
            verifyCode rfcSecret (Just (s - 1)) now (hotp rfcSecret s) @?= Just s
            verifyCode rfcSecret (Just s) (addUTCTime 30 now) (hotp rfcSecret (s + 1)) @?= Just (s + 1)
        , testCase "a wrong code is refused" $
            verifyCode rfcSecret Nothing (at 59) 0 @?= Nothing
        ]
    , testGroup
        "the accounts key and the sealed secret (L1, L5)"
        [ testCase "the key file: 64 hex characters, whitespace trimmed" $ do
            assertBool "64 hex" (isJust (parseAccountsKey (BC.pack (replicate 64 'F' <> "\n"))))
            assertBool "63 hex" (isNothing (parseAccountsKey (BC.pack (replicate 63 'a'))))
            assertBool "not hex" (isNothing (parseAccountsKey (BC.pack (replicate 63 'a' <> "g"))))
        , testCase "the key never shows" $
            show key @?= "AccountsKey <hidden>"
        , testCase "seal and open round trip" $ do
            let sealed = sealed0
            openSecret key "ala" sealed @?= Just rfcSecret
            assertBool "no plain secret in the sealed bytes" (not (rfcSecret `BS.isInfixOf` sealedData sealed))
            BS.length (sealedData sealed) @?= BS.length rfcSecret + 16
        , testCase "a wrong key, a wrong username or a flipped byte does not open" $ do
            let sealed = sealed0
                flip0 b = BS.cons (BS.head b `xor` 1) (BS.tail b)
            openSecret otherKey "ala" sealed @?= Nothing
            openSecret key "ola" sealed @?= Nothing
            openSecret key "ala" sealed {sealedData = flip0 (sealedData sealed)} @?= Nothing
            openSecret key "ala" sealed {sealedNonce = BS.replicate 12 8} @?= Nothing
        ]
    , testCase "sha256Hex of \"abc\"" $
        sha256Hex (BC.pack "abc") @?= "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    , testCase "the otpauth URI (L19)" $
        otpauthUri "ala" rfcSecret
          @?= "otpauth://totp/Paper%20soccer:ala?secret=GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ&issuer=Paper%20soccer&algorithm=SHA1&digits=6&period=30"
    ]
