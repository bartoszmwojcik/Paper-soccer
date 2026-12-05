-- | Series of games as pure functions (E05, spec
-- @.ai/specs/2026-12-05-series-of-games.md@): the series rule (SR1-SR3,
-- R13-R15) and the random opening of a bot series (O1-O3, R16).
module SeriesSpec (tests) where

import Data.List (nub)
import Data.Maybe (isNothing)
import PaperSoccer.Board
import PaperSoccer.Readable qualified as R
import PaperSoccer.Series
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck

tests :: TestTree
tests = testGroup "series of games (E05)" [ruleTests, openingTests]

ruleTests :: TestTree
ruleTests =
  testGroup
    "the series rule (R13-R15)"
    [ testCase "best of 3 and best of 5 only; targets 2 and 3 (R14)" $ do
        filter validBestOf [1 .. 7] @?= [3, 5]
        (target 3, target 5) @?= (2, 3)
    , testCase "games won decide; a game still on counts for nobody (R13)" $ do
        tally [Just 0, Just 1, Just 1, Nothing] @?= (1, 2)
        seriesWinner 3 [Just 0, Just 1] @?= Nothing
        seriesWinner 3 [Just 1, Just 0, Just 1] @?= Just 1
        seriesWinner 3 [Just 0, Just 0] @?= Just 0
    , testCase "best of 5 at 2:2 is not decided; the fifth game decides (R14)" $ do
        let ws = [Just 0, Just 1, Just 0, Just 1]
        seriesWinner 5 ws @?= Nothing
        seriesWinner 5 (ws <> [Just 1]) @?= Just 1
    , testCase "the start alternates from game to game (R15)" $ do
        map (startsGame True) [0 .. 4] @?= [True, False, True, False, True]
        map (startsGame False) [0 .. 2] @?= [False, True, False]
    ]

openingTests :: TestTree
openingTests =
  testGroup
    "the random opening (R16, Q11)"
    [ testProperty "every opening pass is legal and the opening has 4 passes unless the game ended" $
        \(NonNegative seed) (NonNegative i) -> forAll (elements allSizes) $ \s ->
          let ds = seriesOpening seed (i `mod` 5) s []
           in case R.replay s ds of
                Left _ -> False
                Right p -> length ds == openingLength || not (isNothing (R.ending p))
    , testProperty "no opening pass ends nearer the mover's own goal line than length/2 - 1 when a safe pass exists" $
        \(NonNegative seed) -> forAll (elements allSizes) $ \s ->
          let ds = seriesOpening seed 0 s []
              check _ [] = True
              check pos (d : rest) =
                let mover = R.toMove pos
                    safeExists = any (safeFor s mover pos) (R.legalPasses pos)
                 in case R.pass d pos of
                      Left _ -> False
                      Right p' ->
                        (not safeExists || safeFor s mover pos d || R.ending p' == Just (Goal mover))
                          && check p' rest
           in check (R.newGame s) ds
    , testCase "a reachable goal is always taken" $ do
        -- the ball one pass from the top goal: First attacks the top goal
        let s = Size8x8
            up = [N, N, N, N]
        case R.replay s up of
          Left e -> assertFailure (show e)
          Right pos -> do
            -- whoever moves, a scoring pass is the only candidate when one exists
            let mover = R.toMove pos
                scoring = [d | d <- R.legalPasses pos, Right p' <- [R.pass d pos], R.ending p' == Just (Goal mover)]
            assertBool "a scoring pass exists" (not (null scoring))
            map (\d -> fmap R.ending (R.pass d pos)) (openingCandidates pos) @?= [Right (Just (Goal mover))]
    , testProperty "the same seed gives the same opening" $
        \(NonNegative seed) (NonNegative i) ->
          seriesOpening seed i Size10x8 [] == seriesOpening seed i Size10x8 []
    , testProperty "the openings of a five-game series differ pairwise (O3)" $
        \(NonNegative seed) -> forAll (elements allSizes) $ \s ->
          let os = foldl (\acc i -> acc <> [seriesOpening seed i s acc]) [] [0 .. 4]
           in length (nub os) == 5
    , testCase "firstBotOf is 0 or 1 and both occur" $
        nub (map firstBotOf [0 .. 63]) `elem` [[0, 1], [1, 0]] @? "both seats drawn"
    ]

-- | A pass that keeps the game on and does not end nearer the own goal line
-- than the bound (S4).
safeFor :: Size -> Player -> R.Position -> Direction -> Bool
safeFor s mover pos d = case R.pass d pos of
  Right p' -> isNothing (R.ending p') && ownGoalDistance s mover (R.ball p') >= minOwnGoalDistance s
  Left _ -> False
