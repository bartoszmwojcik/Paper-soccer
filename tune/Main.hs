-- | @bot-tune@: the offline measurement tool for the bot (E06). Not shipped
-- with the server. A thin command line over "PaperSoccer.Ladder".
--
-- > bot-tune ladder [--size 10x8] [--seeds N] [LEVEL ...]
-- > bot-tune match A B [--size 10x8] [--seeds N] [--first S] [--timed]
-- > bot-tune mine [--size 10x8] [--seeds N] [--game FILE ...] [LEVEL ...]
-- > bot-tune fit [--size 10x8] [--seeds N] [LEVEL]
-- > bot-tune verify FILE
-- > bot-tune tactics FILE [LEVEL ...]
-- > bot-tune access [--size 10x8] [--seeds N]
-- > bot-tune trace A B [--size 10x8] [--seeds N]
-- > bot-tune tournament OUT.csv [--size 10x8] [--first S] [--seeds N] [--with ID] [--timed] [--random R] [--empty] [--jitter J] LEVEL ...
-- > bot-tune agree OUT.csv FILE.csv --who ID --deep LEVEL --kmax K [--first S] [--seeds N] [--empty] [--jitter J] [--random R] [--size 10x8]
-- > bot-tune blindspots OUT.csv FILE.csv --who ID --deep LEVEL --last K [--first S] [--seeds N] [--empty] [--jitter J] [--random R] [--size 10x8]
-- > bot-tune elo FILE.csv ... [--anchor ID] [--boot N] [--clusters FILE]
-- > bot-tune starts OUT.csv --random R [--first S] [--seeds N] [--size 10x8]
-- > bot-tune selfplay OUT.csv.gz --model FILE --nodes N [--first S] [--seeds K] [--random R] [--size 10x8]
-- > bot-tune model OUT.json [--weights zero|e08]
-- > bot-tune leafcost [--seeds N] [--nodes N] [--model FILE ...]
-- > bot-tune matrixrows OUT.csv.gz --model FILE --nodes N [--first S] [--seeds K] [--random R]
-- > bot-tune matrixcost [--seeds N]
-- > bot-tune moverows OUT.csv.gz --model FILE --nodes N [--first S] [--seeds K] [--random R]
-- > bot-tune playouts OUT.csv --model FILE --nodes N --random R --positions FILE [--seeds M] [--eps E] [--arms N]
-- > bot-tune score OUT.csv --model FILE (--nodes N | --static) --positions FILE --replay-model FILE --replay-nodes N [--random R] [--arms N]
-- > bot-tune botrows OUT.csv GAMES.csv ... --model FILE --nodes N [--random R]
-- > bot-tune endings OUT.csv FILE.csv [--loser ID] [--random R] [--size 10x8]
-- > bot-tune from-positions OUT.csv FILE.csv --loser ID --losses N --ks K,K,... --games G --jitter J [--random R] [--size 10x8]
-- > bot-tune corpus OUT.csv FILE.csv [--games G] [--count N] [--kmax K] [--draw S] [--size 10x8]
-- > bot-tune bench CORPUS --with LEVEL [--out FILE] [--check REF] [--jobs P]
-- > bot-tune book-humans OUT DIR ...
-- > bot-tune grade-games OUT DIR ... [--count N] [--exclude FILE]
-- > bot-tune grade OUT.csv GAMES --model FILE --nodes N [--times FILE] [--scheme 1|1b|2]
-- > bot-tune book-frontier OUT --layer J [--prev FILE] [--book FILE] [--replies L,L,...] [--jitter-seeds K] [--jitter J] [--humans FILE] [--min-human N] [--min-weight P] [--exhaustive E] [--sample N] [--draw S]
-- > bot-tune book-frontier-merge OUT FILE ... [--min-weight P]
-- > bot-tune book-entries OUT POSITIONS --nodes N [--range A-B] [--with BASE]
-- > bot-tune book-pack OUT.book ENTRIES ...
-- > bot-tune book-verify BOOK POSITIONS ... [--count K] [--draw S]
-- > bot-tune book-coverage BOOK [FILE.csv --who ID [--empty] [--random R] [--jitter J] [--first S] [--seeds N]] [--humans FILE]
--
-- The @book-*@ commands build level 5's opening book (E50-S02, issue #268,
-- "PaperSoccer.Book", @docs/engine.md@, "The opening book of level 5") in
-- layers: @book-frontier@ lists the positions where level 5 is to move at
-- its own move J (either seat, from the empty board), from the book of the
-- layers before; @book-entries@ searches a line range of them at a node
-- budget, the shardable job (the same output on any host); @book-pack@ joins
-- entries files into a book; @book-verify@ searches a sample again;
-- @book-coverage@ measures how often games hit the book; @book-humans@
-- extracts people's games from the server's records (level, seat, size and
-- moves only). A tournament player @SEARCH+book:FILE@ plays the book.
--
-- Every command that takes levels also takes @search-learned:N\@FILE@: the
-- search at N nodes with the learned model in FILE at its leaves (E29, spec
-- @.ai/specs/2026-12-01-learned-eval-bot.md@, I2). Without @\@FILE@ it is the
-- release model, compiled in from "PaperSoccer.Learned.Release" (written by
-- @learn/export.py@). A file that does not
-- load, or whose feature list differs from this build's, stops the run.
-- @selfplay@ plays the model against itself ("PaperSoccer.SelfPlay", S1):
-- the seeded opening, R random complete moves (default 2), then the search;
-- one training row per position after the random moves, appended per game
-- to a gzip CSV with an index next to it (@OUT.index.csv@), so an
-- interrupted run resumes. Use @+RTS -N3@ on a machine that also serves
-- the app (Q7). @model@ writes a model file: zero weights (the loop's start,
-- S4) or the fitted E08 weights mapped to the model (for measuring, M1).
-- @leafcost@ is measurement M2 (F4): the search at @--nodes@ (default
-- 200 000) with each leaf evaluation, on one core, over the same positions
-- (every 8th complete move of @--seeds@ games of @search:2000@ against
-- itself), and each evaluation alone per call; the models of @--model@
-- (default zero weights) against @accessEval@ and the trap-aware one.
-- @matrixrows@ replays the games of @selfplay@ with the same arguments and
-- writes each row with the node matrix after it (the ball's index and the
-- 99 values, from the side to move's view, "PaperSoccer.NodeMatrix"): the
-- offline comparison of
-- @.ai/specs/research/2026-12-11-node-matrix-offline-comparison/@. Its
-- leading columns are exactly the rows of @selfplay@. @matrixcost@ times,
-- per call on one core, today's leaf (the features and the E34 MLP) against
-- the leaf a matrix model would need (the node matrix, the two goal-access
-- searches and a dense first layer of 64 or 128 units), over the positions
-- of @leafcost@. @moverows@ does the same as @matrixrows@ for the six
-- features of issue #206 ("PaperSoccer.MoveFeatures"): k capped at 5, the
-- distances in moves and in passes per goal, the reachable free points
-- (research note @.ai/specs/research/2026-12-12-move-distance-features/@),
-- and the free points of the whole field, @n@ of #209's @q = m / n@
-- (@.ai/specs/research/2026-12-13-relative-distance-m-over-n/@).
-- The level @search-moves:N@ plays the hand-made weights on those features,
-- @search-moves:N\@FILE@ the weights of a file of
-- @learn/move_features.py@; @search-moveq:N@ and @search-moveq:N\@FILE@ the
-- same on #209's set NQ. @playouts@ asks whether an early position decides the game
-- (the same note): each line @seed,k,group@ of @--positions@ names the
-- position before the k-th searched move of that self-play game (replayed
-- with the model, @--nodes@ and @--random@), and @--seeds M@ (default 10)
-- playouts follow per arm ('PaperSoccer.SelfPlay.playout': the level's
-- first move, or one fixed random first move that does not lose at once),
-- each move random with probability @--eps@ (default 0.1). One CSV line per
-- playout, appended per position; positions already in OUT are skipped.
-- @score@ is the teacher of the search-score labels (#217, brief
-- @.ai/specs/briefs/2026-12-13-search-score-labels.md@): each line of
-- @--positions@ (the format of @playouts@; the games replayed with
-- @--replay-model@ at @--replay-nodes@ and @--random@) gets one row with
-- the root score of the search of @--model@ at @--nodes@, from the side to
-- move's view, @sigmoid(score / 1000)@ (exactly 1 or 0 for a forced win or
-- loss), whether it is forced, and the nodes searched
-- ('PaperSoccer.SelfPlay.scorePosition'). Each position is searched with an
-- empty transposition table, so a row does not depend on the other
-- positions or their order. Every line is checked and every game replayed
-- before any search, and OUT is written whole at the end (through a
-- temporary file), so a failed run leaves no partial file.
-- @--arms N@ (#231, step 1 of the search-score follow-up): @playouts@ plays
-- the bot's first move and N - 1 random safe ones per position
-- ('PaperSoccer.SelfPlay.armChildren'; arms @BotFirst@, @RandomFirst@,
-- @Random2@, …), and @score@ scores each of those children instead of the
-- position, from the position's mover's view. Without it both write what
-- they wrote before. @score --static@ is the model's leaf evaluation with
-- no search. A resumed @playouts@ file whose arms are not this run's stops
-- before anything is written.
-- @grade-games@ and @grade@ are the training-mode grading experiment
-- (step 1, brief
-- @.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md@,
-- "PaperSoccer.Grading"): @grade-games@ writes the games file from the
-- server's records (every person's game, then stored matches of
-- @ab-phase:4@ against @search-learned-mlp@ up to @--count@, default 30);
-- @grade@ grades every move of those games at one node budget and writes
-- the rows whole at the end, the timings per game to @--times@.
-- @endings@ (E47, #240: the control probe of @learn/loop.py@) replays the
-- decided games of a tournament file (with @--loser ID@ only those ID lost)
-- from their levels and seeds, at @--random R@ as they were played (by
-- counts, never @--timed@), checks that each gives its row's winner and
-- length, and writes one row per game: how it ended (@goal@, @own-goal@,
-- @stuck@), the ball's point and @loser_rows@, the rows between the ball and
-- the loser's own goal line (0 on that line, -1 in that goal). OUT is
-- written whole at the end, through a temporary file.
-- @from-positions@ (measurement 2b of
-- @.ai/specs/research/2026-12-14-where-it08-loses/@,
-- "PaperSoccer.FromPositions") takes the first N games ID lost in a
-- tournament file (either seat, by seed, the degenerate seeds of @elo@ left
-- out), replays each from its levels and seed (stopping on a replay that
-- differs from its row), and from its position after each k of @--ks@
-- complete moves (k = 0: after the opening; only while the game runs) plays
-- G games of the same two levels in the same seats, each move's node budget
-- drawn uniformly within ±J of the mover's nominal budget from a seed per
-- game and move (search levels only). One row per game,
-- @a,b,seed,k,game,result,moves@: the result for ID (1, 0, 0.5 when cut off
-- at 300 moves) and the moves played from the position. A point's G rows
-- are appended together when its last game ends; points already in OUT are
-- skipped.
--
-- @corpus@ and @bench@ (E48-S01, #253; brief
-- @.ai/specs/briefs/2026-12-15-faster-search.md@, phase 1;
-- "PaperSoccer.Bench") measure the search's node rate on fixed positions.
-- @corpus@ draws them once from a tournament file (by node count, no random
-- moves): G games (default 100) of the decided ones (degenerate seeds left
-- out), drawn with the seed S (default 20261215), replayed and checked
-- against their rows; of their positions up to K complete moves (default
-- 55) where the search searches (more than one move, none that scores at
-- once), N (default 300) drawn uniformly, so the phases keep their shares.
-- Each is written as the passes from the empty board with its hash, so the
-- file stands alone; OUT is written whole at the end. @bench@ searches every
-- position of CORPUS at LEVEL's node budget (the search of @chooseMove@, one
-- position at a time, a fresh table each), prints the node rate per
-- position and overall (median per position, total nodes over total
-- time), and writes the identity of each search, @id,move,score,depth,nodes@,
-- with an FNV-1a checksum of them, to @--out FILE@; @--check REF@ compares
-- them with a reference file of the same form and fails on any difference.
-- @--jobs P@ (E48-S02, #254) runs P such searches of the whole corpus at once
-- in the one process, each in its own thread from its own start
-- ('PaperSoccer.Bench.jobOrder'): the server plays several games at once,
-- one search per move, so a runtime setting is also judged by the node rate
-- each game gets then. It prints each job's node rate and checksum, the
-- throughput (all nodes over the wall time), and fails unless every job's
-- results agree; @--out@ and @--check@ use them.
--
-- @botrows@ (#234, E44-S02, research note @.ai/specs/research/2026-12-13-a-more/@)
-- replays the games of tournament files from their levels and seeds
-- ('PaperSoccer.SelfPlay.replayTournament'; @--random R@ as the file was
-- played, default 0) and writes one row per position where a bot moved, its
-- 15 features and the search score of @--model@ at @--nodes@ as the label
-- ('PaperSoccer.SelfPlay.botRows'). A replayed winner or length that differs
-- from the stored row stops the run. Games run on every core; each game's
-- rows are appended when it is done and its key then goes to @OUT.done@, so
-- an interrupted run resumes.
-- A LEVEL is a level id (@ab2@, @mcts@, …) or ad hoc: @ab:D@, @mcts:N@, and
-- the offline retreat experiment @ab-retreat:D@, @mcts-retreat:N@ (@match@
-- then also prints how many of the guard's checks hit its cap), and the
-- candidates @ab-phase:D@ and @ab-retreat-safe:D@ (E17, E18; @match@ prints
-- the stuck-trap filter's capped checks too). @match@ also splits the
-- results by game length.
-- @match --first S@ plays seeds S to S + N - 1, so a longer series can
-- extend a shorter one without replaying it (E19).
-- @tournament@ plays a resumable round robin into a CSV file
-- ("PaperSoccer.Tournament", E24): every pair of the levels (only those with
-- @--with ID@) on each seed in both argument orders, one row per game appended
-- as soon as it ends; games already in the file are skipped. @elo@ reads such
-- files ("PaperSoccer.TournamentElo"): the Bradley-Terry fit with bootstrap
-- intervals over seeds, the win matrix and χ², time per move and the score by
-- game length. It only reads ids, so they need not be levels of this build.
-- Games run on every core (@+RTS -N@ is the default). @--timed@ plays the
-- search levels under their time limit, as the server does, instead of at
-- their node budget (@match@, @tournament@). A file of @tournament@ does not
-- record which, so a clock series gets a file of its own.
-- @tournament --empty@ starts every game from the empty board, as the
-- server's games start, and @--jitter J@ draws each move's node budget within
-- ±J of the nominal from a seed per game and move; a level
-- @SEARCH+open:K:N1@ searches N1 nodes for its own first K moves
-- ("PaperSoccer.OpeningMatch", E50-S01). A rerun gives the same games, and
-- the file is an ordinary tournament file for @elo@. @agree@ replays one
-- level's games of such a file and searches each distinct position where it
-- moves before complete move K again, at its own budget and at a deeper one:
-- the move-agreement diagnostic of
-- @.ai/specs/research/2026-12-15-opening-ceiling/@. @--empty --random R@
-- starts each game from the empty board with R seeded random complete moves,
-- so that games differ from the start (E50-S01b); @starts@ lists those starts
-- and their clusters (a start and its mirror image), and @elo --clusters@
-- adds the bootstrap over clusters of seeds.
-- Any search level may end in @+lmr:off@ (no late-move reductions) and
-- @+order:leaf@ (moves inside the search ordered by the level's leaf
-- evaluation instead of the old one), E49-S02 ('PaperSoccer.SelfPlay.searchModifiers'):
-- @search-learned-mlp:500000+lmr:off@. @blindspots@ (E49-S02, research
-- note @.ai/specs/research/2026-12-20-move-order-lmr/@) replays the games
-- ID lost in a tournament file and probes ID's last K moves of each
-- ("PaperSoccer.BlindSpots"): the search again at the budget it had, its
-- depth and whether its first iteration dropped the leaf threat check, the
-- deeper LEVEL's move, and where they differ, LEVEL's value and best reply
-- after ID's move, the ranks of that reply and of LEVEL's move in the old
-- score's move order, and ID's move with each modifier. OUT is written
-- whole at the end, through a temporary file.
module Main (main) where

import Control.Exception qualified as X
import Control.Monad (forM, forM_, unless, when)
import Data.Map.Strict qualified as Map
import Data.Set qualified as Set
import Data.IORef (newIORef, readIORef, writeIORef)
import Data.List (nubBy, sortOn)
import Data.Maybe (fromMaybe, isJust)
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), SearchEval (..), accessEval, defaultAccess, chooseMove, chooseMoveTimed, levelById, completeMoves, guardCap, guardCheck, levels, searchOptions)
import PaperSoccer.Bot (trapCheck, trapRootCap)
import PaperSoccer.Eval (fittedWeights, handWeights, weightList)
import PaperSoccer.Features (featureVector)
import PaperSoccer.Learned (mkLayer, modelScore, readModel, weightsModel, writeModel, zeroModel)
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.NodeMatrix (denseLeaf, matrixInputCount, matrixInputs, orientedBall, orientedMatrix)
import PaperSoccer.SelfPlay (SelfPlayGame (..), Replayed (..), botRows, botRowsHeader, checkReplay, replayTournament, armChildren, armName, armScoreHeader, armsOf, isControlSeed, learnedLevel, matrixConfig, matrixGame, moveConfig, moveGame, playoutFrom, renderScore, runMoveRows, resolveLevel, runMatrixRows, runSelfPlay, scoreChild, scoreHeader, scorePosition, selfPlayConfig, selfPlayGame, selfPlayTrace, staticScore)
import Data.List (intercalate)
import System.Directory (doesFileExist, renameFile)
import Data.Vector.Unboxed qualified as VU
import System.Random.SplitMix (mkSMGen, nextDouble)
import Control.Concurrent (forkIO, getNumCapabilities)
import PaperSoccer.Ladder
import PaperSoccer.Search qualified as S
import PaperSoccer.Tournament (Row (..), TimedGame (..), parseRows, playClockedR, playFinalR, playTimedR, runTournament, tournamentPlan)
import PaperSoccer.Tournament qualified as T
import Control.Concurrent.MVar (modifyMVar, newEmptyMVar, newMVar, putMVar, takeMVar, withMVar)
import PaperSoccer.TournamentElo (eloReportClustered)
import PaperSoccer.FromPositions (canJitter, lostGames, playOnJittered, runFromPositions)
import PaperSoccer.OpeningMatch (Budget (..), Start (..), Step (..), agreementHeader, budgetLevel, checkTrace, gameIndex, jitteredTrace, ownPositions, playClockedFrom, playJittered, randomStart, renderMove, resolveBudget, startCluster, uniquePositions)
import PaperSoccer.BlindSpots (lastOwnSteps, probe, probeHeader, renderProbe)
import PaperSoccer.Bench (CorpusEntry (..), PoolEntry (..), benchSearch, checksum, fnv1a64, compareResults, decidedGames, drawCorpus, drawGames, gamePasses, jobOrder, median, parseCorpus, parseResults, phaseShares, poolOf, renderCorpus, renderResults, resultOf, spentNodes)
import System.Environment (getArgs)
import PaperSoccer.Book
import PaperSoccer.Sha256 (sha256Hex)
import PaperSoccer.Grading qualified as G
import Data.ByteString.Char8 qualified as BC
import PaperSoccer.Server (bookThinker)
import PaperSoccer.FromPositions (jitterLevel)
import PaperSoccer.Bot (Move)
import Data.Bits (xor)
import Data.Word (Word64)
import Data.List (isPrefixOf, isSuffixOf)
import Data.Maybe (isNothing)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import System.Directory (listDirectory)
import System.FilePath ((</>))
import System.Random.SplitMix (nextWord64)
import System.Exit (exitFailure)
import System.IO (hFlush, hPutStrLn, stderr, stdout)
import Text.Printf (printf)
import System.FilePath (takeBaseName)
import Text.Read (readMaybe)

data Opts = Opts
  { oSize :: Size
  , oSeeds :: Int
  , oFirst :: Int
  -- ^ @match@'s first seed (@--first@, default 1): seeds @first .. first + N - 1@
  , oGames :: [FilePath]
  , oTimed :: Bool
  , oWith :: Maybe String
  -- ^ @tournament --with ID@: only the pairs containing @ID@
  , oAnchor :: Maybe String
  -- ^ @elo --anchor ID@: the bot at Elo 0
  , oBoot :: Int
  -- ^ @elo --boot N@: bootstrap resamples (default 1000)
  , oModel :: Maybe FilePath
  -- ^ @selfplay --model FILE@
  , oModels :: [FilePath]
  -- ^ every @--model@, in order (@leafcost@)
  , oNodes :: Maybe Int
  -- ^ @--nodes N@: @selfplay@ (default 2000), @leafcost@ (default 200 000)
  , oRandom :: Maybe Int
  -- ^ @--random R@: @selfplay@ (default 2, Q6), @tournament@ (default 0, E34 J1)
  , oEps :: Double
  -- ^ @playouts --eps E@ (default 0.1)
  , oPositions :: Maybe FilePath
  -- ^ @playouts --positions FILE@
  , oReplayModel :: Maybe FilePath
  -- ^ @score --replay-model FILE@: the model that played the games
  , oReplayNodes :: Maybe Int
  -- ^ @score --replay-nodes N@
  , oWeights :: String
  -- ^ @model --weights zero|e08@ (default zero)
  , oArms :: Maybe Int
  -- ^ @playouts --arms N@, @score --arms N@ (#231): the bot's first move and
  -- N - 1 random ones per position
  , oStatic :: Bool
  -- ^ @score --static@: the model's leaf evaluation, no search
  , oLoser :: Maybe String
  -- ^ @endings --loser ID@: only the games ID lost; @from-positions@: the level of interest
  , oLosses :: Maybe Int
  -- ^ @from-positions --losses N@: the first N games ID lost
  , oKs :: Maybe [Int]
  -- ^ @from-positions --ks K,K,...@: the points, in complete moves
  , oPlays :: Maybe Int
  -- ^ @from-positions --games G@: games per point
  , oJitter :: Maybe Double
  -- ^ @from-positions --jitter J@: each move's node budget within ±J of the nominal
  , oCount :: Maybe Int
  -- ^ @corpus --count N@: positions in the corpus (default 300)
  , oKmax :: Maybe Int
  -- ^ @corpus --kmax K@: the last complete move drawn from (default 55)
  , oDraw :: Maybe Int
  -- ^ @corpus --draw S@: the seed of the draw (default 20261215)
  , oOut :: Maybe FilePath
  -- ^ @bench --out FILE@: the result file
  , oCheck :: Maybe FilePath
  -- ^ @bench --check REF@: the reference result file
  , oJobs :: Int
  -- ^ @bench --jobs P@: searches at once in the one process (default 1)
  , oEmpty :: Bool
  -- ^ @tournament --empty@, @agree --empty@: games from the empty board, no opening passes (E50-S01)
  , oWho :: Maybe String
  -- ^ @agree --who ID@: the level whose positions are searched again
  , oDeep :: Maybe String
  -- ^ @agree --deep LEVEL@: the deeper search compared with ID's
  , oClusters :: Maybe FilePath
  -- ^ @elo --clusters FILE@: a cluster label per seed (a file of @starts@), for a second interval over clusters (E50-S01b)
  , oLast :: Maybe Int
  -- ^ @blindspots --last K@: the loser's last K moves of each lost game (E49-S02)
  , oLayer :: Maybe Int
  -- ^ @book-frontier --layer J@: level 5's own move J (1 to 10)
  , oPrev :: Maybe FilePath
  -- ^ @book-frontier --prev FILE@: the positions file of layer J - 1
  , oBook :: Maybe FilePath
  -- ^ @book-frontier --book FILE@: the book so far
  , oReplies :: Maybe [String]
  -- ^ @book-frontier --replies L,L,...@: the opponent levels whose replies are expanded
  , oJitterSeeds :: Maybe Int
  -- ^ @book-frontier --jitter-seeds K@: jitter draws per level and position (default 3)
  , oHumans :: Maybe FilePath
  -- ^ @book-frontier --humans FILE@, @book-coverage --humans FILE@: the people's games (a file of @book-humans@)
  , oMinHuman :: Maybe Int
  -- ^ @book-frontier --min-human N@: a reply people played in fewer than N games is not expanded (default 1)
  , oExhaustive :: Maybe Int
  -- ^ @book-frontier --exhaustive E@: every move of the first E plies (default 2)
  , oSample :: Maybe Int
  -- ^ @book-frontier --sample N@: expand only N positions per ply, drawn with --draw (for estimates)
  , oMinWeight :: Maybe Double
  -- ^ @book-frontier --min-weight P@: a line whose weight falls under P is not followed (default 0: no cut)
  , oRange :: Maybe (Int, Int)
  -- ^ @book-entries --range A-B@: lines A to B of the positions file (1-based, both included)
  , oTimes :: Maybe FilePath
  -- ^ @grade --times FILE@: the timings per game
  , oScheme :: Maybe G.Scheme
  -- ^ @grade --scheme 1|1b|2@: the grading (default 1, step 1 as measured; 2 the comparison of #400)
  , oExclude :: Maybe FilePath
  -- ^ @grade-games --exclude FILE@: games of an earlier games file are left out
  , oNoLadder :: Bool
  -- ^ @grade --no-ladder@: no rungs (the browser's grading): no weaker bot runs, nothing is brilliant
  , oEvals :: Maybe FilePath
  -- ^ @grade --evals FILE@: each graded position's evaluation as the browser engine's Eval JSON
  , oRest :: [String]
  }

-- | The random complete moves of @selfplay@ (default 2, Q6).
selfRandom :: Opts -> Int
selfRandom = fromMaybe 2 . oRandom

parseOpts :: [String] -> Either String Opts
parseOpts = go (Opts Size10x8 10 1 [] False Nothing Nothing 1000 Nothing [] Nothing Nothing 0.1 Nothing Nothing Nothing "zero" Nothing False Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing 1 False Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing Nothing False Nothing [])
  where
    go o [] = Right o {oRest = reverse (oRest o)}
    go o ("--size" : v : r) | Just s <- parseSize v = go o {oSize = s} r
    go o ("--seeds" : v : r) | Just n <- readMaybe v = go o {oSeeds = n} r
    go o ("--first" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oFirst = n} r
    go o ("--game" : v : r) = go o {oGames = oGames o <> [v]} r
    go o ("--timed" : r) = go o {oTimed = True} r
    go o ("--with" : v : r) = go o {oWith = Just v} r
    go o ("--anchor" : v : r) = go o {oAnchor = Just v} r
    go o ("--boot" : v : r) | Just n <- readMaybe v, n >= 0 = go o {oBoot = n} r
    go o ("--model" : v : r) = go o {oModel = Just v, oModels = oModels o <> [v]} r
    go o ("--nodes" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oNodes = Just n} r
    go o ("--random" : v : r) | Just n <- readMaybe v, n >= 0 = go o {oRandom = Just n} r
    go o ("--eps" : v : r) | Just e <- readMaybe v, e >= 0, e <= 1 = go o {oEps = e} r
    go o ("--positions" : v : r) = go o {oPositions = Just v} r
    go o ("--replay-model" : v : r) = go o {oReplayModel = Just v} r
    go o ("--replay-nodes" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oReplayNodes = Just n} r
    go o ("--weights" : v : r) | v `elem` ["zero", "e08"] = go o {oWeights = v} r
    go o ("--arms" : v : r) = case readMaybe v of
      Just n | n >= 2, n <= 64 -> go o {oArms = Just n} r
      _ -> Left ("--arms needs a whole number of arms from 2 to 64 (the bot's move and N - 1 random ones), got " <> show v)
    go o ("--static" : r) = go o {oStatic = True} r
    go o ("--loser" : v : r) = go o {oLoser = Just v} r
    go o ("--losses" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oLosses = Just n} r
    go o ("--ks" : v : r) = case mapM readMaybe (splitComma v) of
      Just ks@(_ : _) | all (\k -> k >= 0 && k <= 300) ks -> go o {oKs = Just ks} r
      _ -> Left ("--ks needs complete-move counts from 0 to 300 separated by commas, got " <> show v)
    go o ("--games" : v : r) = case readMaybe v of
      Just n | n >= 1, n <= 1000 -> go o {oPlays = Just n} r
      _ -> Left ("--games needs a whole number of games per point from 1 to 1000, got " <> show v)
    go o ("--jitter" : v : r) = case readMaybe v of
      Just j | j >= 0, j < 1 -> go o {oJitter = Just j} r
      _ -> Left ("--jitter needs a fraction from 0 to below 1 (0.15: within 15% of the node budget), got " <> show v)
    go o ("--count" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oCount = Just n} r
    go o ("--kmax" : v : r) | Just n <- readMaybe v, n >= 0, n <= 300 = go o {oKmax = Just n} r
    go o ("--draw" : v : r) | Just n <- readMaybe v, n >= 0 = go o {oDraw = Just n} r
    go o ("--out" : v : r) = go o {oOut = Just v} r
    go o ("--check" : v : r) = go o {oCheck = Just v} r
    go o ("--jobs" : v : r) = case readMaybe v of
      Just n | n >= 1, n <= 64 -> go o {oJobs = n} r
      _ -> Left ("--jobs needs a whole number of simultaneous searches from 1 to 64, got " <> show v)
    go o ("--empty" : r) = go o {oEmpty = True} r
    go o ("--who" : v : r) = go o {oWho = Just v} r
    go o ("--deep" : v : r) = go o {oDeep = Just v} r
    go o ("--clusters" : v : r) = go o {oClusters = Just v} r
    go o ("--last" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oLast = Just n} r
    go o ("--layer" : v : r) | Just n <- readMaybe v, n >= 1, n <= 10 = go o {oLayer = Just n} r
    go o ("--prev" : v : r) = go o {oPrev = Just v} r
    go o ("--book" : v : r) = go o {oBook = Just v} r
    go o ("--replies" : v : r) = go o {oReplies = Just (filter (not . null) (splitComma v))} r
    go o ("--jitter-seeds" : v : r) | Just n <- readMaybe v, n >= 1, n <= 999 = go o {oJitterSeeds = Just n} r
    go o ("--humans" : v : r) = go o {oHumans = Just v} r
    go o ("--min-human" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oMinHuman = Just n} r
    go o ("--exhaustive" : v : r) | Just n <- readMaybe v, n >= 0, n <= 3 = go o {oExhaustive = Just n} r
    go o ("--min-weight" : v : r) | Just w <- readMaybe v, w >= 0, w <= 1 = go o {oMinWeight = Just w} r
    go o ("--sample" : v : r) | Just n <- readMaybe v, n >= 1 = go o {oSample = Just n} r
    go o ("--times" : v : r) = go o {oTimes = Just v} r
    go o ("--scheme" : v : r) = case G.parseScheme v of
      Just x -> go o {oScheme = Just x} r
      Nothing -> Left ("--scheme needs 1 (step 1), 1b (step 1b) or 2 (#400), got " <> show v)
    go o ("--exclude" : v : r) = go o {oExclude = Just v} r
    go o ("--no-ladder" : r) = go o {oNoLadder = True} r
    go o ("--evals" : v : r) = go o {oEvals = Just v} r
    go o ("--range" : v : r) = case break (== '-') v of
      (a, '-' : b) | Just x <- readMaybe a, Just y <- readMaybe b, x >= 1, y >= x -> go o {oRange = Just (x, y)} r
      _ -> Left ("--range needs A-B, lines A to B of the positions file (1-based, both included), got " <> show v)
    go _ (('-' : '-' : x) : _) = Left ("unknown or incomplete option --" <> x)
    go o (x : r) = go o {oRest = x : oRest o} r

usage :: String
usage =
  unlines
    [ "usage: bot-tune ladder [--size 10x8] [--seeds N] [LEVEL ...]"
    , "       bot-tune match A B [--size 10x8] [--seeds N] [--first S] [--timed]"
    , "       bot-tune mine [--size 10x8] [--seeds N] [--game FILE ...] [LEVEL ...]"
    , "       bot-tune fit [--size 10x8] [--seeds N] [LEVEL]   (self-play with LEVEL, default search-hand:20000)"
    , "       bot-tune solve FILE CAP     (the endgame solver on positions along the suite's games)"
    , "       bot-tune verify FILE"
    , "       bot-tune tactics FILE [LEVEL ...]"
    , "       bot-tune access [--size 10x8] [--seeds N]   (micro-benchmark of the goal-access primitives, P4)"
    , "       bot-tune trace A B [--size 10x8] [--seeds N]   (match, plus which goal got sealed first, T3)"
    , "       bot-tune tournament OUT.csv [--size 10x8] [--first S] [--seeds N] [--with ID] [--timed] [--random R] LEVEL ...   (resumable round robin, CSV; --random R complete moves after the seeded opening, default 0 for tournaments)"
    , "       bot-tune tournament OUT.csv ... --empty [--random R] [--jitter J] LEVEL ...   (E50-S01: games from the empty board, no opening passes; with --random R (E50-S01b) the first R complete moves are uniformly random, drawn from the seed, the same for both games of a seed; --jitter J: each move's node budget within +-J of the nominal, drawn from a seed per game and move, so a rerun gives the same games; the file does not record these flags, so resume a file only with the flags it was started with)"
    , "       bot-tune agree OUT.csv FILE.csv --who ID --deep LEVEL --kmax K [--first S] [--seeds N] [--empty] [--jitter J] [--random R]   (replays ID's games of a tournament file on seeds S .. S+N-1 with the file's --empty/--jitter/--random; each distinct position where ID moves before complete move K searched by ID (nominal budget) and by LEVEL: k,hash,count,plain,deep,same, and the share that differ by k)"
    , "       bot-tune blindspots OUT.csv FILE.csv --who ID --deep LEVEL --last K [--first S] [--seeds N] [--empty] [--jitter J] [--random R]   (E49-S02: replays the games ID lost in a tournament file on seeds S .. S+N-1 with the file's --empty/--jitter/--random; ID's last K moves of each searched again at the budget it had, by LEVEL, and, where LEVEL's move differs, LEVEL after ID's move and ID with +lmr:off and +order:leaf: one row per position, see PaperSoccer.BlindSpots)"
    , "       bot-tune elo FILE.csv ... [--anchor ID] [--boot N] [--clusters FILE]   (Elo from tournament files, bootstrap over seeds; with --clusters, a file of starts, also the bootstrap over clusters of seeds)"
    , "       bot-tune starts OUT.csv --random R [--first S] [--seeds N]   (E50-S01b: each seed's R random complete moves from the empty board, as tournament --empty --random R plays them, and its cluster (the start or its mirror image): seed,moves,cluster)"
    , "       bot-tune selfplay OUT.csv.gz --model FILE --nodes N [--first S] [--seeds K] [--random R]   (resumable self-play rows, gzip CSV)"
    , "       bot-tune model OUT.json [--weights zero|e08]   (a model file: zero weights or the E08 weights mapped)"
    , "       bot-tune leafcost [--seeds N] [--nodes N] [--model FILE ...]   (the leaf cost of learned models against accessEval and TrapAware, M2)"
    , "       bot-tune matrixrows OUT.csv.gz --model FILE --nodes N [--first S] [--seeds K] [--random R]   (the rows of selfplay with the node matrix after each)"
    , "       bot-tune moverows OUT.csv.gz --model FILE --nodes N [--first S] [--seeds K] [--random R]   (the rows of selfplay with the move-distance features of #206 after each)"
    , "       bot-tune matrixcost [--seeds N]   (per call: today's leaf against a node-matrix leaf at 64 and 128 units)"
    , "       bot-tune playouts OUT.csv --model FILE --nodes N --random R --positions FILE [--seeds M] [--eps E] [--arms N]   (noisy playouts of self-play positions, two first-move arms, or the bot's move and N - 1 random ones)"
    , "       bot-tune score OUT.csv --model FILE (--nodes N | --static) --positions FILE --replay-model FILE --replay-nodes N [--random R] [--arms N]   (the root score of each position of a playouts file at N nodes, or the model's static evaluation: seed,k,group,side,score,p,forced,nodes,depth; empty transposition table per position; with --arms one row per child of playouts --arms N, seed,k,group,arm,side,..., from the position's mover's view)"
    , "       bot-tune botrows OUT.csv GAMES.csv ... --model FILE --nodes N [--random R]   (the positions of replayed tournament games, labelled by the search of FILE at N nodes; a replay that differs from its row stops the run)"
    , "       bot-tune endings OUT.csv FILE.csv [--loser ID] [--random R] [--size 10x8]   (replays the decided games of a tournament file, only those ID lost with --loser, and writes how each ended and where the ball was: a,b,seed,winner,moves,end,ball_x,ball_y,loser_rows)"
    , "       bot-tune from-positions OUT.csv FILE.csv --loser ID --losses N --ks K,K,... --games G --jitter J [--random R] [--size 10x8]   (the first N games ID lost in a tournament file, replayed; from each one's position after k complete moves, G games of the same levels and seats with each move's node budget within +-J of the nominal: a,b,seed,k,game,result,moves, the result for ID; resumable)"
    , "       bot-tune corpus OUT.csv FILE.csv [--games G] [--count N] [--kmax K] [--draw S] [--size 10x8]   (the bench corpus: G games of a tournament file (default 100) drawn with seed S (default 20261215) and replayed; N positions (default 300) of them up to K complete moves (default 55) where the search searches, drawn uniformly; each as its passes from the empty board)"
    , "       bot-tune bench CORPUS --with LEVEL [--out FILE] [--check REF] [--jobs P]   (searches every corpus position at LEVEL's node budget, one at a time: node rate per position and overall; id,move,score,depth,nodes and their checksum to FILE; --check fails on any difference from REF; --jobs P: P threads search the corpus at once, each from its own start, as P games in one server process: each job's node rate, the throughput, and every job's checksum)"
    , "       bot-tune book-humans OUT DIR ...   (E50-S02: people's games from the server's records in DIR (game-*.json): level,human,size,moves per line, nothing else; keep the file on the server)"
    , "       bot-tune book-frontier OUT --layer J [--prev FILE] [--book FILE] [--replies L,L,...] [--jitter-seeds K] [--jitter J] [--humans FILE] [--min-human N] [--min-weight P] [--exhaustive E] [--sample N] [--draw S]   (the positions where level 5 is to move at its own move J (plies 2J-2, 2J-1) from the empty board: every move of the first E plies (default 2), then the replies of --replies (default ab2,ab4,ab-retreat4,search-access,search-learned-mlp:500000) under +-J jitter (default 0.15) with K seeds (default 3) and people's replies seen in N games (default 1) after level 5's book moves; from layer 3 on, --prev is layer J-1 and --book has its entries; lines under weight P not followed; --sample N expands N drawn positions per ply and estimates the rest; one line per position: ply,hash,sources,humans,weight,moves)"
    , "       bot-tune book-frontier-merge OUT FILE ... [--min-weight P]   (the shards of one layer's book-frontier, each run on a line range of --prev with --min-weight 0, joined in shard order: each ply's positions once, weights summed, then lines under P cut, as one unsharded run)"
    , "       bot-tune book-entries OUT POSITIONS --nodes N [--range A-B] [--with BASE]   (the book entries of lines A..B of a positions file: BASE:N's move (default search-learned-mlp), a fresh table each, by node count: the same file on any host)"
    , "       bot-tune book-pack OUT.book ENTRIES ...   (entries files of one level, budget and size into a book file; a position with two moves is refused; prints the sha256)"
    , "       bot-tune book-verify BOOK POSITIONS ... [--count K] [--draw S]   (K book positions (default 20) drawn with S (default 31001) searched again at the book's budget; fails on any difference)"
    , "       bot-tune book-coverage BOOK [FILE.csv --who ID [--empty] [--random R] [--jitter J] [--first S] [--seeds N]] [--humans FILE]   (the share of positions that hit the book per own move 1-10, in ID's games of a tournament file and in people's games)"
    , "       bot-tune grade-games OUT DIR ... [--count N] [--exclude FILE]   (training mode, step 1; --exclude leaves out the games of an earlier games file, step 1b: the games file from the server's records in DIR: every person's game (game-*, pvp-*) with two complete moves or more, then stored matches of ab-phase:4 against search-learned-mlp, half per seat in sha256 order, up to N games (default 30): source,detail,human,size,start,moves; keep the file on the server)"
    , "       bot-tune grade OUT.csv GAMES --model FILE --nodes N [--times FILE] [--scheme 1|1b|2] [--no-ladder] [--evals FILE]   (training mode, step 1; --scheme 1b the redesign of step 1b, --scheme 2 1b with the drop taken from the position after the engine's move (#400), default 1: every move of the games graded by the search of FILE at N nodes, the solver at N/5, the best alternative and, for only moves, the ladder ab2, ab4, ab-retreat4, search-access:200000, FILE at 20000 nodes; --no-ladder: no ladder, as the browser grades (nothing brilliant); one row per move, see PaperSoccer.Grading; prints the sha256 of OUT; --times: game,source,moves,rows,nodes,seconds per game; --evals: one JSON line per graded position and the last one, {\"game\":ID,\"k\":K,\"eval\":EVAL} with the browser engine's Eval of docs/engine-protocol.md, and under --scheme 2 one per position after the engine's move that differs from the played one, {\"game\":ID,\"k\":K,\"suggested\":true,\"eval\":EVAL}, K the move's number)"
    , "LEVEL: a level id, ab:D, mcts:N, ..., search-learned:N (the release model) or search-learned:N@FILE (a model file)"
    , "       any search LEVEL may end in +lmr:off (no late-move reductions) and/or +order:leaf (moves ordered by the leaf evaluation, not the old one), E49-S02, e.g. search-learned-mlp:500000+lmr:off"
    , "       tournament only: SEARCH+open:K:N1, the search level SEARCH with N1 nodes for its own first K moves of a game (e.g. search-learned-mlp:250000+open:10:2000000)"
    , "       tournament --timed --empty [--random R] (E50-S03): the server's clock from the empty board, each move by Bot.chooseMoveTimed; search-learned-mlp+book:FILE plays through Server.bookThinker, as the server with --book; no --jitter, no +open"
    , "       tournament only: LEVEL+book:FILE (also after +open:K:N1), the opening book in FILE in front of LEVEL: in a book position the book's move, otherwise LEVEL's (E50-S02, e.g. search-learned-mlp:500000+book:level5.book)"
    ]

die' :: String -> IO a
die' msg = hPutStrLn stderr msg >> exitFailure

-- | Where the games of @tournament@ and @agree@ start: @--empty@ alone the
-- empty board (E50-S01), @--empty --random R@ the empty board after R seeded
-- random complete moves (E50-S01b), otherwise the seeded opening and
-- @--random R@ random moves (default 0).
startOf :: Opts -> Start
startOf o = case (oEmpty o, fromMaybe 0 (oRandom o)) of
  (True, 0) -> EmptyBoard
  (True, r) -> EmptyRandom r
  (False, r) -> SeededOpening r

startName :: Start -> String
startName EmptyBoard = "the empty board"
startName (EmptyRandom r) = "the empty board after " <> show r <> " random complete moves"
startName (SeededOpening _) = "the seeded opening"

-- | A file of @starts@ (or any CSV with a header whose first column is the
-- seed and whose last is the cluster label) as the label of each seed.
parseClusters :: String -> Either String (Map.Map Int String)
parseClusters txt = case lines txt of
  [] -> Left "empty file"
  _ : body -> Map.fromList <$> mapM row (zip [2 :: Int ..] (filter (not . null) body))
  where
    row (n, l) = case splitComma l of
      f : rest@(_ : _) | Just sd <- readMaybe f -> Right (sd, last rest)
      _ -> Left ("line " <> show n <> ": expected seed,...,cluster, got " <> show l)

levelsOr :: [String] -> IO [Level]
levelsOr [] = pure levels
levelsOr ids = mapM (\i -> resolveLevel i >>= either die' pure) ids

main :: IO ()
main = do
  args <- getArgs
  case args of
    cmd : rest -> either (\e -> die' (e <> "\n" <> usage)) (run cmd) (parseOpts rest)
    [] -> die' usage

run :: String -> Opts -> IO ()
run "ladder" o = do
  ls <- levelsOr (oRest o)
  let seeds = [1 .. oSeeds o]
      pairs = [(i, j) | i <- [0 .. length ls - 1], j <- [0 .. length ls - 1], i /= j]
  -- one job per ordered pair and seed; the row level is the game's first level
  results <-
    parMapIO
      (\(i, j, sd) -> let w = grWinner (playGameRecord (ls !! i) (ls !! j) (oSize o) sd) in w `seq` (i, j, w))
      [(i, j, sd) | (i, j) <- pairs, sd <- seeds]
  let wins i j
        | i == j = 0
        | otherwise =
            length [() | (a, b, Just True) <- results, a == i, b == j]
              + length [() | (a, b, Just False) <- results, a == j, b == i]
      m = [[wins i j | j <- idx ls] | i <- idx ls]
  printf "%s, %d seeds per ordered pair (%d games per pair); games cut off at 300 moves count for nobody\n" (sizeName (oSize o)) (oSeeds o) (2 * oSeeds o)
  printf "row beat column:\n"
  putStr (renderMatrix (map levelId ls) m)
  where
    idx xs = [0 .. length xs - 1]
run "match" o = case oRest o of
  [ia, ib] -> do
    [a, b] <- levelsOr [ia, ib]
    rs <- parForIO [oFirst o .. oFirst o + oSeeds o - 1] (timedGame (oTimed o) a b (oSize o))
    let aWins = length [() | (Just True, _, _, _, _, _) <- rs]
        bWins = length [() | (Just False, _, _, _, _, _) <- rs]
        cut = length rs - aWins - bWins
        avg xs = if null xs then 0 else sum xs / fromIntegral (length xs) :: Double
        ta = concat [t | (_, t, _, _, _, _) <- rs]
        tb = concat [t | (_, _, t, _, _, _) <- rs]
        -- keyed by seat, so a level against itself is counted once per side
        censusOf isA = [c | (_, _, _, cs, _, _) <- rs, (isA', c) <- cs, isA' == isA]
        trapsOf isA = [c | (_, _, _, _, cs, _) <- rs, (isA', c) <- cs, isA' == isA]
        census isA = (sum (map fst (censusOf isA)), sum (map snd (censusOf isA)))
    printf "%s: %s won %d, %s won %d, %d cut off, of %d games\n" (sizeName (oSize o)) (levelId a) aWins (levelId b) bWins cut (length rs)
    printf "seeds %d to %d\n" (oFirst o) (oFirst o + oSeeds o - 1)
    printf "time per move: %s avg %.0f ms max %.0f ms; %s avg %.0f ms max %.0f ms\n" (levelId a) (avg ta * 1000) (maximum (0 : ta) * 1000) (levelId b) (avg tb * 1000) (maximum (0 : tb) * 1000)
    forM_ (filter (isRetreat . levelAlgorithm . fst) [(a, True), (b, False)]) $ \(l, isA) ->
      let (checks, capped) = census isA
       in printf "guard at %s's roots: %d full checks, %d hit the cap of %d positions\n" (levelId l) checks capped guardCap
    forM_ (filter (isSafeRetreat . levelAlgorithm . fst) [(a, True), (b, False)]) $ \(l, isA) ->
      let ts = trapsOf isA
       in printf "stuck-trap filter at %s's roots: %d full checks, %d hit the cap of %d positions, %d traps found\n" (levelId l) (sum [x | (x, _, _) <- ts]) (sum [y | (_, y, _) <- ts]) trapRootCap (sum [z | (_, _, z) <- ts])
    -- results by game length in complete moves (spec T4: short games under 30)
    forM_ [("under 30", (< 30)), ("30-44", \k -> k >= 30 && k < 45), ("45 or more", (>= 45))] $ \(name, inB) ->
      let gs = [w | (w, _, _, _, _, k) <- rs, inB k]
       in printf "games of %s moves: %d, %s won %d, %s won %d\n" (name :: String) (length gs) (levelId a) (length (filter (== Just True) gs)) (levelId b) (length (filter (== Just False) gs))
  _ -> die' usage
run "mine" o = do
  ls <- levelsOr (oRest o)
  fromFiles <- mapM readGameFile (oGames o)
  let pairs = [(a, b) | a <- ls, b <- ls, levelId a /= levelId b]
      jobs = [(levelId a <> "-" <> levelId b <> "-s" <> show sd, a, b, sd) | (a, b) <- pairs, sd <- [1 .. oSeeds o]]
  fileCases <- parMapIO (\(name, s, ps) -> forceCases (mineGame name s ps)) fromFiles
  gameCases <- parMapIO (\(name, a, b, sd) -> forceCases (mineGame name (oSize o) (grPasses (playGameRecord a b (oSize o) sd)))) jobs
  let cases = nubBy (\x y -> B.stateKey (casePosition x) == B.stateKey (casePosition y)) (concat fileCases <> concat gameCases)
  putStrLn "# Tactical suite: name | size | passes before | safe moves (;) | move count"
  putStrLn ("# Mined by bot-tune mine. Safe: wins, or no opponent reply scores or leaves the mover losing at once (horizon " <> show trapHorizon <> "); proved under " <> show proofCap <> " positions.")
  mapM_ (putStrLn . renderCase) cases
  hPutStrLn stderr (show (length cases) <> " cases")
run "fit" o = do
  lvl <- case oRest o of
    [] -> maybe (die' "no level") pure (parseLevel "search-hand:20000")
    [i] -> maybe (die' ("unknown level " <> i)) pure (parseLevel i)
    _ -> die' usage
  games' <- parMapIO (\sd -> let xs = selfPlayPositions lvl (oSize o) sd in length xs `seq` xs) [1 .. oSeeds o]
  let xs = concat games'
      -- pick the logistic scale that fits the starting weights best
      k = snd (minimum [(texelError kk handWeights xs, kk) | kk <- [100, 200 .. 1000] <> [1500, 2000 .. 60000]])
      (w, e) = fitWeights k handWeights xs
  printf "%d positions from %d games; scale k = %.0f\n" (length xs) (length [g | g <- games', not (null g)]) k
  printf "hand-picked error %.5f, fitted error %.5f\n" (texelError k handWeights xs) e
  putStrLn ("fitted weights: " <> show (weightList w))
run "solve" o = case oRest o of
  [file, capS] | Just cap <- readMaybe capS -> do
    cases <- readCases file
    -- positions along each game of the suite: every 10th pass, and the case itself
    let positions = [(tcName c <> "@" <> show k, tcSize c, take k (tcHistory c)) | c <- cases, k <- [40, 50 .. length (tcHistory c)] <> [length (tcHistory c)]]
        one (name, sz, h) = case B.replay sz h of
          Left _ -> Nothing
          Right p
            | isJust (B.ending p) -> Nothing
            | otherwise ->
                let r = S.solve cap p
                    n = length (S.genMoves (S.moves p))
                 in S.solvedNodes r `seq` Just (name, length h, n, S.solvedProof r, S.solvedNodes r)
    rs <- parMapIO one positions
    forM_ [r | Just r <- rs] $ \(name, len, n, proof, nodes) ->
      printf "%-28s passes %4d moves %5d nodes %8d  %s\n" name len n nodes (showProof proof)
  _ -> die' usage
run "verify" o = case oRest o of
  [file] -> do
    cases <- readCases file
    results <- parMapIO (\c -> let r = verifyCase c in r `seq` (tcName c, r)) cases
    bad <- fmap concat . mapM (\(n, r) -> either (\e -> hPutStrLn stderr e >> pure [n]) (const (pure [])) r) $ results
    printf "%d of %d cases verified\n" (length cases - length bad) (length cases)
    unless (null bad) exitFailure
  _ -> die' usage
run "tactics" o = case oRest o of
  file : ids -> do
    cases <- readCases file
    ls <- levelsOr ids
    forM_ ls $ \l -> do
      solved <- parMapIO (\c -> maybe False (isSafeChoice c) (chooseMove l 1 (casePosition c))) cases
      let k = length (filter id solved)
      printf "%-10s %3d / %3d safe (%.0f%%)\n" (levelId l) k (length cases) (100 * fromIntegral k / fromIntegral (max 1 (length cases)) :: Double)
      unless (k == length cases) (putStrLn ("  missed: " <> unwords [tcName c | (c, False) <- zip cases solved]))
      hFlush stdout
  _ -> die' usage
run "access" o = accessBench o
run "trace" o = case oRest o of
  [ia, ib] -> do
    [a, b] <- levelsOr [ia, ib]
    traceMatch a b o
  _ -> die' usage
run "tournament" o = case oRest o of
  out : ids@(_ : _ : _) -> do
    bs <- mapM (\i -> resolveBudget i >>= either die' (\b -> pure (i, b))) ids
    case oWith o of
      Just w | w `notElem` ids -> die' ("--with " <> w <> " is not among the levels")
      _ -> pure ()
    let plan = tournamentPlan (oWith o) ids [oFirst o .. oFirst o + oSeeds o - 1]
        player i = maybe (error ("unknown level " <> i)) id (lookup i bs)
        level = buLevel . player
        say l = putStrLn l >> hFlush stdout
        -- E50-S01: from the empty board, a jittered budget or an opening
        -- budget take the jittered game; otherwise the game is as before
        jittered = oEmpty o || isJust (oJitter o) || any (\(_, b) -> isJust (buOpening b) || isJust (buBook b)) bs
        j = fromMaybe 0 (oJitter o)
    -- E50-S03: the server's clock from the empty board, level 5 with the book
    -- through the server's own book thinker; no jitter and no +open
    let clockedStart = oTimed o && (oEmpty o || any (\(_, b) -> isJust (buBook b)) bs)
    when (clockedStart && (isJust (oJitter o) || any (\(_, b) -> isJust (buOpening b)) bs)) $ die' "--timed from the empty board or with +book takes no --jitter and no +open (the clock varies the games)"
    when (clockedStart && not (oEmpty o)) $ die' "--timed with +book plays from the empty board: add --empty"
    when (jittered && oTimed o && not clockedStart) $ die' "--timed plays the clock; --empty, --jitter, +open and +book play by node count"
    forM_ bs $ \(i, b) -> unless (j == 0 || canJitter (buLevel b)) $ die' (i <> " has no node budget to jitter (only search levels do); use a search level or leave out --jitter")
    if clockedStart
      then do
        let start = startOf o
            think b = case buBook b of
              Nothing -> \sd p -> chooseMoveTimed (buLevel b) sd p
              Just bk -> \sd p -> bookThinker (Just bk) chooseMoveTimed serverLevel5 sd p
            serverLevel5 = maybe (error "no level search-learned-mlp") id (levelById "search-learned-mlp")
        forM_ bs $ \(i, b) -> when (isJust (buBook b) && takeWhile (/= '+') i /= "search-learned-mlp") $ die' (i <> ": on the clock the book is played by the server's level 5 only: search-learned-mlp+book:FILE")
        printf "games from %s on the server's clock (Bot.chooseMoveTimed; the book through Server.bookThinker), on %d cores\n" (startName start) =<< getNumCapabilities
        hFlush stdout
        _ <- runTournament (\(x, y, sd) -> playClockedFrom start (think (player x)) (think (player y)) (oSize o) sd) out plan say
        pure ()
    else if jittered
      then do
        let start = startOf o
        printf "games from %s, node budgets within +-%.0f%% per move, on %d cores\n" (startName start) (j * 100) =<< getNumCapabilities
        hFlush stdout
        _ <- runTournament (\(x, y, sd) -> playJittered j start (player x) (player y) (oSize o) sd) out plan say
        pure ()
      else do
        _ <- runTournament (\(x, y, sd) -> (if oTimed o then playClockedR else playTimedR) (fromMaybe 0 (oRandom o)) (level x) (level y) (oSize o) sd) out plan say
        pure ()
  _ -> die' ("tournament needs OUT.csv and at least two levels\n" <> usage)
run "starts" o = case (oRest o, oRandom o) of
  ([out], Just r) | r >= 1, oSeeds o >= 1 -> do
    let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
        rows = [(sd, ms, startCluster ms) | sd <- seeds, let (ms, _) = randomStart r (oSize o) sd]
        clusters = Map.fromListWith (+) [(c, 1 :: Int) | (_, _, c) <- rows]
        moves = Set.fromList [ms | (_, ms, _) <- rows]
    writeFile out (unlines ("seed,moves,cluster" : [intercalate "," [show sd, startCluster' ms, c] | (sd, ms, c) <- rows]))
    printf "%d seeds (%d to %d), %d random complete moves from the empty board: %d distinct starts, %d clusters (a start and its mirror image), largest cluster %d seeds\n" (length seeds) (oFirst o) (last seeds) r (Set.size moves) (Map.size clusters) (maximum (Map.elems clusters))
    printf "wrote %s\n" out
  _ -> die' ("starts needs OUT.csv, --random R (at least 1) and at least one seed\n" <> usage)
  where
    startCluster' ms = if null ms then "-" else unwords (map (renderMove . Just) ms)
run "agree" o = case (oRest o, oWho o, oDeep o, oKmax o) of
  ([out, file], Just who, Just deepId, Just kmax) -> do
    rows <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseRows
    let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
        games = [r | r <- rows, rowSeed r `elem` seeds, who `elem` [rowA r, rowB r], rowA r /= rowB r]
        ids = Set.toList (Set.fromList (concat [[rowA r, rowB r] | r <- games]))
    when (null games) $ die' (file <> ": no game of " <> who <> " on seeds " <> show (oFirst o) <> " to " <> show (last seeds))
    bs <- Map.fromList <$> mapM (\i -> resolveBudget i >>= either die' (\b -> pure (i, b))) ids
    deep <- resolveLevel deepId >>= either die' pure
    let pl i = Map.findWithDefault (error i) i bs
        j = fromMaybe 0 (oJitter o)
        start = startOf o
        plain = budgetLevel (pl who) maxBound
        trace r = jitteredTrace j start (pl (rowA r)) (pl (rowB r)) (oSize o) (rowSeed r) (gameIndex (rowA r) (rowB r))
    when (isJust (buOpening (pl who))) $ die' (who <> " has an opening budget; --who takes the plain level")
    printf "%d games of %s on seeds %d to %d, replayed from %s with node budgets within +-%.0f%%; its positions before complete move %d searched by %s and %s\n" (length games) who (oFirst o) (last seeds) (startName start) (j * 100) kmax who deepId
    hFlush stdout
    replays <- parForIO games $ \r -> do
      let tr@(steps, _, _) = trace r
      either (X.throwIO . userError) pure (checkTrace r tr)
      X.evaluate (ownPositions (rowA r == who) kmax steps)
    let ps = uniquePositions (concat replays)
    printf "%d positions, %d distinct; searching them on %d cores\n" (length (concat replays)) (length ps) =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    done <- newMVar (0 :: Int)
    results <- parForIO ps $ \(k, p, c) -> do
      -- the bot seed only breaks ties of non-search levels; a search ignores it
      a <- X.evaluate (forceMove (chooseMove plain 0 p))
      b <- X.evaluate (forceMove (chooseMove deep 0 p))
      n <- modifyMVar done (\x -> pure (x + 1, x + 1))
      t <- getMonotonicTime
      when (n `mod` 25 == 0) $ printf "[%.0fs] %d/%d positions\n" (t - t0) n (length ps) >> hFlush stdout
      pure (k, B.hash p, c, a, b)
    writeFile out (unlines (agreementHeader : [intercalate "," [show k, show h, show c, renderMove a, renderMove b, if a == b then "1" else "0"] | (k, h, c, a, b) <- results]))
    printf "%-6s %10s %10s %10s %12s\n" ("k" :: String) ("positions" :: String) ("differ" :: String) ("reached" :: String) ("differ (w)" :: String)
    let byK = Map.fromListWith (\(a1, b1, c1, d1) (a2, b2, c2, d2) -> (a1 + a2, b1 + b2, c1 + c2, d1 + d2)) [(k, (1 :: Int, if a /= b then 1 else 0 :: Int, c, if a /= b then c else 0)) | (k, _, c, a, b) <- results]
        line lbl (np, nd, ng, gd) = printf "%-6s %10d %9.3f %10d %11.3f\n" (lbl :: String) np (fromIntegral nd / fromIntegral np :: Double) ng (fromIntegral gd / fromIntegral ng :: Double)
    forM_ (Map.toList byK) $ \(k, v) -> line (show k) v
    line "all" (foldr (\(a1, b1, c1, d1) (a2, b2, c2, d2) -> (a1 + a2, b1 + b2, c1 + c2, d1 + d2)) (0, 0, 0, 0) (Map.elems byK))
    printf "wrote %s\n" out
  _ -> die' ("agree needs OUT.csv, a tournament file, --who ID, --deep LEVEL and --kmax K\n" <> usage)
  where
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m
run "blindspots" o = case (oRest o, oWho o, oDeep o, oLast o) of
  ([out, file], Just who, Just deepId, Just lastK) -> do
    rows <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseRows
    let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
        lost = [r | r <- rows, rowSeed r `elem` seeds, who `elem` [rowA r, rowB r], rowA r /= rowB r, rowWinner r `notElem` [who, "none"]]
        ids = Set.toList (Set.fromList (concat [[rowA r, rowB r] | r <- lost]))
    when (null lost) $ die' (file <> ": no game lost by " <> who <> " on seeds " <> show (oFirst o) <> " to " <> show (last seeds))
    bs <- Map.fromList <$> mapM (\i -> resolveBudget i >>= either die' (\b -> pure (i, b))) ids
    deep <- resolveLevel deepId >>= either die' pure
    deepC <- case levelAlgorithm deep of
      Search c -> pure c
      _ -> die' ("--deep needs a search level, not " <> deepId)
    let pl i = Map.findWithDefault (error i) i bs
        j = fromMaybe 0 (oJitter o)
        start = startOf o
    printf "%d games lost by %s on seeds %d to %d, replayed from %s with node budgets within +-%.0f%%; its last %d moves of each searched again, and by %s\n" (length lost) who (oFirst o) (last seeds) (startName start) (j * 100) lastK deepId
    hFlush stdout
    calls <- fmap concat . parForIO lost $ \r -> do
      let tr@(steps, _, _) = jitteredTrace j start (pl (rowA r)) (pl (rowB r)) (oSize o) (rowSeed r) (gameIndex (rowA r) (rowB r))
      either (X.throwIO . userError) pure (checkTrace r tr)
      X.evaluate (length steps `seq` [(r, st) | st <- lastOwnSteps (rowA r == who) lastK steps])
    printf "%d positions; searching them on %d cores\n" (length calls) =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    done <- newMVar (0 :: Int)
    results <- parForIO calls $ \(r, st) -> do
      plainC <- case (levelAlgorithm (stLevel st), stMove st) of
        (Search c, Just _) -> pure c
        _ -> X.throwIO (userError (who <> " is not a search level"))
      let p = stPosition st
          played = fromMaybe [] (stMove st)
      line <- X.evaluate (forceLine (maybe "" (renderProbe p (rowSeed r) (rowA r) (rowB r) (stK st)) (probe plainC deepC p played)))
      n <- modifyMVar done (\x -> pure (x + 1, x + 1))
      t <- getMonotonicTime
      when (n `mod` 10 == 0) $ printf "[%.0fs] %d/%d positions\n" (t - t0) n (length calls) >> hFlush stdout
      pure line
    let kept = filter (not . null) results
        tmp = out <> ".tmp"
    writeFile tmp (unlines (probeHeader : kept))
    renameFile tmp out
    printf "%d rows (%d positions without a move left out); wrote %s\n" (length kept) (length results - length kept) out
  _ -> die' ("blindspots needs OUT.csv, a tournament file, --who ID, --deep LEVEL and --last K\n" <> usage)
  where
    forceLine l = length l `seq` l
run "endings" o = case oRest o of
  [out, file] -> do
    rows <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseRows
    let decided = [r | r <- rows, rowWinner r /= "none", maybe True (\l -> l `elem` [rowA r, rowB r] && rowWinner r /= l) (oLoser o)]
        ids = foldr (\i acc -> if i `elem` acc then acc else i : acc) [] (concat [[rowA r, rowB r] | r <- decided])
    ls <- mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ids
    let level i = maybe (error ("unknown level " <> i)) id (lookup i ls)
        r0 = fromMaybe 0 (oRandom o)
        sz = oSize o
        one r = do
          (g, final) <- playFinalR r0 (level (rowA r)) (level (rowB r)) sz (rowSeed r)
          let won = maybe "none" (\aw -> if aw then rowA r else rowB r) (tgWinner g)
          case B.ending final of
            Just e | won == rowWinner r, tgMoves g == rowMoves r -> do
              let (x, y) = B.ball final
                  loser = other (winner e)
                  rowsLeft = if loser == First then sizeLength sz - y else y
                  how = case e of
                    Goal _ -> "goal"
                    OwnGoal _ -> "own-goal"
                    Stuck _ -> "stuck"
              pure (Right (intercalate "," [rowA r, rowB r, show (rowSeed r), rowWinner r, show (rowMoves r), how, show x, show y, show rowsLeft]))
            _ -> pure (Left (file <> ": " <> rowA r <> " against " <> rowB r <> " on seed " <> show (rowSeed r) <> " replays to " <> won <> " in " <> show (tgMoves g) <> " moves, the file says " <> rowWinner r <> " in " <> show (rowMoves r)))
    t0 <- getMonotonicTime
    lines' <- parForIO decided one >>= either die' pure . sequence
    t1 <- getMonotonicTime
    let tmp = out <> ".tmp"
    writeFile tmp (unlines ("a,b,seed,winner,moves,end,ball_x,ball_y,loser_rows" : lines'))
    renameFile tmp out
    printf "%d games replayed in %.1f s; wrote %s\n" (length lines') (t1 - t0) out
  _ -> die' ("endings needs OUT.csv and a tournament file\n" <> usage)
run "from-positions" o = case (oRest o, oLoser o, oLosses o, oKs o, oPlays o, oJitter o) of
  ([out, file], Just loser, Just n, Just ks, Just g, Just j) -> do
    rows <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseRows
    let losses = take n (lostGames loser rows)
        ids = Set.toList (Set.fromList (concat [[rowA r, rowB r] | r <- losses]))
    when (length losses < n) $ die' (file <> ": " <> loser <> " lost only " <> show (length losses) <> " games (degenerate seeds left out), not " <> show n)
    when (any (\r -> rowA r == rowB r) losses) $ die' (file <> ": a game of " <> loser <> " against itself; whose result would it be?")
    lvls <- Map.fromList <$> mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ids
    forM_ (Map.toList lvls) $ \(i, l) ->
      unless (j == 0 || canJitter l) $ die' (i <> " has no node budget to jitter (only search levels do); use --jitter 0 or a search level")
    let lv i = Map.findWithDefault (error i) i lvls
        r0 = fromMaybe 0 (oRandom o)
        sz = oSize o
        replay r = X.evaluate (let rp = replayTournament r0 (lv (rowA r)) (lv (rowB r)) sz (rowSeed r) in length (rpPositions rp) `seq` rp)
        play r k i p = X.evaluate (let res@(w, mv) = playOnJittered j (lv (rowA r)) (lv (rowB r)) (rowSeed r) k i p in mv `seq` w `seq` res)
        say l = putStrLn l >> hFlush stdout
    printf "%s: the first %d games %s lost: %s\n" file n loser (unwords [show (rowSeed r) <> (if rowA r == loser then "a" else "b") | r <- losses])
    printf "points k = %s, %d games each, node budgets within +-%.0f%%, %d random moves, on %d cores\n" (intercalate "," (map show ks)) g (j * 100) r0 =<< getNumCapabilities
    hFlush stdout
    result <- X.try (runFromPositions loser ks g replay play out losses say)
    case result of
      Left e -> die' ("from-positions stopped: " <> show (e :: X.IOException))
      Right _ -> pure ()
  _ -> die' ("from-positions needs OUT.csv, a tournament file, --loser ID, --losses N, --ks K,K,..., --games G and --jitter J\n" <> usage)
run "corpus" o = case oRest o of
  [out, file] -> do
    unless (fromMaybe 0 (oRandom o) == 0) $ die' "corpus draws from games without random moves (--random 0), as tournaments are played"
    rows <- readFile file >>= either (\e -> die' (file <> ": " <> e)) pure . parseRows
    let g = fromMaybe 100 (oPlays o)
        n = fromMaybe 300 (oCount o)
        kmax = fromMaybe 55 (oKmax o)
        seed = fromMaybe 20261215 (oDraw o)
        sz = oSize o
        decided = decidedGames rows
        games = drawGames seed g rows
        ids = Set.toList (Set.fromList (concat [[rowA r, rowB r] | (_, r) <- games]))
    when (length games < g) $ die' (file <> ": only " <> show (length decided) <> " decided games, not " <> show g)
    lvls <- Map.fromList <$> mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ids
    let lv i = Map.findWithDefault (error i) i lvls
    printf "%s: %d decided games; drawing %d with seed %d, on %d cores\n" file (length decided) g seed =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    replayed <- X.try $ parForIO games $ \(i, r) -> do
      rp <- X.evaluate (let x = replayTournament 0 (lv (rowA r)) (lv (rowB r)) sz (rowSeed r) in length (rpPositions x) `seq` x)
      either (X.throwIO . userError) pure (checkReplay r rp)
      xs <- either (X.throwIO . userError) pure (gamePasses sz (rowSeed r) kmax rp)
      _ <- X.evaluate (sum [length ps | (_, _, ps) <- xs])
      t <- getMonotonicTime
      printf "[%.0fs] seed %d %s vs %s replayed, %d moves\n" (t - t0) (rowSeed r) (rowA r) (rowB r) (rpMoves rp)
      hFlush stdout
      pure (i, r, xs)
    games' <- either (\e -> die' ("corpus stopped: " <> show (e :: X.IOException))) pure replayed
    let pool = poolOf games'
        corpus = drawCorpus seed n pool
        allKs = [k | r <- decided, k <- [0 .. min kmax (rowMoves r - 1)]]
        shares name ks = name <> ": " <> unwords [b <> " " <> printf "%.3f" v | (b, v) <- phaseShares ks] <> " (" <> show (length ks) <> " positions)"
        summary =
          [ "The bench corpus of E48-S01 (#253), drawn by bot-tune corpus from " <> takeBaseName file <> ".csv:"
          , show g <> " of its " <> show (length decided) <> " decided games (degenerate seeds left out) drawn with seed " <> show seed <> ", replayed by node count and checked against their rows;"
          , show (length corpus) <> " of the " <> show (length pool) <> " positions up to k = " <> show kmax <> " where the search searches (more than one move, none scoring at once), drawn uniformly with the same seed."
          , "k counts complete moves after the opening; passes are from the empty " <> sizeName sz <> " board, the hash is the position's Zobrist hash."
          , "Phase shares, " <> shares "all decided games, every position up to k = 55" allKs
          , "Phase shares, " <> shares "the drawn games' searched positions" (map peK pool)
          , "Phase shares, " <> shares "this corpus" (map ceK corpus)
          ]
    when (length corpus < n) $ die' ("only " <> show (length pool) <> " positions to draw from, not " <> show n)
    let txt = renderCorpus summary corpus
    -- read back before writing: every pass replays and every hash matches
    either (\e -> die' ("the drawn corpus does not read back: " <> e)) (const (pure ())) (parseCorpus txt)
    writeFile (out <> ".tmp") txt
    renameFile (out <> ".tmp") out
    mapM_ putStrLn summary
    printf "wrote %s\n" out
  _ -> die' ("corpus needs OUT.csv and a tournament file\n" <> usage)
run "bench" o = case (oRest o, oWith o) of
  ([file], Just i) -> do
    l <- resolveLevel i >>= either die' pure
    corpusTxt <- readFile file
    entries <- either (\e -> die' (file <> ": " <> e)) pure (parseCorpus corpusTxt)
    ref <- case oCheck o of
      Nothing -> pure Nothing
      Just f -> Just <$> (readFile f >>= either (\e -> die' (f <> ": " <> e)) (pure . fst) . parseResults)
    caps <- getNumCapabilities
    let jobs = oJobs o
        n = length entries
    if jobs == 1
      then printf "%s: %d positions at %s, one at a time, on %d capabilities\n" file n i caps
      else printf "%s: %d positions at %s, %d jobs at once (each the whole corpus, one position at a time), on %d capabilities\n" file n i jobs caps
    hFlush stdout
    -- one search, timed; Left on a level the bench cannot run or no move
    let searchOne (e, p) = case benchSearch l p of
          Left err -> pure (Left err)
          Right it -> do
            t0 <- getMonotonicTime
            -- the last iteration itself, so the whole search runs inside the timing
            r <- X.evaluate (case it of Nothing -> Nothing; Just x -> x `seq` Just x)
            t1 <- getMonotonicTime
            pure $ case r of
              Nothing -> Left (ceId e <> ": the search found no move")
              Just x -> Right (e, x, spentNodes l p x, t1 - t0)
        -- the corpus by index
        byIndex = Map.fromList (zip [0 :: Int ..] entries)
        stopped = "stopped: another job failed"
        -- one job: the corpus in its order, stopping at its first failure or
        -- when another job has failed; results back in corpus order
        runJob failed j = go (jobOrder jobs j n) []
          where
            go [] acc = pure (Right (map snd (sortOn fst acc)))
            go (k : ks) acc = do
              stop <- readIORef failed
              if stop
                then pure (Left stopped)
                else searchOne (byIndex Map.! k) >>= either (\err -> writeIORef failed True >> pure (Left err)) (\(e, x, spent, dt) -> do
                  when (jobs == 1) $ do
                    printf "%s k %2d depth %2d nodes %8d spent %8d %7.0f ms %8.0f nodes/s\n" (ceId e) (ceK e) (S.itDepth x) (S.itNodes x) spent (dt * 1000) (fromIntegral spent / max 1e-9 dt)
                    hFlush stdout
                  go ks ((k, (resultOf (ceId e) x, spent, dt)) : acc))
    failed <- newIORef False
    w0 <- getMonotonicTime
    jobResults <-
      if jobs == 1
        then (: []) <$> runJob failed 0
        else do
          vars <- forM [0 .. jobs - 1] $ \j -> do
            v <- newEmptyMVar
            _ <- forkIO ((X.try (runJob failed j >>= X.evaluate) >>= \r -> either (const (writeIORef failed True)) (const (pure ())) r >> pure r) >>= putMVar v)
            pure v
          forM vars $ \v -> either (\ex -> Left (show (ex :: X.SomeException))) id <$> takeMVar v
    w1 <- getMonotonicTime
    -- the first real failure, not a job stopped because of it
    perJob <- case [err | Left err <- jobResults, err /= stopped] of
      err : _ -> die' err
      [] -> either die' pure (sequence jobResults)
    let summary results = (jrs, spentAll, total, median rates, fromIntegral spentAll / max 1e-9 total)
          where
            jrs = [r | (r, _, _) <- results]
            total = sum [dt | (_, _, dt) <- results]
            spentAll = sum [s | (_, s, _) <- results] :: Int
            rates = [fromIntegral s / max 1e-9 dt | (_, s, dt) <- results] :: [Double]
        sums = map summary perJob
        rs = case sums of
          (r, _, _, _, _) : _ -> r
          [] -> []
    forM_ (zip [1 :: Int ..] sums) $ \(j, (jrs, spentAll, total, med, tot)) -> do
      let tag = if jobs == 1 then "" else printf "job %d: " j :: String
      printf "%spositions %d, nodes spent %d, total time %.1f s\n" tag (length jrs) spentAll total
      printf "%snodes/s: median per position %.0f, total %.0f\n" tag med tot
      printf "%schecksum %s\n" tag (checksum jrs)
    when (jobs > 1) $ do
      let spentEvery = sum [s | (_, s, _, _, _) <- sums]
      printf "jobs %d, wall time %.1f s, throughput %.0f nodes/s; per job: median per position %.0f, total %.0f (medians over jobs)\n" jobs (w1 - w0) (fromIntegral spentEvery / max 1e-9 (w1 - w0) :: Double) (median [m | (_, _, _, m, _) <- sums]) (median [t | (_, _, _, _, t) <- sums])
      case [j | (j, (jrs, _, _, _, _)) <- zip [1 :: Int ..] sums, not (null (compareResults rs jrs))] of
        [] -> printf "checksum %s (all %d jobs agree)\n" (checksum rs) jobs
        bad -> die' ("jobs " <> intercalate ", " (map show bad) <> " differ from job 1")
    forM_ (oOut o) $ \f -> do
      writeFile f (renderResults ["bot-tune bench " <> takeBaseName file <> ".csv --with " <> i, "corpus FNV-1a " <> printf "%016x" (fnv1a64 corpusTxt), "id,move (passes),score (root, side to move),depth (complete moves),nodes (S.itNodes of the last finished iteration)"] rs)
      printf "wrote %s\n" f
    forM_ ref $ \refRs -> case compareResults refRs rs of
      [] -> printf "identical to the reference %s\n" (fromMaybe "" (oCheck o))
      diffs -> do
        mapM_ (hPutStrLn stderr) (take 20 diffs)
        die' (show (length diffs) <> " positions differ from the reference " <> fromMaybe "" (oCheck o))
  _ -> die' ("bench needs a corpus file and --with LEVEL\n" <> usage)
run "elo" o = case oRest o of
  [] -> die' ("elo needs at least one tournament file\n" <> usage)
  files -> do
    rows <- concat <$> mapM (\f -> readFile f >>= either (\e -> die' (f <> ": " <> e)) pure . parseRows) files
    labels <- case oClusters o of
      Nothing -> pure Nothing
      Just f -> Just <$> (readFile f >>= either (\e -> die' (f <> ": " <> e)) pure . parseClusters)
    either die' putStr (eloReportClustered files (oAnchor o) (oBoot o) labels rows)
run "selfplay" o = case (oRest o, oModel o) of
  ([out], Just file) -> do
    m <- readModel file >>= either die' pure
    let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
        nodes = maybe 2000 id (oNodes o)
        lvl = learnedLevel ("search-learned:" <> show nodes <> "@" <> file) nodes m
        say l = putStrLn l >> hFlush stdout
    unless (null (filter isControlSeed seeds)) $
      die' ("seeds " <> show (oFirst o) <> ".." <> show (last seeds) <> " reach the control seeds 3001-3030, never used for training (S3)")
    t0 <- getMonotonicTime
    (games, rows) <- runSelfPlay (selfPlayConfig nodes m (selfRandom o) (oSize o)) (selfPlayGame lvl (selfRandom o) (oSize o)) out seeds say
    t1 <- getMonotonicTime
    printf "%d games, %d rows in %.1f s (%.1f games per hour) at %d nodes, %d random moves, on %d cores\n" games rows (t1 - t0) (fromIntegral games * 3600 / max 1e-9 (t1 - t0) :: Double) nodes (selfRandom o) =<< getNumCapabilities
  ([_], Nothing) -> die' ("selfplay needs --model FILE\n" <> usage)
  _ -> die' usage
run "matrixrows" o = case (oRest o, oModel o) of
  ([out], Just file) -> do
    m <- readModel file >>= either die' pure
    let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
        nodes = maybe 2000 id (oNodes o)
        lvl = learnedLevel ("search-learned:" <> show nodes <> "@" <> file) nodes m
        say l = putStrLn l >> hFlush stdout
    unless (null (filter isControlSeed seeds)) $
      die' ("seeds " <> show (oFirst o) <> ".." <> show (last seeds) <> " reach the control seeds 3001-3030, never used for training (S3)")
    t0 <- getMonotonicTime
    (games, rows) <- runMatrixRows (oSize o) (matrixConfig nodes m (selfRandom o) (oSize o)) (matrixGame lvl (selfRandom o) (oSize o)) out seeds say
    t1 <- getMonotonicTime
    printf "%d games, %d rows in %.1f s (%.1f games per hour) at %d nodes, %d random moves, on %d cores\n" games rows (t1 - t0) (fromIntegral games * 3600 / max 1e-9 (t1 - t0) :: Double) nodes (selfRandom o) =<< getNumCapabilities
  ([_], Nothing) -> die' ("matrixrows needs --model FILE\n" <> usage)
  _ -> die' usage
run "moverows" o = case (oRest o, oModel o) of
  ([out], Just file) -> do
    m <- readModel file >>= either die' pure
    let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
        nodes = maybe 2000 id (oNodes o)
        lvl = learnedLevel ("search-learned:" <> show nodes <> "@" <> file) nodes m
        say l = putStrLn l >> hFlush stdout
    unless (null (filter isControlSeed seeds)) $
      die' ("seeds " <> show (oFirst o) <> ".." <> show (last seeds) <> " reach the control seeds 3001-3030, never used for training (S3)")
    t0 <- getMonotonicTime
    (games, rows) <- runMoveRows (moveConfig nodes m (selfRandom o) (oSize o)) (moveGame lvl (selfRandom o) (oSize o)) out seeds say
    t1 <- getMonotonicTime
    printf "%d games, %d rows in %.1f s (%.1f games per hour) at %d nodes, %d random moves, on %d cores\n" games rows (t1 - t0) (fromIntegral games * 3600 / max 1e-9 (t1 - t0) :: Double) nodes (selfRandom o) =<< getNumCapabilities
  ([_], Nothing) -> die' ("moverows needs --model FILE\n" <> usage)
  _ -> die' usage
run "matrixcost" o = matrixCost (oSize o) (oSeeds o)
run "playouts" o = case (oRest o, oModel o, oPositions o) of
  ([out], Just file, Just posFile) -> do
    m <- readModel file >>= either die' pure
    let nodes = maybe 2000 id (oNodes o)
        r = selfRandom o
        lvl = learnedLevel ("search-learned:" <> show nodes <> "@" <> file) nodes m
        n = oSeeds o
        nArms = fromMaybe 2 (oArms o)
        arms = armsOf nArms
        parse l = case splitComma l of
          [a, b, c] | Just sd <- readMaybe a, Just k <- readMaybe b -> Just (sd, k, c)
          _ -> Nothing
    poss <- mapM (\l -> maybe (die' (posFile <> ": expected seed,k,group, got " <> l)) pure (parse l)) . filter (not . null) . lines =<< readFile posFile
    have <- doesFileExist out
    old <- if have then map splitComma . drop 1 . lines <$> (readFile out >>= \t -> length t `seq` pure t) else pure []
    -- a resumed file must hold exactly this run's arms, checked before writing
    let armsIn = Map.fromListWith Set.union [((a, b), Set.singleton arm) | a : b : _ : arm : _ <- old]
        planned = Set.fromList (map armName arms)
    forM_ (Map.toList armsIn) $ \((a, b), got) -> do
      case Set.toList (Set.difference got planned) of
        x : _ -> die' (out <> ": seed " <> a <> " k " <> b <> " has the unknown arm " <> show x <> " (this run plays " <> intercalate ", " (map armName arms) <> ")")
        [] -> pure ()
      unless (got == planned) $ die' (out <> ": seed " <> a <> " k " <> b <> " was played with the arms " <> intercalate ", " (Set.toList got) <> ", not this run's " <> intercalate ", " (map armName arms))
    let done = map (take 2) old
    unless have $ writeFile out "seed,k,group,arm,playout,result,moves\n"
    let todo = [x | x@(sd, k, _) <- poss, [show sd, show k] `notElem` done]
    printf "%d positions, %d to play, %d playouts per arm, %d arms, eps %.2f\n" (length poss) (length todo) n nArms (oEps o)
    hFlush stdout
    forM_ (zip [1 :: Int ..] todo) $ \(j, (sd, k, grp)) -> do
      let (g, ps) = selfPlayTrace lvl r (oSize o) sd
      unless (k >= 0 && k < length ps) $ die' ("seed " <> show sd <> ": no row " <> show k <> " (" <> show (length (spRows g)) <> " rows)")
      let p = ps !! k
          kids = armChildren lvl nArms (sd * 1000 + k) p
          jobs = [(arm, c, i) | (arm, c) <- kids, i <- [0 .. n - 1]]
      res <- parMapIO (\(arm, c, i) -> let (v, mv) = playoutFrom lvl (oEps o) (B.toMove p) c (sd * 100000 + k * 1000 + i) in v `seq` (arm, i, v, mv)) jobs
      appendFile out (concat [intercalate "," [show sd, show k, grp, armName arm, show i, show v, show mv] <> "\n" | (arm, i, v, mv) <- res])
      printf "%d/%d seed %d k %d (%s): %s\n" j (length todo) sd k grp (intercalate ", " [printf "%s %.2f" (armName a) (mean [v | (a', _, v, _) <- res, a' == a]) :: String | a <- arms])
      hFlush stdout
  _ -> die' ("playouts needs OUT.csv, --model FILE and --positions FILE\n" <> usage)
run "score" o = case (oRest o, oModel o, oPositions o, oReplayModel o, budget, oReplayNodes o) of
  ([out], Just file, Just posFile, Just rfile, Just nodes, Just rnodes) -> do
    m <- readModel file >>= either (\e -> die' (file <> ": " <> e)) pure
    rm <- readModel rfile >>= either (\e -> die' (rfile <> ": " <> e)) pure
    let r = selfRandom o
        lvl = learnedLevel ("search-learned:" <> show rnodes <> "@" <> rfile) rnodes rm
        parse l = case splitComma l of
          [a, b, c] | Just sd <- readMaybe a, Just k <- readMaybe b, k >= 0, not (null c) -> Just (sd, k, c)
          _ -> Nothing
    txt <- readFile posFile
    poss <- mapM (\(i, l) -> maybe (die' (posFile <> ":" <> show i <> ": expected seed,k,group, got " <> show l)) pure (parse l)) [(i, l) | (i, l) <- zip [1 :: Int ..] (lines txt), not (null l)]
    when (null poss) $ die' (posFile <> ": no positions")
    -- every game once, before any search
    let seeds = Set.toList (Set.fromList [sd | (sd, _, _) <- poss])
    replays <- parMapIO (\sd -> let (_, ps) = selfPlayTrace lvl r (oSize o) sd in length ps `seq` (sd, ps)) seeds
    let games = Map.fromList replays
    targets <- mapM (\(sd, k, grp) -> case drop k (Map.findWithDefault [] sd games) of
                      p : _ -> pure (sd, k, show sd <> "," <> show k <> "," <> grp, p)
                      [] -> die' (posFile <> ": seed " <> show sd <> " has no row " <> show k <> " (" <> show (length (Map.findWithDefault [] sd games)) <> " rows, replayed with " <> rfile <> " at " <> show rnodes <> " nodes, " <> show r <> " random moves)")) poss
    let what = maybe "the static evaluation" (\n -> show n <> " nodes") nodes
    (header, jobs) <- case oArms o of
      Nothing -> pure (scoreHeader, [(label, B.toMove p, p) | (_, _, label, p) <- targets])
      Just nArms -> do
        -- the children of playouts --arms N (the same bot moves and seeds)
        kids <- parMapIO (\(sd, k, label, p) -> let cs = armChildren lvl nArms (sd * 1000 + k) p in sum (map (B.segmentCount . snd) cs) `seq` [(label <> "," <> armName a, B.toMove p, c) | (a, c) <- cs]) targets
        pure (armScoreHeader, concat kids)
    printf "%d positions from %d games, %d rows; scoring with %s on %d cores\n" (length targets) (length seeds) (length jobs) what =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    let one (label, me, q) = case oArms o of
          Nothing -> renderScore label me (maybe (staticScore m me q) (\n -> scorePosition m n q) nodes)
          Just _ -> renderScore label me (scoreChild m nodes me q)
    rows <- parMapIO (\j -> let row = one j in length row `seq` row) jobs
    t1 <- getMonotonicTime
    let tmp = out <> ".tmp"
    writeFile tmp (unlines (header : rows))
    renameFile tmp out
    printf "%d rows in %.1f s; wrote %s\n" (length rows) (t1 - t0) out
  ([_], Nothing, _, _, _, _) -> die' ("score needs --model FILE\n" <> usage)
  ([_], _, Nothing, _, _, _) -> die' ("score needs --positions FILE\n" <> usage)
  ([_], _, _, Nothing, _, _) -> die' ("score needs --replay-model FILE (the model that played the games)\n" <> usage)
  ([_], _, _, _, Nothing, _) -> die' ("score needs either --nodes N (the search's node budget) or --static (the model's evaluation, no search), not both\n" <> usage)
  ([_], _, _, _, _, Nothing) -> die' ("score needs --replay-nodes N (the node budget the games were played at)\n" <> usage)
  _ -> die' ("score needs one OUT.csv\n" <> usage)
  where
    budget = case (oNodes o, oStatic o) of
      (Just n, False) -> Just (Just n)
      (Nothing, True) -> Just Nothing
      _ -> Nothing
run "botrows" o = case (oRest o, oModel o, oNodes o) of
  (out : files@(_ : _), Just file, Just nodes) -> do
    m <- readModel file >>= either (\e -> die' (file <> ": " <> e)) pure
    games <- concat <$> mapM (\f -> readFile f >>= either (\e -> die' (f <> ": " <> e)) pure . parseRows) files
    let r = fromMaybe 0 (oRandom o)
        keyOf g = intercalate "," [T.rowA g, T.rowB g, show (T.rowSeed g)]
        doneFile = out <> ".done"
        ids = Set.toList (Set.fromList (concat [[T.rowA g, T.rowB g] | g <- games]))
    when (Map.size (Map.fromList [(keyOf g, ()) | g <- games]) /= length games) $ die' "the same game (a, b, seed) twice in the files"
    lvls <- Map.fromList <$> mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ids
    have <- doesFileExist out
    haveDone <- doesFileExist doneFile
    txt <- if have then readFile out >>= \t -> length t `seq` pure t else pure ""
    dtxt <- if haveDone then readFile doneFile >>= \t -> length t `seq` pure t else pure ""
    when (have && take 1 (lines txt) /= [botRowsHeader]) $ die' (out <> ": not a botrows file of this build (unexpected header)")
    when (any (\t -> not (null t) && last t /= '\n') [txt, dtxt]) $ die' (out <> ": the last line is cut short; repair the file first")
    let done = Set.fromList (lines dtxt)
        inOut = Set.fromList [intercalate "," (take 3 (splitComma l)) | l <- drop 1 (lines txt)]
    unless (inOut `Set.isSubsetOf` done) $ die' (out <> ": holds rows of a game missing from " <> doneFile <> "; repair the files first")
    unless have $ writeFile out (botRowsHeader <> "\n")
    let todo = [g | g <- games, keyOf g `Set.notMember` done]
    printf "%d games, %d already done, %d to replay; labels: %s at %d nodes; %d random moves; on %d cores\n" (length games) (length games - length todo) (length todo) file nodes r =<< getNumCapabilities
    hFlush stdout
    lock <- newMVar ()
    t0 <- getMonotonicTime
    result <- X.try $ parForIO todo $ \g -> do
      let lv i = Map.findWithDefault (error i) i lvls
          rp = replayTournament r (lv (T.rowA g)) (lv (T.rowB g)) (oSize o) (T.rowSeed g)
      _ <- X.evaluate (rpMoves rp)
      either (X.throwIO . userError) pure (checkReplay g rp)
      let rows = botRows m nodes g rp
      _ <- X.evaluate (sum (map length rows))
      withMVar lock $ \_ -> do
        appendFile out (concatMap (<> "\n") rows)
        appendFile doneFile (keyOf g <> "\n")
        t <- getMonotonicTime
        printf "[%.0fs] %s: %s in %d moves, %d rows\n" (t - t0) (keyOf g) (T.rowWinner g) (rpMoves rp) (length rows)
        hFlush stdout
    case result of
      Left e -> die' ("botrows stopped: " <> show (e :: X.IOException))
      Right _ -> printf "done: %d games replayed, every one as stored\n" (length todo)
  _ -> die' ("botrows needs OUT.csv, at least one tournament file, --model FILE and --nodes N\n" <> usage)
run "model" o = case oRest o of
  [out] -> do
    let m = if oWeights o == "e08" then weightsModel fittedWeights else zeroModel
    writeModel out m
    putStrLn ("wrote " <> out <> " (" <> oWeights o <> " weights)")
  _ -> die' usage
run "leafcost" o = do
  models <- mapM (\f -> (,) f <$> (readModel f >>= either die' pure)) (oModels o)
  let nodes = maybe 200000 id (oNodes o)
      evals =
        [("TrapAware (fitted)", TrapAware fittedWeights), ("accessEval", AccessEval defaultAccess)]
          <> [("LearnedEval " <> f, LearnedEval m) | (f, m) <- if null models then [("zero", zeroModel)] else models]
  leafCost (oSize o) (oSeeds o) nodes evals
run "grade-games" o = case oRest o of
  out : dirs@(_ : _) -> do
    let count = fromMaybe 30 (oCount o)
        wanted f = any (`isPrefixOf` f) ["game-", "pvp-", "match-"] && ".json" `isSuffixOf` f
    files <- concat <$> mapM (\d -> map (d </>) . filter wanted <$> listDirectory d) dirs
    rs <- forM (sortOn id files) $ \f -> do
      raw <- BL.readFile f
      case G.recordOfJson raw of
        Left e -> hPutStrLn stderr ("skipped a record that does not read: " <> e) >> pure Nothing
        Right g -> pure g
    excluded <- maybe (pure Set.empty) (fmap (Set.fromList . filter (not . null) . lines) . readFile) (oExclude o)
    let recs = [g | Just g <- rs, not (Set.member (G.renderGameLine g) excluded)]
        dropped = length [() | Just g <- rs, Set.member (G.renderGameLine g) excluded]
        bySha = sortOn (sha256Hex . BC.pack . G.renderGameLine)
        humans = bySha [g | g <- recs, G.grSource g /= "bot-bot"]
        seat d = bySha [g | g <- recs, G.grSource g == "bot-bot", G.grDetail g == d, length (G.grMoves g) - G.grStart g >= 10]
        interleave (a : as) bs = a : interleave bs as
        interleave [] bs = bs
        bots = interleave (seat "ab-phase:4|search-learned-mlp") (seat "search-learned-mlp|ab-phase:4")
        chosen = take count (humans <> bots)
        txt = unlines (map G.renderGameLine chosen)
    when (isJust (oExclude o)) $ printf "--exclude: %d of the file's %d games left out\n" dropped (Set.size excluded)
    when (isJust (oExclude o) && dropped == 0 && not (Set.null excluded)) $ die' "--exclude: no game of that file is in the records; is it a games file of grade-games?"
    writeFile (out <> ".tmp") txt
    renameFile (out <> ".tmp") out
    printf "%d records, %d games: %d people's (%d against a bot, %d between people), %d stored bot matches; wrote %s, sha256 %s\n" (length files) (length chosen) (min count (length humans)) (length [g | g <- humans, G.grSource g == "human-bot"]) (length [g | g <- humans, G.grSource g == "human-human"]) (max 0 (count - length humans) `min` length bots) out (sha256Hex (BC.pack txt))
    forM_ chosen $ \g -> printf "  %s %s %d moves (from %d)\n" (G.gameId g) (G.grSource g) (length (G.grMoves g)) (G.grStart g)
  _ -> die' ("grade-games needs OUT and at least one entries directory\n" <> usage)
run "grade" o = case (oRest o, oModel o, oNodes o) of
  ([out, gamesFile], Just file, Just nodes) -> do
    let scheme = fromMaybe G.Scheme1 (oScheme o)
    m <- readModel file >>= either (\e -> die' (file <> ": " <> e)) pure
    txt <- readFile gamesFile
    games <- mapM (\(i, l) -> either (\e -> die' (gamesFile <> ":" <> show i <> ": " <> e)) pure (G.parseGameLine l)) [(i, l) | (i, l) <- zip [1 :: Int ..] (lines txt), not (null l)]
    when (null games) $ die' (gamesFile <> ": no games")
    forM_ games $ \g -> either (\e -> die' (gamesFile <> ": game " <> G.gameId g <> ": " <> e)) (const (pure ())) (G.gamePositions g)
    weak <- if oNoLadder o then pure [] else mapM (\i -> resolveLevel i >>= either die' (\l -> pure (i, l))) ["ab2", "ab4", "ab-retreat4", "search-access:200000"]
    let ladderNodes = 20000
        rungs
          | oNoLadder o = []
          | otherwise = [G.Rung i l (i == "search-access:200000") | (i, l) <- weak] <> [G.Rung ("search-learned:" <> show ladderNodes) (learnedLevel ("search-learned:" <> show ladderNodes <> "@" <> file) ladderNodes m) True]
    printf "%d games, %d moves; grading scheme %s at %d nodes (solver %d), ladder %s, on %d cores\n" (length games) (sum [length (G.grMoves g) - G.grStart g | g <- games]) (G.schemeName scheme) nodes (G.solverCap nodes) (if null rungs then "none" else intercalate ", " (map G.rungName rungs)) =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    res <- parForIO games $ \g -> do
      s0 <- getMonotonicTime
      (rows, evs, sugg) <- either (\e -> X.throwIO (userError e)) pure (G.gradeGameAll scheme G.defaultThresholds m nodes rungs g)
      let rendered = map G.renderGrade rows
          evalLines = if isJust (oEvals o) then ["{\"game\":\"" <> G.gameId g <> "\",\"k\":" <> show k <> ",\"eval\":" <> G.renderEval p e <> "}" | (k, p, e) <- evs] <> ["{\"game\":\"" <> G.gameId g <> "\",\"k\":" <> show k <> ",\"suggested\":true,\"eval\":" <> G.renderEval p e <> "}" | (k, p, e) <- sugg] else []
      _ <- X.evaluate (sum (map length rendered) + sum (map length evalLines))
      s1 <- getMonotonicTime
      printf "  %s %s: %d rows, %d nodes, %.1f s\n" (G.gameId g) (G.grSource g) (length rows) (sum (map G.mgNodes rows)) (s1 - s0)
      hFlush stdout
      pure (g, rows, rendered, s1 - s0, evalLines)
    t1 <- getMonotonicTime
    let body = unlines (G.gradeHeader : concat [r | (_, _, r, _, _) <- res])
    writeFile (out <> ".tmp") body
    renameFile (out <> ".tmp") out
    forM_ (oEvals o) $ \ef -> do
      writeFile (ef <> ".tmp") (unlines (concat [ls | (_, _, _, _, ls) <- res]))
      renameFile (ef <> ".tmp") ef
    forM_ (oTimes o) $ \tf -> do
      let tl = "game,source,moves,rows,nodes,seconds" : [intercalate "," [G.gameId g, G.grSource g, show (length (G.grMoves g)), show (length rows), show (sum (map G.mgNodes rows)), printf "%.3f" secs] | (g, rows, _, secs, _) <- res]
      writeFile (tf <> ".tmp") (unlines tl)
      renameFile (tf <> ".tmp") tf
    printf "%d rows in %.1f s; wrote %s, sha256 %s\n" (sum [length rows | (_, rows, _, _, _) <- res]) (t1 - t0) out (sha256Hex (BC.pack body))
  ([_, _], Nothing, _) -> die' ("grade needs --model FILE\n" <> usage)
  ([_, _], _, Nothing) -> die' ("grade needs --nodes N\n" <> usage)
  _ -> die' ("grade needs OUT.csv and the games file\n" <> usage)
run "book-humans" o = case oRest o of
  out : dirs@(_ : _) -> do
    files <- concat <$> mapM (\d -> map (d </>) . filter (\f -> "game-" `isPrefixOf` f && ".json" `isSuffixOf` f) <$> listDirectory d) dirs
    rs <- forM (sortOn id files) $ \f -> do
      raw <- BL.readFile f
      case humanGameOf raw of
        Left e -> hPutStrLn stderr ("skipped a record that does not read: " <> e) >> pure Nothing
        Right g -> pure g
    let games = [g | Just g <- rs, not (null (hgMoves g))]
    writeFile (out <> ".tmp") (unlines (map renderHumanGame games))
    renameFile (out <> ".tmp") out
    printf "%d game records, %d games with at least one complete move; wrote %s (level, the person's seat, size and moves only)\n" (length files) (length games) out
  _ -> die' ("book-humans needs OUT and at least one entries directory\n" <> usage)
run "book-frontier" o = case (oRest o, oLayer o) of
  ([out], Just layer) -> do
    let sz = oSize o
        e = fromMaybe 2 (oExhaustive o)
        j = fromMaybe 0.15 (oJitter o)
        k = fromMaybe 3 (oJitterSeeds o)
        minH = fromMaybe 1 (oMinHuman o)
        minW = fromMaybe 0 (oMinWeight o)
        replyIds = fromMaybe defaultReplies (oReplies o)
        plies = layerPlies layer
        -- a ply above the exhaustive ones whose sources are level 5's own positions two plies back
        needPrev = any (\n -> n - 1 > e) plies
    replyLevels <- mapM (\i -> resolveLevel i >>= either die' pure) replyIds
    book <- case oBook o of
      Nothing -> pure Nothing
      Just f -> Just <$> (readFile f >>= either (\err -> die' (f <> ": " <> err)) pure . parseBook)
    prev <- case (needPrev, oPrev o) of
      (False, _) -> pure []
      (True, Nothing) -> die' ("layer " <> show layer <> " needs --prev, the positions of layer " <> show (layer - 1))
      (True, Just f) -> readFile f >>= either (\err -> die' (f <> ": " <> err)) (pure . map lineNode) . parsePositions sz
    humans <- case oHumans o of
      Nothing -> pure Map.empty
      Just f -> humanReplies <$> (readFile f >>= either (\err -> die' (f <> ": " <> err)) pure . parseHumanGames)
    when (needPrev && isNothing book) $ die' ("layer " <> show layer <> " needs --book, the book with the entries of layer " <> show (layer - 1))
    let seeds = [31001 .. 31000 + k]
        humanAt q = [(m, c) | (m, c) <- maybe [] Map.toList (Map.lookup (B.hash q) humans), c >= minH, legalMove q m]
        -- the distinct replies at an opponent's position: the bot levels under jitter, then people's
        replies q =
          let bots = [m | lvl <- replyLevels, sd <- seeds, Just m <- [chooseMove (jitterLevel j (replySeed q sd) lvl) sd q]]
              share = 1 / fromIntegral (max 1 (length bots))
           in [(m, BotReply, 0, share) | m <- bots] <> [(m, HumanReply, c, 1) | (m, c) <- humanAt q]
        missing = [n | n <- prev, ndPly n `elem` map (subtract 2) plies, isNothing (book >>= (`bookMove` ndPosition n))]
    unless (null missing) $ die' (show (length missing) <> " positions of layer " <> show (layer - 1) <> " have no entry in the book (pack every entries file of that layer first)")
    printf "layer %d (plies %s): every move of the first %d plies; replies of %s, %d jitter seeds of +-%.0f%% each; people's replies seen in at least %d games (%d positions); lines of weight under %g cut; on %d cores\n" layer (intercalate "," (map show plies)) e (intercalate "," replyIds) k (j * 100) minH (Map.size humans) minW =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    perPly <- forM plies $ \n -> do
      let draw xs = case oSample o of
            Nothing -> xs
            Just c -> map snd (take c (sortOn fst [(fst (nextWord64 (mkSMGen (fromIntegral (fromMaybe 31001 (oDraw o)) `xor` B.hash (ndPosition x)))), x) | x <- xs]))
      (kind, srcs, nodes) <-
        if n <= e
          then pure ("exhaustive" :: String, 0 :: Int, plyPositions sz n)
          else do
            -- the opponent's positions: every position of the ply before, or level 5's book moves
            let opp
                  | n - 1 <= e = plyPositions sz (n - 1)
                  | otherwise = [childNode x BotReply 0 1 m | x <- prev, ndPly x == n - 2, Just m <- [book >>= (`bookMove` ndPosition x)], B.ending (foldl' (flip B.passUnchecked) (ndPosition x) m) == Nothing]
                picked = draw opp
            done <- newMVar (0 :: Int)
            kids <- parForIO picked $ \q -> do
              rs <- X.evaluate (forceReplies (replies (ndPosition q)))
              c <- modifyMVar done (\x -> pure (x + 1, x + 1))
              when (c `mod` 50 == 0) $ do
                t <- getMonotonicTime
                printf "[%.0fs] ply %d: %d/%d opponent positions\n" (t - t0) n c (length picked)
                hFlush stdout
              pure [childNode q src h sh m | (m, src, h, sh) <- rs, B.ending (foldl' (flip B.passUnchecked) (ndPosition q) m) == Nothing]
            -- the cut: a line below the weight is not followed (people's replies always are)
            let kept = [x | x <- dedupeNodes (concat kids), ndWeight x >= minW || HumanReply `Set.member` ndSources x]
            pure (if isJust (oSample o) then "sampled" else "replies", length opp, kept)
      let srcCount = if kind == "exhaustive" then 0 else min srcs (fromMaybe srcs (oSample o))
      printf "ply %d (own move %d): %d positions (%s); %d opponent positions%s; sources: %s\n" n (ownMoveIndex n) (length nodes) kind srcs (if kind == "sampled" then printf ", %d expanded: %.2f per opponent position, about %.0f for the whole ply" srcCount (fromIntegral (length nodes) / fromIntegral (max 1 srcCount) :: Double) (fromIntegral (length nodes) * fromIntegral srcs / fromIntegral (max 1 srcCount) :: Double) else "" :: String) (sourceSummary nodes)
      hFlush stdout
      pure nodes
    let allNodes = concat perPly
    writeFile (out <> ".tmp") (unlines (map (renderPositionLine . nodeLine) allNodes))
    renameFile (out <> ".tmp") out
    t1 <- getMonotonicTime
    printf "%d positions in %.1f s; wrote %s\n" (length allNodes) (t1 - t0) out
  _ -> die' ("book-frontier needs OUT and --layer J\n" <> usage)
  where
    forceReplies rs = sum [length m + h | (m, _, h, _) <- rs] `seq` rs
    sourceSummary ns = intercalate ", " [name <> " " <> show (length [() | x <- ns, s `Set.member` ndSources x]) | (s, name) <- [(Exhaustive, "every move"), (BotReply, "bot replies"), (HumanReply, "people's replies")]]
-- @book-frontier-merge@: a layer's frontier run as shards over line ranges of
-- @--prev@ (each with @--min-weight 0@), joined: the shards' files in shard
-- order, each ply's positions once with their copies merged as
-- @book-frontier@ merges them ('dedupeNodes'), ply by ply, then the cut. The
-- same positions as one unsharded run; a merged weight can differ from it in
-- the 9th significant digit (the shards' partial weights are read as text).
run "book-frontier-merge" o = case oRest o of
  out : files@(_ : _) -> do
    let sz = oSize o
        minW = fromMaybe 0 (oMinWeight o)
    nodes <- concat <$> forM files (\f -> readFile f >>= either (\err -> die' (f <> ": " <> err)) (pure . map lineNode) . parsePositions sz)
    let plies = Set.toAscList (Set.fromList (map ndPly nodes))
        kept = concat [[x | x <- dedupeNodes [n | n <- nodes, ndPly n == k], ndWeight x >= minW || HumanReply `Set.member` ndSources x] | k <- plies]
    writeFile (out <> ".tmp") (unlines (map (renderPositionLine . nodeLine) kept))
    renameFile (out <> ".tmp") out
    forM_ plies $ \k -> printf "ply %d: %d positions\n" k (length [() | x <- kept, ndPly x == k])
    printf "%d positions from %d files (%d lines), lines of weight under %g cut; wrote %s\n" (length kept) (length files) (length nodes) minW out
  _ -> die' ("book-frontier-merge needs OUT and at least one positions file\n" <> usage)
run "book-entries" o = case oRest o of
  [out, file] -> do
    nodes <- maybe (die' "book-entries needs --nodes N (8000000 for the real book)") pure (oNodes o)
    let base = fromMaybe "search-learned-mlp" (oWith o)
        sz = oSize o
    lvl <- resolveLevel (base <> ":" <> show nodes) >>= either die' pure
    cfg <- case levelAlgorithm lvl of
      Search c | not (scSolver c) -> pure c
      _ -> die' (base <> ": a book needs a search level without the endgame solver")
    ps <- readFile file >>= either (\err -> die' (file <> ": " <> err)) pure . parsePositions sz
    let todo = linesInRange (oRange o) ps
    printf "%s: %d positions, lines %s; each searched by %s (a fresh table each, by node count) on %d cores\n" file (length todo) (maybe "all" (\(a, b) -> show a <> "-" <> show b) (oRange o)) (levelId lvl) =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    done <- newMVar (0 :: Int)
    rows <- parForIO todo $ \(pl, p) -> do
      s0 <- getMonotonicTime
      -- the whole search between the timestamps (an iteration's fields are strict)
      it <- X.evaluate (case S.bestAtBudget (searchOptions cfg (scNodes cfg)) p of Nothing -> Nothing; Just x -> x `seq` Just x)
      s1 <- getMonotonicTime
      row <- case it of
        Nothing -> X.throwIO (userError ("no move at line hash " <> hex16 (plHash pl)))
        Just x -> X.evaluate (let r = renderEntryLine (EntryLine (plHash pl) (S.itMove x) (plPly pl) (S.itScore x) (S.itDepth x) (S.itNodes x)) in length r `seq` r)
      c <- modifyMVar done (\x -> pure (x + 1, x + 1))
      when (c `mod` 10 == 0 || c == length todo) $ do
        t <- getMonotonicTime
        printf "[%.0fs] %d/%d entries (last %.1f s)\n" (t - t0) c (length todo) (s1 - s0)
        hFlush stdout
      pure (row, s1 - s0)
    t1 <- getMonotonicTime
    writeFile (out <> ".tmp") (unlines (entriesHeader base nodes sz : map fst rows))
    renameFile (out <> ".tmp") out
    let ts = map snd rows
    printf "%d entries in %.1f s wall, %.1f s of search (mean %.2f s, max %.2f s per entry); wrote %s\n" (length rows) (t1 - t0) (sum ts) (mean ts) (maximum (0 : ts)) out
  _ -> die' ("book-entries needs OUT and a positions file\n" <> usage)
run "book-pack" o = case oRest o of
  out : files@(_ : _) -> do
    es <- mapM (\f -> readFile f >>= either (\err -> die' (f <> ": " <> err)) pure . parseEntries) files
    b <- either die' pure (packEntries es)
    let txt = renderBook b
    either (\err -> die' ("the packed book does not read back: " <> err)) (const (pure ())) (parseBook txt)
    writeFile (out <> ".tmp") txt
    renameFile (out <> ".tmp") out
    raw <- BS.readFile out
    printf "%d entries files, %d entries, %d positions; %s at %d nodes on %s; wrote %s, sha256 %s\n" (length files) (sum (map (length . snd) es)) (bookSize b) (bkLevel b) (bkNodes b) (sizeName (bkSize b)) out (sha256Hex raw)
  _ -> die' ("book-pack needs OUT.book and at least one entries file\n" <> usage)
run "book-verify" o = case oRest o of
  bookFile : files@(_ : _) -> do
    b <- readFile bookFile >>= either (\err -> die' (bookFile <> ": " <> err)) pure . parseBook
    lvl <- resolveLevel (bkLevel b <> ":" <> show (bkNodes b)) >>= either die' pure
    ps <- concat <$> mapM (\f -> readFile f >>= either (\err -> die' (f <> ": " <> err)) pure . parsePositions (bkSize b)) files
    let inBook = Map.elems (Map.fromList [(plHash pl, p) | (pl, p) <- ps, isJust (bookMove b p)])
        n = fromMaybe 20 (oCount o)
        seed = fromMaybe 31001 (oDraw o)
        sample = map snd (take n (sortOn fst [(fst (nextWord64 (mkSMGen (fromIntegral seed `xor` B.hash p))), p) | p <- inBook]))
    printf "%s: %d entries, %d of them among %d positions; searching %d drawn with seed %d again with %s on %d cores\n" bookFile (bookSize b) (length inBook) (length ps) (length sample) seed (levelId lvl) =<< getNumCapabilities
    hFlush stdout
    t0 <- getMonotonicTime
    res <- parForIO sample $ \p -> do
      m <- X.evaluate (let r = chooseMove lvl 0 p in maybe 0 length r `seq` r)
      pure (B.hash p, bookMove b p, m)
    t1 <- getMonotonicTime
    let bad = [(h, a, c) | (h, a, c) <- res, a /= c]
    forM_ bad $ \(h, a, c) -> hPutStrLn stderr (hex16 h <> ": book " <> maybe "none" renderMoveDigits a <> ", search " <> maybe "none" renderMoveDigits c)
    printf "%d of %d sampled entries equal the search's move at %d nodes (%.1f s)\n" (length res - length bad) (length res) (bkNodes b) (t1 - t0)
    unless (null bad) exitFailure
  _ -> die' ("book-verify needs a book and at least one positions file\n" <> usage)
run "book-coverage" o = case oRest o of
  bookFile : rest -> do
    b <- readFile bookFile >>= either (\err -> die' (bookFile <> ": " <> err)) pure . parseBook
    let hitOf p = isJust (bookMove b p)
        table title rows' = do
          let byJ = Map.fromListWith (\(a1, b1) (a2, b2) -> (a1 + a2, b1 + b2)) [(jj, (1 :: Int, if h then 1 else 0 :: Int)) | (jj, h) <- rows', jj <= 10]
          printf "%s\n" (title :: String)
          printf "  %-8s %10s %10s %8s\n" ("own move" :: String) ("positions" :: String) ("in book" :: String) ("share" :: String)
          forM_ (Map.toList byJ) $ \(jj, (np, nh)) -> printf "  %-8d %10d %10d %8.3f\n" jj np nh (fromIntegral nh / fromIntegral (max 1 np) :: Double)
          hFlush stdout
    case (rest, oWho o) of
      ([file], Just who) -> do
        rows <- readFile file >>= either (\err -> die' (file <> ": " <> err)) pure . parseRows
        let seeds = [oFirst o .. oFirst o + oSeeds o - 1]
            games = [r | r <- rows, rowSeed r `elem` seeds, who `elem` [rowA r, rowB r], rowA r /= rowB r]
            ids = Set.toList (Set.fromList (concat [[rowA r, rowB r] | r <- games]))
        when (null games) $ die' (file <> ": no game of " <> who <> " on seeds " <> show (oFirst o) <> " to " <> show (last seeds))
        bs <- Map.fromList <$> mapM (\i -> resolveBudget i >>= either die' (\x -> pure (i, x))) ids
        let pl i = Map.findWithDefault (error i) i bs
            j = fromMaybe 0 (oJitter o)
            start = startOf o
        hits <- parForIO games $ \r -> do
          let tr@(steps, _, _) = jitteredTrace j start (pl (rowA r)) (pl (rowB r)) (oSize o) (rowSeed r) (gameIndex (rowA r) (rowB r))
          either (X.throwIO . userError) pure (checkTrace r tr)
          X.evaluate (let xs = zip [1 :: Int ..] [hitOf (stPosition st) | st <- steps, stA st == (rowA r == who), isJust (stMove st)] in sum [1 :: Int | (_, True) <- xs] `seq` xs)
        table (printf "%s: %d games of %s on seeds %d to %d from %s" file (length games) who (oFirst o) (last seeds) (startName start)) (concat hits)
      ([], _) -> pure ()
      _ -> die' ("book-coverage takes a tournament file only with --who ID\n" <> usage)
    forM_ (oHumans o) $ \f -> do
      gs <- readFile f >>= either (\err -> die' (f <> ": " <> err)) pure . parseHumanGames
      let botPositions g = [p | (p, _) <- walkMoves (B.newGame (hgSize g)) (hgMoves g), B.toMove p /= hgHuman g]
          rowsOf sel = concat [zip [1 :: Int ..] (map hitOf (botPositions g)) | g <- gs, sel g]
          five = filter ((== "search-learned-mlp") . hgLevel) gs
      table (printf "people's games against level 5 (search-learned-mlp): %d games" (length five)) (rowsOf ((== "search-learned-mlp") . hgLevel))
      table (printf "people's games against every level, the bot's positions: %d games" (length gs)) (rowsOf (const True))
  _ -> die' ("book-coverage needs a book\n" <> usage)
run cmd _ = die' ("unknown command " <> cmd <> "\n" <> usage)

-- | Measurement M2 (spec @.ai/specs/2026-12-01-learned-eval-bot.md@, F4):
-- each leaf evaluation in the search at a node budget, sequentially on the
-- calling thread over the same positions, and each evaluation alone.
leafCost :: Size -> Int -> Int -> [(String, SearchEval)] -> IO ()
leafCost s seeds nodes evals = do
  let ps = leafPositions s seeds
  _ <- X.evaluate (sum (map B.segmentCount ps))
  printf "%d positions (every 8th complete move of %d games of search:2000, %s); search at %d nodes, one core\n" (length ps) seeds (sizeName s) nodes
  hFlush stdout
  forM_ evals $ \(name, ev) -> do
    let cfg = SearchConfig {scTimeMs = 1000, scNodes = nodes, scSolver = False, scEval = ev, scReductions = True, scLeafOrder = False}
        leaf = S.soEval (searchOptions cfg nodes)
    t0 <- getMonotonicTime
    ns <- mapM (\p -> X.evaluate (maybe 0 (\it -> length (S.itMove it) `seq` S.itNodes it) (S.bestAtBudget (searchOptions cfg nodes) p))) ps
    t1 <- getMonotonicTime
    -- the evaluation alone, repeated for about a second
    let once r = sum [leaf (if even r then First else Second) p `mod` 7 | p <- ps]
        loop r tA acc = do
          v <- X.evaluate (once r)
          t <- getMonotonicTime
          if t - tA > 1 then pure (r + 1, t - tA, acc + v) else loop (r + 1) tA (acc + v)
    tA <- getMonotonicTime
    (reps, dt, _) <- loop (0 :: Int) tA 0
    printf "%-34s %8.1f ms per search (%d nodes avg, %.2f us per node, %.2f s per %d nodes), %6.2f us per evaluation\n" name ((t1 - t0) * 1000 / fromIntegral (max 1 (length ps))) (sum ns `div` max 1 (length ns)) ((t1 - t0) * 1e6 / fromIntegral (max 1 (sum ns))) ((t1 - t0) * fromIntegral nodes / fromIntegral (max 1 (sum ns))) nodes (dt * 1e6 / fromIntegral (reps * length ps))
    hFlush stdout

-- | The positions of @leafcost@ and @matrixcost@: every 8th complete move
-- of @seeds@ games of @search:2000@ against itself, games not over.
leafPositions :: Size -> Int -> [B.Position]
leafPositions s seeds = [p | g <- games, Right p0 <- [B.replay s []], (k, p) <- zip [0 :: Int ..] (starts p0 g), k `mod` 8 == 0, B.ending p == Nothing]
  where
    base = maybe (error "search:2000") id (parseLevel "search:2000")
    games = [grPasses (playGameRecord base base s sd) | sd <- [1 .. seeds]]
    starts p0 g = [p | (_, p, _) <- moveStarts p0 [] g]

-- | The leaf cost of a node-matrix model (brief
-- @.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md@): per
-- call on one core, today's leaf against the inputs of models B and C and a
-- dense first layer over them. Model C's first layer takes the 99 matrix
-- values, the 99 bounce flags, the ball one hot (99), k and d for both
-- goals and the seal state one hot: 305 inputs, with random weights. A
-- plain dense product, the way 'L.netOutput' computes today's first layer;
-- the one-hot and flag inputs leave room for a sparser one.
matrixCost :: Size -> Int -> IO ()
matrixCost s seeds = do
  let ps = leafPositions s seeds
      layer h k = either error id (mkLayer (chunk k (take (h * k) (randoms (fromIntegral (h + k))))) (replicate h 0.01))
      own p = attacks (other (B.toMove p))
      att p = attacks (B.toMove p)
      calls =
        [ ("today: featureVector (15 features)", \p -> sum (snd (featureVector p)))
        , ("today: E34 MLP leaf (it08, 19-64-1)", modelScore Mlp.releaseModel)
        , ("dropped by B/C: reachableEnds + freeSpace", \p -> length (B.reachableEnds p) + B.freeSpace p)
        , ("node matrix + ball (oriented)", \p -> sum (orientedMatrix p) + orientedBall p)
        , ("two goalAccess searches (k, d)", \p -> let both g = let (k, d) = B.goalAccess 3 p g in k + maybe 0 id d in both (own p) + both (att p))
        , ("C inputs (matrix, flags, ball, k, d, seal)", \p -> VU.length (matrixInputs True p))
        ]
          <> [ (name <> " leaf: inputs + " <> show k <> "-" <> show h <> "-1 dense", \p -> round (1000 * denseLeaf l1 l2 (matrixInputs withD p)))
             | (name, withD) <- [("B", False), ("C", True)]
             , h <- [64, 128]
             , let k = matrixInputCount s withD
                   l1 = layer h k
                   l2 = layer 1 h
             ]
  _ <- X.evaluate (sum (map B.segmentCount ps))
  printf "%d positions (every 8th complete move of %d games of search:2000, %s), one core\n" (length ps) seeds (sizeName s)
  forM_ calls $ \(name, f) -> do
    let once r = sum [f p `mod` (7 + r `mod` 2) | p <- ps]
        loop r tA acc = do
          v <- X.evaluate (once r)
          t <- getMonotonicTime
          if t - tA > 2 then pure (r + 1, t - tA, acc + v) else loop (r + 1) tA (acc + v)
    tA <- getMonotonicTime
    (reps, dt, _) <- loop (0 :: Int) tA 0
    printf "%-48s %7.2f us per call\n" (name :: String) (dt * 1e6 / fromIntegral (reps * length ps))
    hFlush stdout
  where
    chunk k xs = case splitAt k xs of
      (a, []) -> [a]
      (a, rest) -> a : chunk k rest
    randoms :: Word -> [Double]
    randoms sd = go (mkSMGen (fromIntegral sd))
      where
        go g = let (d, g') = nextDouble g in (d - 0.5) * 0.1 : go g'

-- | 'parMapIO' forces only to weak head normal form; this forces every
-- mined case (each one's proof) on the worker thread.
forceCases :: [TacticCase] -> [TacticCase]
forceCases cs = sum (map tcMoves cs) `seq` cs

showProof :: S.Proof -> String
showProof (S.ProvenWin _ k) = "win in " <> show k
showProof (S.ProvenLoss _ k) = "loss in " <> show k
showProof S.Unknown = "unknown"

readCases :: FilePath -> IO [TacticCase]
readCases f = readFile f >>= either (\e -> die' (f <> ": " <> e)) pure . parseCases

-- | A game file: comment lines starting with @#@, then the size, then the
-- passes as direction names.
readGameFile :: FilePath -> IO (String, Size, [Direction])
readGameFile f = do
  ls <- filter (\l -> not (null (words l)) && take 1 l /= "#") . lines <$> readFile f
  case ls of
    sz : rest | Just s <- parseSize (unwords (words sz)), Just ps <- parsePasses (unwords rest) -> pure (takeName f, s, ps)
    _ -> die' (f <> ": expected a size line and a pass list")
  where
    takeName = takeBaseName

-- | The experimental retreat levels (spec
-- @.ai/specs/2026-11-28-retreat-evaluation-experiment.md@), and the
-- guarded candidates of E17 and E18: the levels whose guard is counted.
isRetreat :: Algorithm -> Bool
isRetreat (AlphaBetaRetreat _) = True
isRetreat (MctsRetreat _) = True
isRetreat (AlphaBetaPhase _ _) = True
isRetreat (AlphaBetaRetreatSafe _ _) = True
isRetreat _ = False

-- | The candidate with the stuck-trap filter (E18).
isSafeRetreat :: Algorithm -> Bool
isSafeRetreat (AlphaBetaRetreatSafe _ _) = True
isSafeRetreat _ = False

-- | The stuck-trap check over every open root move of one position (B4):
-- how many needed the full check (the cheap proof did not rule a trap
-- out), how many of those hit the root cap, and how many were traps.
trapCensus :: B.Position -> (Int, Int, Int)
trapCensus p =
  let full = [q | (_, q) <- completeMoves p, B.ending q == Nothing, not (B.noStuckReply q)]
      rs = map (trapCheck True) full
   in (length full, length (filter (== Nothing) rs), length (filter (== Just True) rs))

-- | The no-concede guard over every root move of one position: how many
-- checks needed the full move generation (the flood fill did not rule a
-- goal out), and how many of those hit the guard's cap. A sample of the
-- guard checks the search makes inside its tree.
rootCensus :: B.Position -> (Int, Int)
rootCensus p =
  let full = [q | (_, q) <- completeMoves p, B.ending q == Nothing, B.goalMaybeReachable q]
   in (length full, length [() | q <- full, guardCheck q == Nothing])

-- | 'playGameRecord' with each bot move timed: the result and the seconds per
-- move of each level, and for a retreat level the guard census at the root
-- of each of its moves ('rootCensus'), for @ab-retreat-safe@ the stuck-trap
-- census ('trapCensus'), and the game's length in complete moves. Seeded
-- the same way.
timedGame :: Bool -> Level -> Level -> Size -> Int -> IO (Maybe Bool, [Double], [Double], [(Bool, (Int, Int))], [(Bool, (Int, Int, Int))], Int)
timedGame clock a b s seed = do
  let aSeat = if even seed then First else Second
      start = opening seed (4 :: Int) (B.newGame s)
      play p n ta tb cs ts
        | isJust (B.ending p) || n > 300 = pure (p, ta, tb, cs, ts, n)
        | otherwise = do
            let isA = (B.toMove p == First) == even seed
                lvl = if isA then a else b
            t0 <- getMonotonicTime
            mm <-
              if clock
                then chooseMoveTimed lvl (seed * 1000 + n) p
                else X.evaluate (forceMove (chooseMove lvl (seed * 1000 + n) p))
            t1 <- getMonotonicTime
            let (ta', tb') = if isA then (t1 - t0 : ta, tb) else (ta, t1 - t0 : tb)
            cs' <-
              if isRetreat (levelAlgorithm lvl)
                then (\c -> (isA, c) : cs) <$> X.evaluate (let c@(x, y) = rootCensus p in x `seq` y `seq` c)
                else pure cs
            ts' <-
              if isSafeRetreat (levelAlgorithm lvl)
                then (\c -> (isA, c) : ts) <$> X.evaluate (let c@(x, y, z) = trapCensus p in x `seq` y `seq` z `seq` c)
                else pure ts
            case mm of
              Nothing -> pure (p, ta', tb', cs', ts', n)
              Just m -> play (foldl (flip B.passUnchecked) p m) (n + 1) ta' tb' cs' ts'
  (final, ta, tb, cs, ts, len) <- play start (0 :: Int) [] [] [] []
  pure (fmap ((== aSeat) . winner) (B.ending final), ta, tb, cs, ts, len)
  where
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)

-- Goal access (E20, E22) --------------------------------------------------------------

-- | P4: the goal-access primitives timed on one core, over every position
-- along @--seeds@ games of @ab2@ against @ab4@ (both colours). Each
-- primitive runs on every position for both goals, repeated until about a
-- second has passed.
accessBench :: Opts -> IO ()
accessBench o = do
  let lv i = maybe (error i) id (parseLevel i)
      games = [grPasses (playGameRecord (lv a) (lv b) (oSize o) sd) | sd <- [1 .. oSeeds o], (a, b) <- [("ab2", "ab4"), ("ab4", "ab2")]]
      ps = [p | g <- games, k <- [0 .. length g - 1], Right p <- [B.replay (oSize o) (take k g)], B.ending p == Nothing]
  _ <- X.evaluate (sum (map B.segmentCount ps))
  let n = length ps
      sealedShare g = length (filter (`B.goalSealed` g) ps)
  printf "%d positions from %d games (%s); sealed: top %d, bottom %d\n" n (length games) (sizeName (oSize o)) (sealedShare TopGoal) (sealedShare BottomGoal)
  let bench :: String -> (Int -> B.Position -> Goal -> Int) -> IO ()
      bench name f = do
        let once r = sum [f r p g | p <- ps, g <- if even r then [TopGoal, BottomGoal] else [BottomGoal, TopGoal]]
            loop r t0 acc = do
              v <- X.evaluate (once r)
              t <- getMonotonicTime
              if t - t0 > 1 then pure (r + 1, t - t0, acc + v) else loop (r + 1) t0 (acc + v)
        t0 <- getMonotonicTime
        (reps, dt, v) <- loop 0 t0 0
        printf "%-24s %8.2f us per call  (%d calls, checksum %d)\n" name (dt * 1e6 / fromIntegral (reps * 2 * n)) (reps * 2 * n) v
  bench "goalSealed" (\_ p g -> if B.goalSealed p g then 1 else 0)
  bench "goalPaths 3" (\_ p g -> B.goalPaths 3 p g)
  bench "goalDistance" (\_ p g -> maybe 99 id (B.goalDistance p g))
  bench "goalAccess 3" (\_ p g -> let (k, d) = B.goalAccess 3 p g in k + maybe 99 id d)
  bench "accessEval (default)" (\_ p g -> accessEval defaultAccess (if g == TopGoal then First else Second) p `mod` 7)
  hFlush stdout

-- | One game seeded as 'playGameRecord', each bot move timed: the first
-- level's result, the seconds per move of each level, the number of
-- complete moves, and the goal sealed first with the number of the move
-- that sealed it.
tracedGame :: Level -> Level -> Size -> Int -> IO (Maybe Bool, [Double], [Double], Int, Maybe (Goal, Int))
tracedGame a b s seed = do
  let aSeat = if even seed then First else Second
      start = opening seed (4 :: Int) (B.newGame s)
      firstSealed p = [g | g <- [TopGoal, BottomGoal], B.goalSealed p g]
      play p n ta tb sealedFirst
        | isJust (B.ending p) || n > 300 = pure (p, ta, tb, n, sealedFirst)
        | otherwise = do
            let isA = (B.toMove p == First) == even seed
                lvl = if isA then a else b
            t0 <- getMonotonicTime
            mm <- X.evaluate (forceMove (chooseMove lvl (seed * 1000 + n) p))
            t1 <- getMonotonicTime
            let (ta', tb') = if isA then (t1 - t0 : ta, tb) else (ta, t1 - t0 : tb)
            case mm of
              Nothing -> pure (p, ta', tb', n, sealedFirst)
              Just m -> do
                let q = foldl (flip B.passUnchecked) p m
                    sf = case (sealedFirst, firstSealed q) of
                      (Nothing, g : _) | B.ending q == Nothing -> Just (g, n + 1)
                      _ -> sealedFirst
                play q (n + 1) ta' tb' sf
  (final, ta, tb, n, sf) <- play start (0 :: Int) [] [] Nothing
  pure (fmap ((== aSeat) . winner) (B.ending final), ta, tb, n, sf)
  where
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)

-- | @match@ with the mechanism check of T3: whose own goal got sealed
-- first, how those games ended, and each side's short-game losses (under
-- 30 complete moves).
traceMatch :: Level -> Level -> Opts -> IO ()
traceMatch a b o = do
  rs <- parForIO [1 .. oSeeds o] (\sd -> do r <- tracedGame a b (oSize o) sd; pure (sd, r))
  let aWins = length [() | (_, (Just True, _, _, _, _)) <- rs]
      bWins = length [() | (_, (Just False, _, _, _, _)) <- rs]
      avg xs = if null xs then 0 else sum xs / fromIntegral (length xs) :: Double
      ta = concat [t | (_, (_, t, _, _, _)) <- rs]
      tb = concat [t | (_, (_, _, t, _, _)) <- rs]
      aSeat sd = if even sd then First else Second
      -- whose own goal was sealed first: Just True for the first level's
      ownOfA sd g = g == attacks (other (aSeat sd))
      sealedBy who = [(w, k) | (sd, (w, _, _, _, Just (g, k))) <- rs, ownOfA sd g == who]
      unsealed = [w | (_, (w, _, _, _, Nothing)) <- rs]
      count v ws = length (filter (== Just v) ws)
      short v = length [() | (_, (w, _, _, n, _)) <- rs, w == Just v, n < 30]
      avgK xs = avg (map (fromIntegral . snd) xs)
  printf "%s: %s won %d, %s won %d, %d cut off, of %d games\n" (sizeName (oSize o)) (levelId a) aWins (levelId b) bWins (length rs - aWins - bWins) (length rs)
  printf "time per move: %s avg %.0f ms max %.0f ms; %s avg %.0f ms max %.0f ms\n" (levelId a) (avg ta * 1000) (maximum (0 : ta) * 1000) (levelId b) (avg tb * 1000) (maximum (0 : tb) * 1000)
  printf "%s's own goal sealed first: %d games (at move %.1f on average), %s won %d\n" (levelId a) (length (sealedBy True)) (avgK (sealedBy True)) (levelId a) (count True (map fst (sealedBy True)))
  printf "%s's own goal sealed first: %d games (at move %.1f on average), %s won %d\n" (levelId b) (length (sealedBy False)) (avgK (sealedBy False)) (levelId a) (count True (map fst (sealedBy False)))
  printf "no goal sealed: %d games, %s won %d\n" (length unsealed) (levelId a) (count True unsealed)
  printf "losses under 30 moves: %s %d, %s %d\n" (levelId a) (short False) (levelId b) (short True)
  hFlush stdout

splitComma :: String -> [String]
splitComma str = case break (== ',') str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitComma t

-- | The opponent levels of @book-frontier@ (E50-S02): the server's levels 1
-- to 5 by their counts, level 5 at its server budget of about 500 000 nodes.
defaultReplies :: [String]
defaultReplies = ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-mlp:500000"]

-- | The jitter seed of an opponent's reply in a position: the position's hash
-- and the reply seed, so each position gets its own draws.
replySeed :: B.Position -> Int -> Word64
replySeed q sd = B.hash q `xor` (fromIntegral sd * 0x9E3779B97F4A7C15)

-- | The positions before each complete move, with the move.
walkMoves :: B.Position -> [Move] -> [(B.Position, Move)]
walkMoves _ [] = []
walkMoves p (m : ms) = (p, m) : walkMoves (foldl' (flip B.passUnchecked) p m) ms

mean :: [Double] -> Double
mean [] = 0
mean xs = sum xs / fromIntegral (length xs)
