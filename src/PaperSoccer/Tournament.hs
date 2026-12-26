-- | The round-robin tournament of @bot-tune tournament@ (spec
-- @.ai/specs/2026-11-30-tournament-and-search-access.md@, T1): which games a
-- run plays, one timed game, the CSV rows of the record
-- (@.ai/specs/research/2026-11-30-bot-tournament/README.md@, "The CSV
-- schema") and the resumable runner that appends them.
--
-- The plan and the rows are pure; only 'playTimed', 'playClocked' (the clock)
-- and 'runTournament' (the file) do IO.
module PaperSoccer.Tournament
  ( -- * The plan
    GameKey
  , tournamentPlan
  , missingGames
    -- * One game
  , TimedGame (..)
  , playTimed
  , playClocked
  , playTimedR
  , playClockedR
  , randomOpening
  , randomMoves
  , playFinalR
    -- * The CSV rows
  , Row (..)
  , csvHeader
  , gameRow
  , renderRow
  , parseRows
    -- * The runner
  , runTournament
  )
where

import Control.Concurrent.MVar (newMVar, withMVar)
import Control.Exception qualified as X
import Control.Monad (when)
import Data.List (intercalate, nub, tails)
import Data.Maybe (isJust)
import Data.Set qualified as Set
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Level, Move, chooseMove, chooseMoveTimed, completeMoves, modLen, nextInt64)
import PaperSoccer.Ladder (parForIO)
import System.Directory (doesFileExist)
import System.Random.SplitMix (mkSMGen)
import Text.Read (readMaybe)

-- The plan ------------------------------------------------------------------------------

-- | A game of the tournament: the first argument of 'PaperSoccer.Ladder.playGame'
-- (column @a@), the second (column @b@) and the seed.
type GameKey = (String, String, Int)

-- | Every game of a round robin, in playing order: seed by seed, every unordered
-- pair of the (deduplicated) ids, each in both argument orders, so the two games
-- of a pair and seed are the same opening with colours swapped. With
-- @Just w@ only the pairs containing @w@ are played.
tournamentPlan :: Maybe String -> [String] -> [Int] -> [GameKey]
tournamentPlan with ids seeds =
  [(x, y, sd) | sd <- seeds, (a, b) <- pairs, (x, y) <- [(a, b), (b, a)]]
  where
    pairs = [(a, b) | (a : bs) <- tails (nub ids), b <- bs, maybe True (`elem` [a, b]) with]

-- | The games of the plan not yet in the file (a resumed run plays only these).
missingGames :: [Row] -> [GameKey] -> [GameKey]
missingGames done = filter (`Set.notMember` Set.fromList (map rowKey done))

-- One game ------------------------------------------------------------------------------

-- | A finished game with the think time of every move, in seconds.
data TimedGame = TimedGame
  { tgWinner :: Maybe Bool
  -- ^ @Just True@ when the first level won, @Nothing@ for a game cut off
  , tgMoves :: Int
  -- ^ complete moves after the opening, as 'PaperSoccer.Ladder.grMoves'
  , tgTimesA :: [Double]
  , tgTimesB :: [Double]
  }
  deriving (Show)

-- | 'PaperSoccer.Ladder.playGameRecord' with each move timed: the same seats,
-- the same four seeded opening passes, the same bot seeds and the same cut-off
-- after 300 moves. The bots play by their counts, never the clock, so the
-- winner and the length do not depend on the times. A final call that finds no
-- move is timed too.
playTimed :: Level -> Level -> Size -> Int -> IO TimedGame
playTimed = playTimedR 0

-- | 'playTimed' after @r@ random complete moves (E34 addendum J1).
playTimedR :: Int -> Level -> Level -> Size -> Int -> IO TimedGame
playTimedR = playWith (\l sd p -> X.evaluate (forceMove (chooseMove l sd p)))
  where
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m

-- | 'playTimed' with the bots on their time limit, as the server plays a public
-- level ('chooseMoveTimed'): a search level thinks for its limit (1 s) instead
-- of its node budget, @ab-retreat4@ has its bound, the others play by their
-- counts. The game depends on the machine's speed and load, so it is not
-- reproducible (E33, the clock series of @bot-tune tournament --timed@).
playClocked :: Level -> Level -> Size -> Int -> IO TimedGame
playClocked = playClockedR 0

-- | 'playClocked' after @r@ random complete moves (E34 addendum J1).
playClockedR :: Int -> Level -> Level -> Size -> Int -> IO TimedGame
playClockedR = playWith chooseMoveTimed

