{-# LANGUAGE BangPatterns #-}

-- | Games from the positions of lost games, with the node budget jittered
-- per move (@bot-tune from-positions@; measurement 2b of the research note
-- @.ai/specs/research/2026-12-14-where-it08-loses/@).
--
-- A search level plays by its node count and ignores the seed, so a game of
-- a tournament file replays exactly from its levels and seed
-- ('replayTournament'), and N games from one of its positions would be one
-- game played N times. Here each move's node budget is drawn uniformly
-- within ±jitter of the level's nominal budget, from a seed per game and
-- move, which stands in for the clock (whose node count varies from move to
-- move anyway) and makes the games differ. With jitter 0 a game is the
-- replay's own continuation.
--
-- Everything is pure except 'runFromPositions', which writes the file.
module PaperSoccer.FromPositions
  ( -- * The jittered budget
    jitterSeed
  , jitterNodes
  , jitterLevel
  , canJitter
    -- * Losses and their positions
  , lostGames
  , positionAfter
  , playOnJittered
  , resultFor
    -- * The file
  , fromPositionsHeader
  , BlockKey
  , doneBlocks
  , runFromPositions
  ) where

import Control.Concurrent.MVar (modifyMVar_, newMVar)
import Control.Exception qualified as X
import Control.Monad (forM_, unless, when)
import Data.List (intercalate, sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Set qualified as Set
import Data.Word (Word64)
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig (..), chooseMove)
import PaperSoccer.Ladder (parForIO)
import PaperSoccer.SelfPlay (Replayed (..), checkReplay)
import PaperSoccer.Tournament (Row (..))
import PaperSoccer.TournamentElo (degenerateSeeds)
import System.Directory (doesFileExist)
import System.Random.SplitMix (mkSMGen, nextDouble)
import Text.Printf (printf)
import Text.Read (readMaybe)

-- The jittered budget ----------------------------------------------------------------

-- | The seed of one move's budget: the game's seed, the point k, the game's
-- index at that point and the move's number (from 0 at the game's start, as
-- the bot seeds @seed * 1000 + n@ count). One-to-one while k, the index and
-- the move number stay below 1000 (a game is cut off after 300 moves;
-- @bot-tune from-positions@ refuses more than 1000 games per point).
jitterSeed :: Int -> Int -> Int -> Int -> Word64
jitterSeed seed k i n = fromIntegral (((seed * 1000 + k) * 1000 + i) * 1000 + n)

-- | The node budget of one move: @round (nominal * (1 + u))@ with @u@
-- uniform in @[-jitter, jitter)@, drawn from the seed; at least 1. With
-- jitter 0 it is the nominal budget.
jitterNodes :: Double -> Word64 -> Int -> Int
jitterNodes j s nominal = max 1 (round (fromIntegral nominal * (1 + u) :: Double))
  where
    (d, _) = nextDouble (mkSMGen s)
    u = j * (2 * d - 1)

-- | The level with its node budget jittered for one move ('jitterNodes').
-- Only a search level has a node budget; any other level is returned as it
-- is (check 'canJitter' first).
jitterLevel :: Double -> Word64 -> Level -> Level
jitterLevel j s l = case levelAlgorithm l of
  Search c -> l {levelAlgorithm = Search c {scNodes = jitterNodes j s (scNodes c)}}
  _ -> l

-- | Whether 'jitterLevel' changes the level: a search level (a node budget).
canJitter :: Level -> Bool
canJitter l = case levelAlgorithm l of
  Search _ -> True
  _ -> False

-- Losses and their positions -----------------------------------------------------------

-- | The games of a tournament file that @loser@ lost, in either seat, by seed
-- (then by the columns @a@, @b@), leaving out the degenerate seeds of
-- @bot-tune elo@ ('degenerateSeeds': every game of the seed ended after at
-- most one move) and games cut off.
lostGames :: String -> [Row] -> [Row]
lostGames loser rows =
  sortOn
    (\r -> (rowSeed r, rowA r, rowB r))
    [ r
    | r <- rows
    , loser `elem` [rowA r, rowB r]
    , rowWinner r `elem` [rowA r, rowB r]
    , rowWinner r /= loser
    , rowSeed r `Set.notMember` degenerate
    ]
  where
    degenerate = Set.fromList (degenerateSeeds rows)

