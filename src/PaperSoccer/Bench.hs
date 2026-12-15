-- | The search benchmark of level 5 (@bot-tune corpus@ and @bot-tune bench@;
-- E48-S01, phase 1 of the brief @.ai/specs/briefs/2026-12-15-faster-search.md@).
--
-- A /corpus/ is a fixed list of positions from real games, each stored as the
-- passes from the empty board that reach it (with the position's Zobrist
-- hash, checked when the file is read), so the file stands alone: the
-- benchmark replays no game. 'drawCorpus' draws one from the replayed games
-- of a tournament file.
--
-- The /bench/ searches every position at a level's node budget, exactly as
-- the pure 'PaperSoccer.Bot.chooseMove' does ('benchSearch'), and keeps the
-- result of each: (move, score, depth, nodes). The search is deterministic at
-- a node count, so these results, and their 'checksum', are the identity
-- check of a behaviour-preserving speedup (the brief's class 1): a faster
-- build must give the same file.
--
-- Everything here is pure; @tune/Main.hs@ does the files and the clock.
module PaperSoccer.Bench
  ( -- * The corpus
    CorpusEntry (..)
  , corpusHeader
  , renderCorpus
  , parseCorpus
    -- * Drawing a corpus
  , decidedGames
  , drawGames
  , gamePasses
  , openingPasses
  , searched
  , PoolEntry (..)
  , poolOf
  , drawCorpus
  , phaseBins
  , phaseShares
    -- * The bench
  , benchSearch
  , spentNodes
  , BenchResult (..)
  , resultOf
  , resultHeader
  , renderResults
  , parseResults
  , compareResults
  , checksum
  , fnv1a64
  , median
  , jobOrder
  ) where

import Data.Bits (xor)
import Data.Char (isSpace)
import Data.List (intercalate, sort, sortOn)
import Data.Maybe (listToMaybe)
import Data.Set qualified as Set
import Data.Word (Word64)
import Numeric (readHex)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), searchOptions)
import PaperSoccer.Search qualified as S
import PaperSoccer.SelfPlay (Replayed (..))
import PaperSoccer.Tournament (Row (..))
import PaperSoccer.Tournament qualified as T
import PaperSoccer.TournamentElo (degenerateSeeds)
import System.Random.SplitMix (mkSMGen, nextWord64)
import Text.Printf (printf)
import Text.Read (readMaybe)

-- The corpus ------------------------------------------------------------------------

-- | One position of a corpus: where it comes from (the game of a tournament
-- file: @a@, @b@, @seed@; @k@ complete moves after the opening; the level to
-- move there), and how to reach it (the passes from the empty board of
-- @size@), with its Zobrist hash.
data CorpusEntry = CorpusEntry
  { ceId :: String
  , ceSeed :: Int
  , ceA :: String
  , ceB :: String
  , ceK :: Int
  , ceMover :: String
  , ceSize :: Size
  , ceHash :: Word64
  , cePasses :: [Direction]
  }
  deriving (Eq, Show)

corpusHeader :: String
corpusHeader = "id,seed,a,b,k,mover,size,hash,passes"

