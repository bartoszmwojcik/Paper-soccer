-- | @grade-wasm@: the WASI command of the wasm feasibility test (training
-- mode, step 2, @.ai/specs/research/2026-12-26-wasm-feasibility/@). It runs
-- the work of two native @bot-tune@ commands on one thread, so their outputs
-- can be compared byte for byte:
--
-- > grade-wasm bench CORPUS LEVEL     (bot-tune bench CORPUS --with LEVEL --jobs 1)
-- > grade-wasm grade GAMES NODES [MODEL]   (bot-tune grade OUT GAMES --model MODEL --nodes N --scheme 1b)
--
-- @bench@ prints the result file of @bot-tune bench --out@ to stdout and
-- the node rate to stderr; @grade@ prints the grade CSV to stdout and its
-- sha256, and the seconds per game, to stderr. Without MODEL, @grade@ uses
-- the compiled-in release model ('PaperSoccer.Learned.Mlp.releaseModel'), as
-- a browser would; with it, the model file, as @bot-tune@ does.
module Main (main) where

import Control.Exception qualified as X
import Data.ByteString.Char8 qualified as BC
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bench (CorpusEntry (..), benchSearch, parseCorpus, renderResults, resultOf, checksum, spentNodes)
import PaperSoccer.Grading qualified as G
import PaperSoccer.Learned (Model, readModel)
import PaperSoccer.Learned.Mlp (releaseModel)
import PaperSoccer.SelfPlay (learnedLevel, resolveLevel)
import PaperSoccer.Sha256 (sha256Hex)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO (hFlush, hPutStrLn, stderr, stdout)
import Text.Printf (hPrintf)
import Text.Read (readMaybe)

die' :: String -> IO a
die' m = hPutStrLn stderr m >> exitFailure

main :: IO ()
main = do
  args <- getArgs
  case args of
    ["bench", corpus, lvl] -> bench corpus lvl
    ["grade", games, n] | Just nodes <- readMaybe n -> grade games nodes releaseModel
    ["grade", games, n, mf] | Just nodes <- readMaybe n -> readModel mf >>= either (\e -> die' (mf <> ": " <> e)) (grade games nodes)
    _ -> die' "usage: grade-wasm bench CORPUS LEVEL | grade-wasm grade GAMES NODES [MODEL]"

bench :: FilePath -> String -> IO ()
bench file i = do
  l <- resolveLevel i >>= either die' pure
  entries <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseCorpus
  t0 <- getMonotonicTime
  rs <- mapM (one l) entries
  t1 <- getMonotonicTime
  let results = [r | (r, _, _) <- rs]
      nodes = sum [n | (_, n, _) <- rs]
      secs = sum [s | (_, _, s) <- rs]
  putStr (renderResults ["grade-wasm bench " <> file <> " " <> i] results)
  hPrintf stderr "%d positions in %.1f s (searching %.1f s): %d nodes, %.0f nodes/s; checksum %s\n" (length results) (t1 - t0) secs nodes (fromIntegral nodes / secs :: Double) (checksum results)
  where
    one l (e, p) = case benchSearch l p of
      Left err -> die' err
      Right it -> do
        s0 <- getMonotonicTime
        r <- X.evaluate (case it of Nothing -> Nothing; Just x -> x `seq` Just x)
        s1 <- getMonotonicTime
        case r of
          Nothing -> die' (ceId e <> ": no move")
          Just x -> pure (resultOf (ceId e) x, spentNodes l p x, s1 - s0)

grade :: FilePath -> Int -> Model -> IO ()
grade file nodes m = do
  txt <- readFile file
  games <- mapM (either die' pure . G.parseGameLine) (filter (not . null) (lines txt))
  weak <- mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ["ab2", "ab4", "ab-retreat4", "search-access:200000"]
  let ladderNodes = 20000 :: Int
      -- the label is bot-tune's, with the model file it reads there
      rungs = [G.Rung i l (i == "search-access:200000") | (i, l) <- weak] <> [G.Rung ("search-learned:" <> show ladderNodes) (learnedLevel ("search-learned:" <> show ladderNodes <> "@it08.json") ladderNodes m) True]
  t0 <- getMonotonicTime
  rows <- mapM (gameRows m rungs) games
  t1 <- getMonotonicTime
  let body = unlines (G.gradeHeader : concat rows)
  putStr body
  hFlush stdout
  hPrintf stderr "%d games, %d rows in %.1f s; sha256 %s\n" (length games) (length (concat rows)) (t1 - t0) (sha256Hex (BC.pack body))
  where
    gameRows md rungs g = do
      s0 <- getMonotonicTime
      rs <- either (\e -> die' (G.gameId g <> ": " <> e)) pure (G.gradeGame G.Scheme1b G.defaultThresholds md nodes rungs g)
      let rendered = map G.renderGrade rs
      _ <- X.evaluate (sum (map length rendered))
      s1 <- getMonotonicTime
      hPrintf stderr "  %s: %d rows, %d nodes, %.1f s\n" (G.gameId g) (length rs) (sum (map G.mgNodes rs)) (s1 - s0)
      pure rendered
