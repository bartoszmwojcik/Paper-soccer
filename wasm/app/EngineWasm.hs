-- | @engine-wasm@: the browser reactor of the wasm feasibility test (training
-- mode, step 2, @.ai/specs/research/2026-12-26-wasm-feasibility/@).
--
-- One JS export, @analyse(position, nodes, ms, callback)@: level 5's
-- deepening ('S.iterations' with the options of @search-learned-mlp@ at
-- @nodes@, the compiled-in release model), one finished iteration at a
-- time. After each iteration it calls @callback@ with a JSON string: the
-- depth, the score and win chance for the side to move, the nodes so far,
-- the milliseconds since the call (the line included), the best move and the
-- line (the move and up to 4 replies, each the choice of a 5 000-node
-- search). It stops when the deepening ends (the budget is spent, a forced
-- result or the maximum depth: stop @"budget"@) or when @ms@ milliseconds
-- have passed, checked between iterations (stop @"time"@), and then calls
-- @callback@ once more with @"done":true@. No threads: each iteration is
-- bounded by the node budget, as in the pure 'chooseMove'.
--
-- @position@ is @SIZE:PASSES@, e.g. @10x8:NE NE SE E@: the passes from the
-- empty board by compass name, as in the bench corpus. Moves in the results
-- are lists of passes by compass name too.
module Main (main) where

import Control.Exception qualified as X
import Data.List (intercalate)
import GHC.Clock (getMonotonicTime)
import GHC.Wasm.Prim (JSString (..), JSVal, fromJSString, toJSString)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), levelById, searchOptions)
import PaperSoccer.Search qualified as S
import Text.Printf (printf)

foreign import javascript unsafe "$1($2)"
  js_callback :: JSVal -> JSString -> IO ()

foreign export javascript "analyse sync"
  analyse :: JSString -> Int -> Int -> JSVal -> IO ()

main :: IO ()
main = pure ()

-- | Level 5's search configuration at a node budget.
levelFive :: Int -> SearchConfig
levelFive n = case levelById "search-learned-mlp" of
  Just Level {levelAlgorithm = Search c} -> c {scNodes = n}
  _ -> error "engine-wasm: no level search-learned-mlp"

-- | The position of @SIZE:PASSES@.
parsePosition :: String -> Either String B.Position
parsePosition t = case break (== ':') t of
  (sz, ':' : ps)
    | Just s <- parseSize sz
    , Just ds <- traverse (\w -> lookup w [(show d, d) | d <- allDirections]) (words ps) ->
        either (\(i, e) -> Left ("pass " <> show i <> ": " <> show e)) Right (B.replay s ds)
  _ -> Left ("expected SIZE:PASSES, got " <> show t)

-- | A move as its passes by compass name.
renderMove :: [Direction] -> String
renderMove = unwords . map show

analyse :: JSString -> Int -> Int -> JSVal -> IO ()
analyse jpos nodes ms cb = do
  t0 <- getMonotonicTime
  let send s = js_callback cb (toJSString s)
      elapsed t = round ((t - t0) * 1000) :: Int
  case parsePosition (fromJSString jpos) of
    Left e -> send (object [("done", "true"), ("error", str e)])
    Right p
      | B.ending p /= Nothing -> send (object [("done", "true"), ("error", str "the game is over")])
      | otherwise -> do
          let c = levelFive nodes
              go [] n = finish n "budget"
              go (it : rest) _ = do
                _ <- X.evaluate it
                -- the line first, so the time below and the check include it
                line <- X.evaluate (force (lineOf p (S.itMove it)))
                t <- getMonotonicTime
                send
                  ( object
                      [ ("depth", show (S.itDepth it))
                      , ("score", show (S.itScore it))
                      , ("p", printf "%.6f" (chance (S.itScore it)))
                      , ("nodes", show (S.itNodes it))
                      , ("ms", show (elapsed t))
                      , ("move", str (renderMove (S.itMove it)))
                      , ("line", "[" <> intercalate "," (map (str . renderMove) line) <> "]")
                      ]
                  )
                if elapsed t >= ms then finish (S.itNodes it) "time" else go rest (S.itNodes it)
              finish n why = do
                t <- getMonotonicTime
                send (object [("done", "true"), ("stop", str why), ("nodes", show n), ("ms", show (elapsed t))])
          go (S.iterations (searchOptions c nodes) p) (0 :: Int)

-- | The win chance of a score: 1 or 0 for a mate score.
chance :: Int -> Double
chance v
  | v > S.winScore - 10000 = 1
  | v < 10000 - S.winScore = 0
  | otherwise = 1 / (1 + exp (negate (fromIntegral v / 1000)))

-- | Forces a line fully.
force :: [[Direction]] -> [[Direction]]
force l = sum (map length l) `seq` l

-- | The move and up to 4 replies, each the choice of a 5 000-node search.
lineOf :: B.Position -> [Direction] -> [[Direction]]
lineOf p0 mv0 = mv0 : go (4 :: Int) (play p0 mv0)
  where
    five = searchOptions (levelFive 5000) 5000
    play = foldl (flip B.passUnchecked)
    go 0 _ = []
    go k q
      | B.ending q /= Nothing = []
      | otherwise = case S.bestAtBudget five q of
          Just it -> S.itMove it : go (k - 1) (play q (S.itMove it))
          Nothing -> []

object :: [(String, String)] -> String
object kvs = "{" <> intercalate "," [str k <> ":" <> v | (k, v) <- kvs] <> "}"

str :: String -> String
str s = "\"" <> concatMap esc s <> "\""
  where
    esc '"' = "\\\""
    esc '\\' = "\\\\"
    esc ch
      | ch < ' ' = printf "\\u%04x" (fromEnum ch)
      | otherwise = [ch]
