-- | E06-S01 (issue #31): the tactical suite. Trap positions, each with the
-- moves proved safe (no reply that scores or leaves the mover losing at
-- once), mined from the owner's trap game and from bot-vs-bot games
-- (@bot-tune mine@). Every case re-verifies under the proof cap, and each
-- level's pass rate is reported. The existing levels' rates are recorded,
-- not asserted.
module TacticsSpec (tests, loadSuite, suiteFile) where

import Data.List (isPrefixOf)
import PaperSoccer.Bot (Level (..), levels)
import PaperSoccer.Ladder
import Test.Tasty
import Test.Tasty.HUnit
import Text.Printf (printf)

suiteFile :: FilePath
suiteFile = "test/fixtures/tactics.txt"

loadSuite :: IO [TacticCase]
loadSuite = readFile suiteFile >>= either (assertFailure . ((suiteFile <> ": ") <>)) pure . parseCases

tests :: TestTree
tests =
  testGroup
    "tactical suite (E06-S01)"
    [ testCase "has about 30 cases, the owner's trap game among them" $ do
        cs <- loadSuite
        assertBool ("only " <> show (length cs) <> " cases") (length cs >= 30)
        assertBool "a case from the owner's game" (any (("owner-trap-1" `isPrefixOf`) . tcName) cs)
    , testCase "every case re-verifies under the proof cap (exactly the listed moves are safe)" $ do
        cs <- loadSuite
        results <- parMapIO verifyCase cs
        case [e | Left e <- results] of
          [] -> pure ()
          errs -> assertFailure (unlines errs)
    , testCase "a safe move is recognised in any pass order, an unsafe one is not (negative)" $ do
        cs <- loadSuite
        mapM_
          ( \c -> do
              mapM_ (\m -> assertBool (tcName c <> ": listed safe move rejected") (isSafeChoice c m)) (tcSafe c)
              assertBool (tcName c <> ": an empty move counts as safe") (not (isSafeChoice c []))
          )
          cs
    , testGroup
        "pass rate per level (recorded, not asserted for ab2, ab4, mcts)"
        [ testCaseInfo (levelId l) $ do
            cs <- loadSuite
            solved <- parMapIO (\c -> tacticalScore l [c]) cs
            let k = sum (map fst solved)
            pure (printf "%d of %d safe (%.0f%%)" k (length cs) (100 * fromIntegral k / fromIntegral (max 1 (length cs)) :: Double))
        | l <- levels
        ]
    ]