-- | The corpus file: comment lines (each given line gets @# @), the header,
-- one line per position. The passes are direction names separated by spaces.
renderCorpus :: [String] -> [CorpusEntry] -> String
renderCorpus comments es = unlines (map ("# " <>) comments <> [corpusHeader] <> map line es)
  where
    line e =
      intercalate
        ","
        [ceId e, show (ceSeed e), ceA e, ceB e, show (ceK e), ceMover e, sizeName (ceSize e), hex16 (ceHash e), renderPasses (cePasses e)]

-- | Reads a corpus file and replays every position: an illegal pass, a hash
-- that differs from the file's, a position where the game is over or an
-- id used twice is refused with its line.
parseCorpus :: String -> Either String [(CorpusEntry, B.Position)]
parseCorpus txt = case [(n, l) | (n, l) <- zip [1 :: Int ..] (lines txt), keep l] of
  [] -> Left "empty corpus (no header)"
  (n0, h) : rest
    | trim h /= corpusHeader -> Left ("line " <> show n0 <> ": expected the header " <> corpusHeader)
    | otherwise -> do
        es <- mapM one rest
        let ids = map (ceId . fst) es
        if Set.size (Set.fromList ids) /= length ids then Left "an id is used twice" else Right es
  where
    keep l = let t = trim l in not (null t) && take 1 t /= "#"
    one (n, l) = either (\e -> Left ("line " <> show n <> ": " <> e)) Right $ case splitOn ',' (trim l) of
      [i, sd, a, b, k, mover, sz, h, ps]
        | Just sd' <- readMaybe sd
        , Just k' <- readMaybe k
        , Just sz' <- parseSize sz
        , [(h', "")] <- readHex h
        , Just ps' <- parsePasses ps -> do
            let e = CorpusEntry i sd' a b k' mover sz' h' ps'
            p <- either (\(at, err) -> Left ("pass " <> show at <> " is illegal: " <> show err)) Right (B.replay sz' ps')
            if B.hash p /= h'
              then Left ("the passes reach hash " <> hex16 (B.hash p) <> ", not " <> h)
              else if B.ending p /= Nothing then Left "the game is over in this position" else Right (e, p)
      _ -> Left ("expected " <> corpusHeader <> ", got " <> show l)

-- Drawing a corpus --------------------------------------------------------------------

-- | The games of a tournament file a corpus is drawn from: decided (not cut
-- off), without the degenerate seeds of @bot-tune elo@ (every game of the
-- seed ended after at most one move), sorted by seed, then @a@, then @b@.
decidedGames :: [Row] -> [Row]
decidedGames rows =
  sortOn
    (\r -> (rowSeed r, rowA r, rowB r))
    [r | r <- rows, rowWinner r `elem` [rowA r, rowB r], rowSeed r `Set.notMember` degenerate]
  where
    degenerate = Set.fromList (degenerateSeeds rows)

-- | A fixed pseudo-random key from the draw's seed and two numbers.
drawKey :: Int -> Int -> Int -> Word64
drawKey seed i j = fst (nextWord64 (mkSMGen (fromIntegral (seed * 1000003 + i * 1009 + j))))

-- | @g@ games of 'decidedGames', drawn without replacement by the key of
-- each game's index in that list, with their indices, in index order.
drawGames :: Int -> Int -> [Row] -> [(Int, Row)]
drawGames seed g rows =
  sortOn fst (take g (sortOn (\(i, _) -> drawKey seed i (-1)) (zip [0 ..] (decidedGames rows))))

-- | The passes from the empty board to a replayed game's opening position
-- ('T.randomOpening' without random moves: @bot-tune@'s 4 seeded passes),
-- found by trying every sequence of up to 4 legal passes.
openingPasses :: Size -> Int -> Maybe [Direction]
openingPasses s seed = passPath 4 (B.newGame s) (T.randomOpening 0 s seed)

passPath :: Int -> B.Position -> B.Position -> Maybe [Direction]
passPath depth from to
  | same from to = Just []
  | depth <= 0 = Nothing
  | otherwise = listToMaybe [d : ds | d <- B.legalPasses from, Just ds <- [passPath (depth - 1) (B.passUnchecked d from) to]]

same :: B.Position -> B.Position -> Bool
same p q = p == q && B.hash p == B.hash q

-- | Every position of a replayed game (without random moves) up to @kmax@
-- complete moves, with the passes from the empty board that reach it: the
-- opening's ('openingPasses'), then each complete move, found among the
-- moves of the position before it ('S.moves', the list the search plays
-- from) by its end position.
gamePasses :: Size -> Int -> Int -> Replayed -> Either String [(Int, B.Position, [Direction])]
gamePasses s seed kmax rp = case rpPositions rp of
  [] -> Right []
  (k0, p0) : rest -> do
    open <- maybe (Left ("seed " <> show seed <> ": no opening of 4 passes reaches the first position")) Right (openingPasses s seed)
    let walk acc _ [] = Right (reverse acc)
        walk acc (kp, pp, ps) ((k, p) : more)
          | k > kmax = Right (reverse acc)
          | otherwise = case [m | (m, q) <- S.genMoves (S.moves pp), same q p] of
              m : _ -> let e = (k, p, ps <> m) in walk (e : acc) e more
              [] -> Left ("seed " <> show seed <> ": no complete move leads from move " <> show kp <> " to move " <> show k)
        first = (k0, p0, open)
    if k0 > kmax then Right [] else walk [first] first rest

-- | Whether the search really searches here: more than one complete move,
-- and none that scores at once ('S.iterations' answers those without a
-- search).
searched :: B.Position -> Bool
searched p = not (S.genWins g) && length (S.genMoves g) > 1
  where
    g = S.moves p

-- | A position a corpus can draw: its game, @k@, the position and its passes.
data PoolEntry = PoolEntry
  { peGame :: Int
  -- ^ the game's index in 'decidedGames'
  , peRow :: Row
  , peK :: Int
  , pePosition :: B.Position
  , pePasses :: [Direction]
  }

-- | The positions of the drawn games where the search searches ('searched').
poolOf :: [(Int, Row, [(Int, B.Position, [Direction])])] -> [PoolEntry]
poolOf games = [PoolEntry i r k p ps | (i, r, xs) <- games, (k, p, ps) <- xs, searched p]

-- | @n@ positions of the pool, drawn uniformly without replacement by a key
-- of the game's index and @k@, so the phases keep their shares in the drawn
-- games; in the order of the games, then @k@, numbered @p001@, @p002@, ….
drawCorpus :: Int -> Int -> [PoolEntry] -> [CorpusEntry]
drawCorpus seed n pool = zipWith entry [1 :: Int ..] chosen
  where
    chosen = sortOn (\e -> (peGame e, peK e)) (take n (sortOn (\e -> drawKey seed (peGame e) (peK e)) pool))
    entry i e =
      let r = peRow e
          p = pePosition e
          isA = (B.toMove p == First) == even (rowSeed r)
       in CorpusEntry
            { ceId = printf "p%03d" i
            , ceSeed = rowSeed r
            , ceA = rowA r
            , ceB = rowB r
            , ceK = peK e
            , ceMover = if isA then rowA r else rowB r
            , ceSize = B.size p
            , ceHash = B.hash p
            , cePasses = pePasses e
            }

-- | The phases a corpus is described by, in complete moves after the opening.
phaseBins :: [(String, Int, Int)]
phaseBins = [("0-9", 0, 9), ("10-19", 10, 19), ("20-29", 20, 29), ("30-39", 30, 39), ("40-55", 40, 55)]

-- | The share of each of 'phaseBins' among the given values of k.
phaseShares :: [Int] -> [(String, Double)]
phaseShares ks = [(name, fromIntegral (length [k | k <- ks, k >= lo, k <= hi]) / fromIntegral (max 1 (length ks))) | (name, lo, hi) <- phaseBins]

-- The bench ----------------------------------------------------------------------------

-- | The search of a level at its node budget: exactly the search branch of
-- 'PaperSoccer.Bot.chooseMove' (the options of 'searchOptions' at 'scNodes'),
-- keeping the whole last finished iteration. Only search levels without the
-- endgame solver are benchmarked; any other is refused.
benchSearch :: Level -> B.Position -> Either String (Maybe S.Iteration)
benchSearch l p = case levelAlgorithm l of
  Search c
    | scSolver c -> Left (levelId l <> " uses the endgame solver; the bench measures the search alone")
    | otherwise -> Right (S.bestAtBudget (searchOptions c (scNodes c)) p)
  _ -> Left (levelId l <> " is not a search level; the bench measures the search")

-- | The nodes the search spent, for the node rate. A search that ran out of
-- its budget spent the budget (the unfinished iteration's nodes are not in
-- 'S.itNodes'); one that ended early (a forced win or loss, the maximum
-- depth, a single move) spent the iteration's own count.
spentNodes :: Level -> B.Position -> S.Iteration -> Int
spentNodes l p it = case levelAlgorithm l of
  Search c
    | early c -> S.itNodes it
    | otherwise -> max (scNodes c) (S.itNodes it)
  _ -> S.itNodes it
  where
    early c =
      abs (S.itScore it) > S.winScore - 10000
        || S.itDepth it >= S.soMaxDepth (searchOptions c (scNodes c))
        || not (searched p)

-- | The result of one position: the identity of the search there.
data BenchResult = BenchResult
  { brId :: String
  , brMove :: [Direction]
  , brScore :: Int
  , brDepth :: Int
  , brNodes :: Int
  }
  deriving (Eq, Show)

resultOf :: String -> S.Iteration -> BenchResult
resultOf i it = BenchResult i (S.itMove it) (S.itScore it) (S.itDepth it) (S.itNodes it)

resultHeader :: String
resultHeader = "id,move,score,depth,nodes"

resultLine :: BenchResult -> String
resultLine r = intercalate "," [brId r, renderPasses (brMove r), show (brScore r), show (brDepth r), show (brNodes r)]

-- | The checksum of a list of results: FNV-1a (64 bit) of their lines, each
-- ended by a newline, in order, as 16 hex digits.
checksum :: [BenchResult] -> String
checksum = hex16 . fnv1a64 . concatMap ((<> "\n") . resultLine)

-- | FNV-1a, 64 bit, of a string of 8-bit characters.
fnv1a64 :: String -> Word64
fnv1a64 = foldl' (\h c -> (h `xor` fromIntegral (fromEnum c)) * 0x100000001b3) 0xcbf29ce484222325

-- | The result file: comment lines, the header, one line per position and
-- the checksum as the last line (@checksum,…@).
renderResults :: [String] -> [BenchResult] -> String
renderResults comments rs = unlines (map ("# " <>) comments <> [resultHeader] <> map resultLine rs <> ["checksum," <> checksum rs])

-- | Reads a result file and checks its checksum line against its results.
parseResults :: String -> Either String ([BenchResult], String)
parseResults txt = case [(n, trim l) | (n, l) <- zip [1 :: Int ..] (lines txt), keep l] of
  (_, h) : rest | h == resultHeader -> go [] rest
  _ -> Left ("expected the header " <> resultHeader)
  where
    keep l = let t = trim l in not (null t) && take 1 t /= "#"
    go acc [(_, l)] | Just c <- stripChecksum l =
      let rs = reverse acc
       in if checksum rs == c then Right (rs, c) else Left ("the checksum line says " <> c <> ", the results give " <> checksum rs)
    go _ [] = Left "no checksum line at the end"
    go acc ((n, l) : more) = case splitOn ',' l of
      [i, m, s, d, k]
        | Just m' <- parsePasses m
        , Just s' <- readMaybe s
        , Just d' <- readMaybe d
        , Just k' <- readMaybe k ->
            go (BenchResult i m' s' d' k' : acc) more
      _ -> Left ("line " <> show n <> ": expected " <> resultHeader <> ", got " <> show l)
    stripChecksum l = case splitOn ',' l of
      ["checksum", c] -> Just c
      _ -> Nothing

-- | The differences between a reference and a run, one line each: a
-- position whose result differs, or one only in either list.
compareResults :: [BenchResult] -> [BenchResult] -> [String]
compareResults ref run =
  [ brId a <> ": reference " <> resultLine a <> ", this run " <> resultLine b
  | a <- ref
  , Just b <- [lookup (brId a) runById]
  , a /= b
  ]
    <> [brId a <> ": in the reference only" | a <- ref, lookup (brId a) runById == Nothing]
    <> [brId b <> ": in this run only" | b <- run, lookup (brId b) refById == Nothing]
  where
    runById = [(brId r, r) | r <- run]
    refById = [(brId r, r) | r <- ref]

-- | The median of a non-empty list (the mean of the middle two for an even
-- length); 0 for an empty one.
median :: [Double] -> Double
median xs = case drop ((n - 1) `div` 2) (sort xs) of
  a : b : _ | even n -> (a + b) / 2
  a : _ -> a
  [] -> 0
  where
    n = length xs

-- | The order in which job @j@ (from 0) of @jobs@ searches a corpus of @n@
-- positions, as indices from 0: every position once, starting at
-- @j * n / jobs@ and wrapping round, so simultaneous jobs (@bot-tune bench
-- --jobs@, several games at once in one process) are at different phases of
-- the game at any moment, as the server's games are.
jobOrder :: Int -> Int -> Int -> [Int]
jobOrder jobs j n
  | n <= 0 = []
  | otherwise = [(start + i) `mod` n | i <- [0 .. n - 1]]
  where
    start = (j * n) `div` max 1 jobs

-- Helpers -----------------------------------------------------------------------------

hex16 :: Word64 -> String
hex16 = printf "%016x"

renderPasses :: [Direction] -> String
renderPasses = unwords . map show

parsePasses :: String -> Maybe [Direction]
parsePasses = traverse (\w -> lookup w [(show d, d) | d <- allDirections]) . words

splitOn :: Char -> String -> [String]
splitOn c s = case break (== c) s of
  (h, []) -> [h]
  (h, _ : r) -> h : splitOn c r

trim :: String -> String
trim = f . f where f = reverse . dropWhile isSpace
