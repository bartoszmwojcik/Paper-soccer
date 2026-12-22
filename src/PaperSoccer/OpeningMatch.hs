{-# LANGUAGE BangPatterns #-}
{-# LANGUAGE ScopedTypeVariables #-}

-- | The opening's ceiling (E50-S01, issue #267, brief
-- @.ai/specs/briefs/2026-12-15-opening-book.md@, step 1; research note
-- @.ai/specs/research/2026-12-15-opening-ceiling/@): a search level that
-- searches more nodes in its own first moves, and tournament games from the
-- empty board with each move's node budget jittered.
--
-- __The opening budget.__ @BASE+open:K:N1@ is the search level @BASE@
-- (any search spec of @bot-tune@, e.g. @search-learned-mlp:250000@) that
-- searches @N1@ nodes for its own first @K@ moves of a game and @BASE@'s
-- budget after them: @search-learned-mlp:250000+open:10:2000000@. A level
-- has no memory of the game, so the budget is the game loop's business
-- ('budgetLevel', by the side's own move count); only @bot-tune tournament@
-- plays such a level.
--
-- __The book.__ @LEVEL+book:FILE@ (E50-S02, "PaperSoccer.Book") puts level
-- 5's opening book in front of a player: in a book position it plays the
-- book's move ('playerMove'), otherwise its own, exactly as without the
-- book. It combines with the opening budget (@BASE+open:K:N1+book:FILE@).
--
-- __The games.__ 'jitteredTrace' plays a game of 'PaperSoccer.Tournament'
-- (the same seats, bot seeds and cut-off after 300 moves) from a chosen
-- start: the empty board ('EmptyBoard', as the server's games start), the
-- empty board after R seeded random complete moves ('EmptyRandom', E50-S01b:
-- games that differ from the first moves on) or the seeded opening of every
-- earlier tournament ('SeededOpening'). Each move's
-- budget is the mover's nominal one for that move, jittered within ±J
-- ('PaperSoccer.FromPositions.jitterLevel', as measurement 2b) from a seed
-- per game and move ('moveSeed'), so a rerun gives the same games. With J = 0,
-- the seeded opening and no opening budget it is 'PaperSoccer.Tournament.playTimedR'.
--
-- Everything is pure except 'playJittered' (it times the moves) and the
-- agreement runner.
module PaperSoccer.OpeningMatch
  ( -- * The opening budget
    Budget (..)
  , plainBudget
  , parseOpening
  , parseBookSpec
  , playerMove
  , resolveBudget
  , budgetLevel
    -- * The games
  , Start (..)
  , startPosition
  , randomStart
  , startCluster
  , gameIndex
  , moveSeed
  , Step (..)
  , jitteredTrace
  , playJittered
  , playClockedFrom
    -- * The move-agreement diagnostic
  , ownPositions
  , uniquePositions
  , agreementHeader
  , renderMove
  , checkTrace
  ) where

import Control.Exception qualified as X
import Data.List (intercalate, isPrefixOf, sortOn)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust, listToMaybe)
import Data.Word (Word64)
import GHC.Clock (getMonotonicTime)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Book (Book, bookMove, parseBook)
import PaperSoccer.Bot (Algorithm (..), Level (..), Move, SearchConfig (..), chooseMove)
import PaperSoccer.FromPositions (jitterLevel, jitterSeed)
import PaperSoccer.SelfPlay (resolveLevel)
import PaperSoccer.Tournament (Row (..), TimedGame (..), randomMoves, randomOpening)
import Text.Read (readMaybe)

-- The opening budget -------------------------------------------------------------------

-- | A player of a tournament: its id (the column of the file), its level and,
-- for an opening budget, @Just (K, N1)@.
data Budget = Budget
  { buId :: String
  , buLevel :: Level
  , buOpening :: Maybe (Int, Int)
  , buBook :: Maybe Book
  -- ^ @+book:FILE@ (E50-S02): in a position of the book the book's move,
  -- otherwise the level's own
  }
  deriving (Eq, Show)

-- | A level without an opening budget.
plainBudget :: String -> Level -> Budget
plainBudget i l = Budget i l Nothing Nothing

-- | @BASE+open:K:N1@ as @(BASE, K, N1)@, both numbers at least 1; any other
-- id gives 'Nothing'.
parseOpening :: String -> Maybe (String, Int, Int)
parseOpening s = do
  (base, rest) <- listToMaybe [(take i s, drop (i + length tag) s) | i <- [0 .. length s - length tag], tag `isPrefixOf` drop i s]
  (kTxt, ':' : nTxt) <- Just (break (== ':') rest)
  k <- digits kTxt
  n <- digits nTxt
  if null base || k < 1 || n < 1 then Nothing else Just (base, k, n)
  where
    tag = "+open:"
    digits t
      | not (null t), all (`elem` ['0' .. '9']) t = readMaybe t
      | otherwise = Nothing

-- | The player of an id: an opening budget on a search level, or any level
-- @bot-tune@ resolves ('resolveLevel'), either of them optionally followed
-- by @+book:FILE@, the opening book in FILE ('PaperSoccer.Book', E50-S02):
-- @search-learned-mlp:500000+book:level5.book@. A book that does not read
-- stops the run.
resolveBudget :: String -> IO (Either String Budget)
resolveBudget i = case parseBookSpec i of
  Just (base, file) -> do
    r <- X.try (readFile file >>= \t -> length t `seq` pure t)
    case r of
      Left (e :: X.IOException) -> pure (Left (i <> ": cannot read the book " <> file <> ": " <> show e))
      Right txt -> case parseBook txt of
        Left e -> pure (Left (i <> ": the book " <> file <> ": " <> e))
        Right bk -> fmap (\b -> b {buId = i, buLevel = (buLevel b) {levelId = i}, buBook = Just bk}) <$> resolveBudget base
  Nothing -> case parseOpening i of
    Nothing -> fmap (plainBudget i) <$> resolveLevel i
    Just (base, k, n) -> do
      r <- resolveLevel base
      pure $ case r of
        Left e -> Left e
        Right l@Level {levelAlgorithm = Search _} -> Right (Budget i l {levelId = i} (Just (k, n)) Nothing)
        Right _ -> Left (i <> ": +open needs a search level (a node budget), not " <> base)

-- | @BASE+book:FILE@ as @(BASE, FILE)@ (the last @+book:@ of the id; the
-- file is everything after it); any other id gives 'Nothing'.
parseBookSpec :: String -> Maybe (String, FilePath)
parseBookSpec s = case [i | i <- [0 .. length s - length tag], tag `isPrefixOf` drop i s] of
  [] -> Nothing
  is ->
    let i = last is
        base = take i s
        file = drop (i + length tag) s
     in if null base || null file then Nothing else Just (base, file)
  where
    tag = "+book:"

-- | A player's move: the book's in a book position ('bookMove'), otherwise
-- the level's at its budget for this move.
playerMove :: Budget -> Level -> Int -> B.Position -> Maybe Move
playerMove b lvl seed p = case buBook b >>= (`bookMove` p) of
  Just m -> Just m
  Nothing -> chooseMove lvl seed p

-- | The nominal level of a player for its own move @j@ (from 0 at the game's
-- start): @N1@ nodes while @j < K@, the base level after.
budgetLevel :: Budget -> Int -> Level
budgetLevel b j = case (buOpening b, levelAlgorithm l) of
  (Just (k, n), Search c) | j < k -> l {levelAlgorithm = Search c {scNodes = n}}
  _ -> l
  where
    l = buLevel b

-- The games ------------------------------------------------------------------------------

-- | Where a game starts.
data Start
  = -- | the empty board, no opening passes (the server's games)
    EmptyBoard
  | -- | the four seeded passes and R random complete moves of
    -- 'PaperSoccer.Tournament.randomOpening' (every earlier tournament)
    SeededOpening Int
  | -- | the empty board, then R complete moves chosen uniformly by the seed
    -- ('randomStart', E50-S01b): no opening passes; both games of a seed
    -- start alike, with the seats swapped
    EmptyRandom Int
  deriving (Eq, Show)

startPosition :: Start -> Size -> Int -> B.Position
startPosition EmptyBoard s _ = B.newGame s
startPosition (SeededOpening r) s seed = randomOpening r s seed
startPosition (EmptyRandom r) s seed = snd (randomStart r s seed)

-- | The start of 'EmptyRandom' @r@ on seed @seed@: @r@ complete moves from
-- the empty board, each uniform among the distinct moves
-- ('PaperSoccer.Tournament.randomMoves', the generator of
-- 'PaperSoccer.Tournament.randomOpening' seeded the same way), and the
-- position they reach.
randomStart :: Int -> Size -> Int -> ([Move], B.Position)
randomStart r s seed = randomMoves r seed (B.newGame s)

-- | The cluster of a start for the bootstrap (E50-S01b): its moves, the same
-- for a start and its left-right mirror image (the board and the goals are
-- symmetric about the middle column, so the two are the same opening seen in
-- a mirror). Written as the moves with 'renderMove', the smaller of the two
-- renderings; @-@ for no moves. Exact for R = 2, where every move from the
-- centre is a single pass (no bounce); for longer random starts with bounces
-- 'PaperSoccer.Bot.completeMoves' may pick a path that is not the mirror of
-- the mirrored start's, so a mirror pair can land in two clusters (the
-- interval is then only less conservative).
startCluster :: [Move] -> String
startCluster ms = min (render ms) (render (map (map mirror) ms))
  where
    render [] = "-"
    render xs = intercalate " " (map (renderMove . Just) xs)
    mirror d = case d of
      NE -> NW
      NW -> NE
      E -> W
      W -> E
      SE -> SW
      SW -> SE
      _ -> d

-- | Which of a seed's two games of a pair a game is, for its jitter seeds:
-- 0 when column @a@ sorts first, 1 when @b@ does. The two seats of a seed get
-- different draws.
gameIndex :: String -> String -> Int
gameIndex a b = if a <= b then 0 else 1

-- | The seed of move @n@'s budget (from 0 at the game's start) in game @g@
-- ('gameIndex') of seed @seed@: 'jitterSeed' with the point k = 0. The
-- same space as @from-positions@' points at k = 0 (games 0 and 1); studies
-- keep apart by using fresh seeds.
moveSeed :: Int -> Int -> Int -> Word64
moveSeed seed g n = jitterSeed seed 0 g n

-- | One call for a move: the complete moves before it, whether column @a@
-- moves, the level it searched with (the jittered budget), the position and
-- the move (@Nothing@: the game is over, the mover is stuck).
data Step = Step
  { stK :: Int
  , stA :: Bool
  , stLevel :: Level
  , stPosition :: B.Position
  , stMove :: Maybe Move
  }

-- | The game of a seed between columns @a@ and @b@ with jitter J: every call
-- for a move in order, the final position and the complete moves played.
-- Seats, bot seeds and the cut-off are those of
-- 'PaperSoccer.Tournament.playTimedR' (@a@ plays 'First' on an even seed).
jitteredTrace :: Double -> Start -> Budget -> Budget -> Size -> Int -> Int -> ([Step], B.Position, Int)
jitteredTrace j start a b s seed g = go (startPosition start s seed) 0 0 0
  where
    aSeat = if even seed then First else Second
    go !p !n !ja !jb
      | isJust (B.ending p) || n > 300 = ([], p, n)
      | otherwise =
          let isA = B.toMove p == aSeat
              nominal = if isA then budgetLevel a ja else budgetLevel b jb
              lvl = jitterLevel j (moveSeed seed g n) nominal
              mm = playerMove (if isA then a else b) lvl (seed * 1000 + n) p
              st = Step n isA lvl p mm
           in case mm of
                Nothing -> ([st], p, n)
                Just m ->
                  let (rest, final, len) = go (foldl (flip B.passUnchecked) p m) (n + 1) (if isA then ja + 1 else ja) (if isA then jb else jb + 1)
                   in (st : rest, final, len)

-- | The game of 'jitteredTrace' with each call timed, as a row of a
-- tournament file: the same moves, played in IO so that the whole search of a
-- move (its first iteration included) falls between the two timestamps.
playJittered :: Double -> Start -> Budget -> Budget -> Size -> Int -> IO TimedGame
playJittered j start a b s seed = go (startPosition start s seed) 0 0 0 [] []
  where
    aSeat = if even seed then First else Second
    g = gameIndex (buId a) (buId b)
    done p n ta tb = pure (TimedGame (fmap ((== aSeat) . winner) (B.ending p)) n (reverse ta) (reverse tb))
    go p !n !ja !jb ta tb
      | isJust (B.ending p) || n > 300 = done p n ta tb
      | otherwise = do
          let isA = B.toMove p == aSeat
              nominal = if isA then budgetLevel a ja else budgetLevel b jb
              lvl = jitterLevel j (moveSeed seed g n) nominal
          t0 <- getMonotonicTime
          mm <- X.evaluate (forceMove (playerMove (if isA then a else b) lvl (seed * 1000 + n) p))
          t1 <- getMonotonicTime
          let (ta', tb') = if isA then (t1 - t0 : ta, tb) else (ta, t1 - t0 : tb)
          case mm of
            Nothing -> done p n ta' tb'
            Just m -> go (foldl (flip B.passUnchecked) p m) (n + 1) (if isA then ja + 1 else ja) (if isA then jb else jb + 1) ta' tb'
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m

-- | A game on the server's clock from a start (E50-S03, the timed guard
-- match): each side moves by its thinker, as the server's store calls it
-- (@Server.serverThinker@, or @Server.bookThinker@ for level 5 with the
-- book), given the move's seed and the position. The seats, the seeds and the
-- cut-off after 300 moves are those of 'playJittered'. The game depends on
-- the machine's speed and load, so it is not reproducible.
playClockedFrom ::
  Start ->
  (Int -> B.Position -> IO (Maybe Move)) ->
  (Int -> B.Position -> IO (Maybe Move)) ->
  Size ->
  Int ->
  IO TimedGame
