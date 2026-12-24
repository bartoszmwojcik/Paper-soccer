-- | QR codes for the authenticator setup (spec
-- @.ai/specs/2026-12-24-login-authenticator-code.md@, L18): ISO/IEC 18004
-- QR Model 2, byte mode, error correction M, versions 1-10. Pure.
--
-- The steps follow the standard: the data bit stream (mode, count, bytes,
-- terminator, padding), Reed-Solomon error correction over GF(256) per block,
-- interleaving, the function patterns, zig-zag placement, the eight masks
-- scored by the four penalty rules (lowest wins, ties to the lower mask), and
-- finally the format and version information.
--
-- Masks are scored with the format and version areas (and the dark module)
-- still light, as ISO/IEC 18004:2015 7.8 orders it (format information is
-- added after the mask is chosen). This is what the reference encoder used
-- for the golden tests (segno) does too.
module PaperSoccer.QrCode
  ( encode
  , toRows
    -- * Internals, exported for the tests
  , encodeWith
  , Symbol (..)
  , version
  , dataCapacity
  , fitsIn
  , formatBits
  , versionBits
  , penalty
  ) where

import Data.Array.Unboxed
import Data.Bits (shiftL, shiftR, testBit, xor, (.&.), (.|.))
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.List (group, minimumBy)
import Data.Map.Strict qualified as M
import Data.Ord (comparing)
import Data.Text (Text)
import Data.Text qualified as T
import Data.Word (Word8)

-- | The module matrix of the smallest version (1-10) that holds the bytes in
-- byte mode at error correction M, top row first, 'True' dark, without the
-- quiet zone; 'Nothing' when the bytes do not fit in version 10.
encode :: ByteString -> Maybe [[Bool]]
encode bs = symbolRows <$> encodeWith Nothing bs

-- | The wire form of a matrix: one string of @0@/@1@ per row (L18).
toRows :: [[Bool]] -> [Text]
toRows = map (T.pack . map (\b -> if b then '1' else '0'))

-- | An encoded symbol: its version, the mask chosen and the matrix.
data Symbol = Symbol
  { symbolVersion :: Int
  , symbolMask :: Int
  , symbolRows :: [[Bool]]
  }
  deriving (Eq, Show)

-- | Encode, optionally with a forced mask (0-7); 'Nothing' when the bytes do
-- not fit in version 10.
encodeWith :: Maybe Int -> ByteString -> Maybe Symbol
encodeWith forced bs = do
  v <- version (BS.length bs)
  let cws = codewords v bs
      size = sizeOf v
      (fnMap, reserved) = functionModules v
      isFn = listArray ((0, 0), (size - 1, size - 1)) (repeat False)
               // ([(p, True) | p <- M.keys fnMap] ++ [(p, True) | p <- reserved])
               :: UArray (Int, Int) Bool
      base = listArray ((0, 0), (size - 1, size - 1)) (repeat False)
               // M.toList fnMap :: UArray (Int, Int) Bool
      positions = dataPositions size isFn
      bits = concatMap byteBits cws ++ repeat False
      placed = base // zip positions bits
      masked m = placed // [ (p, (placed ! p) /= maskFn m p) | p <- positions ]
      candidates = [ (m, masked m) | m <- maybe [0 .. 7] pure forced ]
      (mask, best) = minimumBy (comparing (penalty . snd)) candidates
      final = best // (formatModules size mask ++ versionModules v)
  pure Symbol { symbolVersion = v, symbolMask = mask, symbolRows = toLists final }
 where
  toLists a =
    let ((r0, c0), (r1, c1)) = bounds a
     in [ [ a ! (r, c) | c <- [c0 .. c1] ] | r <- [r0 .. r1] ]

------------------------------------------------------------------------------
-- Versions and capacity

-- | Error correction codewords per block and the block groups (count, data
-- codewords per block) at level M, versions 1-10 (ISO/IEC 18004 table 9).
blockSpec :: Int -> (Int, [(Int, Int)])
blockSpec v = case v of
  1 -> (10, [(1, 16)])
  2 -> (16, [(1, 28)])
  3 -> (26, [(1, 44)])
  4 -> (18, [(2, 32)])
  5 -> (24, [(2, 43)])
  6 -> (16, [(4, 27)])
  7 -> (18, [(4, 31)])
  8 -> (22, [(2, 38), (2, 39)])
  9 -> (22, [(3, 36), (2, 37)])
  10 -> (26, [(4, 43), (1, 44)])
  _ -> error "PaperSoccer.QrCode.blockSpec: version outside 1-10"

