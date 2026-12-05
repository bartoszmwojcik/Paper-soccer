-- | Series of games (spec @.ai/specs/2026-12-05-series-of-games.md@, epic
-- E05): the series rule (R13-R15) and the seeded random opening of a series
-- between two bots (R16), as pure functions. The records, their JSON and the
-- endpoints live in "PaperSoccer.Api" and "PaperSoccer.Server".
module PaperSoccer.Series
  ( -- * The series rule (SR1-SR3)
    validBestOf
  , target
  , tally
  , seriesWinner
  , startsGame
    -- * The random opening (O1-O4, R16)
  , openingLength
  , minOwnGoalDistance
  , ownGoalDistance
  , openingCandidates
  , randomOpening
  , seriesOpening
  , firstBotOf
  ) where

import Data.Bits (shiftL, xor, (.&.))
import Data.Maybe (isNothing)
import Data.Word (Word64)
import PaperSoccer.Board
import PaperSoccer.Readable qualified as R
import System.Random.SplitMix (SMGen, mkSMGen, nextWord64)

-- | A series is best of 3 or best of 5 (R14).
validBestOf :: Int -> Bool
validBestOf n = n == 3 || n == 5

-- | The wins that decide a series: 2 of 3, 3 of 5 (R14).
target :: Int -> Int
target bestOf = bestOf `div` 2 + 1

-- | Games won by side 0 and side 1, from each game's winner ('Nothing'
-- while a game is on). Every game won counts one (R13, D20).
tally :: [Maybe Int] -> (Int, Int)
tally ws = (count 0, count 1)
  where
    count s = length (filter (== Just s) ws)

-- | The side (0 or 1) that has reached the target, if any (R14).
seriesWinner :: Int -> [Maybe Int] -> Maybe Int
seriesWinner bestOf ws
  | a >= t = Just 0
  | b >= t = Just 1
  | otherwise = Nothing
  where
    (a, b) = tally ws
    t = target bestOf

-- | Whether the side that started game 0 also starts game @i@: the start
-- alternates (R15).
startsGame :: Bool -> Int -> Bool
startsGame startedFirst i = if even i then startedFirst else not startedFirst

-- Random opening --------------------------------------------------------------------

-- | K, the random passes that open each game of a bot series (Q11, A2).
openingLength :: Int
openingLength = 4

-- | A random pass may not end nearer the mover's own goal line than this
-- (Q11, A3): one row behind the centre.
minOwnGoalDistance :: Size -> Int
minOwnGoalDistance s = sizeLength s `div` 2 - 1

-- | Rows between a point and the player's own goal line. 'First' attacks
-- the top goal, so its own goal line is @y = length@.
ownGoalDistance :: Size -> Player -> Point -> Int
ownGoalDistance s p (_, y) = case p of
  First -> sizeLength s - y
  Second -> y

-- | The passes the opening may draw from a live position (O2): a pass that
-- scores, when one exists, alone; otherwise the passes that neither end in
-- the own goal nor nearer the own goal line than 'minOwnGoalDistance';
-- failing those, any pass but an own goal; failing that, any legal pass.
openingCandidates :: R.Position -> [Direction]
openingCandidates pos
  | not (null scoring) = take 1 scoring
  | not (null safe) = safe
  | not (null notOwn) = notOwn
  | otherwise = map fst results
  where
    mover = R.toMove pos
    s = R.size pos
    results = [(d, p') | d <- R.legalPasses pos, Right p' <- [R.pass d pos]]
    scoring = [d | (d, p') <- results, R.ending p' == Just (Goal mover)]
    notOwn = [d | (d, p') <- results, R.ending p' /= Just (OwnGoal mover)]
    safe =
      [ d | (d, p') <- results, isNothing (R.ending p')
      , ownGoalDistance s mover (R.ball p') >= minOwnGoalDistance s
      ]

-- | Up to @k@ opening passes from the start of a game on the given board,
-- drawn with the generator; it stops early when the game ends (O1).
randomOpening :: SMGen -> Size -> Int -> [Direction]
randomOpening g0 s k = go g0 k (R.newGame s)
  where
    go _ 0 _ = []
    go g n pos
      | Just _ <- R.ending pos = []
      | null cands = []
      | otherwise = case R.pass d pos of
          Right pos' -> d : go g' (n - 1) pos'
          Left _ -> [] -- cannot happen: the candidates are legal
      where
        cands = openingCandidates pos
        (w, g') = nextWord64 g
        d = case drop (fromIntegral (w `mod` fromIntegral (length cands))) cands of
          x : _ -> x
          [] -> N -- unreachable: the index is below the length of 'cands'

-- | The opening of game @i@ of a bot series with the given seed, redrawn
-- (attempt 1, 2, …, up to 16) while it equals an earlier game's opening
-- (O3). Deterministic: the same seed gives the same openings.
seriesOpening :: Int -> Int -> Size -> [[Direction]] -> [Direction]
seriesOpening seed i s earlier = pick 0
  where
    pick attempt
      | attempt >= 15 || opening `notElem` earlier = opening
      | otherwise = pick (attempt + 1)
      where
        opening = randomOpening (generator seed i attempt) s openingLength

generator :: Int -> Int -> Int -> SMGen
generator seed i attempt =
  mkSMGen (fromIntegral seed `xor` (fromIntegral i * 0x9E3779B97F4A7C15) `xor` (fromIntegral attempt `shiftL` 48 :: Word64))

-- | Which bot (0 or 1) sits in the first seat of game 0 of a bot series,
-- from the series seed (S6, A5).
firstBotOf :: Int -> Int
firstBotOf seed = fromIntegral (fst (nextWord64 (mkSMGen (fromIntegral seed `xor` 0xD1B54A32D192ED03))) .&. 1)