-- | The position of a replayed game after @k@ complete moves (k = 0: after
-- the opening), while the game is still running there.
positionAfter :: Replayed -> Int -> Maybe B.Position
positionAfter rp k = lookup k (rpPositions rp)

-- | The game of a tournament row (levels @a@ and @b@, its seed) played on
-- from its position after @k@ complete moves, as game @i@ of that point:
-- the same seats, bot seeds and cut-off (after 300 moves of the whole game)
-- as 'PaperSoccer.SelfPlay.replayTournament', each move with the mover's
-- budget jittered ('jitterLevel', seed 'jitterSeed'). The winner (@Just True@
-- when @a@ won, 'Nothing' when cut off) and the complete moves played from
-- the position.
playOnJittered :: Double -> Level -> Level -> Int -> Int -> Int -> B.Position -> (Maybe Bool, Int)
playOnJittered j a b seed k i = go k
  where
    aSeat = if even seed then First else Second
    go !n p
      | isJust (B.ending p) || n > 300 = done n p
      | otherwise =
          let isA = (B.toMove p == First) == even seed
              lvl = jitterLevel j (jitterSeed seed k i n) (if isA then a else b)
           in case chooseMove lvl (seed * 1000 + n) p of
                Nothing -> done n p
                Just m -> go (n + 1) (foldl (flip B.passUnchecked) p m)
    done n p = (fmap ((== aSeat) . winner) (B.ending p), n - k)