-- | Data codewords of a version at level M.
dataCapacity :: Int -> Int
dataCapacity v = sum [ n * k | (n, k) <- snd (blockSpec v) ]

countBits :: Int -> Int
countBits v = if v <= 9 then 8 else 16

-- | Whether this many bytes fit in byte mode in the version at level M.
fitsIn :: Int -> Int -> Bool
fitsIn v n = n < 2 ^ countBits v && 4 + countBits v + 8 * n <= 8 * dataCapacity v

-- | The smallest version (1-10) that holds this many bytes.
version :: Int -> Maybe Int
version n = case filter (`fitsIn` n) [1 .. 10] of
  (v : _) -> Just v
  [] -> Nothing

sizeOf :: Int -> Int
sizeOf v = 17 + 4 * v

------------------------------------------------------------------------------
-- Bit stream and codewords

-- | The final interleaved message (data then error correction codewords).
codewords :: Int -> ByteString -> [Word8]
codewords v bs = interleave dataBlocks ++ interleave ecBlocks
 where
  cap = dataCapacity v
  header = bitsOf 4 (4 :: Int) ++ bitsOf (countBits v) (BS.length bs)
  payload = header ++ concatMap byteBits (BS.unpack bs)
  term = take (min 4 (8 * cap - length payload)) (repeat False)
  bits0 = payload ++ term
  bits1 = bits0 ++ replicate ((8 - length bits0 `mod` 8) `mod` 8) False
  dataBytes = take cap (toBytes bits1 ++ cycle [0xEC, 0x11])
  (ecLen, groups) = blockSpec v
  sizes = concat [ replicate n k | (n, k) <- groups ]
  dataBlocks = splitPlaces sizes dataBytes
  gen = generator ecLen
  ecBlocks = map (rsRemainder gen ecLen) dataBlocks

bitsOf :: Int -> Int -> [Bool]
bitsOf n x = [ testBit x i | i <- [n - 1, n - 2 .. 0] ]

byteBits :: Word8 -> [Bool]
byteBits w = [ testBit w i | i <- [7, 6 .. 0] ]

toBytes :: [Bool] -> [Word8]
toBytes [] = []
toBytes bs =
  let (h, t) = splitAt 8 bs
   in foldl' (\acc b -> acc * 2 + (if b then 1 else 0)) 0 h : toBytes t

splitPlaces :: [Int] -> [a] -> [[a]]
splitPlaces [] _ = []
splitPlaces (n : ns) xs = let (h, t) = splitAt n xs in h : splitPlaces ns t

-- | Column-wise interleaving: the first codeword of every block, then the
-- second, ...; shorter blocks are skipped once exhausted.
interleave :: [[a]] -> [a]
interleave blocks = concat (go blocks)
 where
  go bs = case [ x | (x : _) <- bs ] of
    [] -> []
    heads -> heads : go [ t | (_ : t) <- bs ]

------------------------------------------------------------------------------
-- GF(256) and Reed-Solomon

gfExp :: UArray Int Word8
gfExp = listArray (0, 511) (take 512 (cycle (take 255 (iterate step 1))))
 where
  step :: Word8 -> Word8
  step x =
    let y = (fromIntegral x :: Int) `shiftL` 1
     in fromIntegral (if y >= 256 then y `xor` 0x11D else y)

gfLog :: UArray Word8 Int
gfLog = accumArray (\_ x -> x) 0 (0, 255) [ (gfExp ! i, i) | i <- [0 .. 254] ]

gfMul :: Word8 -> Word8 -> Word8
gfMul 0 _ = 0
gfMul _ 0 = 0
gfMul a b = gfExp ! (gfLog ! a + gfLog ! b)

