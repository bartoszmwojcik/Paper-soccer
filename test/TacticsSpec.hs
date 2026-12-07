-- | E06-S01 (issue #31): the tactical suite. Trap positions, each with the
-- moves proved safe (no reply that scores or leaves the mover losing at
-- once), mined from the owner's trap game and from bot-vs-bot games
-- (@bot-tune mine@). Every case re-verifies under the proof cap, and each
-- level's pass rate is reported. The existing levels' rates are recorded,
-- not asserted; @strong@, @search-access@ and @search-learned-mlp@ must reach
-- 90% and @master@
-- (catalogue) every case (R11c).
module TacticsSpec (tests, loadSuite, suiteFile) where

import Data.List (isPrefixOf)
import PaperSoccer.Bot (Level (..), levels, masterLevel, strongLevel)
import PaperSoccer.Ladder
import Test.Tasty
import Test.Tasty.HUnit
import Text.Printf (printf)

-- | The pass rate a level must reach, in percent (R11c); 'Nothing' for the
-- levels that only record theirs.
required :: Level -> Maybe Int
required l = case levelId l of
  "strong" -> Just 90
  -- E25-S01, B3: search-access keeps strong's floor, 40 of the 44 cases;
  -- the public level at its 200 000-node test budget is search-access:200000
  "search-access" -> Just 90
  -- level 5 since 2026-12-05 keeps the floor of the public search levels
  -- (41 of the 44 cases when promoted)
  "search-learned-mlp" -> Just 90
  _ -> Nothing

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
    , testCaseInfo "the fitted weights solve no fewer cases than the hand-picked ones (E08-S02)" $ do
        cs <- loadSuite
        let rate i = sum <$> parMapIO (\c -> maybe 0 (\l -> fst (tacticalScore l [c])) (parseLevel i)) cs
        fitted <- rate "search:200000"
        hand <- rate "search-hand:200000"
        assertBool ("fitted " <> show fitted <> ", hand-picked " <> show hand) (fitted >= hand)
        pure ("fitted " <> show fitted <> ", hand-picked " <> show hand <> " of " <> show (length cs))
    , testCaseInfo "master, in the catalogue since E26, plays the safe move in every case (R11c)" $ do
        cs <- loadSuite
        k <- sum <$> parMapIO (\c -> fst (tacticalScore masterLevel [c])) cs
        let summary = show k <> " of " <> show (length cs) <> " safe"
        assertBool summary (k == length cs)
        pure summary
    , testGroup
        "pass rate per level (recorded for ab2, ab4, mcts; asserted for the search levels, R11c)"
        [ testCaseInfo (levelId l <> maybe "" (\r -> " (needs " <> show r <> "%)") (required l)) $ do
            cs <- loadSuite
            solved <- parMapIO (\c -> fst (tacticalScore l [c])) cs
            let k = sum solved
                rate = 100 * fromIntegral k / fromIntegral (max 1 (length cs)) :: Double
                summary = printf "%d of %d safe (%.0f%%)" k (length cs) rate
            case required l of
              Just r -> assertBool summary (rate >= fromIntegral r)
              Nothing -> pure ()
            pure summary
        -- strong left the public list (2026-12-05) and keeps its floor
        | l <- levels <> [strongLevel]
        ]
    ]
