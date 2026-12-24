-- | QR codes for the authenticator setup (spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@, L18): byte mode, error
-- correction M, versions 1-10. Pure. (Stub; filled in by E53 phase 1.)
module PaperSoccer.QrCode
  ( encode
  , toRows
  ) where

import Data.ByteString (ByteString)
import Data.Text (Text)
import Data.Text qualified as T

-- | The module matrix of the smallest version (1-10) that holds the bytes in
-- byte mode at error correction M, top row first, 'True' dark, without the
-- quiet zone; 'Nothing' when the bytes do not fit in version 10.
encode :: ByteString -> Maybe [[Bool]]
encode _ = Nothing

-- | The wire form of a matrix: one string of @0@/@1@ per row (L18).
toRows :: [[Bool]] -> [Text]
toRows = map (T.pack . map (\b -> if b then '1' else '0'))