-- | The result of a game for @who@ (one of the row's levels): 1 won, 0 lost,
-- 0.5 cut off.
resultFor :: String -> Row -> Maybe Bool -> Double
resultFor who r w = case w of
  Nothing -> 0.5
  Just aWon -> if aWon == (who == rowA r) then 1 else 0

-- The file -------------------------------------------------------------------------------

-- | One row per game: the lost game (@a@, @b@, @seed@ as in the tournament
-- file), the point @k@, the game's index at that point, the result for the
-- loser of the original game ('resultFor') and the complete moves played
-- from the position.
fromPositionsHeader :: String
fromPositionsHeader = "a,b,seed,k,game,result,moves"

-- | A point: the lost game (@a@, @b@, @seed@) and @k@.
type BlockKey = (String, String, Int, Int)

-- | The points already complete in a file's text, for @games@ games per
-- point. A point's games are written together, so a point with other game
-- indices than @0 .. games - 1@, a malformed row, another header or a last
-- line cut short is refused.
doneBlocks :: Int -> String -> Either String (Set.Set BlockKey)
doneBlocks games txt = case lines txt of
  [] -> Right Set.empty
  h : rest
    | h /= fromPositionsHeader -> Left "not a from-positions file (unexpected header)"
    | last txt /= '\n' -> Left "the last line is cut short; repair the file first"
    | otherwise -> do
        keyed <- mapM one [(ln, l) | (ln, l) <- zip [2 :: Int ..] rest, not (null l)]
        let byKey = Map.fromListWith (<>) [(key, [i]) | (key, i) <- keyed]
        forM_ (Map.toList byKey) $ \((a, b, sd, k), is) ->
          unless (Set.fromList is == Set.fromList [0 .. games - 1] && length is == games) $
            Left (a <> " vs " <> b <> " seed " <> show sd <> " k " <> show k <> ": " <> show (length is) <> " games, not this run's " <> show games <> " (0 to " <> show (games - 1) <> ")")
        pure (Map.keysSet byKey)
  where
    one (ln, l) = case splitOn ',' l of
      [a, b, s, k, i, r, m]
        | Just sd <- readMaybe s
        , Just k' <- readMaybe k
        , Just i' <- readMaybe i
        , Just (_ :: Double) <- readMaybe r
        , Just (_ :: Int) <- readMaybe m ->
            Right ((a, b, sd, k'), i' :: Int)
      _ -> Left ("line " <> show ln <> ": expected " <> fromPositionsHeader <> ", got " <> show l)

splitOn :: Char -> String -> [String]
splitOn c s = case break (== c) s of
  (h, []) -> [h]
  (h, _ : r) -> h : splitOn c r

-- | Plays @games@ games from each point (a lost game of @losses@, @loser@'s,
-- and a k of @ks@ where that game is still running) not yet complete in
-- the file, on every core, and appends each point's rows together once its
-- last game ends, so an interrupted run resumes at the points it had not
-- finished. First every game with a point to play is replayed (@replay@)
-- and checked against its row; a replay that differs stops the run before
-- anything is written. @play row k i p@ plays game @i@ of a point from its
-- position @p@ and gives the winner (@Just True@: @a@ won) and the moves
-- played. @say@ gets one progress line per point. Returns the number of
-- points played.
runFromPositions ::
  String ->
  [Int] ->
  Int ->
  (Row -> IO Replayed) ->
  (Row -> Int -> Int -> B.Position -> IO (Maybe Bool, Int)) ->
  FilePath ->
  [Row] ->
  (String -> IO ()) ->
  IO Int
runFromPositions loser ks games replay play out losses say = do
  exists <- doesFileExist out
  txt <- if exists then readFile out >>= \s -> length s `seq` pure s else pure ""
  done <- either (X.throwIO . userError . ((out <> ": ") <>)) pure (doneBlocks games txt)
  let keyOf r k = (rowA r, rowB r, rowSeed r, k)
      -- a point exists while the game runs after k moves: k < its length
      open r = [k | k <- ks, k >= 0, k < rowMoves r, keyOf r k `Set.notMember` done]
      todo = [r | r <- losses, not (null (open r))]
  say (show (length losses) <> " lost games of " <> loser <> ", " <> show (length todo) <> " with points to play; replaying them")
  replays <- parForIO todo $ \r -> do
    rp <- replay r
    either (X.throwIO . userError) pure (checkReplay r rp)
    pure (r, rp)
  let points = [(r, k, p) | (r, rp) <- replays, k <- open r, Just p <- [positionAfter rp k]]
      jobs = [(r, k, p, i) | (r, k, p) <- points, i <- [0 .. games - 1]]
  say (show (length points) <> " points to play, " <> show games <> " games each, " <> show (length done) <> " already in " <> out)
  when (null txt) $ writeFile out (fromPositionsHeader <> "\n")
  -- the games of each unfinished point, and the points written; the MVar
  -- also keeps the appends one at a time
  state <- newMVar (Map.empty :: Map.Map BlockKey [(Int, Double, Int)], 0 :: Int)
  t0 <- getMonotonicTime
  _ <- parForIO jobs $ \(r, k, p, i) -> do
    (w, mv) <- play r k i p
    let v = resultFor loser r w
    _ <- X.evaluate (v + fromIntegral mv)
    modifyMVar_ state $ \(m, n) -> do
      let key = keyOf r k
          rs = (i, v, mv) : Map.findWithDefault [] key m
      if length rs < games
        then pure (Map.insert key rs m, n)
        else do
          let sorted = sortOn (\(x, _, _) -> x) rs
          appendFile out (concat [intercalate "," [rowA r, rowB r, show (rowSeed r), show k, show x, showResult y, show z] <> "\n" | (x, y, z) <- sorted])
          t <- getMonotonicTime
          say
            ( printf
                "[%.0fs] %d/%d %s vs %s seed %d k %d: %s %.3f over %d games, %.1f moves on average"
                (t - t0)
                (n + 1)
                (length points)
                (rowA r)
                (rowB r)
                (rowSeed r)
                k
                loser
                (sum [y | (_, y, _) <- rs] / fromIntegral games)
                games
                (fromIntegral (sum [z | (_, _, z) <- rs]) / fromIntegral games :: Double)
            )
          pure (Map.delete key m, n + 1)
  say ("done: " <> show (length points) <> " points, " <> show (length jobs) <> " games")
  pure (length points)
  where
    showResult :: Double -> String
    showResult 1 = "1"
    showResult 0 = "0"
    showResult x = show x