playClockedFrom start thinkA thinkB s seed = go (startPosition start s seed) (0 :: Int) [] []
  where
    aSeat = if even seed then First else Second
    done p n ta tb = pure (TimedGame (fmap ((== aSeat) . winner) (B.ending p)) n (reverse ta) (reverse tb))
    go p !n ta tb
      | isJust (B.ending p) || n > 300 = done p n ta tb
      | otherwise = do
          let isA = B.toMove p == aSeat
          t0 <- getMonotonicTime
          mm <- (if isA then thinkA else thinkB) (seed * 1000 + n) p >>= X.evaluate . forceMove
          t1 <- getMonotonicTime
          let (ta', tb') = if isA then (t1 - t0 : ta, tb) else (ta, t1 - t0 : tb)
          case mm of
            Nothing -> done p n ta' tb'
            Just m -> go (foldl (flip B.passUnchecked) p m) (n + 1) ta' tb'
    forceMove mm = case mm of
      Nothing -> Nothing
      Just m -> length m `seq` Just m

-- The move-agreement diagnostic -----------------------------------------------------------

-- | The positions where column @a@ (@True@) or @b@ moves before complete move
-- @kmax@, with their k.
ownPositions :: Bool -> Int -> [Step] -> [(Int, B.Position)]
ownPositions isA kmax steps = [(stK st, stPosition st) | st <- takeWhile ((< kmax) . stK) steps, stA st == isA, isJust (stMove st)]