-- | The start of a game: the four seeded opening passes of
-- 'PaperSoccer.Ladder.playGameRecord', then @r@ complete moves chosen
-- uniformly by the seed, as @bot-tune selfplay@ plays them (S1). The same
-- seed gives the same start for both colours, so a pair's two games on a seed
-- are the same opening with colours swapped. A game that ends during the
-- random moves starts over, and its seed counts as degenerate (no bot moved).
-- With @r = 0@ it is the opening of every earlier tournament.
randomOpening :: Int -> Size -> Int -> B.Position
randomOpening r s seed = snd (randomMoves r seed (opening seed (4 :: Int) (B.newGame s)))
  where
    opening _ 0 p = p
    opening sd k p = case B.legalPasses p of
      [] -> p
      ds -> opening (sd * 31 + 7) (k - 1) (B.passUnchecked (ds !! (sd `mod` length ds)) p)

-- | @r@ complete moves from a position, each chosen uniformly among
-- 'completeMoves' (one per distinct resulting position) by a SplitMix
-- generator seeded with @seed@: the moves played and the position reached.
-- It stops early when the game ends or the mover is stuck. The random part of
-- 'randomOpening'; @bot-tune tournament --empty --random R@ plays it from the
-- empty board (E50-S01b, "PaperSoccer.OpeningMatch").
randomMoves :: Int -> Int -> B.Position -> ([Move], B.Position)
randomMoves r seed = go r (mkSMGen (fromIntegral seed))
  where
    go 0 _ p = ([], p)
    go k g p
      | isJust (B.ending p) = ([], p)
      | otherwise = case completeMoves p of
          [] -> ([], p)
          ms ->
            let (i, g') = nextInt64 g
                (m, p') = ms !! modLen i ms
                (rest, final) = go (k - 1 :: Int) g' p'
             in (m : rest, final)

-- | The game of 'playTimed', with the way a bot chooses its move given.
playWith :: (Level -> Int -> B.Position -> IO (Maybe Move)) -> Int -> Level -> Level -> Size -> Int -> IO TimedGame
playWith choose r a b s seed = fst <$> playWithFinal choose r a b s seed

-- | 'playTimedR' and the position the game ended in (E47, #240: where the
-- ball was when a game of a tournament file ended, @bot-tune endings@). The
-- same game: a row of a file replays to it from its levels and seed.
playFinalR :: Int -> Level -> Level -> Size -> Int -> IO (TimedGame, B.Position)
playFinalR = playWithFinal (\l sd p -> X.evaluate (forceMove (chooseMove l sd p)))
  where
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m

playWithFinal :: (Level -> Int -> B.Position -> IO (Maybe Move)) -> Int -> Level -> Level -> Size -> Int -> IO (TimedGame, B.Position)
playWithFinal choose r a b s seed = do
  (final, n, ta, tb) <- play start 0 [] []
  pure (TimedGame (fmap ((== aSeat) . winner) (B.ending final)) n (reverse ta) (reverse tb), final)
  where
    aSeat = if even seed then First else Second
    start = randomOpening r s seed
    play p n ta tb
      | isJust (B.ending p) || n > 300 = pure (p, n, ta, tb)
      | otherwise = do
          let isA = (B.toMove p == First) == even seed
          t0 <- getMonotonicTime
          mm <- choose (if isA then a else b) (seed * 1000 + n) p
          t1 <- getMonotonicTime
          let (ta', tb') = if isA then (t1 - t0 : ta, tb) else (ta, t1 - t0 : tb)
          case mm of
            Nothing -> pure (p, n, ta', tb')
            Just m -> play (foldl (flip B.passUnchecked) p m) (n + 1 :: Int) ta' tb'

-- The CSV rows --------------------------------------------------------------------------

-- | One row of a tournament file. Times are whole milliseconds.
data Row = Row
  { rowA :: String
  , rowB :: String
  , rowSeed :: Int
  , rowFirst :: String
  -- ^ the id playing the 'First' side: @a@ on an even seed, @b@ on an odd one
  , rowWinner :: String
  -- ^ @a@, @b@, or @none@ for a game cut off
  , rowMoves :: Int
  , rowTimesA :: [Int]
  , rowTimesB :: [Int]
  }
  deriving (Eq, Show)

rowKey :: Row -> GameKey
rowKey r = (rowA r, rowB r, rowSeed r)

csvHeader :: String
csvHeader = "a,b,seed,first,winner,moves,a_ms_total,a_moves,a_ms_max,b_ms_total,b_moves,b_ms_max,a_ms_list,b_ms_list"

-- | The row of a finished game (times rounded to milliseconds).
gameRow :: GameKey -> TimedGame -> Row
gameRow (x, y, sd) g =
  Row
    { rowA = x
    , rowB = y
    , rowSeed = sd
    , rowFirst = if even sd then x else y
    , rowWinner = maybe "none" (\aw -> if aw then x else y) (tgWinner g)
    , rowMoves = tgMoves g
    , rowTimesA = ms (tgTimesA g)
    , rowTimesB = ms (tgTimesB g)
    }
  where
    ms = map (round . (* 1000))

-- | One CSV line, without the newline. The totals, counts and maxima are
-- derived from the lists.
renderRow :: Row -> String
renderRow r =
  intercalate "," $
    [rowA r, rowB r, show (rowSeed r), rowFirst r, rowWinner r, show (rowMoves r)]
      <> stats (rowTimesA r)
      <> stats (rowTimesB r)
      <> [unwords (map show (rowTimesA r)), unwords (map show (rowTimesB r))]
  where
    stats ts = [show (sum ts), show (length ts), show (maximum (0 : ts))]

-- | The rows of a tournament file. The columns are found by the header's names;
-- the totals, counts and maxima are not read (they follow from the lists).
parseRows :: String -> Either String [Row]
parseRows txt = case lines txt of
  [] -> Right []
  (h : rest) -> do
    let names = splitOn ',' h
        col n = maybe (Left ("missing column " <> n)) Right (lookup n (zip names [0 :: Int ..]))
    ca <- col "a"
    cb <- col "b"
    cs <- col "seed"
    cf <- col "first"
    cw <- col "winner"
    cm <- col "moves"
    cla <- col "a_ms_list"
    clb <- col "b_ms_list"
    let one (ln, l) = do
          let fs = splitOn ',' l
              at i = if i < length fs then Right (fs !! i) else Left ("line " <> show ln <> ": too few columns")
              num what v = maybe (Left ("line " <> show ln <> ": bad " <> what <> " " <> show v)) Right (readMaybe v)
              list v = mapM (num "time") (words v)
          Row
            <$> at ca
            <*> at cb
            <*> (at cs >>= num "seed")
            <*> at cf
            <*> at cw
            <*> (at cm >>= num "moves")
            <*> (at cla >>= list)
            <*> (at clb >>= list)
    mapM one [(ln, l) | (ln, l) <- zip [2 :: Int ..] rest, not (null l)]

splitOn :: Char -> String -> [String]
splitOn c s = case break (== c) s of
  (h, []) -> [h]
  (h, _ : r) -> h : splitOn c r

-- The runner ----------------------------------------------------------------------------

-- | Plays the games of the plan that are not yet in the file, on every core,
-- and appends each row as soon as its game ends, so an interrupted run loses at
-- most the games in flight and the next run resumes. A missing file is created
-- with the header; a file with another header, a malformed row or a last line
-- cut short is refused rather than extended. The player is passed in (normally
-- 'playTimed' on the parsed levels) and @say@ gets one progress line per game.
-- Returns the rows written by this run, in plan order.
runTournament :: (GameKey -> IO TimedGame) -> FilePath -> [GameKey] -> (String -> IO ()) -> IO [Row]
runTournament player out plan say = do
  exists <- doesFileExist out
  txt <- if exists then readFile out >>= \s -> length s `seq` pure s else pure ""
  when (not (null txt) && last txt /= '\n') $ X.throwIO (userError (out <> ": the last line is cut short; repair the file first"))
  done <- case txt of
    "" -> writeFile out (csvHeader <> "\n") >> pure []
    _
      | takeWhile (/= '\n') txt /= csvHeader -> X.throwIO (userError (out <> ": not a tournament file (unexpected header)"))
      | otherwise -> either (X.throwIO . userError . ((out <> ": ") <>)) pure (parseRows txt)
  let todo = missingGames done plan
      already = length plan - length todo
  say (show (length plan) <> " games in plan, " <> show already <> " already done, " <> show (length todo) <> " to play")
  lock <- newMVar ()
  t0 <- getMonotonicTime
  parForIO todo $ \k@(x, y, sd) -> do
    r <- gameRow k <$> player k
    withMVar lock $ \_ -> do
      appendFile out (renderRow r <> "\n")
      t <- getMonotonicTime
      say ("[" <> show (round (t - t0) :: Int) <> "s] " <> x <> " vs " <> y <> " seed " <> show sd <> " -> " <> rowWinner r <> " (" <> show (rowMoves r) <> " moves)")
    pure r
