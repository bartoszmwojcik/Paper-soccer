-- | The search scores of @bot-tune score@ (#217): step 0 of the search-score
-- labels (brief @.ai/specs/briefs/2026-12-13-search-score-labels.md@).
module ScoreSpec (tests) where

import BotSpec (bb)
import Control.Monad (forM_)
import Data.List (sort)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (learnedEval)
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.Features (featureVector, featureNames, sealIndex)
import PaperSoccer.Ladder (parMapIO, parseLevel)
import PaperSoccer.SelfPlay
import PaperSoccer.Tournament qualified as T
import SearchSpec (samplePositions)
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "search scores (bot-tune score, #217)"
    [ testCase "the same positions give the same rows, twice and in another order" $ do
        ps <- positions
        let one (i, p) = let r = renderScore (show i) (B.toMove p) (scorePosition Mlp.releaseModel nodes p) in length r `seq` r
            labelled = zip [0 :: Int ..] ps
        a <- parMapIO one labelled
        b <- parMapIO one labelled
        c <- parMapIO one (reverse labelled)
        a @?= b
        sort a @?= sort c
        -- not a constant: the model and the search do something
        assertBool "scores differ between positions" (length (Set.fromList [drop 2 (splitComma r) | r <- a]) > 1)
    , testCase "rows: the header's columns, a probability of sigmoid(score / 1000)" $ do
        ps <- positions
        p <- case ps of
          x : _ -> pure x
          [] -> assertFailure "no sample positions"
        let s = scorePosition Mlp.releaseModel nodes p
            row = renderScore "7,3,early" (B.toMove p) s
        length (splitComma row) @?= length (splitComma scoreHeader)
        assertBool "within the node budget's reach" (ssNodes s > 0)
        if ssForced s
          then pure ()
          else abs (ssProb s - 1 / (1 + exp (negate (fromIntegral (ssScore s) / 1000)))) < 1e-12 @? "sigmoid"
    , testCase "a forced win or loss is marked forced, with a probability of exactly 1 or 0" $ do
        -- the last two positions of short self-play games: the game's winner
        -- scores (or the loser is cornered) within a move or two
        let lvl = learnedLevel "replay" 300 Mlp.releaseModel
            ends =
              [ (w == Just (B.toMove p), scorePosition Mlp.releaseModel nodes p)
              | sd <- [100000 .. 100007]
              , let (g, ps) = selfPlayTrace lvl 2 Size10x8 sd
                    w = spWinner g
              , p <- take 2 (reverse ps)
              ]
            forced = [(won, s) | (won, s) <- ends, ssForced s]
        assertBool "a forced win among them" (any fst forced)
        assertBool "a forced loss among them" (any (not . fst) forced)
        mapM_
          ( \(won, s) -> do
              ssProb s @?= (if won then 1 else 0)
              compare (ssScore s) 0 @?= (if won then GT else LT)
              take 2 (drop 5 (splitComma (renderScore "1,2,x" First s))) @?= [if won then "1" else "0", "1"]
          )
          forced
    , testCase "children (--arms, #231): one row each from the mover's view, the same twice and in any order" $ do
        let lvl = learnedLevel "replay" 300 Mlp.releaseModel
            kids =
              [ (show sd <> "," <> show k <> ",early," <> armName a, B.toMove p, c)
              | sd <- [100000, 100001]
              , let (_, ps) = selfPlayTrace lvl 2 Size10x8 sd
              , k <- [0, 4]
              , let p = ps !! k
              , (a, c) <- armChildren lvl 4 (sd * 1000 + k) p
              ]
        forM_ [Nothing, Just nodes] $ \budget -> do
          let one (label, me, c) = let r = renderScore label me (scoreChild Mlp.releaseModel budget me c) in length r `seq` r
          a <- parMapIO one kids
          b <- parMapIO one kids
          c <- parMapIO one (reverse kids)
          a @?= b
          sort a @?= sort c
          length a @?= 16
          map (length . splitComma) a @?= replicate 16 (length (splitComma armScoreHeader))
          assertBool "children score differently" (length (Set.fromList [drop 4 (splitComma r) | r <- a]) > 1)
        -- the mover's view: the search's score of the child, turned when the opponent moves
        forM_ kids $ \(_, me, c) -> do
          let s = scoreChild Mlp.releaseModel (Just nodes) me c
              t = scorePosition Mlp.releaseModel nodes c
          if B.ending c /= Nothing
            then ssForced s @? "a finished child is forced"
            else ssScore s @?= (if B.toMove c == me then ssScore t else negate (ssScore t))
          let st = scoreChild Mlp.releaseModel Nothing me c
          (ssNodes st, ssDepth st) @?= (0, 0)
          if B.ending c /= Nothing then pure () else ssScore st @?= learnedEval Mlp.releaseModel me c
    , botRowsTests
    ]
  where
    nodes = 2000
    positions = map (bb Size10x8) <$> samplePositions Size10x8 11 120

splitComma :: String -> [String]
splitComma str = case break (== ',') str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitComma t

-- | @bot-tune botrows@ (#234, E44-S02): tournament games replayed from their
-- levels and seeds, checked against the stored row, one labelled row per
-- position where a bot moved.
botRowsTests :: TestTree
botRowsTests =
  testGroup
    "positions of other bots' games (bot-tune botrows, #234)"
    [ testCase "the replay is the tournament's game: same winner and length as playTimedR, with and without random moves" $ do
        a <- level "ab:1"
        b <- level "ab:2"
        forM_ [(r, sd) | r <- [0, 2], sd <- [3 .. 8]] $ \(r, sd) -> do
          g <- T.playTimedR r a b Size10x8 sd
          let rp = replayTournament r a b Size10x8 sd
          (rpWinner rp, rpMoves rp) @?= (T.tgWinner g, T.tgMoves g)
          map fst (rpPositions rp) @?= [0 .. length (rpPositions rp) - 1]
    , testCase "a game of the 2026-11-30 tournament replays as stored (round1, ab-guard:4 vs ab-trap:4, seed 1014)" $ do
        txt <- readFile ".ai/specs/research/2026-11-30-bot-tournament/round1.csv"
        rows <- either assertFailure pure (T.parseRows txt)
        row <- case [x | x <- rows, (T.rowA x, T.rowB x, T.rowSeed x) == ("ab-guard:4", "ab-trap:4", 1014)] of
          x : _ -> pure x
          [] -> assertFailure "the game is not in round1.csv"
        a <- level "ab-guard:4"
        b <- level "ab-trap:4"
        let rp = replayTournament 0 a b Size10x8 1014
        checkReplay row rp @?= Right ()
        length (rpPositions rp) @?= T.rowMoves row
    , testCase "a replay that differs from its stored row is refused: another winner, another length (negative)" $ do
        a <- level "ab:1"
        b <- level "ab:2"
        let rp = replayTournament 0 a b Size10x8 5
            won = maybe "none" (\aw -> if aw then "ab:1" else "ab:2") (rpWinner rp)
            row = T.Row "ab:1" "ab:2" 5 (if even (5 :: Int) then "ab:1" else "ab:2") won (rpMoves rp) [] []
            loser = if won == "ab:1" then "ab:2" else "ab:1"
        checkReplay row rp @?= Right ()
        assertBool "another winner" (isLeft (checkReplay row {T.rowWinner = loser} rp))
        assertBool "another length" (isLeft (checkReplay row {T.rowMoves = T.rowMoves row + 1} rp))
    , testCase "rows: one per position where a bot moved, the header's columns, its features, the search score as the label" $ do
        a <- level "ab:1"
        b <- level "ab:2"
        let sd = 6
            rp = replayTournament 2 a b Size10x8 sd
            won = maybe "none" (\aw -> if aw then "ab:1" else "ab:2") (rpWinner rp)
            row = T.Row "ab:1" "ab:2" sd "ab:1" won (rpMoves rp) [] []
            rs = map splitComma (botRows Mlp.releaseModel nodes row rp)
            cols = splitComma botRowsHeader
        assertBool "a game long enough to test" (length rs > 4)
        length rs @?= length (rpPositions rp)
        forM_ (zip rs (rpPositions rp)) $ \(r, (n, p)) -> do
          length r @?= length cols
          let (st, xs) = featureVector p
              s = scorePosition Mlp.releaseModel nodes p
              me = B.toMove p
              aSeat = if even sd then First else Second
          take 7 r @?= ["ab:1", "ab:2", show sd, show n, if me == First then "1" else "2", if me == aSeat then "ab:1" else "ab:2", show (sealIndex st)]
          take (length featureNames) (drop 7 r) @?= map show xs
          drop (7 + length featureNames) r !! 0 @?= show (ssScore s)
          let res = last r
          res @?= maybe "0.5" (\aw -> if aw == (me == aSeat) then "1" else "0") (rpWinner rp)
    , testCase "a degenerate opening (decided in the first move) gives no rows" $ do
        a <- level "ab:1"
        let deg = [sd | sd <- [1 .. 60], let rp = replayTournament 0 a a Size10x8 sd, rpMoves rp <= 1, rpWinner rp /= Nothing]
        sd <- case deg of
          x : _ -> pure x
          [] -> assertFailure "no degenerate opening among seeds 1-60"
        let rp = replayTournament 0 a a Size10x8 sd
        botRows Mlp.releaseModel nodes (T.Row "ab:1" "ab:1" sd "ab:1" "ab:1" (rpMoves rp) [] []) rp @?= []
    ]
  where
    nodes = 2000
    level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)
    isLeft = either (const True) (const False)
