-- | The search scores of @bot-tune score@ (#217): step 0 of the search-score
-- labels (brief @.ai/specs/briefs/2026-12-13-search-score-labels.md@).
module ScoreSpec (tests) where

import BotSpec (bb)
import Data.List (sort)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Learned.Mlp qualified as Mlp
import PaperSoccer.Ladder (parMapIO)
import PaperSoccer.SelfPlay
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
    ]
  where
    nodes = 2000
    positions = map (bb Size10x8) <$> samplePositions Size10x8 11 120

splitComma :: String -> [String]
splitComma str = case break (== ',') str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitComma t
