-- | How many nodes level 5 searches on its 1 s clock. Plays level 5
-- (search-learned-mlp, timed) against itself from bot-tune's 4 seeded opening
-- passes, one game at a time, and for every move logs each completed
-- iteration of the iterative deepening: depth, cumulative nodes, ms since the
-- move started. Iterations keep running past the limit up to --extra ms (to
-- see the next depth's cost); the move played is that of the last iteration
-- completed within the limit, as the server does ('chooseMoveTimedWith'; the
-- first iteration always completes). Build: cabal exec -- ghc -O2 -threaded.
-- Usage: clock-nodes FIRST_SEED SEEDS LIMIT_MS EXTRA_MS > out.csv
module Main (main) where

import Control.Exception qualified as X
import Data.IORef
import Data.List (intercalate)
import Data.Maybe (isJust)
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board (Size (..))
import PaperSoccer.Bot (Algorithm (..), Level (..), levelById, searchOptions)
import PaperSoccer.Search qualified as S
import System.Environment (getArgs)
import System.IO
import System.Timeout (timeout)

main :: IO ()
main = do
  [a, b, l, e] <- map read <$> getArgs
  hSetBuffering stdout LineBuffering
  let Just lvl = levelById "search-learned-mlp"
      Search c = levelAlgorithm lvl
      o = searchOptions c 2000000000
  putStrLn "seed,move,played_depth,played_nodes,played_ms,iterations"
  mapM_ (game o l e) [a .. a + b - 1]

game :: S.SearchOptions -> Int -> Int -> Int -> IO ()
game o limitMs extraMs seed = play start 0
  where
    start = opening seed (4 :: Int) (B.newGame Size10x8)
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)
    play p n
      | isJust (B.ending p) || n > 300 = pure ()
      | otherwise = do
          t0 <- getMonotonicTime
          ref <- newIORef []
          let stamp it = do
                _ <- X.evaluate it
                t <- getMonotonicTime
                modifyIORef' ref ((it, round ((t - t0) * 1000) :: Int) :)
          -- the server's fallbacks: the first iteration gets half the 10 s
          -- cap; out of time, a fresh first iteration without the threat
          -- check gets until 9 s
          r <- timeout 5000000 (X.evaluate (firstOf o p))
          r2 <- case r of
            Just x -> pure (fmap (\y -> (y, "")) x)
            Nothing -> do
              t <- getMonotonicTime
              let us = 9000000 - round ((t - t0) * 1000000)
              x <- timeout us (X.evaluate (firstOf o {S.soFirst = 0} p))
              pure (fmap (\y -> (y, "nothreat ")) (maybe Nothing id x))
          case r2 of
            Nothing -> hPutStrLn stderr ("seed " <> show seed <> " move " <> show n <> ": no iteration in time, stopping") >> pure ()
            Just ((first, rest), tag) -> do
              stamp first
              _ <- timeout ((limitMs + extraMs) * 1000) (mapM_ stamp rest)
              its <- reverse <$> readIORef ref
              let inTime = [x | x@(_, ms) <- its, ms <= limitMs]
                  (pit, pms) = last (if null inTime then take 1 its else inTime)
                  fmt (it, ms) = show (S.itDepth it) <> ":" <> show (S.itNodes it) <> ":" <> show ms
              putStrLn (intercalate "," [show seed, show n, show (S.itDepth pit), show (S.itNodes pit), show pms, tag <> unwords (map fmt its)])
              play (foldl (flip B.passUnchecked) p (S.itMove pit)) (n + 1)
    firstOf opts q = case S.iterations opts q of
      [] -> Nothing
      it : rest -> it `seq` Just (it, rest)
