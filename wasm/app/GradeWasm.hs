-- | @grade-wasm@: the WASI command of the wasm feasibility test (training
-- mode, step 2, @.ai/specs/research/2026-12-26-wasm-feasibility/@). It runs
-- the work of two native @bot-tune@ commands on one thread, so their results
-- can be compared with native:
--
-- > grade-wasm bench CORPUS LEVEL     (bot-tune bench CORPUS --with LEVEL --jobs 1)
-- > grade-wasm grade GAMES NODES [MODEL]   (bot-tune grade OUT GAMES --model MODEL --nodes N --scheme 1b)
-- > grade-wasm choose CORPUS LEVEL    (any level's 'chooseMove' at the ladder's seed)
-- > grade-wasm profile GAMES NODES    (the time of each piece of the browser's grading, E59-S04)
--
-- @profile@ times, for every position of the games at NODES with the
-- compiled-in model, the pieces of 'G.evalAt' (the search with the line,
-- the same search without it, the solver at N/5, and 'G.evalAt' whole) and,
-- for every move, 'G.verdictOf'' whole and its alternatives search: one line
-- @op,game,k,ms@ per measure on stdout, the totals on stderr. Built natively
-- and for wasm, it gives the ratio per piece.
--
-- @bench@ prints the result rows and checksum of @bot-tune bench --out@ (its
-- comment lines differ) to stdout and the node rate to stderr; @grade@ prints
-- the grade CSV, byte for byte @bot-tune grade@'s, to stdout and its sha256,
-- and the seconds per game, to stderr. Without MODEL, @grade@ uses the
-- compiled-in release model ('PaperSoccer.Learned.Mlp.releaseModel'), as a
-- browser would; with it, the model file, as @bot-tune@ does. @choose@ has no
-- native twin in @bot-tune@: it covers the levels the bench refuses (@ab2@,
-- @ab4@, @ab-retreat4@, whose ties are broken at random), and is compared by
-- building this same program natively (@cabal run grade-wasm@ in @wasm/@ with
-- the native GHC).
module Main (main) where

import Control.Exception qualified as X
import Data.ByteString.Char8 qualified as BC
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bench (CorpusEntry (..), benchSearch, parseCorpus, renderResults, resultOf, checksum, spentNodes)
import PaperSoccer.Bot (chooseMove)
import PaperSoccer.Board (Direction)
import PaperSoccer.Grading qualified as G
import PaperSoccer.Learned (Model, readModel)
import PaperSoccer.Learned.Mlp (releaseModel)
import PaperSoccer.SelfPlay (learnedLevel, resolveLevel)
import PaperSoccer.Sha256 (sha256Hex)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Bot (SearchConfig (..), SearchEval (..), searchOptions)
import PaperSoccer.Search qualified as S
import Control.Monad (forM, forM_)
import Data.IORef (modifyIORef', newIORef, readIORef)
import Data.Map.Strict qualified as M
import Data.Maybe (isNothing)
import Text.Printf (printf)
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
    ["choose", corpus, lvl] -> choose corpus lvl
    ["profile", games, n] | Just nodes <- readMaybe n -> profile games nodes
    ["grade", games, n] | Just nodes <- readMaybe n -> grade games nodes releaseModel
    ["grade", games, n, mf] | Just nodes <- readMaybe n -> readModel mf >>= either (\e -> die' (mf <> ": " <> e)) (grade games nodes)
    _ -> die' "usage: grade-wasm bench CORPUS LEVEL | grade-wasm grade GAMES NODES [MODEL] | grade-wasm choose CORPUS LEVEL | grade-wasm profile GAMES NODES"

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

-- | Each corpus position's move by the level at 'G.ladderSeed', as the
-- grader's ladder asks it: @id,passes@ per line, then the sha256 on stderr.
choose :: FilePath -> String -> IO ()
choose file i = do
  l <- resolveLevel i >>= either die' pure
  entries <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseCorpus
  t0 <- getMonotonicTime
  let row (e, p) = ceId e <> "," <> maybe "-" render (chooseMove l G.ladderSeed p)
      render :: [Direction] -> String
      render = unwords . map show
      body = unlines (map row entries)
  putStr body
  hFlush stdout
  t1 <- getMonotonicTime
  hPrintf stderr "%d positions in %.1f s; sha256 %s\n" (length entries) (t1 - t0) (sha256Hex (BC.pack body))

grade :: FilePath -> Int -> Model -> IO ()
grade file nodes m = do
  txt <- readFile file
  games <- mapM (either die' pure . G.parseGameLine) (filter (not . null) (lines txt))
  -- bot-tune grade's checks
  if null games then die' (file <> ": no games") else pure ()
  mapM_ (\g -> either (\e -> die' (file <> ": game " <> G.gameId g <> ": " <> e)) (const (pure ())) (G.gamePositions g)) games
  weak <- mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ["ab2", "ab4", "ab-retreat4", "search-access:200000"]
  let ladderNodes = 20000 :: Int
      -- the label is bot-tune's with step 1b's model file; it is not in the
      -- output (the rung's name is), so it names it08 even for the
      -- compiled-in model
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

-- | The time of an action's result, forced by the given function, in ms.
timed :: (a -> Int) -> IO a -> IO (a, Double)
timed f act = do
  t0 <- getMonotonicTime
  x <- act
  _ <- X.evaluate (f x)
  t1 <- getMonotonicTime
  pure (x, (t1 - t0) * 1000)

profile :: FilePath -> Int -> IO ()
profile file nodes = do
  txt <- readFile file
  games <- mapM (either die' pure . G.parseGameLine) (filter (not . null) (lines txt))
  totals <- newIORef (M.empty :: M.Map String (Double, Int))
  let m = releaseModel
      o = searchOptions (SearchConfig {scTimeMs = 1000, scNodes = nodes, scSolver = False, scEval = LearnedEval m, scReductions = True, scLeafOrder = False}) nodes
      note op gid k ms = do
        printf "%s,%s,%d,%.1f\n" op gid k ms
        modifyIORef' totals (M.insertWith (\(a, b) (c, d) -> (a + c, b + d)) op (ms, 1))
  putStrLn "op,game,k,ms"
  forM_ games $ \g -> do
    ps <- either die' pure (G.gamePositions g)
    let gid = G.gameId g
    evs <- forM (zip [0 :: Int ..] ps) $ \(k, p) ->
      if isNothing (B.ending p) && k >= G.grStart g
        then do
          let searched = length (S.genMoves (S.moves p)) > 1 && not (S.genWins (S.moves p))
          if searched
            then do
              (_, t1) <- timed (\its -> sum [S.itNodes it + length l | (it, l) <- its]) (pure (S.iterationsWithLine o p))
              note "search+line" gid k t1
              (_, t2) <- timed (sum . map S.itNodes) (pure (S.iterations o p))
              note "search" gid k t2
              (_, t3) <- timed S.solvedNodes (pure (S.solve (G.solverCap nodes) p))
              note "solver" gid k t3
            else pure ()
          (e, t4) <- timed (\e -> G.peNodes e + length (G.peLine e)) (pure (G.evalAt m nodes p))
          note "evaluate" gid k t4
          pure (Just e)
        else pure Nothing
    forM_ (drop (G.grStart g) (zip3 [0 :: Int ..] (zip ps (drop 1 ps)) (zip evs (drop 1 evs)))) $ \(k, (p, q), (eb, ea)) -> case eb of
      Just e -> do
        (v, t5) <- timed G.mvNodes (pure (G.verdictOf' G.Scheme1b G.defaultThresholds m nodes (p, e) (q, ea)))
        note "verdict" gid k t5
        if G.mvVerdict v == G.Best && isNothing (B.ending q) && G.peFact e /= G.FactLoss
          then do
            (_, t6) <- timed (maybe 0 snd) (pure (G.alternativeChance m nodes p (B.hash q)))
            note "alternatives" gid k t6
          else pure ()
      Nothing -> pure ()
  ts <- readIORef totals
  forM_ (M.toList ts) $ \(op, (ms, c)) -> hPrintf stderr "%-12s %4d calls %9.1f ms\n" op c ms