-- | Each distinct (k, position) once, with how often it occurs, by k then
-- by first occurrence.
uniquePositions :: [(Int, B.Position)] -> [(Int, B.Position, Int)]
uniquePositions xs = map snd (sortOn fst [((k, i), (k, p, c)) | ((k, _), (i, p, c)) <- Map.toList counts])
  where
    counts = Map.fromListWith merge [((k, B.stateKey p), (i, p, 1 :: Int)) | (i, (k, p)) <- zip [0 :: Int ..] xs]
    merge (_, _, c1) (i, p, c2) = (i, p, c1 + c2)

-- | One row per distinct position: k, the position's hash, how many games
-- reached it, the plain and the deep search's moves, and whether they agree.
agreementHeader :: String
agreementHeader = "k,hash,count,plain,deep,same"

-- | A move as its passes, e.g. @N-NE-E@.
renderMove :: Maybe Move -> String
renderMove Nothing = "none"
renderMove (Just m) = intercalate "-" (map show m)

-- | Whether a replayed game matches its row of the tournament file (winner and
-- complete moves).
checkTrace :: Row -> ([Step], B.Position, Int) -> Either String ()
checkTrace r (_, final, n)
  | won == rowWinner r && n == rowMoves r = Right ()
  | otherwise =
      Left (rowA r <> " against " <> rowB r <> " on seed " <> show (rowSeed r) <> " replays to " <> won <> " in " <> show n <> " moves, the file says " <> rowWinner r <> " in " <> show (rowMoves r))
  where
    aSeat = if even (rowSeed r) then First else Second
    won = case B.ending final of
      Just e -> if winner e == aSeat then rowA r else rowB r
      Nothing -> "none"