-- | The generator polynomial of degree @n@, highest coefficient first
-- (the leading 1 included): the product of (x - a^i) for i in 0..n-1.
generator :: Int -> [Word8]
generator n = foldl' mulRoot [1] [0 .. n - 1]
 where
  mulRoot p i =
    let r = gfExp ! i
     in zipWith xor (p ++ [0]) (0 : map (gfMul r) p)

-- | The remainder of data(x) * x^n divided by the generator.
rsRemainder :: [Word8] -> Int -> [Word8] -> [Word8]
rsRemainder gen n msg = foldl' step (replicate n 0) msg
 where
  g = drop 1 gen
  step rem0 d =
    let factor = d `xor` head' rem0
        shifted = drop 1 rem0 ++ [0]
     in zipWith xor shifted (map (gfMul factor) g)
  head' (x : _) = x
  head' [] = 0

------------------------------------------------------------------------------
-- Function patterns

type Pos = (Int, Int) -- (row, column)

alignmentCentres :: Int -> [Int]
alignmentCentres v = case v of
  1 -> []
  2 -> [6, 18]
  3 -> [6, 22]
  4 -> [6, 26]
  5 -> [6, 30]
  6 -> [6, 34]
  7 -> [6, 22, 38]
  8 -> [6, 24, 42]
  9 -> [6, 26, 46]
  10 -> [6, 28, 50]
  _ -> error "PaperSoccer.QrCode.alignmentCentres: version outside 1-10"

-- | The drawn function modules (timing, finders with separators, alignment
-- patterns) and the reserved ones (format and version areas and the dark
-- module), which stay light until the mask is chosen.
functionModules :: Int -> (M.Map Pos Bool, [Pos])
functionModules v = (drawn, reserved)
 where
  size = sizeOf v
  inside (r, c) = r >= 0 && c >= 0 && r < size && c < size
  timing = [ ((6, k), even k) | k <- [0 .. size - 1] ] ++ [ ((k, 6), even k) | k <- [0 .. size - 1] ]
  finder (cr, cc) =
    [ ((cr + dr, cc + dc), d /= 2 && d /= 4)
    | dr <- [-4 .. 4], dc <- [-4 .. 4]
    , let d = max (abs dr) (abs dc)
    , inside (cr + dr, cc + dc)
    ]
  finders = concatMap finder [(3, 3), (3, size - 4), (size - 4, 3)]
  cs = alignmentCentres v
  lastC = last (0 : cs)
  corner p = p `elem` [(6, 6), (6, lastC), (lastC, 6)]
  aligns =
    [ ((r + dr, c + dc), max (abs dr) (abs dc) /= 1)
    | r <- cs, c <- cs, not (corner (r, c))
    , dr <- [-2 .. 2], dc <- [-2 .. 2]
    ]
  drawn = M.fromList (timing ++ finders ++ aligns)
  formatArea =
    [ (r, 8) | r <- [0 .. 8], r /= 6 ] ++ [ (8, c) | c <- [0 .. 8], c /= 6 ]
      ++ [ (8, c) | c <- [size - 8 .. size - 1] ] ++ [ (r, 8) | r <- [size - 8 .. size - 1] ]
  versionArea
    | v >= 7 = concat [ [(r, c), (c, r)] | r <- [0 .. 5], c <- [size - 11 .. size - 9] ]
    | otherwise = []
  reserved = formatArea ++ versionArea

