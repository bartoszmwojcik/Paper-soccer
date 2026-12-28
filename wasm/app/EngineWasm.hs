-- | @engine-wasm@: the browser engine of the training mode (spec
-- @.ai/specs/2026-12-26-training-mode.md@, ADR 0002), a wasm reactor. Its
-- JS-facing contract is @docs/engine-protocol.md@; the page's Web Worker
-- (@web/engine/worker.mjs@) loads it.
--
-- Two synchronous JS exports, each calling its callback once with a JSON
-- string:
--
-- * @evaluate(size, passes, budget, callback)@: the Eval of the position
--   after the passes, 'G.evalAt' with the compiled-in release model
--   ('PaperSoccer.Learned.Mlp.releaseModel', it08) at @budget@ nodes;
-- * @verdict(size, passesBefore, move, before, after, best, budget, callback)@:
--   the Verdict of one complete move, 'G.verdictWith' under scheme 2 (#400)
--   with the default thresholds and no ladder, from the Evals the page
--   already has: before and after the move, and after the engine's move
--   (@best@, @null@ for the engine's own move).
--
-- Positions travel as the board size and the Game's passes (points, as on
-- the wire); the reactor replays them, so the browser holds no rules or
-- geometry. Anything that does not replay, parse or fit gives
-- @{"ok":false,"error":...}@, never a grade. Every call is independent and
-- deterministic (each search starts from an empty table), so its answer
-- equals native @bot-tune grade --scheme 2 --no-ladder@'s.
module Main (main) where

import Control.Exception qualified as X
import Data.ByteString.Char8 qualified as BC
import Data.ByteString.Lazy qualified as BL
import Data.Text.Lazy qualified as TL
import Data.Text.Lazy.Encoding qualified as TLE
import GHC.Wasm.Prim (JSString (..), JSVal, fromJSString, toJSString)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board (parseSize)
import PaperSoccer.Grading qualified as G
import PaperSoccer.Learned.Mlp (releaseModel)

foreign import javascript unsafe "$1($2)"
  js_callback :: JSVal -> JSString -> IO ()

-- | A JSON argument: a string as it is, any other value through
-- @JSON.stringify@ (so the Worker may pass arrays and objects as they are).
foreign import javascript unsafe "(typeof $1 === 'string' ? $1 : (JSON.stringify($1) ?? 'null'))"
  js_json :: JSVal -> IO JSString

foreign export javascript "evaluate sync"
  evaluate :: JSString -> JSVal -> Int -> JSVal -> IO ()

foreign export javascript "verdict sync"
  verdict :: JSString -> JSVal -> JSVal -> JSVal -> JSVal -> JSVal -> Int -> JSVal -> IO ()

main :: IO ()
main = pure ()

-- | The largest node budget a call takes (the ladder's top rung is 1 000 000).
maxBudget :: Int
maxBudget = 10000000

-- | Sends the answer, fully computed; an exception becomes an Error.
answer :: JSVal -> Either String String -> IO ()
answer cb r = do
  out <- X.try (X.evaluate (force (either G.renderError id r)))
  js_callback cb (toJSString (either (\e -> G.renderError (show (e :: X.SomeException))) id out))
  where
    force s = length s `seq` s

json :: JSVal -> IO BL.ByteString
json v = TLE.encodeUtf8 . TL.pack . fromJSString <$> js_json v

checkBudget :: Int -> Either String ()
checkBudget n
  | n >= 1 && n <= maxBudget = Right ()
  | otherwise = Left ("the budget must be 1 to " <> show maxBudget <> " nodes, got " <> show n)

evaluate :: JSString -> JSVal -> Int -> JSVal -> IO ()
evaluate jsize jpasses budget cb = do
  raw <- json jpasses
  answer cb $ do
    checkBudget budget
    s <- maybe (Left ("unknown size " <> show (fromJSString jsize))) Right (parseSize (fromJSString jsize))
    pts <- either (Left . ("passes: " <>)) Right (G.parsePasses raw)
    (p, _, _) <- either (Left . ("passes: " <>)) Right (G.replayPasses s pts)
    pure (G.renderEval p (if B.ending p == Nothing then Just (G.evalAt releaseModel budget p) else Nothing))

verdict :: JSString -> JSVal -> JSVal -> JSVal -> JSVal -> JSVal -> Int -> JSVal -> IO ()
verdict jsize jbefore jmove jevBefore jevAfter jbest budget cb = do
  rawBefore <- json jbefore
  rawMove <- json jmove
  rawEvBefore <- json jevBefore
  rawEvAfter <- json jevAfter
  rawBest <- json jbest
  answer cb $ do
    checkBudget budget
    s <- maybe (Left ("unknown size " <> show (fromJSString jsize))) Right (parseSize (fromJSString jsize))
    ptsBefore <- either (Left . ("passesBefore: " <>)) Right (G.parsePasses rawBefore)
    (p, k, atStart) <- either (Left . ("passesBefore: " <>)) Right (G.replayPasses s ptsBefore)
    if B.ending p /= Nothing then Left "passesBefore: the game is over" else Right ()
    if atStart then Right () else Left "passesBefore: ends in the middle of a move"
    ptsMove <- either (Left . ("move: " <>)) Right (G.parsePasses rawMove)
    q <- either (Left . ("move: " <>)) Right (G.playMove p ptsMove)
    eb <- either (Left . ("before: " <>)) Right (G.parseEval rawEvBefore)
    e <- maybe (Left "before: the evaluation is of a game that is over") Right eb
    ea <- either (Left . ("after: " <>)) Right (G.parseEval rawEvAfter)
    case (B.ending q, ea) of
      (Nothing, Nothing) -> Left "after: the evaluation is of a game that is over, the move does not end it"
      (Just _, Just _) -> Left "after: the move ends the game, the evaluation is of a game that is on"
      _ -> Right ()
    -- the position after the engine's move, found by the hash 'G.peTop'
    -- among the complete moves (the parsed Eval has no line)
    sugg <-
      if G.peTop e == B.hash q
        then Right Nothing
        else do
          s' <- maybe (Left "best: the engine's move is not a move of the position before") Right (G.suggestedAfter p e)
          if rawBest == BL.fromStrict (BC.pack "null")
            then Left "best: missing, the move is not the engine's"
            else Right ()
          eb' <- either (Left . ("best: " <>)) Right (G.parseEval rawBest)
          case (B.ending s', eb') of
            (Nothing, Nothing) -> Left "best: the evaluation is of a game that is over, the engine's move does not end it"
            (Just _, Just _) -> Left "best: the engine's move ends the game, the evaluation is of a game that is on"
            _ -> Right (Just (s', eb'))
    pure (G.renderVerdict k (G.verdictWith G.Scheme2 G.defaultThresholds releaseModel budget (p, e) (q, ea) sugg))
