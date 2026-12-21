{-# LANGUAGE BangPatterns #-}

-- | Self-play data for the learned evaluation (E29-S02, spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, S1-S4, I2): the games of a
-- model against itself, the training rows they give, the seed ranges, and
-- the resumable gzip CSV writer behind @bot-tune selfplay@.
--
-- A game: the seeded opening of 'PaperSoccer.Ladder.playGameRecord' (four
-- passes), then R complete moves chosen uniformly by seed from
-- 'completeMoves', then the search. One row per position at the start of a
-- complete move after the last random one: seed, ply (the complete move's
-- number, from 0), side to move (1 first, 2 second), seal state
-- ('sealIndex'), the feature vector ('featureVector') and the game's result
-- for the side to move (1, 0, or 0.5 when cut off at 'moveCap' moves). A
-- game decided in its first move (a degenerate opening) gives no rows (S1).
module PaperSoccer.SelfPlay
  ( -- * Seeds (S3)
    trainingSeed
  , gateSeed
  , controlSeeds
  , isControlSeed
    -- * Levels (I2)
  , learnedLevel
  , resolveLevel
  , SearchModifier (..)
  , searchModifiers
    -- * Games and rows (S1)
  , Row (..)
  , Status (..)
  , SelfPlayGame (..)
  , moveCap
  , selfPlayGame
  , selfPlayTrace
  , csvHeader
  , renderRow
  , parseRow
    -- * The writer (S1, S2)
  , indexPath
  , selfPlayConfig
  , runSelfPlay
  , readRows
    -- * Matrix rows (offline node-matrix comparison)
  , matrixHeader
  , matrixGame
  , matrixConfig
  , runMatrixRows
    -- * Move rows (#206)
  , moveHeader
  , moveGame
  , moveConfig
  , runMoveRows
    -- * Playouts (are early positions decided? #204)
  , Arm (..)
  , armName
  , readArm
  , armsOf
  , armChildren
  , safeMoves
  , playout
  , playoutFrom
    -- * Search scores (step 0 of search-score labels, #217)
  , SearchScore (..)
  , scorePosition
  , staticScore
  , scoreChild
  , scoreHeader
  , armScoreHeader
  , renderScore
    -- * Positions of other bots' games (#234)
  , Replayed (..)
  , replayTournament
  , checkReplay
  , botRowsHeader
  , botRows
  ) where

import Codec.Compression.GZip qualified as GZ
import Control.Concurrent (forkIO, getNumCapabilities)
import Control.Concurrent.MVar (modifyMVar, newEmptyMVar, newMVar, putMVar, takeMVar)
import Control.Exception qualified as X
import Control.Monad (forM_, unless, when)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.ByteString.Lazy.Char8 qualified as BLC
import Data.Bits (xor)
import Data.List (intercalate, isPrefixOf, isSuffixOf, stripPrefix)
import Data.Word (Word64)
import Data.Maybe (isJust)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), Move, SearchConfig (..), SearchEval (..), chooseMove, completeMoves, learnedEval, searchOptions)
import PaperSoccer.Features
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.Learned
import PaperSoccer.MoveFeatures (MoveSet (..), moveRow, moveRowNames, parseMovesWeights)
import PaperSoccer.NodeMatrix (matrixPoints, orientedBall, orientedMatrix)
import PaperSoccer.Search qualified as S
import PaperSoccer.Tournament qualified as T
import Text.Printf (printf)
import System.Directory (doesFileExist, getFileSize, renameFile)
import System.IO (IOMode (ReadWriteMode), hSetFileSize, withFile)
import System.Random.SplitMix (SMGen, mkSMGen, nextDouble, nextInt)
import Text.Read (readMaybe)

-- Seeds ----------------------------------------------------------------------------------

-- | The @j@-th training seed of iteration @i@: @100000 + 10000 i + j@, for
-- @0 <= j < 10000@ and @0 <= i < 40@ (S3): iteration 40 would reach the
-- gate seeds, so it is an error.
trainingSeed :: Int -> Int -> Int
trainingSeed i j
  | i < 0 || i >= 40 || j < 0 || j >= 10000 = error ("trainingSeed " <> show i <> " " <> show j <> ": iteration 0..39, game 0..9999 (beyond, it reaches the gate seeds)")
  | otherwise = 100000 + 10000 * i + j

-- | The @j@-th gate seed of iteration @i@: @500000 + 1000 i + j@, for
-- @0 <= j < 1000@ (S3).
gateSeed :: Int -> Int -> Int
gateSeed i j
  | i < 0 || j < 0 || j >= 1000 = error ("gateSeed " <> show i <> " " <> show j <> ": game 0..999")
  | otherwise = 500000 + 1000 * i + j

-- | The control-match seeds, never used for training (S3, L3).
controlSeeds :: [Int]
controlSeeds = [3001 .. 3030]

isControlSeed :: Int -> Bool
isControlSeed s = s >= 3001 && s <= 3030

-- Levels ---------------------------------------------------------------------------------

-- | The search at @n@ nodes with a model at its leaves, under the given id.
-- The time limit and the solver are those of @search:N@.
learnedLevel :: String -> Int -> Model -> Level
learnedLevel i n m = Level i 0 (Search SearchConfig {scTimeMs = 1000, scNodes = n, scSolver = False, scEval = LearnedEval m, scReductions = True, scLeafOrder = False})

-- | A level id for @bot-tune@: @search-learned:N@FILE@ reads the model file
-- (refused with the loader's reason); any other id is 'parseLevel', the bare
-- @search-learned:N@ with the release model included. Either may end in the
-- search modifiers of 'searchModifiers' (E49-S02).
resolveLevel :: String -> IO (Either String Level)
resolveLevel i = case searchModifiers i of
  (_, []) -> resolveBase i
  (base, ms)
    | length ms /= length (Set.toList (Set.fromList ms)) -> pure (Left (i <> ": a search modifier is given twice"))
    | otherwise -> do
        r <- resolveBase base
        pure $ case r of
          Left e -> Left e
          Right l@Level {levelAlgorithm = Search c} ->
            Right l {levelId = i, levelRank = 0, levelAlgorithm = Search c {scReductions = notElem LmrOff ms && scReductions c, scLeafOrder = elem LeafOrder ms || scLeafOrder c}}
          Right _ -> Left (i <> ": +lmr:off and +order:leaf need a search level, not " <> base)

-- | A modifier of a search level's search (E49-S02, issue #298, research
-- only): @+lmr:off@ turns the late-move reductions off ('scReductions'),
-- @+order:leaf@ orders the moves inside the search by the level's own leaf
-- evaluation instead of the old 'PaperSoccer.Bot.evaluate'
-- ('scLeafOrder'). Nothing else changes: the budget, the leaves, the table,
-- the threat check, the root trap filter. (Under @--timed@ the hard-cap
-- fallback 'S.quickMove' ranks by 'S.soOrder' too, so with @+order:leaf@ it
-- uses the leaf evaluation.) A modified level is never a public one: its
-- rank is 0.
data SearchModifier = LmrOff | LeafOrder
  deriving (Eq, Ord, Show)

-- | The id without its trailing search modifiers, and those modifiers in
-- order: @search-learned-mlp:500000+lmr:off@ is
-- @(search-learned-mlp:500000, [LmrOff])@. An id with none gives @(id, [])@;
-- a bare modifier is not stripped. Only 'resolveLevel' (@bot-tune@) reads
-- them; the server's ids never have them.
searchModifiers :: String -> (String, [SearchModifier])
searchModifiers i = case [(take (length i - length t) i, m) | (t, m) <- tags, t `isSuffixOf` i, length i > length t] of
  (base, m) : _ -> let (b, ms) = searchModifiers base in (b, ms <> [m])
  [] -> (i, [])
  where
    tags = [("+lmr:off", LmrOff), ("+order:leaf", LeafOrder)]

-- | 'resolveLevel' without the search modifiers.
resolveBase :: String -> IO (Either String Level)
resolveBase i = case parseLearnedId i of
  Just (n, file) -> fmap (learnedLevel i n) <$> readModel file
  Nothing -> case parseMovesId i of
    Just (set, n, file) -> do
      txt <- X.try (readFile file >>= \t -> length t `seq` pure t)
      pure $ case txt of
        Left e -> Left (file <> ": " <> show (e :: X.IOException))
        Right t -> either (Left . ((file <> ": ") <>)) (Right . movesLevel n) (parseMovesWeights set t)
    Nothing -> pure (maybe (Left unknown) Right (parseLevel i))
  where
    movesLevel n w = Level i 0 (Search SearchConfig {scTimeMs = 1000, scNodes = n, scSolver = False, scEval = MovesEval w, scReductions = True, scLeafOrder = False})
    unknown
      | "search-learned:" `isPrefixOf` i = "expected search-learned:N or search-learned:N@FILE, got " <> i
      | otherwise = "unknown level " <> i

-- | @search-moves:N\@FILE@ (#206, the set N) and @search-moveq:N\@FILE@
-- (#209, the set NQ): the set, the node budget and the weights file.
parseMovesId :: String -> Maybe (MoveSet, Int, FilePath)
parseMovesId str = do
  (set, rest) <- case (stripPrefix "search-moves:" str, stripPrefix "search-moveq:" str) of
    (Just r, _) -> Just (SetN, r)
    (_, Just r) -> Just (SetNQ, r)
    _ -> Nothing
  let (d, f) = break (== '@') rest
  n <- readMaybe d
  file <- stripPrefix "@" f
  if n >= 1 && not (null file) then Just (set, n, file) else Nothing

-- Games and rows -------------------------------------------------------------------------

-- | A game is cut off after this many complete moves; each side's rows then
-- get 0.5.
moveCap :: Int
moveCap = 300

data Row = Row
  { rowSeed :: !Int
  , rowPly :: !Int
  , rowSide :: !Int
  -- ^ 1 the first player, 2 the second
  , rowSeal :: !Int
  , rowFeatures :: ![Int]
  , rowResult :: !Double
  }
  deriving (Eq, Show)

-- | What became of a game.
data Status
  = -- | rows written
    Kept
  | -- | decided in its first move: dropped (S1)
    Degenerate
  | -- | over before the search moved (during the random moves): no rows
    NoRows
  deriving (Eq, Show, Read)

data SelfPlayGame = SelfPlayGame
  { spSeed :: !Int
  , spMoves :: !Int
  -- ^ complete moves played, random ones included
  , spWinner :: !(Maybe Player)
  -- ^ 'Nothing' when cut off
  , spStatus :: !Status
  , spRows :: ![Row]
  -- ^ empty unless 'Kept'
  }
  deriving (Eq, Show)

-- | One self-play game of a level against itself (S1), with @r@ random
-- complete moves after the opening. Pure and seeded: the same arguments
-- give the same game.
selfPlayGame :: Level -> Int -> Size -> Int -> SelfPlayGame
selfPlayGame lvl r s seed = fst (selfPlayTrace lvl r s seed)

-- | 'selfPlayGame' and the position behind each of its rows, in row order
-- (empty unless 'Kept'). The offline node-matrix comparison reads them.
selfPlayTrace :: Level -> Int -> Size -> Int -> (SelfPlayGame, [B.Position])
selfPlayTrace lvl r s seed =
  let (final, n, starts) = play (mkSMGen (fromIntegral seed)) (opening seed (4 :: Int) (B.newGame s)) 0 []
      win = winner <$> B.ending final
      result side = case win of
        Nothing -> 0.5
        Just w -> if w == side then 1 else 0
      rows =
        [ Row seed k (sideNo side) (sealIndex st) xs (result side)
        | (k, side, (st, xs), _) <- reverse starts
        ]
      status
        | n <= 1 && isJust win = Degenerate
        | null rows = NoRows
        | otherwise = Kept
      kept = status == Kept
   in (SelfPlayGame seed n win status (if kept then rows else []), if kept then [p | (_, _, _, p) <- reverse starts] else [])
  where
    sideNo First = 1
    sideNo Second = 2
    play g p !n acc
      | isJust (B.ending p) || n >= moveCap = (p, n, acc)
      | n < r = case completeMoves p of
          [] -> (p, n, acc)
          ms ->
            let (i, g') = nextInt g
             in play g' (snd (ms !! (i `mod` length ms))) (n + 1) acc
      | otherwise = case chooseMove lvl (seed * 1000 + n) p of
          Nothing -> (p, n, acc)
          Just m -> play g (foldl (flip B.passUnchecked) p m) (n + 1) ((n, B.toMove p, featureVector p, p) : acc)
    -- the opening of 'playGameRecord'
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)

-- | The CSV header: the fixed columns and the feature names (S2).
csvHeader :: String
csvHeader = intercalate "," (["seed", "ply", "side", "seal"] <> featureNames <> ["result"])

renderRow :: Row -> String
renderRow (Row sd k side st xs res) = intercalate "," (map show [sd, k, side, st] <> map show xs <> [showResult res])
  where
    showResult x
      | x == 1 = "1"
      | x == 0 = "0"
      | otherwise = "0.5"

parseRow :: String -> Maybe Row
parseRow l = case splitOn ',' l of
  (a : b : c : d : rest)
    | length rest == featureCount + 1
    , Just [sd, k, side, st] <- mapM readMaybe [a, b, c, d]
    , Just xs <- mapM readMaybe (take featureCount rest)
    , Just res <- readMaybe (last rest) ->
        Just (Row sd k side st xs res)
  _ -> Nothing

splitOn :: Char -> String -> [String]
splitOn c str = case break (== c) str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitOn c t

-- The writer -----------------------------------------------------------------------------

-- | The index kept next to the data: one line per finished game, with the
-- data file's size after it. It makes the run resumable.
indexPath :: FilePath -> FilePath
indexPath out = out <> ".index.csv"

indexHeader :: String
indexHeader = "seed,moves,rows,winner,status,end"

-- | A gzip member: the data file is a sequence of them (the header first,
-- then one per game), which @gzip -d@ and Python's @gzip@ read as one CSV.
member :: String -> BL.ByteString
member txt = GZ.compress (BLC.pack txt)

-- | The configuration a self-play file is written with, for its index: the
-- node budget, the random moves, the board and a hash of the model (not its
-- path), so a resume with another model, budget or R is refused instead of
-- mixing rows.
selfPlayConfig :: Int -> Model -> Int -> Size -> String
selfPlayConfig nodes m r s =
  "selfplay nodes=" <> show nodes <> " random=" <> show r <> " size=" <> sizeName s <> " model-fnv=" <> show (fnv (encodeModel m))
  where
    fnv = BL.foldl' (\h w -> (h `xor` fromIntegral w) * 1099511628211) (14695981039346656037 :: Word64)

-- | Plays the games of @seeds@ that are not yet in the index, on every core,
-- and appends each game's rows to @out@ (gzip CSV) in seed order, with one
-- index line per game, under a first line naming @config@
-- ('selfPlayConfig'). An interrupted run resumes: the data file is cut
-- back to the last game in the index, so no row is duplicated, and the
-- games done are skipped. The same arguments give the same bytes. The data
-- file without its index, or an index that does not match the data file,
-- is refused rather than extended, and so is an index of another
-- configuration. Returns (games played now, rows written
-- now).
runSelfPlay :: String -> (Int -> SelfPlayGame) -> FilePath -> [Int] -> (String -> IO ()) -> IO (Int, Int)
runSelfPlay = runRowsWith csvHeader (\g -> (g, concatMap ((<> "\n") . renderRow) (spRows g)))

-- | 'runSelfPlay' over any row format: the CSV header, and per seed the game
-- (for the index and the log) and the text of its rows.
runRowsWith :: String -> (a -> (SelfPlayGame, String)) -> String -> (Int -> a) -> FilePath -> [Int] -> (String -> IO ()) -> IO (Int, Int)
runRowsWith header rowsOf config game out seeds say = do
  let idx = indexPath out
      base = BL.length (member (header <> "\n"))
  outExists <- doesFileExist out
  idxExists <- doesFileExist idx
  when (outExists && not idxExists) $ X.throwIO (userError (out <> ": exists without its index " <> idx <> "; remove it or restore the index"))
  txt <- if idxExists then readFile idx >>= \t -> length t `seq` pure t else pure ""
  size <- if outExists then getFileSize out else pure 0
  -- nothing was played yet: no index, or one cut inside its header lines
  -- with no data behind it
  let fresh = size == 0 && txt /= headerLines && txt `isPrefixOf` headerLines
  done <-
    if not fresh
      then do
        case lines txt of
          c : h : _
            | h /= indexHeader -> X.throwIO (userError (idx <> ": not a self-play index (unexpected header)"))
            | c /= configLine -> X.throwIO (userError (idx <> ": written by another configuration (" <> drop 2 c <> "), not " <> config <> "; use another OUT"))
            | otherwise -> pure ()
          _ -> X.throwIO (userError (idx <> ": not a self-play index (no header)"))
        -- a last line cut short is not a finished game
        let cut = not (null txt) && last txt /= '\n'
            complete = if cut then init (lines txt) else lines txt
        entries <- mapM (\l -> maybe (X.throwIO (userError (idx <> ": malformed line: " <> l))) pure (parseIndex l)) (drop 2 complete)
        when cut $ replaceFile idx (headerLines <> unlines (drop 2 complete))
        let end = if null entries then fromIntegral base else maximum (map snd entries)
        -- no game yet: the data header may be missing or cut short
        if null entries && size < fromIntegral base
          then BL.writeFile out (member (header <> "\n"))
          else do
            when (size < end) $ X.throwIO (userError (out <> ": shorter than its index says (" <> show size <> " < " <> show end <> " bytes)"))
            withFile out ReadWriteMode (\h -> hSetFileSize h end)
            -- read strictly: a lazy read would keep the file open (and
            -- locked) while the games are appended
            hdr <- takeWhile (/= '\n') . BLC.unpack . BL.take 4096 . GZ.decompress . BL.fromStrict <$> BS.readFile out
            unless (hdr == header) $ X.throwIO (userError (out <> ": the header differs from this build's features"))
        pure (Set.fromList (map fst entries))
      else do
        replaceFile idx headerLines
        BL.writeFile out (member (header <> "\n"))
        pure Set.empty
  let todo = filter (`Set.notMember` done) seeds
  say (show (length seeds) <> " games in plan, " <> show (length seeds - length todo) <> " already done, " <> show (length todo) <> " to play")
  counts <- newMVar (0 :: Int, 0 :: Int)
  orderedPar todo (force . rowsOf . game) $ \(g, rowsTxt) -> do
    let bytes = if null rowsTxt then BL.empty else member rowsTxt
    BL.appendFile out bytes
    end <- getFileSize out
    appendFile idx (renderIndex g end <> "\n")
    (k, nr) <- modifyMVar counts (\(a, b) -> let c = (a + 1, b + length (spRows g)) in pure (c, c))
    say ("seed " <> show (spSeed g) <> ": " <> show (spMoves g) <> " moves, " <> winnerName (spWinner g) <> ", " <> show (length (spRows g)) <> " rows" <> statusNote (spStatus g) <> " [" <> show k <> "/" <> show (length todo) <> ", " <> show nr <> " rows]")
  modifyMVar counts (\c -> pure (c, c))
  where
    configLine = "# " <> config
    headerLines = unlines [configLine, indexHeader]
    -- through a temporary file and a rename, so a kill or a full disk never
    -- leaves a good index damaged
    replaceFile f t = writeFile (f <> ".tmp") t >> renameFile (f <> ".tmp") f
    -- the rows are worked out on the worker thread, not by the writer
    force (g, txt) = length txt `seq` (g, txt)
    statusNote Kept = ""
    statusNote Degenerate = " (degenerate opening, dropped)"
    statusNote NoRows = " (over during the random moves)"

winnerName :: Maybe Player -> String
winnerName (Just First) = "first"
winnerName (Just Second) = "second"
winnerName Nothing = "none"

renderIndex :: SelfPlayGame -> Integer -> String
renderIndex g end = intercalate "," [show (spSeed g), show (spMoves g), show (length (spRows g)), winnerName (spWinner g), show (spStatus g), show end]

parseIndex :: String -> Maybe (Int, Integer)
parseIndex l = case splitOn ',' l of
  [sd, _, _, _, _, end] -> (,) <$> readMaybe sd <*> readMaybe end
  _ -> Nothing

-- | Runs @f@ on every item on a pool of threads, one per capability, and
-- hands the results to @sink@ in the items' order, each as soon as it and
-- every earlier one are ready. An exception in @f@ is rethrown.
orderedPar :: [a] -> (a -> b) -> (b -> IO ()) -> IO ()
orderedPar xs f sink = do
  n <- getNumCapabilities
  vars <- mapM (const newEmptyMVar) xs
  queue <- newMVar (zip xs vars)
  let worker = do
        next <- modifyMVar queue (\q -> pure (drop 1 q, take 1 q))
        case next of
          [] -> pure ()
          (x, v) : _ -> do
            X.try (X.evaluate (f x)) >>= putMVar v
            worker
  mapM_ (const (forkIO worker)) [1 .. max 1 n]
  forM_ vars $ \v -> takeMVar v >>= either (\e -> X.throwIO (e :: X.SomeException)) sink

-- | Every row of a self-play file (the gzip members read as one CSV).
readRows :: FilePath -> IO (Either String [Row])
readRows f = do
  ls <- lines . BLC.unpack . GZ.decompress <$> BL.readFile f
  pure $ case ls of
    h : rest
      | h == csvHeader -> maybe (Left (f <> ": malformed row")) Right (mapM parseRow rest)
      | otherwise -> Left (f <> ": unexpected header")
    [] -> Left (f <> ": empty")

-- Matrix rows --------------------------------------------------------------------------

-- | The CSV header of @bot-tune matrixrows@: the columns of 'csvHeader',
-- then the ball's index in the oriented matrix and the 99 matrix values
-- (on 10x8; @m0@ is @(0, 0)@ after the rotation, row-major), all for the
-- side to move ("PaperSoccer.NodeMatrix").
matrixHeader :: Size -> String
matrixHeader s = csvHeader <> ",ball," <> intercalate "," ["m" <> show i | i <- [0 .. matrixPoints s - 1]]

-- | The game of 'selfPlayGame' and its rows in the format of 'matrixHeader':
-- the leading columns are exactly the rows of 'selfPlayGame'.
matrixGame :: Level -> Int -> Size -> Int -> (SelfPlayGame, String)
matrixGame lvl r s seed = (g, concat (zipWith line (spRows g) ps))
  where
    (g, ps) = selfPlayTrace lvl r s seed
    line row p = renderRow row <> "," <> intercalate "," (map show (orientedBall p : orientedMatrix p)) <> "\n"

-- | The configuration line of a matrix rows file: that of 'selfPlayConfig'
-- under another name, so a matrix file and a self-play file never resume
-- each other.
matrixConfig :: Int -> Model -> Int -> Size -> String
matrixConfig nodes m r s = "matrix" <> selfPlayConfig nodes m r s

-- | 'runSelfPlay' for matrix rows: resumable the same way, one gzip member
-- per game, an index next to the file.
runMatrixRows :: Size -> String -> (Int -> (SelfPlayGame, String)) -> FilePath -> [Int] -> (String -> IO ()) -> IO (Int, Int)
runMatrixRows s = runRowsWith (matrixHeader s) id

-- Move rows (#206) ----------------------------------------------------------------------

-- | The CSV header of @bot-tune moverows@: the columns of 'csvHeader', then
-- the columns of 'moveRowNames' ("PaperSoccer.MoveFeatures").
moveHeader :: String
moveHeader = csvHeader <> "," <> intercalate "," moveRowNames

-- | The game of 'selfPlayGame' and its rows in the format of 'moveHeader':
-- the leading columns are exactly the rows of 'selfPlayGame'.
moveGame :: Level -> Int -> Size -> Int -> (SelfPlayGame, String)
moveGame lvl r s seed = (g, concat (zipWith line (spRows g) ps))
  where
    (g, ps) = selfPlayTrace lvl r s seed
    line row p = renderRow row <> "," <> intercalate "," (map show (moveRow p)) <> "\n"

-- | The configuration line of a move rows file, as 'matrixConfig'.
moveConfig :: Int -> Model -> Int -> Size -> String
moveConfig nodes m r s = "moves" <> selfPlayConfig nodes m r s

-- | 'runSelfPlay' for move rows, as 'runMatrixRows'.
runMoveRows :: String -> (Int -> (SelfPlayGame, String)) -> FilePath -> [Int] -> (String -> IO ()) -> IO (Int, Int)
runMoveRows = runRowsWith moveHeader id

-- Playouts -----------------------------------------------------------------------------

-- | The first complete move of a playout: the level's own ('BotFirst'), or
-- a random complete move that does not lose at once, fixed per position.
-- 'RandomFirst' is the random arm of #205; @RandomArm j@ (j >= 2) are the
-- further random arms of @--arms N@ (#231), each drawn from its own seed.
data Arm = BotFirst | RandomFirst | RandomArm Int
  deriving (Eq, Ord, Show, Read)

-- | The arm's name in a CSV: @BotFirst@, @RandomFirst@ (as #205's files),
-- then @Random2@, @Random3@, …
armName :: Arm -> String
armName a = case a of
  BotFirst -> "BotFirst"
  RandomFirst -> "RandomFirst"
  RandomArm j -> "Random" <> show j

-- | The inverse of 'armName'.
readArm :: String -> Maybe Arm
readArm t = case t of
  "BotFirst" -> Just BotFirst
  "RandomFirst" -> Just RandomFirst
  'R' : 'a' : 'n' : 'd' : 'o' : 'm' : d | Just j <- readMaybe d, j >= 2, show j == d -> Just (RandomArm j)
  _ -> Nothing

-- | The @n@ arms of @--arms n@ (n >= 2), in order: the bot's move, then
-- @n - 1@ random ones. @armsOf 2@ is #205's two arms.
armsOf :: Int -> [Arm]
armsOf n = take (max 2 n) (BotFirst : RandomFirst : map RandomArm [2 ..])

-- | The children of a position whose game is not over, one per arm of
-- @armsOf n@: the position after the level's complete move, then after
-- random complete moves from 'safeMoves'. For @n = 2@ (#205's two arms, the
-- default of @bot-tune playouts@) 'RandomFirst' is drawn from @fixed@
-- exactly as in #205, so it may coincide with the bot's move. For @n >= 3@
-- (#231) random arm @j@ (1 for 'RandomFirst') is drawn from the seed
-- @fixed * 64 + j@ among the safe moves whose position is not already a
-- child, the bot's included (any safe move when none is left), so the
-- children differ whenever the position has enough safe moves. Lazy in the
-- arms: for @3 <= m <= n@ a prefix of @armChildren lvl n@ is
-- @armChildren lvl m@.
armChildren :: Level -> Int -> Int -> B.Position -> [(Arm, B.Position)]
armChildren lvl n fixed p0
  | n <= 2 = zip (armsOf 2) [bot, pick fixed safe]
  | otherwise = zip (armsOf n) (bot : more [bot] 1)
  where
    safe = map snd (safeMoves p0)
    bot = maybe p0 (foldl (flip B.passUnchecked) p0) (chooseMove lvl 0 p0)
    more seen j
      | j >= n = []
      | otherwise =
          let fresh = [q | q <- safe, B.hash q `notElem` map B.hash seen]
              c = pick (fixed * 64 + j) (if null fresh then safe else fresh)
           in c : more (c : seen) (j + 1)
    pick sd cs = case cs of
      [] -> p0
      _ -> cs !! (fst (nextInt (mkSMGen (fromIntegral sd))) `mod` length cs)

-- | The complete moves that do not end the game in the mover's loss (all of
-- them when every move loses).
safeMoves :: B.Position -> [(Move, B.Position)]
safeMoves p = case filter safe ms of
  [] -> ms
  xs -> xs
  where
    ms = completeMoves p
    me = B.toMove p
    safe (_, q) = maybe True ((== me) . winner) (B.ending q)

-- | One playout of a position whose game is not over, for the offline
-- question of the research note
-- @.ai/specs/research/2026-12-11-node-matrix-offline-comparison/@: does the
-- early position decide the game? The first complete move is the arm's
-- ('armChildren'; the random ones are drawn from @fixed@, the same for every
-- playout of a position), then 'playoutFrom'.
playout :: Level -> Double -> Arm -> Int -> Int -> B.Position -> (Double, Int)
playout lvl eps arm fixed seed p0 = playoutFrom lvl eps (B.toMove p0) first seed
  where
    n = case arm of
      RandomArm j -> j + 1
      _ -> 2
    first = maybe p0 id (lookup arm (armChildren lvl n fixed p0))

-- | A playout from @first@, the position after the mover @me@'s first
-- complete move: both sides play the level's move, except that each
-- complete move is, with probability @eps@, a uniformly random one from
-- 'safeMoves', drawn from @seed@: the search ignores its seed, so this noise
-- is what makes two playouts differ. Returns the result for @me@ (1, 0, or
-- 0.5 when cut off after 'moveCap' complete moves) and the complete moves
-- played, the first one included.
playoutFrom :: Level -> Double -> Player -> B.Position -> Int -> (Double, Int)
playoutFrom lvl eps me first seed = go (mkSMGen (fromIntegral seed)) first 1
  where
    apply p m = foldl (flip B.passUnchecked) p m
    go :: SMGen -> B.Position -> Int -> (Double, Int)
    go g p !n = case B.ending p of
      Just e -> (if winner e == me then 1 else 0, n)
      Nothing
        | n >= moveCap -> (0.5, n)
        | otherwise ->
            let (u, g1) = nextDouble g
                (i, g2) = nextInt g1
             in if u < eps
                  then case safeMoves p of
                    [] -> (0.5, n)
                    ms -> go g2 (snd (ms !! (i `mod` length ms))) (n + 1)
                  else case chooseMove lvl 0 p of
                    Nothing -> (0.5, n)
                    Just m -> go g2 (apply p m) (n + 1)

-- Search scores (#217) -------------------------------------------------------------------

-- | What a deeper search makes of one position, for step 0 of the
-- search-score labels (brief @.ai/specs/briefs/2026-12-13-search-score-labels.md@).
data SearchScore = SearchScore
  { ssScore :: !Int
  -- ^ the root score for the side to move (the model's logit times 1000 at
  -- the leaves; beyond @winScore - 10000@ a forced result)
  , ssProb :: !Double
  -- ^ @sigmoid(score / 1000)@, exactly 1 or 0 when forced
  , ssForced :: !Bool
  -- ^ a proven win or loss for the side to move
  , ssNodes :: !Int
  -- ^ nodes searched up to the end of the last finished iteration (the
  -- iteration cut off by the budget is not counted)
  , ssDepth :: !Int
  -- ^ the depth of the last finished iteration
  }
  deriving (Eq, Show)

-- | The search of a learned level (@search-learned:N@ with model @m@ at
-- @n@ nodes, the options of 'chooseMove') on one position, from the side to
-- move's view. Pure: every call starts with an empty transposition table and
-- no killers, so the score does not depend on what was searched before.
-- When the side to move has a single complete move the search does not look
-- at it (it plays it at once); its score is then that of the position after
-- it. A position whose game is over is forced.
scorePosition :: Model -> Int -> B.Position -> SearchScore
scorePosition m n p = case B.ending p of
  Just e -> forced (winner e == me) 0 0
  Nothing -> case S.genMoves (S.moves p) of
    [(_, q)] -> case B.ending q of
      Just e -> forced (winner e == me) 0 0
      Nothing -> let s = scorePosition m n q in if B.toMove q == me then s else flipScore s
    _ -> case S.bestAtBudget (searchOptions cfg n) p of
      Nothing -> forced False 0 0
      Just it -> fromScore (S.itScore it) (S.itNodes it) (S.itDepth it)
  where
    me = B.toMove p
    cfg = SearchConfig {scTimeMs = 1000, scNodes = n, scSolver = False, scEval = LearnedEval m, scReductions = True, scLeafOrder = False}
    forced w = SearchScore (if w then S.winScore else negate S.winScore) (if w then 1 else 0) True
    flipScore s = fromScore (negate (ssScore s)) (ssNodes s) (ssDepth s)

-- | The leaf evaluation of a learned model on one position, from @me@'s
-- view, without search (@bot-tune score --static@, #231): the model's score
-- ('learnedEval'), nodes and depth 0. A position whose game is over is
-- forced.
staticScore :: Model -> Player -> B.Position -> SearchScore
staticScore m me p = fromScore (learnedEval m me p) 0 0

-- | The score of a child (the position after @me@'s complete move) from
-- @me@'s view: 'staticScore' for @Nothing@, else 'scorePosition' at the
-- node budget, turned to @me@'s side when the opponent is to move.
scoreChild :: Model -> Maybe Int -> Player -> B.Position -> SearchScore
scoreChild m budget me q = case (B.ending q, budget) of
  (Just e, _) -> SearchScore (if winner e == me then S.winScore else negate S.winScore) (if winner e == me then 1 else 0) True 0 0
  (Nothing, Nothing) -> staticScore m me q
  (Nothing, Just n) ->
    let s = scorePosition m n q
     in if B.toMove q == me then s else fromScore (negate (ssScore s)) (ssNodes s) (ssDepth s)

fromScore :: Int -> Int -> Int -> SearchScore
fromScore v nodes depth
  | v > S.winScore - 10000 = SearchScore v 1 True nodes depth
  | v < 10000 - S.winScore = SearchScore v 0 True nodes depth
  | otherwise = SearchScore v (1 / (1 + exp (negate (fromIntegral v / 1000)))) False nodes depth

-- | The CSV header of @bot-tune score@: the position (as in its positions
-- file), the side to move (1 first, 2 second) and the 'SearchScore'.
scoreHeader :: String
scoreHeader = "seed,k,group,side,score,p,forced,nodes,depth"

-- | The CSV header of @bot-tune score --arms N@ (#231): one row per child,
-- the arm after the position, the side the position's mover and every score
-- from that mover's view.
armScoreHeader :: String
armScoreHeader = "seed,k,group,arm,side,score,p,forced,nodes,depth"

-- | One row of @bot-tune score@: the position's label (the leading columns),
-- the side to move and its score. The probability has 6 decimals, exactly
-- @1@ or @0@ when forced.
renderScore :: String -> Player -> SearchScore -> String
renderScore label side s =
  intercalate
    ","
    [ label
    , if side == First then "1" else "2"
    , show (ssScore s)
    , if ssForced s then (if ssProb s == 1 then "1" else "0") else printf "%.6f" (ssProb s)
    , if ssForced s then "1" else "0"
    , show (ssNodes s)
    , show (ssDepth s)
    ]

-- Positions of other bots' games (#234) -------------------------------------------------

-- | A tournament game played again from its levels and seed
-- (@.ai/specs/research/2026-12-13-a-more/@, E44-S02).
data Replayed = Replayed
  { rpWinner :: !(Maybe Bool)
  -- ^ @Just True@ when the first level (column @a@) won, 'Nothing' when cut off
  , rpMoves :: !Int
  -- ^ complete moves after the opening, as the @moves@ column
  , rpPositions :: ![(Int, B.Position)]
  -- ^ every position where a bot made a complete move, with the move's
  -- number from 0, in order
  }

-- | The game of 'PaperSoccer.Tournament.playTimedR' with the same arguments,
-- without the clock: the same opening ('T.randomOpening'), seats, bot seeds
-- and cut-off, so the same winner and length (the bots play by their
-- counts). Pure.
replayTournament :: Int -> Level -> Level -> Size -> Int -> Replayed
replayTournament r a b s seed = go (T.randomOpening r s seed) 0 []
  where
    aSeat = if even seed then First else Second
    go p !n acc
      | isJust (B.ending p) || n > 300 = done p n acc
      | otherwise =
          let isA = (B.toMove p == First) == even seed
           in case chooseMove (if isA then a else b) (seed * 1000 + n) p of
                Nothing -> done p n acc
                Just m -> go (foldl (flip B.passUnchecked) p m) (n + 1) ((n, p) : acc)
    done p n acc = Replayed (fmap ((== aSeat) . winner) (B.ending p)) n (reverse acc)

-- | The stored row against its replay: the winner and the length must be the
-- same, else the reason (the run stops on it).
checkReplay :: T.Row -> Replayed -> Either String ()
checkReplay row g
  | won /= T.rowWinner row || rpMoves g /= T.rowMoves row =
      Left
        ( T.rowA row <> " vs " <> T.rowB row <> " seed " <> show (T.rowSeed row) <> ": stored "
            <> T.rowWinner row <> " in " <> show (T.rowMoves row) <> " moves, replayed "
            <> won <> " in " <> show (rpMoves g) <> " moves"
        )
  | otherwise = Right ()
  where
    won = maybe "none" (\aw -> if aw then T.rowA row else T.rowB row) (rpWinner g)

-- | The CSV header of @bot-tune botrows@: the game (@a@, @b@, @seed@ as in
-- its tournament file), the complete move's number, the side to move (1
-- first, 2 second), the level id that moves, the seal state and the 15
-- features as in 'csvHeader', then the label: the search score of
-- 'scorePosition' (@score@, @p@, @forced@), and the game's result for the
-- side to move, kept for reference only (never a label between bots of
-- unequal strength).
botRowsHeader :: String
botRowsHeader = intercalate "," (["a", "b", "seed", "ply", "side", "mover", "seal"] <> featureNames <> ["score", "p", "forced", "result"])

-- | The rows of one replayed tournament game, each position labelled by the
-- search of model @m@ at @nodes@ ('scorePosition'). A game decided in its
-- first move (a degenerate opening) gives no rows, as in self-play (S1).
botRows :: Model -> Int -> T.Row -> Replayed -> [String]
botRows m nodes row g
  | rpMoves g <= 1 && isJust (rpWinner g) = []
  | otherwise = map line (rpPositions g)
  where
    aSeat = if even (T.rowSeed row) then First else Second
    line (n, p) =
      let me = B.toMove p
          (st, xs) = featureVector p
          s = scorePosition m nodes p
          res = case rpWinner g of
            Nothing -> "0.5"
            Just aw -> if aw == (me == aSeat) then "1" else "0"
       in intercalate
            ","
            ( [T.rowA row, T.rowB row, show (T.rowSeed row), show n, if me == First then "1" else "2", if me == aSeat then T.rowA row else T.rowB row, show (sealIndex st)]
                <> map show xs
                <> [show (ssScore s), if ssForced s then (if ssProb s == 1 then "1" else "0") else printf "%.6f" (ssProb s), if ssForced s then "1" else "0", res]
            )
