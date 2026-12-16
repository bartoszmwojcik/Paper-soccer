{-# LANGUAGE PackageImports #-}

-- | @l5match@: the timed match of E48-S08 (#260), the new level 5 against
-- today's, two builds of the engine in one process.
--
-- @bot-tune tournament --timed@ plays levels of one build. Here the two sides
-- are two builds: @paper-soccer@ (main, the class-1 speedups) and
-- @paper-soccer-old@ (commit 9ecd7cc, the server's build, its library only,
-- the package renamed). Each side is level 5 of its own build,
-- @search-learned-mlp@ (its 'SearchConfig': 1 s, no solver, the release MLP),
-- searched by its own 'S.iterations' on its own position, on the clock of
-- 'chooseMoveTimedWith' (Bot.hs, the same in both builds): the first
-- iteration within half of the 10 s cap, then deeper iterations until 1 s
-- from the request, the move of the last one finished; the two fallbacks
-- (the first iteration without the threat check by 90% of the cap, then
-- 'S.quickMove') as there. That loop is copied here, as in
-- @.ai/specs/research/2026-12-14-where-it08-loses/probe/ClockNodes.hs@, so
-- the depth and the nodes of every move can be logged.
--
-- The games are those of @bot-tune tournament --timed@: the four seeded
-- opening passes, the seats by the seed's parity, the 300-move cut-off, both
-- argument orders per seed, every capability running one game
-- ('runTournament', 'parForIO'), one row per game appended to an ordinary
-- tournament file for @bot-tune elo@. Both builds' positions are advanced by
-- the same passes and checked equal (hash, side to move, ending) after every
-- move.
--
-- Usage: @l5match OUT.csv NODES.csv FIRST SEEDS +RTS -N -A64m -RTS@
module Main (main) where

import Control.Concurrent.MVar (newMVar, withMVar)
import Control.Exception qualified as X
import Control.Monad (unless, when)
import Data.IORef
import Data.List (intercalate)
import Data.Maybe (isJust)
import GHC.Clock (getMonotonicTime)
import "paper-soccer" PaperSoccer.Bitboard qualified as NB
import "paper-soccer" PaperSoccer.Board (Player (..), Size (..), winner)
import "paper-soccer" PaperSoccer.Bot qualified as NBot
import "paper-soccer" PaperSoccer.Search qualified as NS
import "paper-soccer" PaperSoccer.Tournament (TimedGame (..), randomOpening, runTournament, tournamentPlan)
import "paper-soccer-old" PaperSoccer.Bitboard qualified as OB
import "paper-soccer-old" PaperSoccer.Board qualified as OBd
import "paper-soccer-old" PaperSoccer.Bot qualified as OBot
import "paper-soccer-old" PaperSoccer.Search qualified as OS
import System.Directory (doesFileExist)
import System.Environment (getArgs)
import System.Exit (die)
import System.IO
import System.Timeout (timeout)

newId, oldId :: String
newId = "l5-new"
oldId = "l5-old"

-- | 'Bot.timedNodeCeiling' (not exported; 2 000 000 000 in both builds).
nodeCeiling :: Int
nodeCeiling = 2000000000

-- | One side: its search on the shared position, given as the passes so far
-- in the side's own build. The result: the move as direction indices, the
-- played iteration's depth and cumulative nodes, and which path chose it.
data Side = Side
  { sdMove :: Int -> IO (Maybe ([Int], Int, Int, String))
  -- ^ the cap in ms; reads the side's current position
  , sdPlay :: [Int] -> IO ()
  }

-- | The timed loop of 'chooseMoveTimedWith' for a 'Search' level with no
-- solver, over one build's iteration list.
timedLoop ::
  Int -> -- limit ms (the level's scTimeMs)
  Int -> -- cap ms
  [it] -> -- iterations
  [it] -> -- iterations without the threat check
  Maybe [Int] -> -- the quick move
  (it -> ([Int], Int, Int)) -> -- move, depth, nodes
  IO (Maybe ([Int], Int, Int, String))
timedLoop limitMs capMs its itsNoThreat quick view = do
  t0 <- getMonotonicTime
  let within share act = do
        now <- getMonotonicTime
        let us = floor ((t0 + fromIntegral capMs * share / 1000 - now) * 1000000) :: Int
        if us > 0 then timeout us act else pure Nothing
      firstOf xs = X.evaluate $ case xs of
        [] -> Nothing
        it : rest -> it `seq` Just (it, rest)
  r <- within (0.5 :: Double) (firstOf its)
  case r of
    Just Nothing -> pure Nothing
    Just (Just (first, rest)) -> do
      ref <- newIORef first
      tFirst <- getMonotonicTime
      let leftUs = limitMs * 1000 - round ((tFirst - t0) * 1000000)
      when (leftUs > 0) $ () <$ timeout leftUs (mapM_ (\it -> X.evaluate it >>= writeIORef ref) rest)
      it <- readIORef ref
      let (m, d, n) = view it
      pure (Just (m, d, n, "searched"))
    Nothing -> do
      r2 <- within 0.9 (firstOf itsNoThreat)
      case r2 of
        Just (Just (it, _)) -> let (m, d, n) = view it in pure (Just (m, d, n, "nothreat"))
        _ -> do
          q <- X.evaluate (fmap (\m -> length m `seq` m) quick)
          pure (fmap (\m -> (m, 0, 0, "quick")) q)

newSide :: IO (IORef NB.Position, Side)
newSide = do
  ref <- newIORef (NB.newGame Size10x8)
  let Just lvl = NBot.levelById "search-learned-mlp"
  c <- case NBot.levelAlgorithm lvl of
    NBot.Search c | not (NBot.scSolver c) -> pure c
    _ -> die "new: level 5 is not a search without the solver"
  let o = NBot.searchOptions c nodeCeiling
      view it = (map fromEnum (NS.itMove it), NS.itDepth it, NS.itNodes it)
      move capMs = do
        p <- readIORef ref
        timedLoop (min (NBot.scTimeMs c) capMs) capMs (NS.iterations o p) (NS.iterations o {NS.soFirst = 0} p) (map fromEnum <$> NS.quickMove o p) view
      play ds = modifyIORef' ref (\p -> foldl (flip NB.passUnchecked) p (map toEnum ds))
  pure (ref, Side move play)

oldSide :: IO (IORef OB.Position, Side)
oldSide = do
  ref <- newIORef (OB.newGame OBd.Size10x8)
  let Just lvl = OBot.levelById "search-learned-mlp"
  c <- case OBot.levelAlgorithm lvl of
    OBot.Search c | not (OBot.scSolver c) -> pure c
    _ -> die "old: level 5 is not a search without the solver"
  let o = OBot.searchOptions c nodeCeiling
      view it = (map fromEnum (OS.itMove it), OS.itDepth it, OS.itNodes it)
      move capMs = do
        p <- readIORef ref
        timedLoop (min (OBot.scTimeMs c) capMs) capMs (OS.iterations o p) (OS.iterations o {OS.soFirst = 0} p) (map fromEnum <$> OS.quickMove o p) view
      play ds = modifyIORef' ref (\p -> foldl (flip OB.passUnchecked) p (map toEnum ds))
  pure (ref, Side move play)

-- | One game of the key (a, b, seed), as 'PaperSoccer.Tournament.playWithFinal'
-- plays it, and its per-move log lines.
game :: (String, String, Int) -> IO (TimedGame, [String])
game (a, b, seed) = do
  (nref, nside) <- newSide
  (oref, oside) <- oldSide
  let sideOf i = if i == newId then nside else oside
      -- the opening of 'randomOpening' 0, by the new build's legal passes
      opening _ 0 acc = pure (reverse acc)
      opening sd k acc = do
        p <- readIORef nref
        case NB.legalPasses p of
          [] -> pure (reverse acc)
          ds -> do
            let d = fromEnum (ds !! (sd `mod` length ds))
            sdPlay nside [d] >> sdPlay oside [d]
            opening (sd * 31 + 7) (k - 1 :: Int) (d : acc)
      check n = do
        np <- readIORef nref
        op <- readIORef oref
        let same =
              toInteger (NB.hash np) == toInteger (OB.hash op)
                && show (NB.toMove np) == show (OB.toMove op)
                && show (NB.ending np) == show (OB.ending op)
        unless same $ die ("seed " <> show seed <> " move " <> show n <> ": the two builds' positions differ")
  _ <- opening seed (4 :: Int) []
  start <- readIORef nref
  when (NB.hash start /= NB.hash (randomOpening 0 Size10x8 seed)) $ die "the opening differs from randomOpening 0"
  check (-1 :: Int)
  let aSeat = if even seed then First else Second
      loop n ta tb logs = do
        p <- readIORef nref
        if isJust (NB.ending p) || n > 300
          then pure (p, n, ta, tb, logs)
          else do
            let isA = (NB.toMove p == First) == even seed
                who = if isA then a else b
            t0 <- getMonotonicTime
            mm <- sdMove (sideOf who) NBot.moveCapMs
            t1 <- getMonotonicTime
            let dt = t1 - t0
                (ta', tb') = if isA then (dt : ta, tb) else (ta, dt : tb)
            case mm of
              Nothing -> pure (p, n, ta', tb', logs)
              Just (ds, d, nodes, tag) -> do
                sdPlay nside ds >> sdPlay oside ds
                check n
                let line = intercalate "," [a, b, show seed, show n, who, show d, show nodes, show (round (dt * 1000) :: Int), tag]
                loop (n + 1) ta' tb' (line : logs)
  (final, n, ta, tb, logs) <- loop (0 :: Int) [] [] []
  pure (TimedGame (fmap ((== aSeat) . winner) (NB.ending final)) n (reverse ta) (reverse tb), reverse logs)

main :: IO ()
main = do
  args <- getArgs
  (out, nodesOut, first, seeds) <- case args of
    [o, nd, f, s] -> pure (o, nd, read f, read s)
    _ -> die "usage: l5match OUT.csv NODES.csv FIRST SEEDS +RTS -N -A64m -RTS"
  hSetBuffering stdout LineBuffering
  haveNodes <- doesFileExist nodesOut
  unless haveNodes $ writeFile nodesOut "a,b,seed,move,side,depth,nodes,ms,path\n"
  lock <- newMVar ()
  let plan = tournamentPlan Nothing [newId, oldId] [first .. first + seeds - 1]
      player k = do
        (g, logs) <- game k
        withMVar lock $ \_ -> appendFile nodesOut (concatMap (<> "\n") logs)
        pure g
  _ <- runTournament player out plan putStrLn
  pure ()
