-- | The Elo report of @bot-tune elo@ (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, T2; issue #103):
-- a Bradley-Terry fit on the rows of tournament files
-- ("PaperSoccer.Tournament") with bootstrap intervals over seeds, the win
-- matrix with the model's expectation and χ², time per move and the score by
-- game length. A game cut off counts half to each side everywhere, the score
-- by length included (the original script counted it for nobody there; the
-- record has no such game).
--
-- It is a port of the out-of-tree @analyze.py@ that produced the record
-- @.ai/specs/research/2026-11-30-bot-tournament/@, down to its random numbers:
-- the bootstrap draws its seeds with CPython's @random.Random(1).choice@
-- (Mersenne Twister, 'pyRandom'), and float sums are Neumaier-compensated as
-- CPython 3.12's @sum@ is, so the committed files give the published
-- intervals exactly. Pure; the level ids are only names here, never parsed.
--
-- 'PaperSoccer.Ladder.eloEstimates' (the @ladder@ command) is a separate fit
-- and stays as it is.
module PaperSoccer.TournamentElo
  ( -- * The games counted
    Analysis (..)
  , analyse
  , degenerateSeeds
  , score
    -- * The fit
  , fitElo
  , bootstrapElo
  , bootstrapClustered
  , clustersOf
    -- * The report
  , eloReport
  , eloReportClustered
    -- * CPython compatibility
  , pyRandom
  , pyRandBelow
  , neumaierSum
  , fixed
  )
where

import Control.Monad (forM_, when)
import Data.Array.ST (newArray, readArray, runSTUArray, writeArray)
import Data.Array.Unboxed (Array, IArray, UArray, accumArray, bounds, elems, listArray, (!))
import Data.Bits (shiftL, shiftR, xor, (.&.), (.|.))
import Data.List (intercalate, nub, sort, sortBy, sortOn)
import Data.Map.Strict qualified as Map
import Data.Ord (Down (..), comparing)
import Data.Ratio ((%))
import Data.Word (Word32)
import PaperSoccer.Tournament (Row (..))

foreign import ccall unsafe "math.h log10" c_log10 :: Double -> Double

-- The games counted ---------------------------------------------------------------------

-- | The rows of one or more tournament files, ready for the fit.
data Analysis = Analysis
  { anBots :: [String]
  -- ^ every id of the files, sorted
  , anDegenerate :: [Int]
  -- ^ the seeds dropped by 'degenerateSeeds'
  , anSeeds :: [Int]
  -- ^ the seeds counted, sorted
  , anBySeed :: Map.Map Int [Row]
  -- ^ every row, by seed, in file order
  , anGames :: [Row]
  -- ^ the counted rows, seed by seed
  }

-- | The seeds whose every game ended after at most one move: the side to move
-- scores at once, whoever plays, so they say nothing about strength.
degenerateSeeds :: [Row] -> [Int]
degenerateSeeds rows = Map.keys (Map.filter (all ((<= 1) . rowMoves)) (bySeed rows))

bySeed :: [Row] -> Map.Map Int [Row]
bySeed rows = Map.fromListWith (flip (<>)) [(rowSeed r, [r]) | r <- rows]

analyse :: [Row] -> Analysis
analyse rows = Analysis bots degenerate seeds by [r | s <- seeds, r <- by Map.! s]
  where
    by = bySeed rows
    degenerate = degenerateSeeds rows
    seeds = filter (`notElem` degenerate) (Map.keys by)
    bots = sort (nub (map rowA rows <> map rowB rows))

-- | A game's points for a bot: 1 for a win, a half for a game cut off
-- (winner @none@), else 0.
score :: String -> Row -> Double
score k r
  | rowWinner r == k = 1
  | rowWinner r == "none" = 0.5
  | otherwise = 0

-- The fit -------------------------------------------------------------------------------

-- | @w ! (i, j)@: the wins of bot @i@ over bot @j@ (a game cut off is half to
-- each); @n ! (i, j)@: the games between them.
type Wins = UArray (Int, Int) Double

winsOf :: Map.Map String Int -> Int -> [Row] -> (Wins, UArray (Int, Int) Int)
winsOf idx k rows = (accumArray (+) 0 bnds ws, accumArray (+) 0 bnds ns)
  where
    bnds = ((0, 0), (k - 1, k - 1))
    ix = (idx Map.!)
    ws = concatMap one rows
    ns = concat [[((ix (rowA r), ix (rowB r)), 1), ((ix (rowB r), ix (rowA r)), 1)] | r <- rows]
    one r
      | rowWinner r == "none" = [((a, b), 0.5), ((b, a), 0.5)]
      | rowWinner r == rowA r = [((a, b), 1)]
      | otherwise = [((b, a), 1)]
      where
        a = ix (rowA r)
        b = ix (rowB r)

-- | Bradley-Terry strengths by minorization-maximization, half a win added each
-- way to every pair that played, normalised to a geometric mean of 1, until no
-- strength moves by more than a factor e^1e-10 (at most 2000 rounds).
btStrengths :: Int -> Wins -> UArray (Int, Int) Int -> [Double]
btStrengths k w0 n = go (0 :: Int) (replicate k 1)
  where
    w i j = w0 ! (i, j) + (if n ! (i, j) > 0 then 0.5 else 0)
    is = [0 .. k - 1]
    go r p
      | r == 2000 = p
      | done = p'
      | otherwise = go (r + 1) p'
      where
        new =
          [ let d = neumaierSum [(w i j + w j i) / (pi' + pj) | (j, pj) <- zip is p, j /= i]
             in if d /= 0 then neumaierSum [w i j | j <- is, j /= i] / d else pi'
          | (i, pi') <- zip is p
          ]
        g = exp (neumaierSum (map log new) / fromIntegral k)
        p' = map (/ g) new
        done = maximum (zipWith (\a b -> abs (log (a / b))) p' p) < 1e-10

-- | Elo per bot (in the order of @bots@), 400·log₁₀ of the strength ratio to
-- the anchor's.
fitElo :: [String] -> String -> [Row] -> [Double]
fitElo bots anchor rows = eloFrom bots anchor (btStrengths k w n)
  where
    k = length bots
    (w, n) = winsOf (Map.fromList (zip bots [0 ..])) k rows

eloFrom :: [String] -> String -> [Double] -> [Double]
eloFrom bots anchor p = map (\x -> 400 * c_log10 (x / pa)) p
  where
    pa = maybe 1 (p !!) (lookup anchor (zip bots [0 ..]))

-- | @boot@ resamples of the counted seeds with replacement (all games of a seed
-- together), drawn as @random.Random(1).choice@ draws them, each fitted again.
-- Returns every bot's sorted Elo samples, in the order of 'anBots'.
bootstrapElo :: Int -> String -> Analysis -> [[Double]]
bootstrapElo boot anchor an = bootstrapClustered boot anchor [[s] | s <- anSeeds an] an

-- | 'bootstrapElo' over clusters of seeds (E50-S01b): each resample draws as
-- many clusters as there are, with replacement, and counts all games of a
-- drawn cluster's seeds together. For games that are not independent between
-- seeds (seeds sharing a start). With one cluster per seed it is
-- 'bootstrapElo', draw for draw.
bootstrapClustered :: Int -> String -> [[Int]] -> Analysis -> [[Double]]
bootstrapClustered boot anchor clusters an = map sort (transposeN k (go (max 0 boot) (pyRandom 1)))
  where
    bots = anBots an
    k = length bots
    idx = Map.fromList (zip bots [0 ..])
    nUnits = length clusters
    perUnit = listArray (0, nUnits - 1) [let ms = map (\s -> winsOf idx k (Map.findWithDefault [] s (anBySeed an))) c in (addAll (map fst ms), addAll (map snd ms)) | c <- clusters] :: Array Int (Wins, UArray (Int, Int) Int)
    go 0 _ = []
    go b g =
      let (picks, g') = draws nUnits g
          mats = [perUnit ! i | i <- picks]
          w = addAll (map fst mats)
          n = addAll (map snd mats)
       in eloFrom bots anchor (btStrengths k w n) : go (b - 1 :: Int) g'
    draws 0 g = ([], g)
    draws m g = let (i, g') = pyRandBelow nUnits g; (is, g'') = draws (m - 1 :: Int) g' in (i : is, g'')
    addAll :: (Num e, IArray UArray e) => [UArray (Int, Int) e] -> UArray (Int, Int) e
    addAll ms = listArray ((0, 0), (k - 1, k - 1)) (foldr (zipWith (+) . elems) (replicate (k * k) 0) ms)
    transposeN m xss = [map (!! i) xss | i <- [0 .. m - 1]]

-- The report ----------------------------------------------------------------------------

-- | The report of @bot-tune elo@ on the rows of @files@, the anchor at 0
-- (default @ab-guard:4@ when present, as in the record, else the first id),
-- with @boot@ bootstrap resamples. An unknown anchor or no counted game is an
-- error.
eloReport :: [FilePath] -> Maybe String -> Int -> [Row] -> Either String String
eloReport files anchorOpt boot = eloReportClustered files anchorOpt boot Nothing

-- | The counted seeds grouped by their cluster label, clusters in the order of
-- their first seed. A counted seed without a label is an error.
clustersOf :: Map.Map Int String -> Analysis -> Either String [[Int]]
clustersOf labels an = case [s | s <- anSeeds an, not (Map.member s labels)] of
  [] -> Right (sortOn (take 1) (Map.elems groups))
  missing -> Left ("no cluster for seeds " <> unwords (map show (take 10 missing)) <> (if length missing > 10 then " …" else ""))
  where
    groups = Map.fromListWith (flip (<>)) [(labels Map.! s, [s]) | s <- anSeeds an]

-- | 'eloReport' with, when cluster labels by seed are given (@bot-tune elo
-- --clusters FILE@, E50-S01b), a second interval: the bootstrap over clusters
-- of seeds ('bootstrapClustered'), for seeds whose games are not independent.
eloReportClustered :: [FilePath] -> Maybe String -> Int -> Maybe (Map.Map Int String) -> [Row] -> Either String String
eloReportClustered files anchorOpt boot clusterLabels rows = do
  when (null (anSeeds an)) (Left "no counted games (every seed is degenerate, or the files are empty)")
  clusters <- maybe (Right Nothing) (fmap Just . (`clustersOf` an)) clusterLabels
  anchor <- case anchorOpt of
    Just a | a `elem` bots -> Right a
    Just a -> Left ("--anchor " <> a <> " is not among the bots: " <> unwords bots)
    Nothing -> Right (if "ab-guard:4" `elem` bots then "ab-guard:4" else head' bots)
  let elo = Map.fromList (zip bots (fitElo bots anchor games))
      samples = Map.fromList (zip bots (if boot > 0 then bootstrapElo boot anchor an else map (const []) bots))
      order = sortOn (Down . (elo Map.!)) bots
      gamesOf k = [r | r <- games, k `elem` [rowA r, rowB r]]
      ci k = case samples Map.! k of
        [] -> Nothing
        xs ->
          let m = length xs
           in Just (xs !! truncate (0.025 * fromIntegral m :: Double), xs !! min (m - 1) (truncate (0.975 * fromIntegral m :: Double)))
      eloTable =
        [ "| # | bot | Elo | 95% CI | score |"
        , "|---|---|---|---|---|"
        ]
          <> [ let g = gamesOf k
                   sc = neumaierSum (map (score k) g)
                   (e, c) =
                     if k == anchor
                       then ("0", "—")
                       else (signed 0 (elo Map.! k), maybe "—" (\(lo, hi) -> signed 0 lo <> " … " <> signed 0 hi) (ci k))
                in "| " <> show i <> " | `" <> k <> "` | " <> e <> " | " <> c <> " | " <> gnum sc <> "/" <> show (length g) <> (if null g then "" else " (" <> fixed 0 (100 * sc / fromIntegral (length g)) <> "%)") <> " |"
             | (i, k) <- zip [1 :: Int ..] order
             ]
      clusterSection = case clusters of
        Nothing -> []
        Just cs ->
          let cl = Map.fromList (zip bots (if boot > 0 then bootstrapClustered boot anchor cs an else map (const []) bots))
              ciOf xs = case xs of
                [] -> "—"
                _ ->
                  let m = length xs
                   in signed 0 (xs !! truncate (0.025 * fromIntegral m :: Double)) <> " … " <> signed 0 (xs !! min (m - 1) (truncate (0.975 * fromIntegral m :: Double)))
           in [ ""
              , "## Elo, 95% bootstrap over clusters of seeds (" <> show (length cs) <> " clusters, largest " <> show (maximum (map length cs)) <> " seeds, " <> show boot <> " resamples)"
              , ""
              , "| bot | Elo | 95% CI (clusters) |"
              , "|---|---|---|"
              ]
                <> [ "| `" <> k <> "` | " <> (if k == anchor then "0 | —" else signed 0 (elo Map.! k) <> " | " <> ciOf (cl Map.! k)) <> " |"
                   | k <- order
                   ]
      pairGames i j = [r | r <- games, (rowA r == i && rowB r == j) || (rowA r == j && rowB r == i)]
      expect i j = 1 / (1 + 10 ** ((elo Map.! j - elo Map.! i) / 400)) :: Double
      cell i j
        | i == j = "—"
        | otherwise =
            let g = pairGames i j
                wi = neumaierSum (map (score i) g)
             in gnum wi <> "/" <> show (length g) <> " (" <> fixed 0 (expect i j * fromIntegral (length g)) <> ")"
      resid =
        [ (abs z, i, j, wi, n, e * fromIntegral n)
        | i <- order
        , j <- order
        , i < j
        , let g = pairGames i j
              n = length g
              wi = neumaierSum (map (score i) g)
              e = expect i j
              z = (wi - e * fromIntegral n) / sqrt (fromIntegral n * e * (1 - e))
        , n > 0
        ]
      chi2 = neumaierSum [z * z | (z, _, _, _, _, _) <- resid]
      dof = length resid - (length bots - 1)
      big = sortBy (comparing Down) [x | x@(z, _, _, _, _, _) <- resid, z > 2]
      matrix =
        [ "| | " <> intercalate " | " [tick c | c <- order] <> " |"
        , "|---|" <> concat (replicate (length order) "---|")
        ]
          <> ["| " <> tick i <> " | " <> intercalate " | " [cell i j | j <- order] <> " |" | i <- order]
      timesOf k = sort (concat ([rowTimesA r | r <- games, rowA r == k] <> [rowTimesB r | r <- games, rowB r == k]))
      timeRow k = case timesOf k of
        [] -> "| " <> tick k <> " | 0 | — | — | — | — |"
        ts ->
          let m = length ts
              mean = fromRational (fromIntegral (sum ts) % fromIntegral m) :: Double
           in "| " <> tick k <> " | " <> show m <> " | " <> fixed 0 mean <> " | " <> show (ts !! (m `div` 2)) <> " | " <> show (ts !! truncate (0.95 * fromIntegral m :: Double)) <> " | " <> show (last ts) <> " |"
      lengthRow k =
        "| "
          <> tick k
          <> " | "
          <> intercalate
            " | "
            [ let g = [r | r <- gamesOf k, lo <= rowMoves r, rowMoves r <= hi]
                  w = neumaierSum (map (score k) g)
               in gnum w <> "/" <> show (length g) <> (if null g then "" else " (" <> fixed 0 (100 * w / fromIntegral (length g)) <> "%)")
            | (lo, hi) <- [(0, 29), (30, 44), (45, maxBound)]
            ]
          <> " |"
      lens = sort (map rowMoves games)
  Right . unlines $
    [ "files: " <> intercalate ", " files
    , "games: "
        <> show (length games)
        <> " on "
        <> show (length seeds)
        <> " seeds ("
        <> show (head' seeds)
        <> "-"
        <> show (last seeds)
        <> "); dropped degenerate seeds: "
        <> (if null (anDegenerate an) then "none" else "[" <> intercalate ", " (map show (anDegenerate an)) <> "]")
        <> " ("
        <> show (sum [length (anBySeed an Map.! s) | s <- anDegenerate an])
        <> " games); cut off at 300 moves: "
        <> show (length [() | r <- games, rowWinner r == "none"])
    , ""
    , "## Elo (Bradley-Terry, " <> anchor <> " = 0, 95% bootstrap over seeds, " <> show boot <> " resamples)"
    , ""
    ]
      <> eloTable
      <> clusterSection
      <> ["", "## Win matrix (row's wins against column; in brackets the model's expectation)", ""]
      <> matrix
      <> [ ""
         , "Model fit: chi^2 = "
            <> fixed 1 chi2
            <> " on "
            <> show dof
            <> " degrees of freedom (about "
            <> show dof
            <> " ± "
            <> fixed 0 (sqrt (2 * fromIntegral dof :: Double))
            <> " expected if the ratings are transitive)."
         ]
      <> [ "- " <> tick i <> " vs " <> tick j <> ": " <> gnum wi <> " of " <> show n <> ", model expects " <> fixed 0 e <> " (|z| = " <> fixed 1 z <> ")"
         | (z, i, j, wi, n, e) <- big
         ]
      <> ["- no pair deviates by more than 2 standard deviations" | null big]
      <> ["", "## Time per move (ms)", "", "| bot | moves | avg | median | p95 | max |", "|---|---|---|---|---|---|"]
      <> map timeRow order
      <> ["", "## Score by game length (complete moves: < 30 / 30-44 / 45+)", "", "| bot | < 30 | 30-44 | 45+ |", "|---|---|---|---|"]
      <> map lengthRow order
      <> ["", "Game length: median " <> show (lens !! (length lens `div` 2)) <> ", range " <> show (head' lens) <> "-" <> show (last lens) <> " complete moves."]
  where
    an = analyse rows
    bots = anBots an
    seeds = anSeeds an
    games = anGames an
    tick s = "`" <> s <> "`"
    head' :: [a] -> a
    head' (x : _) = x
    head' [] = error "eloReport: empty"

-- Formatting as Python does -------------------------------------------------------------

-- | Python's @format(x, '.Nf')@: the exact binary value rounded half to even,
-- @-0@ for a negative value that rounds to zero, @nan@ and @inf@.
fixed :: Int -> Double -> String
fixed d x
  | isNaN x = "nan"
  | isInfinite x = if x < 0 then "-inf" else "inf"
  | otherwise = (if x < 0 || isNegativeZero x then "-" else "") <> digits
  where
    n = round (abs (toRational x) * 10 ^ d) :: Integer
    s = show n
    padded = replicate (d + 1 - length s) '0' <> s
    (ip, fp) = splitAt (length padded - d) padded
    digits = if d == 0 then ip else ip <> "." <> fp

-- | Python's @format(x, '+.0f')@.
signed :: Int -> Double -> String
signed d x = case fixed d x of
  s@('-' : _) -> s
  s -> '+' : s

-- | Python's @format(x, 'g')@ for the whole and half points of a score.
gnum :: Double -> String
gnum x
  | x == fromIntegral r = show r
  | otherwise = fixed 1 x
  where
    r = round x :: Integer

-- CPython compatibility -----------------------------------------------------------------

-- | CPython 3.12's @sum@ of floats: Neumaier's compensated summation.
neumaierSum :: [Double] -> Double
neumaierSum = finish . foldl step (0, 0)
  where
    step (s, c) x =
      let t = s + x
       in (t, if abs s >= abs x then c + ((s - t) + x) else c + ((x - t) + s))
    finish (s, c) = if c /= 0 && not (isInfinite c) && not (isNaN c) then s + c else s

-- | The 32-bit outputs of CPython's @random.Random(seed)@ (MT19937 seeded by
-- @init_by_array@ with the seed's 32-bit words; a seed below 2^32 here).
pyRandom :: Word32 -> [Word32]
pyRandom seed = concatMap (map temper . elems) (drop 1 (iterate twist (initByArray seed)))
  where
    temper y0 =
      let y1 = y0 `xor` (y0 `shiftR` 11)
          y2 = y1 `xor` ((y1 `shiftL` 7) .&. 0x9d2c5680)
          y3 = y2 `xor` ((y2 `shiftL` 15) .&. 0xefc60000)
       in y3 `xor` (y3 `shiftR` 18)

mtN, mtM :: Int
mtN = 624
mtM = 397

initByArray :: Word32 -> UArray Int Word32
initByArray key = runSTUArray $ do
  mt <- newArray (0, mtN - 1) 0
  writeArray mt 0 19650218
  forM_ [1 .. mtN - 1] $ \i -> do
    prev <- readArray mt (i - 1)
    writeArray mt i (1812433253 * (prev `xor` (prev `shiftR` 30)) + fromIntegral i)
  -- one key word: j stays 0
  let mixIn mult add i = do
        prev <- readArray mt (i - 1)
        cur <- readArray mt i
        writeArray mt i ((cur `xor` ((prev `xor` (prev `shiftR` 30)) * mult)) + add i)
      wrap i =
        if i + 1 >= mtN
          then readArray mt (mtN - 1) >>= writeArray mt 0 >> pure 1
          else pure (i + 1)
      loop1 0 i = pure i
      loop1 (k :: Int) i = mixIn 1664525 (const key) i >> wrap i >>= loop1 (k - 1)
      loop2 (0 :: Int) _ = pure ()
      loop2 k i = mixIn 1566083941 (\ii -> negate (fromIntegral ii)) i >> wrap i >>= loop2 (k - 1)
  i <- loop1 mtN 1
  loop2 (mtN - 1) i
  writeArray mt 0 0x80000000
  pure mt

twist :: UArray Int Word32 -> UArray Int Word32
twist old = runSTUArray $ do
  mt <- newArray (bounds old) 0
  forM_ [0 .. mtN - 1] $ \i -> writeArray mt i (old ! i)
  let mix kk next other = do
        a <- readArray mt kk
        b <- readArray mt next
        o <- readArray mt other
        let y = (a .&. 0x80000000) .|. (b .&. 0x7fffffff)
        writeArray mt kk (o `xor` (y `shiftR` 1) `xor` (if y .&. 1 == 1 then 0x9908b0df else 0))
  forM_ [0 .. mtN - mtM - 1] $ \kk -> mix kk (kk + 1) (kk + mtM)
  forM_ [mtN - mtM .. mtN - 2] $ \kk -> mix kk (kk + 1) (kk + mtM - mtN)
  mix (mtN - 1) 0 (mtM - 1)
  pure mt

-- | CPython's @_randbelow(n)@ by @getrandbits@: draw the top @bit_length n@
-- bits of the next word until the number is below @n@ (for @0 < n < 2^32@).
pyRandBelow :: Int -> [Word32] -> (Int, [Word32])
pyRandBelow n
  | n <= 0 = error "pyRandBelow: n must be positive"
  | otherwise = go
  where
    bitsN = length (takeWhile (> 0) (iterate (`div` 2) n))
    go (x : rest) =
      let r = fromIntegral (x `shiftR` (32 - bitsN))
       in if r >= n then go rest else (r, rest)
    go [] = error "pyRandBelow: the stream is infinite"
