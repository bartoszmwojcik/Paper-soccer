{-# LANGUAGE BangPatterns #-}

-- | The bot (E03, R11). It searches with the bitboard engine, which agrees
-- with the readable one (R10) and is faster.
--
-- A bot answer is always a /complete move/: the passes of one turn, ending
-- when the ball lands on a free point, in a goal, or with the bot stuck
-- (R03, R04, R07).
--
-- Search depth counts complete moves, not passes (Q03 is open; this is the
-- implementer's default, recorded in @docs/engine.md@). There is no time
-- limit yet (Q03); each level is bounded by fixed node and iteration counts,
-- so a level always gives the same answer for the same position and seed.
module PaperSoccer.Bot
  ( Move
  , Level (..)
  , Algorithm (..)
  , levels
  , levelById
  , deprecatedLevels
  , newGameLevel
  , defaultLevel
  , SearchConfig (..)
  , SearchEval (..)
  , completeMoves
  , chooseMove
  , chooseMoveTimed
  , chooseMoveTimedWith
  , TimedAnswer (..)
  , moveCapMs
  , searchOptions
  , nextInt64
  , modLen
  , evaluate
    -- * The retreat evaluation (E10, E11; @ab-retreat4@ public since #60)
  , retreat
  , concedes
  , guardCheck
  , guardCap
  , safeFilter
  , retreatLeaf
  , retreatTimeMs
  , retreatFallbackDepth
    -- * The trap-aware and guard-only alpha-beta (E13)
  , trapAware
  , guardOnly
    -- * The catalogue (E13, creator mode)
  , Group (..)
  , groupName
  , CatalogueEntry (..)
  , catalogue
  , mctsLevel
  , masterLevel
  , strongLevel
    -- * The phase-aware and safe-retreat candidates (E17, E18)
  , PhaseConfig (..)
  , defaultPhase
  , phaseBall
  , phaseAware
  , defaultSafeRows
  , trapRootCap
  , trapTreeCap
  , trapCheck
  , trapSafeFilter
    -- * The goal-access evaluation (E21, @ab-access:D@)
  , AccessConfig (..)
  , defaultAccess
  , accessEval
  , movesEval
  , accessMoves
    -- * The learned evaluation (E29, @search-learned:N@)
  , learnedEval
  ) where

import Control.Exception qualified as X
import Data.IORef (newIORef, readIORef, writeIORef)
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Eval qualified as E
import PaperSoccer.Learned qualified as L
import PaperSoccer.Learned.G3 qualified as G3
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.MoveFeatures qualified as MF
import PaperSoccer.Search qualified as S
import System.IO (hPutStrLn, stderr)
import System.Timeout (timeout)

import Data.List (sortOn)
import Data.Maybe (isNothing)
import Data.Map.Strict qualified as Map
import Data.Ord (Down (..))
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import Data.Int (Int64)
import System.Random.SplitMix (SMGen, mkSMGen, nextDouble, nextWord64)

-- | The passes of one turn, in order.
type Move = [Direction]

data Algorithm
  = -- | alpha-beta search to a depth counted in complete moves
    AlphaBeta Int
  | -- | Monte Carlo tree search with a fixed number of iterations
    Mcts Int
  | -- | the budget-bounded search of "PaperSoccer.Search" (E07)
    Search SearchConfig
  | -- | 'AlphaBeta' with the 'retreat' evaluation and the no-concede guard
    -- (E10); public as @ab-retreat4@ since issue #60
    AlphaBetaRetreat Int
  | -- | experimental, offline only (E11): 'Mcts' with the 'retreat'
    -- evaluation and the no-concede guard at expansions
    MctsRetreat Int
  | -- | 'AlphaBeta' with the trap-aware evaluation ('E.fittedWeights') and
    -- the no-concede guard (E13, @ab-trap:D@; @trap-g@ in the analysis)
    AlphaBetaTrap Int
  | -- | 'AlphaBeta' with the no-concede guard and no evaluation at all: every
    -- open position scores 0 (E13, @ab-guard:D@; @zero-g@ in the analysis)
    AlphaBetaGuard Int
  | -- | offline candidate A (E17, @ab-phase:D@): 'AlphaBeta' with the
    -- phase-aware evaluation ('phaseAware') and the no-concede guard
    AlphaBetaPhase PhaseConfig Int
  | -- | offline candidate B (E18, @ab-retreat-safe:D@): 'AlphaBetaRetreat'
    -- plus the stuck-trap filter; the first number is 'cTrap' (-1 the root
    -- only, r > 0 also within r rows of the mover's own goal), the second
    -- the depth
    AlphaBetaRetreatSafe Int Int
  | -- | alpha-beta with the goal-access evaluation ('accessEval') and the
    -- no-concede guard (E21, @ab-access:D@, offline)
    AlphaBetaAccess AccessConfig Int
  deriving (Eq, Show)

-- | How long the search may think. The server applies 'scTimeMs'
-- ('chooseMoveTimed'); the pure 'chooseMove' uses 'scNodes' instead, so
-- tests stay deterministic. Under a time limit the node budget is only a
-- ceiling ('timedNodeCeiling').
data SearchConfig = SearchConfig
  { scTimeMs :: Int
  , scNodes :: Int
  -- ^ node budget for the pure 'chooseMove' (tests, the ladder)
  , scSolver :: Bool
  -- ^ try the exact endgame proof first (E09)
  , scEval :: SearchEval
  , scReductions :: Bool
  -- ^ late-move reductions ('S.soReductions'); every level has them. Off
  -- only in @bot-tune@'s @+lmr:off@ (E49-S02, research)
  , scLeafOrder :: Bool
  -- ^ order moves inside the search by the leaf evaluation instead of the
  -- old 'evaluate' ('S.soOrder'); off for every level. On only in
  -- @bot-tune@'s @+order:leaf@ (E49-S02, research)
  }
  deriving (Eq, Show)

-- | Which static score the search uses at its leaves.
data SearchEval
  = -- | 'evaluate', the score of the older levels
    OldEval
  | -- | the trap-aware evaluation of "PaperSoccer.Eval" (E08)
    TrapAware E.Weights
  | -- | the phase-aware evaluation of @ab-phase@ ('phaseAware', E17), at the
    -- leaves of the search (@search-phase:N@, spec
    -- @.ai/specs/2026-11-30-tournament-and-search-access.md@, B1)
    PhaseEval PhaseConfig
  | -- | the goal-access evaluation of @ab-access@ ('accessEval', E21), at the
    -- leaves of the search (@search-access:N@, B1)
    AccessEval AccessConfig
  | -- | a learned model ('learnedEval', E29, spec
    -- @.ai/specs/2026-12-01-learned-eval-bot.md@, I1): @search-learned:N@ with
    -- the release model, @search-learned-g3:N@ with the one of the sanity check
    -- G3, @search-learned:N@FILE@ in @bot-tune@
    LearnedEval L.Model
  | -- | the linear evaluation on the six features of issue #206
    -- ('movesEval', "PaperSoccer.MoveFeatures"): @search-moves:N@ with the
    -- hand-made weights, @search-moves:N\@FILE@ in @bot-tune@; and on the
    -- set NQ of issue #209, @search-moveq:N@ and @search-moveq:N\@FILE@.
    -- Research only.
    MovesEval MF.MovesWeights
  deriving (Eq, Show)

data Level = Level
  { levelId :: String
  -- ^ stable id, used on the wire
  , levelRank :: Int
  -- ^ 1 is the weakest
  , levelAlgorithm :: Algorithm
  }
  deriving (Eq, Show)

-- | The public levels, weakest first (R11). The order was measured with
-- seeded series on 10x8 (@test/BotSpec.hs@): each level beats the one
-- before it. Five distinct steps (spec
-- @.ai/specs/2026-11-29-creator-mode-bot-catalogue.md@, Q1, P1): @mcts@
-- left the public list and stays in the 'catalogue'. Since E26 (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, D3, P1)
-- @master@ left the public list and stays in the catalogue
-- ('masterLevel'). Since the owner's decision of 2026-12-05 @strong@ left
-- the public list too ('strongLevel'): @search-access@ is level 4 and
-- level 5 was @search-learned-g3@. Since the owner's decision D38
-- (2026-12-07) level 5 is @search-learned-mlp@: the search with the MLP
-- evaluation trained from zero (E34 variant a, spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, E34 addendum), about 110 Elo
-- above G3 by node count and on the 1 s clock, with @search-access@'s 1 s per
-- move and test budget.
levels :: [Level]
levels =
  [ Level "ab2" 1 (AlphaBeta 2)
  , Level "ab4" 2 (AlphaBeta 4)
  , Level "ab-retreat4" 3 (AlphaBetaRetreat 4)
  , Level "search-access" 4 (Search (SearchConfig {scTimeMs = 1000, scNodes = strongTestNodes, scSolver = False, scEval = AccessEval defaultAccess, scReductions = True, scLeafOrder = False}))
  , Level "search-learned-mlp" 5 (Search (SearchConfig {scTimeMs = 1000, scNodes = strongTestNodes, scSolver = False, scEval = LearnedEval Mlp.releaseModel, scReductions = True, scLeafOrder = False}))
  ]

-- | The former public level @strong@ (the search with the trap-aware
-- evaluation, up to 1 s per move; 200 000 nodes in tests), in the catalogue
-- only since the owner's decision of 2026-12-05. Its rank is 0, as for every
-- level outside the public list; creator mode plays it by its counts.
strongLevel :: Level
strongLevel = Level "strong" 0 (Search (SearchConfig {scTimeMs = 1000, scNodes = strongTestNodes, scSolver = False, scEval = TrapAware E.fittedWeights, scReductions = True, scLeafOrder = False}))

-- | The former public level @mcts@ (3000 iterations), now in the catalogue
-- only. Its rank is 0, as for every level outside the public list.
mctsLevel :: Level
mctsLevel = Level "mcts" 0 (Mcts 3000)

-- | The former public level @master@ (the search with the endgame solver,
-- up to 5 s per move; 1 000 000 nodes in tests), in the catalogue only
-- since E26 (spec @.ai/specs/2026-11-30-tournament-and-search-access.md@,
-- P1). Its rank is 0, as for every level outside the public list.
masterLevel :: Level
masterLevel = Level "master" 0 (Search (SearchConfig {scTimeMs = 5000, scNodes = masterTestNodes, scSolver = True, scEval = TrapAware E.fittedWeights, scReductions = True, scLeafOrder = False}))

-- | Where a catalogue entry belongs.
-- (spec @.ai/specs/2026-11-30-tournament-and-search-access.md@, C1, D4,
-- D5): the public levels, shown separately; then the measured reference set,
-- the open experiments and the bots set aside, in that order (Q5).
data Group
  = -- | a public level ('levels')
    GroupPublic
  | -- | the tournament set of 2026-11-30 by its counts, plus the alpha-beta
    -- twins of @ab4@ and @ab-retreat4@
    GroupClassic
  | -- | an open experiment
    GroupExperiment
  | -- | a settled bot, set aside
    GroupRejected
  deriving (Eq, Ord, Show, Enum, Bounded)

-- | The group's id on the wire and in the docs.
groupName :: Group -> String
groupName GroupPublic = "public"
groupName GroupClassic = "classic"
groupName GroupExperiment = "experiment"
groupName GroupRejected = "rejected"

-- | One bot the owner can play in creator mode.
data CatalogueEntry = CatalogueEntry
  { ceId :: String
  -- ^ the documented id, resolved by @Ladder.parseLevel@
  , ceGroup :: Group
  , ceDescription :: String
  -- ^ one line, shown by the app
  }
  deriving (Eq, Show)

-- | Every bot worth playing, under its documented id (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, C1-C4; the table
-- in @docs/engine.md@ lists the same ids). The groups come in order: the
-- public levels by rank, then classic, experiment and rejected. Each id is
-- in one group only. A classic entry names its Elo in the tournament of
-- 2026-11-30 (@ab-guard:4@ = 0); a rejected one says why it is set aside.
-- Only these ids are accepted from the app (C4).
catalogue :: [CatalogueEntry]
catalogue =
  [ CatalogueEntry "ab2" GroupPublic "Alpha-beta, depth 2: the weakest public level."
  , CatalogueEntry "ab4" GroupPublic "Alpha-beta, depth 4, the progress evaluation."
  , CatalogueEntry "ab-retreat4" GroupPublic "Alpha-beta, depth 4, the retreat evaluation and the no-concede guard; 2 s with a depth-2 fallback."
  , CatalogueEntry "search-access" GroupPublic "The search with the goal-access evaluation, up to 1 s per move: the best bot of the tournament of 2026-11-30 (+243 Elo)."
  , CatalogueEntry "search-learned-mlp" GroupPublic "The search with an MLP evaluation trained from zero by self-play, up to 1 s per move: the best bot of the final tournament of the MLP bots (E34)."
  , CatalogueEntry "search-learned-mlp-g3:200000" GroupClassic "The search with an MLP evaluation at 200 000 nodes, started from G3's weights and trained by self-play (E34 variant b): final tournament Elo +405 by counts, +108 over G3; +272 on the 1 s clock, +105 over G3."
  , CatalogueEntry "search-learned-mlp:200000" GroupClassic "The search with an MLP evaluation at 200 000 nodes, learned from zero by self-play (E34 variant a): final tournament Elo +403 by counts, +106 over G3; +283 on the 1 s clock, +116 over G3."
  , CatalogueEntry "search-learned-g3:200000" GroupClassic "The search with a learned evaluation at 200 000 nodes, trained once on self-play of the hand-made weights: final tournament Elo +285, above search-access:200000 (+229 there); control Elo +314."
  , CatalogueEntry "search-access:200000" GroupClassic "The search with the goal-access evaluation at 200 000 nodes: tournament Elo +243, the best of the 2026-11-30 tournament."
  , CatalogueEntry "ab-phase:4" GroupClassic "Alpha-beta, depth 4, the phase-aware evaluation and the guard: tournament Elo +181."
  , CatalogueEntry "ab-access:4" GroupClassic "Alpha-beta, depth 4, the goal-access evaluation and the guard, seals its own goal: tournament Elo +138."
  , CatalogueEntry "search:200000" GroupClassic "The search with the trap-aware evaluation at 200 000 nodes (strong by counts): tournament Elo +107."
  , CatalogueEntry "ab-trap:4" GroupClassic "Alpha-beta, depth 4, the trap-aware evaluation and the guard, punishes early mistakes: tournament Elo +102."
  , CatalogueEntry "ab-guard:4" GroupClassic "Alpha-beta, depth 4, the guard and no evaluation: tournament Elo 0, the anchor."
  , CatalogueEntry "ab-progress:4" GroupClassic "Alpha-beta, depth 4, the progress evaluation (ab4 by counts): not in the tournament."
  , CatalogueEntry "ab-retreat:4" GroupClassic "Alpha-beta, depth 4, the retreat evaluation and the guard (ab-retreat4 by counts): not in the tournament."
  , CatalogueEntry "search-phase:200000" GroupExperiment "The search with the phase-aware evaluation at 200 000 nodes: even with strong, below its twin ab-phase:4."
  , CatalogueEntry "search-learned:200000" GroupExperiment "The search with a learned evaluation at 200 000 nodes, learned from zero by self-play: final tournament Elo +242, about even with search-access:200000 (+229 there); control Elo +272."
  , CatalogueEntry "strong" GroupRejected "The search with the trap-aware evaluation, 200 000 nodes: the former public level 4, superseded by search-access and the learned level 5."
  , CatalogueEntry "master" GroupRejected "The search with the endgame solver, 1 000 000 nodes: superseded by search-access as level 5, about 4.4 s per move."
  , CatalogueEntry "master:200000" GroupRejected "The search with the endgame solver at 200 000 nodes: superseded by search-access."
  , CatalogueEntry "mcts" GroupRejected "Monte Carlo tree search, 3000 iterations: the former public level 3, superseded by ab-retreat4 and strong."
  , CatalogueEntry "ab:3" GroupRejected "Alpha-beta, depth 3, the progress evaluation: odd depth, the leaves score the opponent's start."
  , CatalogueEntry "ab:5" GroupRejected "Alpha-beta, depth 5, the progress evaluation: not measured against the tournament set; ab-progress:4 is the classic progress bot."
  , CatalogueEntry "mcts:5000" GroupRejected "Monte Carlo tree search, 5000 iterations: MCTS is superseded by the search."
  , CatalogueEntry "mcts:10000" GroupRejected "Monte Carlo tree search, 10 000 iterations: 1.6 s per move, superseded by strong."
  , CatalogueEntry "ab-retreat:2" GroupRejected "Alpha-beta, depth 2, the retreat evaluation and the guard: only ab-retreat4's fallback depth."
  , CatalogueEntry "ab-retreat:5" GroupRejected "Alpha-beta, depth 5, the retreat evaluation and the guard: about 5x the time of depth 4, up to 36 s per move."
  , CatalogueEntry "mcts-retreat:5000" GroupRejected "Monte Carlo tree search, 5000 iterations, the retreat evaluation and the guard: lost to its twin mcts:5000 8 of 20."
  , CatalogueEntry "search:20000" GroupRejected "The search with the trap-aware evaluation at 20 000 nodes: superseded by search:200000."
  , CatalogueEntry "search-hand:20000" GroupRejected "The search with the hand-set trap-aware weights at 20 000 nodes: lost to the fitted weights (E08)."
  , CatalogueEntry "search-old:200000" GroupRejected "The search with the old progress evaluation at 200 000 nodes: lost to the trap-aware evaluation (E08)."
  ]

-- | How long the server lets an @ab-retreat@ level think (issue #60): the
-- full depth must finish within this, or the move of 'retreatFallbackDepth'
-- is played. The average move at depth 4 takes about 0.2 s; rare late-game
-- positions took up to 8.8 s.
retreatTimeMs :: Int
retreatTimeMs = 2000

-- | The depth played when the full depth runs out of time. It keeps the
-- retreat evaluation and the guard.
retreatFallbackDepth :: Int
retreatFallbackDepth = 2

-- | The node budget that stands in for @strong@'s second in tests and in
-- the ladder.
strongTestNodes :: Int
strongTestNodes = 200000

-- | @master@'s test budget: five times @strong@'s, plus the solver (R11).
masterTestNodes :: Int
masterTestNodes = 5 * strongTestNodes

-- | Is the position dense enough to try the exact endgame proof first? Late
-- in a game: at least 40 drawn segments. Measured with @bot-tune solve@:
-- proofs start to appear from about 40 drawn segments, at any root move
-- count (@docs/engine.md@).
denseEnough :: B.Position -> Bool
denseEnough p = B.segmentCount p >= 40

-- | The share of a level's budget the solver may spend: one fifth.
solverShare :: Int -> Int
solverShare n = n `div` 5

-- | The solver's answer, when it proves one: the fastest win or the slowest
-- loss.
provenMove :: S.Proof -> Maybe Move
provenMove (S.ProvenWin m _) = Just m
provenMove (S.ProvenLoss m _) = Just m
provenMove S.Unknown = Nothing

levelById :: String -> Maybe Level
levelById i = lookup i [(levelId l, l) | l <- levels]

-- | Public ids that left the list after the first release (v0.1.0) but are
-- still accepted as a NewGame level for a deprecation period
-- (@BACKWARD_COMPATIBILITY.md@): they play as before, and Config no longer
-- lists them. @search-learned-g3@ was level 5 until D38 (2026-12-07).
deprecatedLevels :: [Level]
deprecatedLevels =
  [ Level "search-learned-g3" 5 (Search (SearchConfig {scTimeMs = 1000, scNodes = strongTestNodes, scSolver = False, scEval = LearnedEval G3.releaseModel, scReductions = True, scLeafOrder = False}))
  ]

-- | The level of a NewGame body without creator mode: a public level, or a
-- deprecated one ('deprecatedLevels').
newGameLevel :: String -> Maybe Level
newGameLevel i = case levelById i of
  Just l -> Just l
  Nothing -> lookup i [(levelId l, l) | l <- deprecatedLevels]

defaultLevel :: Level
defaultLevel = head' levels
  where
    head' (l : _) = l
    head' [] = error "no bot levels"

-- Complete moves -------------------------------------------------------------

-- | How many intermediate positions one move generation may expand. Long
-- bounce chains can branch a lot late in a game; the cap keeps an answer
-- bounded. Pass orders that reach the same position are merged first, and
-- when the cap is hit every branch still open is finished greedily, so the
-- list still covers every direction the move could take.
moveBudget :: Int
moveBudget = 1500

-- | Every complete move for the player to move, each with the position it
-- reaches, one per distinct resulting position. Empty when the game is over.
completeMoves :: B.Position -> [(Move, B.Position)]
completeMoves root
  | B.ending root /= Nothing = []
  | otherwise = dedupe (explore moveBudget Set.empty [([], root)] [])
  where
    me = B.toMove root
    finished q = B.ending q /= Nothing || B.toMove q /= me
    explore :: Int -> Set.Set B.StateKey -> [(Move, B.Position)] -> [(Move, B.Position)] -> [(Move, B.Position)]
    explore _ _ [] acc = acc
    explore !n seen stack@((path, p) : rest) acc
      | n <= 0 = map (uncurry greedy) stack ++ acc
      | otherwise =
          let kids = [(d : path, B.passUnchecked d p) | d <- B.legalPasses p]
              done = [k | k@(_, q) <- kids, finished q]
              open = [k | k@(_, q) <- kids, not (finished q), not (Set.member (B.stateKey q) seen)]
              seen' = foldl' (\s (_, q) -> Set.insert (B.stateKey q) s) seen open
           in explore (n - 1) seen' (open ++ rest) (done ++ acc)
    dedupe ms =
      Map.elems (Map.fromListWith (\_ old -> old) [(B.stateKey q, (reverse path, q)) | (path, q) <- reverse ms])
    -- Finishes a move quickly: a pass to a free point if there is one.
    greedy path p
      | finished p = (path, p)
      | otherwise =
          let options = [(d, B.passUnchecked d p) | d <- B.legalPasses p]
           in case [o | o@(_, q) <- options, finished q] ++ options of
                ((d, q) : _) -> greedy (d : path) q
                [] -> (path, p)

-- Evaluation -----------------------------------------------------------------

winScore :: Int
winScore = 1000000

-- | A static score from one player's point of view: a won game is
-- 'winScore', a lost one its negative; otherwise the ball's distance to the
-- player's own goal minus its distance to the goal they attack, with a small
-- pull towards the middle of the board.
evaluate :: Player -> B.Position -> Int
evaluate pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing ->
    let (x, y) = B.ball p
        l = sizeLength (B.size p)
        w = sizeWidth (B.size p)
        towardsTop = (l + 1 - y) - (y + 1)
        progress = if attacks pl == TopGoal then towardsTop else negate towardsTop
     in progress * 100 - abs (x - w `div` 2) * 8

-- The retreat experiment ---------------------------------------------------------

-- | The retreat evaluation (E10, spec
-- @.ai/specs/2026-11-28-retreat-evaluation-experiment.md@, Q2): 'evaluate'
-- with the sign of progress flipped and no pull to the middle. The closer
-- the ball is to the player's own goal, the better. On 10x8 it runs from
-- -1000 at the goal attacked to +1000 at the own goal line; every point of
-- a row scores the same. Wins and losses are +-'winScore'. Zero-sum.
retreat :: Player -> B.Position -> Int
retreat pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing ->
    let (_, y) = B.ball p
        l = sizeLength (B.size p)
        towardsTop = (l + 1 - y) - (y + 1)
        progress = if attacks pl == TopGoal then towardsTop else negate towardsTop
     in negate (progress * 100)

-- | The trap-aware evaluation of "PaperSoccer.Eval" ('E.fittedWeights')
-- from one player's view, with wins and losses at +-'winScore' (E13,
-- @ab-trap:D@).
trapAware :: Player -> B.Position -> Int
trapAware pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing -> E.evaluateWith E.fittedWeights pl p

-- | No evaluation: every open position scores 0; wins and losses are
-- +-'winScore' (E13, @ab-guard:D@). Only the search and the guard play.
guardOnly :: Player -> B.Position -> Int
guardOnly pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing -> 0

-- | The guard's cap on expanded positions per check (Q8): more than ten
-- times 'moveBudget'.
guardCap :: Int
guardCap = 20000

-- | The guard on one position reached by a complete move: can the player to
-- move there score with a complete move? @Just True@ yes, @Just False@ no,
-- 'Nothing' when the check hit 'guardCap'. A cheap flood fill rules most
-- positions out first; ended positions never concede.
guardCheck :: B.Position -> Maybe Bool
guardCheck q
  | B.ending q /= Nothing = Just False
  | not (B.goalMaybeReachable q) = Just False
  | otherwise = S.scoresWithin guardCap q

-- | Does the position, reached by a complete move, let the player to move
-- there score at once? A capped check counts as "no" (Q8).
concedes :: B.Position -> Bool
concedes q = guardCheck q == Just True

-- | The no-concede filter: the moves whose game is still on and that do not
-- concede, in order, or every move when none survives (Q4). Lazy: taking
-- @k@ moves walks only as far as the @k@-th safe one.
safeFilter :: [(Move, B.Position)] -> [(Move, B.Position)]
safeFilter ms = case [x | x@(_, q) <- ms, isNothing (B.ending q), not (concedes q)] of
  [] -> ms
  safe -> safe

-- | How the classic alpha-beta and MCTS levels score and filter moves: the
-- static evaluation (move order, alpha-beta leaves, MCTS playouts) and
-- whether the no-concede guard applies.
data Classic = Classic
  { cEval :: Player -> B.Position -> Int
  , cGuard :: Bool
  , cTrap :: Int
  -- ^ the stuck-trap filter (E18, B3): 0 off (every level before E18), -1
  -- at the root only, r > 0 at the root and at every node where the ball is
  -- within r rows of the mover's own goal line
  }

-- | The older levels: exactly their behaviour before the experiment.
progressClassic :: Classic
progressClassic = Classic evaluate False 0

-- | The retreat levels (E10, E11).
retreatClassic :: Classic
retreatClassic = Classic retreat True 0

-- | @ab-trap@ (E13): the trap-aware evaluation with the guard.
trapClassic :: Classic
trapClassic = Classic trapAware True 0

-- | @ab-guard@ (E13): the guard alone.
guardClassic :: Classic
guardClassic = Classic guardOnly True 0

-- Alpha-beta -------------------------------------------------------------------

orderedMoves :: Classic -> Player -> B.Position -> [(Move, B.Position)]
orderedMoves c pl p = sortOn (Down . cEval c pl . snd) (completeMoves p)

-- | How many moves alpha-beta looks at per node: the best by static score.
-- A winning move, when there is one, is all that is needed; a losing move is
-- kept only when nothing else is left.
beamWidth :: Int
beamWidth = 12

searchMoves :: Classic -> Player -> B.Position -> [(Move, B.Position)]
searchMoves = searchMovesAt False

-- | 'searchMoves' at the root ('True') or inside the tree: the stuck-trap
-- filter ('cTrap') runs after the guard and before the beam, lazily.
searchMovesAt :: Bool -> Classic -> Player -> B.Position -> [(Move, B.Position)]
searchMovesAt isRoot c pl p =
  let ms = orderedMoves c pl p
      me = B.toMove p
      wins = [x | x@(_, q) <- ms, fmap winner (B.ending q) == Just me]
      open = [x | x@(_, q) <- ms, B.ending q == Nothing]
   in case (wins, open) of
        (w : _, _) -> [w]
        ([], []) -> take 1 ms
        -- the guard runs before the beam, lazily, one check per move walked
        ([], _) -> take beamWidth (trapFilterAt isRoot c p (if cGuard c then safeFilter open else open))

-- | Minimax with alpha-beta pruning, valued from the root player's view.
-- Faster wins and slower losses score better. With the guard on, a leaf
-- where the side to move can score at once is scored as that side's win
-- one ply later (Q5).
alphaBeta :: Classic -> Player -> Int -> Int -> Int -> Int -> B.Position -> Int
alphaBeta c root depth ply alpha beta p
  | Just e <- B.ending p = if winner e == root then winScore - ply else ply - winScore
  | depth == 0 = leafScore c root ply p
  | B.toMove p == root = maxLoop alpha (map snd (searchMoves c root p)) (negate winScore - 1)
  | otherwise = minLoop beta (map snd (searchMoves c (B.toMove p) p)) (winScore + 1)
  where
    child a b = alphaBeta c root (depth - 1) (ply + 1) a b
    maxLoop _ [] best = best
    maxLoop a (q : qs) best =
      let v = child a beta q
          best' = max best v
          a' = max a v
       in if a' >= beta then best' else maxLoop a' qs best'
    minLoop _ [] best = best
    minLoop b (q : qs) best =
      let v = child alpha b q
          best' = min best v
          b' = min b v
       in if alpha >= b' then best' else minLoop b' qs best'

-- | An alpha-beta leaf, from the root player's view: the static score, or
-- with the guard on, a win one ply later for the side to move when it can
-- score at once (Q5).
leafScore :: Classic -> Player -> Int -> B.Position -> Int
leafScore c root ply p
  | cGuard c && concedes p = if B.toMove p == root then winScore - (ply + 1) else ply + 1 - winScore
  | otherwise = cEval c root p

-- | The leaf of @ab-retreat@, exported for the tests: 'leafScore' with the
-- retreat evaluation and the guard.
retreatLeaf :: Player -> Int -> B.Position -> Int
retreatLeaf = leafScore retreatClassic

chooseAlphaBeta :: Classic -> Int -> SMGen -> B.Position -> Maybe Move
chooseAlphaBeta c depth g p = case searchMovesAt True c me p of
  [] -> Nothing
  ms ->
    let scored = go (negate winScore - 1) ms []
        best = maximum (map fst scored)
        top = [m | (v, m) <- scored, v == best]
        (i, _) = nextInt64 g
     in Just (top !! modLen i top)
  where
    me = B.toMove p
    -- Root search with a running alpha; ties stay exact because a move is
    -- searched with alpha one below the best so far.
    go _ [] acc = reverse acc
    go a ((m, q) : rest) acc =
      let v = alphaBeta c me (depth - 1) 1 (a - 1) (winScore + 1) q
       in go (max a v) rest ((v, m) : acc)

-- MCTS -------------------------------------------------------------------------

-- | A search tree node. 'firstWins' sums the results from the first
-- player's view (1 win, 0 loss), so each parent reads it for its own mover.
data Tree = Tree
  { visits :: !Int
  , firstWins :: !Double
  , position :: B.Position
  , children :: Maybe [(Move, Tree)]
  }

-- | At most this many moves per node, the best by static score; winning
-- moves are always kept.
mctsWidth :: Int
mctsWidth = 10

leaf :: B.Position -> Tree
leaf p = Tree 0 0 p Nothing

chooseMcts :: Classic -> Int -> SMGen -> B.Position -> Maybe Move
chooseMcts c iterations g0 p0
  | null (completeMoves p0) = Nothing
  | otherwise =
      case children (loop iterations g0 (leaf p0)) of
        Just kids@(_ : _) -> Just (fst (pick kids))
        _ -> Nothing
  where
    loop 0 _ t = t
    loop n g t = let (t', _, g') = iterateTree c g t in loop (n - 1 :: Int) g' t'
    pick = maximumOn (\(_, t) -> (visits t, winsFor (B.toMove p0) t))
    winsFor pl t = if pl == First then firstWins t else fromIntegral (visits t) - firstWins t

maximumOn :: Ord b => (a -> b) -> [a] -> a
maximumOn f (x : xs) = foldl' (\best y -> if f y > f best then y else best) x xs
maximumOn _ [] = error "maximumOn: empty list"

-- One selection, expansion, playout and backup. Returns the result from the
-- first player's view.
iterateTree :: Classic -> SMGen -> Tree -> (Tree, Double, SMGen)
iterateTree c0 g t
  | Just e <- B.ending (position t) =
      let r = if winner e == First then 1 else 0
       in (record r t, r, g)
  | otherwise = case children t of
      Nothing ->
        let kids = [(m, leaf q) | (m, q) <- expand c0 (position t)]
         in iterateTree c0 g t {children = Just kids}
      Just [] ->
        let (r, g') = playout c0 g (position t) in (record r t, r, g')
      Just kids ->
        let mover = B.toMove (position t)
            parentN = fromIntegral (max 1 (visits t)) :: Double
            score (_, k)
              | visits k == 0 = 1 / 0
              | otherwise =
                  let n = fromIntegral (visits k)
                      w = if mover == First then firstWins k else n - firstWins k
                   in w / n + 0.7 * sqrt (log parentN / n)
            (i, _) = foldl' (\(bi, bs) (j, k) -> let s = score k in if s > bs then (j, s) else (bi, bs)) (0 :: Int, -1 / 0) (zip [0 ..] kids)
            (m, c) = kids !! i
            (c', r, g') =
              if visits c == 0 && B.ending (position c) == Nothing
                then let (r0, g1) = playout c0 g (position c) in (record r0 c, r0, g1)
                else iterateTree c0 g c
            kids' = take i kids ++ [(m, c')] ++ drop (i + 1) kids
         in (record r t {children = Just kids'}, r, g')
  where
    record r node = node {visits = visits node + 1, firstWins = firstWins node + r}

-- | The children of a new node: a winning move alone, or the best
-- 'mctsWidth' by static score. With the guard on, the moves that concede
-- (and the ended ones, all losses here) are dropped first, unless nothing
-- else is left.
expand :: Classic -> B.Position -> [(Move, B.Position)]
expand c p =
  let me = B.toMove p
      ms = orderedMoves c me p
      wins = [x | x@(_, q) <- ms, fmap winner (B.ending q) == Just me]
   in if null wins then take mctsWidth (if cGuard c then safeFilter ms else ms) else take 1 wins

-- | A quick game to the end, pass by pass: take a goal when one is there,
-- avoid an own goal when possible, otherwise mostly the pass that gains most
-- ground. Cut off after a fixed number of passes and scored statically.
playout :: Classic -> SMGen -> B.Position -> (Double, SMGen)
playout c = go (300 :: Int)
  where
    go 0 g p = (static p, g)
    go n g p = case B.ending p of
      Just e -> (if winner e == First then 1 else 0, g)
      Nothing ->
        let me = B.toMove p
            options = [(d, B.passUnchecked d p) | d <- B.legalPasses p]
            goals = [o | o@(_, q) <- options, fmap winner (B.ending q) == Just me]
            safe = [o | o@(_, q) <- options, fmap winner (B.ending q) /= Just (other me)]
            pool = if null safe then options else safe
            (u, g1) = nextDouble g
            (k, g2) = nextInt64 g1
            next
              | (o : _) <- goals = snd o
              | u < 0.7 =
                  let best = maximum (map (cEval c me . snd) pool)
                      top = [q | (_, q) <- pool, cEval c me q == best]
                   in top !! modLen k top
              | otherwise = snd (pool !! modLen k pool)
         in go (n - 1) g2 next
    static p = 1 / (1 + exp (negate (fromIntegral (cEval c First p) / 300)))

-- Random choices ------------------------------------------------------------------

-- | splitmix's 'System.Random.SplitMix.nextInt' with 64 bits on every target.
-- 'nextInt' gives an 'Int', whose low 32 bits only on a 32-bit target (the
-- wasm build), so a tie broken with it would pick another move there.
nextInt64 :: SMGen -> (Int64, SMGen)
nextInt64 g = let (w, g') = nextWord64 g in (fromIntegral w, g')

-- | The draw modulo the list's length, as an index: what @i `mod` length xs@
-- was with the 64-bit 'Int' of 'nextInt'.
modLen :: Int64 -> [a] -> Int
modLen i xs = fromIntegral (i `mod` fromIntegral (length xs))

-- Entry point --------------------------------------------------------------------

-- | The bot's move at a level, for the player to move. 'Nothing' when the game
-- is over, which includes the bot being stuck (R07). The seed only breaks
-- ties (alpha-beta) or drives the playouts (MCTS); the search ignores it.
-- Pure: a search level uses its node budget, never the clock.
chooseMove :: Level -> Int -> B.Position -> Maybe Move
chooseMove lvl seed p
  | B.ending p /= Nothing = Nothing
  | otherwise = case levelAlgorithm lvl of
      AlphaBeta d -> chooseAlphaBeta progressClassic (max 1 d) g p
      Mcts n -> chooseMcts progressClassic (max 1 n) g p
      AlphaBetaRetreat d -> chooseAlphaBeta retreatClassic (max 1 d) g p
      MctsRetreat n -> chooseMcts retreatClassic (max 1 n) g p
      AlphaBetaTrap d -> chooseAlphaBeta trapClassic (max 1 d) g p
      AlphaBetaGuard d -> chooseAlphaBeta guardClassic (max 1 d) g p
      AlphaBetaPhase cfg d -> chooseAlphaBeta (phaseClassic cfg) (max 1 d) g p
      AlphaBetaRetreatSafe r d -> chooseAlphaBeta (safeRetreatClassic r) (max 1 d) g p
      AlphaBetaAccess cfg d -> chooseAccess cfg (max 1 d) g p
      Search c
        | scSolver c && denseEnough p
        , r <- S.solve (solverShare (scNodes c)) p ->
            case provenMove (S.solvedProof r) of
              Just m -> Just m
              Nothing -> fmap S.itMove (S.bestAtBudget (searchOptions c (max 1 (scNodes c - S.solvedNodes r))) p)
        | otherwise -> fmap S.itMove (S.bestAtBudget (searchOptions c (scNodes c)) p)
  where
    g = mkSMGen (fromIntegral seed)

-- | How many node budgets the first iteration of a learned bot may spend
-- before it stops checking leaves for threats ('S.soFirst').
firstIterationFactor :: Int
firstIterationFactor = 20

-- | The search options a level uses at a node budget.
searchOptions :: SearchConfig -> Int -> S.SearchOptions
searchOptions c n = (S.defaultOptions atLeaves n) {S.soOrder = order, S.soFirst = first, S.soReductions = scReductions c}
  where
    -- every level orders by the old score; @+order:leaf@ (E49-S02) by the leaves'
    order = if scLeafOrder c then atLeaves else evaluate
    -- The learned bots play many games at small budgets, where one such move
    -- can take minutes. The other levels keep the search they were measured
    -- with (E32).
    first = case scEval c of
      LearnedEval _ -> firstIterationFactor * n
      _ -> maxBound
    -- moves are ordered by the cheap old score (see 'order'); the leaves get the chosen one
    atLeaves = case scEval c of
      OldEval -> evaluate
      TrapAware w -> E.evaluateWith w
      PhaseEval cfg -> phaseAware cfg
      AccessEval cfg -> accessEval cfg
      LearnedEval m -> learnedEval m
      MovesEval w -> movesEval w

-- | Under a time limit, the node budget is only a ceiling.
timedNodeCeiling :: Int
timedNodeCeiling = 2000000000

-- | The hard cap on one move of a search level under the clock (issue
-- #154): 10 s, the same for every search level. The owner's decision of
-- 2026-12-05: such a move need not keep to the level's own limit (1 s for
-- the public ones), but must not take longer than this.
moveCapMs :: Int
moveCapMs = 10000

-- | Where a timed move came from ('chooseMoveTimedWith').
data TimedAnswer
  = -- | the level's own search (or a level without the cap)
    Searched
  | -- | the first iteration ran out of half the cap; the first iteration
    -- without the leaf threat check ('S.soFirst' 0) finished within 90% of it
    WithoutThreatCheck
  | -- | that ran out too: 'S.quickMove'
    QuickMove
  deriving (Eq, Show)

-- | 'chooseMove' for the server: 'chooseMoveTimedWith' at 'moveCapMs'.
chooseMoveTimed :: Level -> Int -> B.Position -> IO (Maybe Move)
chooseMoveTimed lvl seed p = fmap (fmap fst) (chooseMoveTimedWith moveCapMs lvl seed p)

-- | 'chooseMove' under the clock, with the hard cap in milliseconds as an
-- argument (tests use a small one). A search level thinks for up to its
-- time limit and plays the move of the last iteration finished in time.
-- The first iteration may run past that limit, so that a move comes back,
-- but only up to half the cap; then the first iteration without the leaf
-- threat check gets until 90% of the cap, and when that does not finish
-- either the level plays 'S.quickMove' (issue #154). A move over twice the
-- limit, a move generation that hit the safety cap, and every fallback are
-- logged. An @ab-retreat@ level deeper than 'retreatFallbackDepth' first
-- takes the shallow move, then searches its full depth for what is left of
-- 'retreatTimeMs'; when that runs out it plays the shallow move and logs it.
-- Other levels are 'chooseMove'. Neither of these has the cap.
chooseMoveTimedWith :: Int -> Level -> Int -> B.Position -> IO (Maybe (Move, TimedAnswer))
chooseMoveTimedWith capMs lvl seed p = case levelAlgorithm lvl of
  AlphaBetaRetreat d | d > retreatFallbackDepth, B.ending p == Nothing -> do
    t0 <- getMonotonicTime
    shallow <- X.evaluate (forceMove (chooseMove lvl {levelAlgorithm = AlphaBetaRetreat retreatFallbackDepth} seed p))
    tShallow <- getMonotonicTime
    let leftUs = retreatTimeMs * 1000 - round ((tShallow - t0) * 1000000)
    full <- if leftUs > 0 then timeout leftUs (X.evaluate (forceMove (chooseMove lvl seed p))) else pure Nothing
    case full of
      Just m -> pure (searched m)
      Nothing -> do
        t1 <- getMonotonicTime
        hPutStrLn stderr (levelId lvl <> ": depth " <> show d <> " out of time after " <> show (round ((t1 - t0) * 1000) :: Int) <> " ms, playing depth " <> show retreatFallbackDepth)
        pure (searched shallow)
  Search c | B.ending p == Nothing -> do
    t0 <- getMonotonicTime
    -- the solver first, for at most a fifth of the time; a proof is played at once
    proof <-
      if scSolver c && denseEnough p
        then timeout (solverShare (limitMs c) * 1000) (X.evaluate (S.solvedProof (S.solve timedNodeCeiling p)))
        else pure Nothing
    case proof >>= provenMove of
      Just m -> pure (Just (m, Searched))
      Nothing -> timedSearch c t0
  _ -> searched <$> X.evaluate (forceMove (chooseMove lvl seed p))
  where
    searched = fmap (\m -> (m, Searched))
    forceMove mm = case mm of
      Just m -> foldr seq () m `seq` Just m
      Nothing -> Nothing
    -- the level's limit, never above the cap
    limitMs c = min (scTimeMs c) capMs
    -- runs the action until a share of the cap (from t0) is up
    within t0 share act = do
      now <- getMonotonicTime
      let us = floor ((t0 + fromIntegral capMs * share / 1000 - now) * 1000000) :: Int
      if us > 0 then timeout us act else pure Nothing
    -- the first iteration, forced, and the ones after it
    firstOf o = X.evaluate $ case S.iterations o p of
      [] -> Nothing
      it : rest -> it `seq` Just (it, rest)
    note msg = hPutStrLn stderr (levelId lvl <> ": " <> msg)
    elapsedMs t0 = do
      t1 <- getMonotonicTime
      pure (round ((t1 - t0) * 1000) :: Int)
    timedSearch c t0 = do
      let o = searchOptions c timedNodeCeiling
      r <- within t0 (0.5 :: Double) (firstOf o)
      case r of
        Just Nothing -> pure Nothing
        Just (Just (first, rest)) -> deepen c t0 first rest
        Nothing -> do
          -- a fresh search: the root moves and the root trap filter are
          -- computed again (only in the rare positions that get here)
          r2 <- within t0 0.9 (firstOf o {S.soFirst = 0})
          ms <- elapsedMs t0
          case r2 of
            Just (Just (it, _)) -> do
              note ("first iteration out of time, " <> show ms <> " ms, playing it without the threat check (" <> show (S.itNodes it) <> " nodes)")
              pure (Just (S.itMove it, WithoutThreatCheck))
            _ -> do
              m <- X.evaluate (forceMove (S.quickMove o p))
              ms' <- elapsedMs t0
              note ("first iteration out of time even without the threat check, " <> show ms' <> " ms, playing a quick move")
              pure (fmap (\x -> (x, QuickMove)) m)
    deepen c t0 first rest = do
      ref <- newIORef first
      -- the limit counts from the request: the first iteration's time is
      -- part of it, and when it used the limit up no deeper one starts
      tFirst <- getMonotonicTime
      let leftUs = limitMs c * 1000 - round ((tFirst - t0) * 1000000)
      if leftUs > 0
        then () <$ timeout leftUs (mapM_ (\it -> X.evaluate it >>= writeIORef ref) rest)
        else pure ()
      it <- readIORef ref
      ms <- elapsedMs t0
      if ms > 2 * scTimeMs c || S.itCapped it > 0
        then note (show ms <> " ms, depth " <> show (S.itDepth it) <> ", " <> show (S.itNodes it) <> " nodes, " <> show (S.itCapped it) <> " capped move generations")
        else pure ()
      pure (Just (S.itMove it, Searched))

-- The phase-aware and safe-retreat candidates (E17, E18) ----------------------
--
-- Spec @.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md@. Both are
-- offline alpha-beta levels over the code above: complete moves, the 12-move
-- beam, the guard at every node (R1). Neither changes a level before them
-- (R4): their 'Classic' fields are the only difference.

-- | Candidate A's parameters: where the ball-position weight crosses zero
-- (A2, in drawn segments) and whether the escape terms are on (A3).
data PhaseConfig = PhaseConfig
  { phT :: Int
  , phEscape :: Bool
  }
  deriving (Eq, Show)

-- | @ab-phase:D@'s configuration, chosen by the battle test (E19,
-- @docs/engine.md@): zero at 120 segments, escape terms on.
defaultPhase :: PhaseConfig
defaultPhase = PhaseConfig {phT = 120, phEscape = True}

-- | The ball-position term (A1) at @t@ (the zero crossing), @s@ drawn
-- segments and @prog@ rows of progress (rows from the own goal line minus
-- rows to the goal attacked): from @-100 * prog@ at no segment (retreat) to
-- @+100 * prog@ at @2t@ segments and beyond (progress), zero at @t@. The
-- phase is clamped to 0..1. Rounds towards zero, so it stays zero-sum.
phaseBall :: Int -> Int -> Int -> Int
phaseBall t s prog = (100 * prog * k) `quot` t'
  where
    t' = max 1 t
    k = max (negate t') (min t' (s - t'))

-- | The phase-aware evaluation (E17) from one player's view: 'phaseBall',
-- plus with 'phEscape' the escape terms for the side to move (A3,
-- @-100 * Eval.fFewReplies - 300 * Eval.fAllOwnHalf@, negated for the other
-- player). Wins and losses are +-'winScore'.
phaseAware :: PhaseConfig -> Player -> B.Position -> Int
phaseAware cfg pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing ->
    let (_, y) = B.ball p
        l = sizeLength (B.size p)
        towardsTop = (l + 1 - y) - (y + 1)
        progress = if attacks pl == TopGoal then towardsTop else negate towardsTop
        ball = phaseBall (phT cfg) (B.segmentCount p) progress
        escape
          | phEscape cfg =
              let (few, allOwn) = E.escapeFeatures p
                  v = negate (100 * few + 300 * allOwn)
               in if pl == B.toMove p then v else negate v
          | otherwise = 0
     in ball + escape

phaseClassic :: PhaseConfig -> Classic
phaseClassic cfg = Classic (phaseAware cfg) True 0

-- | Candidate B (E18): the retreat evaluation and guard (B1) plus the
-- stuck-trap filter at 'cTrap' @r@.
safeRetreatClassic :: Int -> Classic
safeRetreatClassic r = Classic retreat True r

-- | @ab-retreat-safe:D@'s rows (B3), chosen by the battle test (E19).
defaultSafeRows :: Int
defaultSafeRows = 3

-- | The stuck-trap check's caps on expanded positions (B4): per root check
-- and per check inside the tree.
trapRootCap, trapTreeCap :: Int
trapRootCap = 300000
trapTreeCap = 20000

-- | The stuck-trap check on one position reached by a complete move, the
-- opponent to move: can it reply so that every move of ours loses at once?
-- 'Nothing' when the check hit its cap (root or tree, B4).
trapCheck :: Bool -> B.Position -> Maybe Bool
trapCheck isRoot q = S.stuckTrap (if isRoot then trapRootCap else trapTreeCap) (other (B.toMove q)) q

-- | The stuck-trap filter (B2): the moves that are not stuck traps, in
-- order, or every move when none survives. A capped check counts as "not a
-- trap". Lazy, like 'safeFilter'.
trapSafeFilter :: Bool -> [(Move, B.Position)] -> [(Move, B.Position)]
trapSafeFilter isRoot ms = case [x | x@(_, q) <- ms, trapCheck isRoot q /= Just True] of
  [] -> ms
  ok -> ok

-- | Where the filter applies (B3): never at 'cTrap' 0; at the root always
-- otherwise; inside the tree within @r@ rows of the mover's own goal line.
trapFilterAt :: Bool -> Classic -> B.Position -> [(Move, B.Position)] -> [(Move, B.Position)]
trapFilterAt isRoot c p ms
  | here = trapSafeFilter isRoot ms
  | otherwise = ms
  where
    r = cTrap c
    (_, y) = B.ball p
    l = sizeLength (B.size p)
    rowsFromOwn = if attacks (B.toMove p) == TopGoal then l - y else y
    here
      | r == 0 = False
      | isRoot = True
      | otherwise = r > 0 && rowsFromOwn <= r

-- The goal-access evaluation (E21) -----------------------------------------------------

-- | The constants of @ab-access@ (spec
-- @.ai/specs/2026-11-29-goal-access-bot.md@, E1-E4, T4).
data AccessConfig = AccessConfig
  { acSealed :: Int
  -- ^ S: one goal sealed (E1); both sealed is S/2 against the side to move (E2)
  , acBottleneck :: Int
  -- ^ G: a bottleneck at one goal while the other is wide (E3)
  , acTarget :: Int
  -- ^ the pass distance from the own goal the opening plan keeps (E4)
  }
  deriving (Eq, Show)

-- | S = 20 000, G = 2 000, two passes from the own goal.
defaultAccess :: AccessConfig
defaultAccess = AccessConfig {acSealed = 20000, acBottleneck = 2000, acTarget = 2}

-- | Which goals are sealed: the top one, the bottom one. A sealed goal
-- stays sealed, so the search passes this down and never recomputes a
-- sealed goal in the subtree (R3).
type Sealed = (Bool, Bool)

isSealed :: Sealed -> Goal -> Bool
isSealed (t, _) TopGoal = t
isSealed (_, b) BottomGoal = b

-- | The goal access of one position, computed once per position (the move
-- order and the leaf share it): the sealed goals, k and the pass distance
-- per goal, from one 'B.goalAccess' per open goal.
data Access = Access
  { axSealed :: !Sealed
  , axKTop :: Int
  , axKBottom :: Int
  , axDTop :: Maybe Int
  , axDBottom :: Maybe Int
  }

-- | The access of a position reached from one whose goals @s@ were sealed.
accessAfter :: Sealed -> B.Position -> Access
accessAfter s q =
  Access
    { axSealed = (fst s || kTop == 0, snd s || kBottom == 0)
    , axKTop = kTop
    , axKBottom = kBottom
    , axDTop = dTop
    , axDBottom = dBottom
    }
  where
    -- a goal sealed before stays sealed: no search for it (R3)
    (kTop, dTop) = if fst s then (0, Nothing) else B.goalAccess 3 q TopGoal
    (kBottom, dBottom) = if snd s then (0, Nothing) else B.goalAccess 3 q BottomGoal

axK :: Access -> Goal -> Int
axK a TopGoal = axKTop a
axK a BottomGoal = axKBottom a

axD :: Access -> Goal -> Maybe Int
axD a TopGoal = axDTop a
axD a BottomGoal = axDBottom a

-- | The goal a player defends.
ownGoal :: Player -> Goal
ownGoal = attacks . other

-- | The goal-access evaluation from one player's view (E1-E5), first
-- match wins:
--
-- * a game over: +-'winScore';
-- * own goal sealed, the attacked one open: +S; the reverse: -S;
-- * both sealed: -S/2 for the side to move;
-- * neither: own goal a bottleneck (k <= 2) and the attacked one wide
--   (k >= 3): +G; the reverse: -G;
-- * otherwise the opening plan, -100 * |dOwn - target|, dOwn the pass
--   distance from the ball to the own goal along undrawn segments.
accessEval :: AccessConfig -> Player -> B.Position -> Int
accessEval cfg pl q = accessScore cfg (accessAfter (False, False) q) pl q

accessScore :: AccessConfig -> Access -> Player -> B.Position -> Int
accessScore cfg ax pl q = case B.ending q of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing -> case (isSealed sealed own, isSealed sealed att) of
    (True, False) -> acSealed cfg
    (False, True) -> negate (acSealed cfg)
    (True, True) -> if B.toMove q == pl then negate half else half
    (False, False)
      | kOwn <= 2 && kAtt >= 3 -> acBottleneck cfg
      | kAtt <= 2 && kOwn >= 3 -> negate (acBottleneck cfg)
      | otherwise -> case axD ax own of
          Just d -> negate (100 * abs (d - acTarget cfg))
          Nothing -> 0
  where
    sealed = axSealed ax
    own = ownGoal pl
    att = attacks pl
    half = acSealed cfg `div` 2
    kOwn = axK ax own
    kAtt = axK ax att

-- | The guard on a child whose sealed goals are known: nobody scores in a
-- sealed goal, so only an open one needs the check.
accessConcedes :: Sealed -> B.Position -> Bool
accessConcedes sealed q
  | isSealed sealed (attacks (B.toMove q)) = False
  | otherwise = concedes q

-- | The moves @ab-access@ searches at a node, for the player to move (R1,
-- R2): ordered by 'accessScore' from the mover's view, a child that seals
-- the goal the mover attacks last; then as 'searchMoves': a winning move
-- alone, the guard before the 12-move beam. Each comes with its goal
-- access, for the subtree (R3) and the leaf.
accessMoves :: AccessConfig -> Sealed -> B.Position -> [(Move, (Access, B.Position))]
accessMoves cfg sealed p =
  let me = B.toMove p
      att = attacks me
      scored =
        [ (sealsAtt, Down (accessScore cfg ax me q), (m, (ax, q)))
        | (m, q) <- completeMoves p
        , let ax = accessAfter sealed q
              sealsAtt = not (isSealed sealed att) && isSealed (axSealed ax) att
        ]
      ms = [x | (_, _, x) <- sortOn (\(a, b, _) -> (a, b)) scored]
      wins = [x | x@(_, (_, q)) <- ms, fmap winner (B.ending q) == Just me]
      open = [x | x@(_, (_, q)) <- ms, B.ending q == Nothing]
      safe = case [x | x@(_, (ax, q)) <- open, not (accessConcedes (axSealed ax) q)] of
        [] -> open
        xs -> xs
   in case (wins, open) of
        (w : _, _) -> [w]
        ([], []) -> take 1 ms
        ([], _) -> take beamWidth safe

-- | Alpha-beta for @ab-access@, valued from the root player's view; the
-- code of 'alphaBeta' with the goal access passed down (R3) and the guard
-- always on (E6).
accessAlphaBeta :: AccessConfig -> Player -> Int -> Int -> Int -> Int -> Access -> B.Position -> Int
accessAlphaBeta cfg root depth ply alpha beta ax p
  | Just e <- B.ending p = if winner e == root then winScore - ply else ply - winScore
  | depth == 0 =
      if accessConcedes (axSealed ax) p
        then if B.toMove p == root then winScore - (ply + 1) else ply + 1 - winScore
        else accessScore cfg ax root p
  | B.toMove p == root = maxLoop alpha (map snd (accessMoves cfg (axSealed ax) p)) (negate winScore - 1)
  | otherwise = minLoop beta (map snd (accessMoves cfg (axSealed ax) p)) (winScore + 1)
  where
    child a b (ax', q) = accessAlphaBeta cfg root (depth - 1) (ply + 1) a b ax' q
    maxLoop _ [] best = best
    maxLoop a (q : qs) best =
      let v = child a beta q
          best' = max best v
          a' = max a v
       in if a' >= beta then best' else maxLoop a' qs best'
    minLoop _ [] best = best
    minLoop b (q : qs) best =
      let v = child alpha b q
          best' = min best v
          b' = min b v
       in if alpha >= b' then best' else minLoop b' qs best'

chooseAccess :: AccessConfig -> Int -> SMGen -> B.Position -> Maybe Move
chooseAccess cfg depth g p = case accessMoves cfg sealed0 p of
  [] -> Nothing
  ms ->
    let scored = go (negate winScore - 1) ms []
        best = maximum (map fst scored)
        top = [m | (v, m) <- scored, v == best]
        (i, _) = nextInt64 g
     in Just (top !! modLen i top)
  where
    me = B.toMove p
    sealed0 = axSealed (accessAfter (False, False) p)
    go _ [] acc = reverse acc
    go a ((m, (ax, q)) : rest) acc =
      let v = accessAlphaBeta cfg me (depth - 1) 1 (a - 1) (winScore + 1) ax q
       in go (max a v) rest ((v, m) : acc)

-- The learned evaluation (E29) ---------------------------------------------------------

-- | The evaluation of @search-moves@ (#206) and @search-moveq@ (#209) from one player's view: a
-- finished game is +-'winScore', otherwise 'MF.movesScore' for the side to
-- move, negated for the other player.
movesEval :: MF.MovesWeights -> Player -> B.Position -> Int
movesEval w pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing -> let v = MF.movesScore w p in if pl == B.toMove p then v else negate v

-- | The learned evaluation from one player's view (spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, M1, M2, I1): a game over is
-- +-'winScore'; otherwise the model's score for the side to move
-- ('L.modelScore', within +-100 000), negated for the other player.
learnedEval :: L.Model -> Player -> B.Position -> Int
learnedEval m pl p = case B.ending p of
  Just e
    | winner e == pl -> winScore
    | otherwise -> negate winScore
  Nothing -> let v = L.modelScore m p in if pl == B.toMove p then v else negate v
