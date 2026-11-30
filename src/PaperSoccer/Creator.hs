-- | Creator mode (spec @.ai/specs/2026-11-29-creator-mode-bot-catalogue.md@,
-- E15): how the server lets a catalogue bot think (S4).
--
-- A catalogue id that is a public level keeps its own bound
-- ('chooseMoveTimed': @strong@ 1 s, @master@ 5 s, @ab-retreat4@ 2 s with the
-- depth-2 fallback). Every other id plays by its counts, as in @bot-tune@
-- ('chooseMove'), under a hard wall of 'creatorWallMs' per move. Past the
-- wall the server plays a shallower move ('fallbackLevel') and logs it.
module PaperSoccer.Creator
  ( creatorWallMs
  , creatorThink
  , isPublicLevel
  , fallbackMove
  , fallbackLevel
  , mctsFallbackIterations
  ) where

import Control.Exception qualified as X
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Bot
  ( Algorithm (..)
  , Level (..)
  , Move
  , SearchConfig (..)
  , chooseMove
  , chooseMoveTimed
  , levelById
  , searchOptions
  )
import PaperSoccer.Search qualified as S
import System.IO (hPutStrLn, stderr)
import System.Timeout (timeout)

-- | The hard wall per move for a catalogue bot that is not a public level
-- (S4): 60 s.
creatorWallMs :: Int
creatorWallMs = 60000

-- | Is this exactly one of the public levels ('PaperSoccer.Bot.levels')?
isPublicLevel :: Level -> Bool
isPublicLevel l = levelById (levelId l) == Just l

-- | How many MCTS iterations the fallback grows. "PaperSoccer.Bot" does not
-- expose the tree of an interrupted search, so the fallback grows a small
-- new one instead (S4 asks for the current tree).
mctsFallbackIterations :: Int
mctsFallbackIterations = 500

-- | The shallower level played past the wall: depth 2 for the alpha-beta
-- bots (same evaluation and guard), 'mctsFallbackIterations' for MCTS, and
-- plain alpha-beta at depth 2 for an algorithm this module does not know
-- yet. A search level ('Search') falls back to its first iteration, see
-- 'fallbackMove'.
fallbackLevel :: Level -> Level
fallbackLevel l = l {levelAlgorithm = shallower (levelAlgorithm l)}
  where
    shallower a = case a of
      AlphaBeta d -> AlphaBeta (min 2 d)
      AlphaBetaRetreat d -> AlphaBetaRetreat (min 2 d)
      AlphaBetaTrap d -> AlphaBetaTrap (min 2 d)
      AlphaBetaGuard d -> AlphaBetaGuard (min 2 d)
      AlphaBetaAccess c d -> AlphaBetaAccess c (min 2 d)
      Mcts n -> Mcts (min mctsFallbackIterations n)
      MctsRetreat n -> MctsRetreat (min mctsFallbackIterations n)
      Search c -> Search c
      -- a constructor added later (a new candidate bot): the plain depth 2
      _ -> AlphaBeta 2

-- | The move played past the wall: the first iteration for a search level,
-- otherwise the move of 'fallbackLevel'. Pure.
fallbackMove :: Level -> Int -> B.Position -> Maybe Move
fallbackMove l seed p = case levelAlgorithm l of
  Search c -> case S.iterations (searchOptions c (max 1 (scNodes c))) p of
    it : _ -> Just (S.itMove it)
    [] -> Nothing
  _ -> chooseMove (fallbackLevel l) seed p

-- | The creator-mode thinker with a wall in milliseconds ('creatorWallMs'
-- on the server; the tests use a tiny one). Same shape as
-- 'PaperSoccer.Api.Thinker'.
creatorThink :: Int -> Level -> Int -> B.Position -> IO (Maybe Move)
creatorThink wallMs l seed p
  | isPublicLevel l = chooseMoveTimed l seed p
  | B.ending p /= Nothing = pure Nothing
  | otherwise = do
      t0 <- getMonotonicTime
      full <- timeout (max 1 wallMs * 1000) (X.evaluate (forceMove (chooseMove l seed p)))
      case full of
        Just m -> pure m
        Nothing -> do
          m <- X.evaluate (forceMove (fallbackMove l seed p))
          t1 <- getMonotonicTime
          hPutStrLn stderr (levelId l <> ": over the " <> show wallMs <> " ms wall, played the shallower move after " <> show (round ((t1 - t0) * 1000) :: Int) <> " ms")
          pure m
  where
    forceMove mm = case mm of
      Just m -> foldr seq () m `seq` Just m
      Nothing -> Nothing