-- | The modules of the encoding region in placement order: two-column
-- strips from the right, alternately upwards and downwards, skipping the
-- vertical timing column.
dataPositions :: Int -> UArray Pos Bool -> [Pos]
dataPositions size isFn =
  [ (r, c)
  | right <- strips
  , vert <- [0 .. size - 1]
  , j <- [0, 1]
  , let c = right - j
        upward = ((right + 1) .&. 2) == 0
        r = if upward then size - 1 - vert else vert
  , not (isFn ! (r, c))
  ]
 where
  strips = takeWhile (>= 1) (go (size - 1))
  go x = let x' = if x == 6 then 5 else x in x' : go (x' - 2)

maskFn :: Int -> Pos -> Bool
maskFn m (i, j) = case m of
  0 -> (i + j) `mod` 2 == 0
  1 -> i `mod` 2 == 0
  2 -> j `mod` 3 == 0
  3 -> (i + j) `mod` 3 == 0
  4 -> (i `div` 2 + j `div` 3) `mod` 2 == 0
  5 -> (i * j) `mod` 2 + (i * j) `mod` 3 == 0
  6 -> ((i * j) `mod` 2 + (i * j) `mod` 3) `mod` 2 == 0
  _ -> ((i + j) `mod` 2 + (i * j) `mod` 3) `mod` 2 == 0

------------------------------------------------------------------------------
-- Format and version information

-- | The 15 format bits for level M and the mask (BCH(15,5), XOR 0x5412).
formatBits :: Int -> Int
formatBits mask =
  let d = (0 `shiftL` 3) .|. mask -- level M is 00
      r = foldl' (\acc _ -> (acc `shiftL` 1) `xor` ((acc `shiftR` 9) * 0x537)) d [1 .. 10 :: Int]
   in ((d `shiftL` 10) .|. r) `xor` 0x5412

-- | The 18 version bits (BCH(18,6)).
versionBits :: Int -> Int
versionBits v =
  let r = foldl' (\acc _ -> (acc `shiftL` 1) `xor` ((acc `shiftR` 11) * 0x1F25)) v [1 .. 12 :: Int]
   in (v `shiftL` 12) .|. r

formatModules :: Int -> Int -> [(Pos, Bool)]
formatModules size mask =
  [ ((i, 8), b i) | i <- [0 .. 5] ]
    ++ [((7, 8), b 6), ((8, 8), b 7), ((8, 7), b 8)]
    ++ [ ((8, 14 - i), b i) | i <- [9 .. 14] ]
    ++ [ ((8, size - 1 - i), b i) | i <- [0 .. 7] ]
    ++ [ ((size - 15 + i, 8), b i) | i <- [8 .. 14] ]
    ++ [((size - 8, 8), True)]
 where
  f = formatBits mask
  b = testBit f

versionModules :: Int -> [(Pos, Bool)]
versionModules v
  | v < 7 = []
  | otherwise =
      concat
        [ [((b, a), bit), ((a, b), bit)]
        | i <- [0 .. 17]
        , let bit = testBit (versionBits v) i
              a = sizeOf v - 11 + i `mod` 3
              b = i `div` 3
        ]

------------------------------------------------------------------------------
-- Penalty (ISO/IEC 18004 7.8.3.1)

-- | The total penalty of a matrix: N1 runs of five or more, N2 2x2 blocks,
-- N3 finder-like 1:1:3:1:1 patterns with four light modules on a side
-- (outside the symbol counts as light), N4 the dark proportion.
penalty :: UArray Pos Bool -> Int
penalty a = n1 + n2 + n3 + n4
 where
  ((_, _), (rmax, cmax)) = bounds a
  size = rmax + 1
  rows = [ [ a ! (r, c) | c <- [0 .. cmax] ] | r <- [0 .. rmax] ]
  cols = [ [ a ! (r, c) | r <- [0 .. rmax] ] | c <- [0 .. cmax] ]
  lines' = rows ++ cols
  n1 = sum [ l - 2 | line <- lines', run <- group line, let l = length run, l >= 5 ]
  n2 =
    3 * length
      [ () | r <- [0 .. rmax - 1], c <- [0 .. cmax - 1]
      , let x = a ! (r, c)
      , a ! (r, c + 1) == x, a ! (r + 1, c) == x, a ! (r + 1, c + 1) == x
      ]
  n3 = sum (map finderLike lines')
  dark = length (filter id (elems a))
  total = size * size
  n4 = 10 * (abs (20 * dark - 10 * total) `div` total)
  finderLike line =
    let s = listArray (0, size - 1) line :: UArray Int Bool
        pat = [True, False, True, True, True, False, True]
        at i = and (zipWith (\k p -> s ! (i + k) == p) [0 ..] pat)
        light lo hi = not (or [ s ! k | k <- [max lo 0 .. min hi (size - 1)] ])
        go i
          | i > size - 7 = 0
          | not (at i) = go (i + 1)
          | i == 0 || i == size - 7 || light (i - 4) (i - 1) || light (i + 7) (i + 10) = 40 + go (i + 7)
          | otherwise = go (i + 4)
     in go 0
