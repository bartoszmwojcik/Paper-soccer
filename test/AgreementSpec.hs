-- | E02-S01 (issue #12): the bitboard engine agrees with the readable engine
-- on every generated position (R10). On a disagreement the test fails and
-- prints the board size and the passes that reach the position, so it can be
-- replayed with 'replayWith'.
module AgreementSpec (tests, compareGame) where

import Data.List (isInfixOf)
import PaperSoccer.Board
import PaperSoccer.Engine
import System.Random.SplitMix (mkSMGen, nextInt)
import Test.QuickCheck
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "bitboard agrees with readable (E02, R10)"
    [ testProperty "random legal play on 8x8 and 10x8: same passes, turn and result" $
        withMaxSuccess 300 $ forAll (elements allSizes) $ \s (NonNegative seed) ->
          case compareGame readable bitboard s (seededGame s seed) of
            Nothing -> property True
            Just why -> counterexample why False
    , testCase "2000 seeded games per size agree on every position, every point and every rejection" $
        mapM_
          ( \s ->
              mapM_
                ( \seed -> case compareGame readable bitboard s (seededGame s seed) of
                    Nothing -> pure ()
                    Just why -> assertFailure why
                )
                [1 .. 2000]
          )
          allSizes
    , testCase "a disagreement fails and prints the position to reproduce (negative)" $ do
        let broken = bitboard {engineName = "broken", legalPasses = drop 1 . legalPasses bitboard}
        case compareGame readable broken Size10x8 [N, E] of
          Nothing -> assertFailure "a broken engine was not caught"
          Just why -> do
            assertBool why ("10x8" `isInfixOf` why)
            assertBool why ("replay" `isInfixOf` why)
            assertBool why ("[]" `isInfixOf` why)
    ]

-- | Plays the passes on both engines and compares them after each one. The
-- passes are given by the reference engine's own legal lists, so a pass the
-- other engine rejects is a disagreement too. 'Nothing' when they agree.
compareGame :: Engine a -> Engine b -> Size -> [Direction] -> Maybe String
compareGame ea eb s = go [] (newGame ea s) (newGame eb s)
  where
    go done pa pb ds
      | Just why <- differ pa pb = Just (report (reverse done) why)
      | otherwise = case ds of
          [] -> Nothing
          d : rest -> case (passAs ea (toMove ea pa) d pa, passAs eb (toMove eb pb) d pb) of
            (Right pa', Right pb') -> go (d : done) pa' pb' rest
            (ra, rb) -> Just (report (reverse (d : done)) ("pass results differ: " <> showEither ra <> " vs " <> showEither rb))
    differ pa pb
      | snapshot ea pa /= snapshot eb pb =
          Just (engineName ea <> " " <> show (snapshot ea pa) <> "\n  " <> engineName eb <> " " <> show (snapshot eb pb))
      | occupied ea pa /= occupied eb pb = Just "occupied points differ"
      | rejections ea pa /= rejections eb pb =
          Just ("rejections differ: " <> show (rejections ea pa) <> " vs " <> show (rejections eb pb))
      | otherwise = Nothing
    occupied e p = [pt | x <- [0 .. sizeWidth s], y <- [-1 .. sizeLength s + 1], let pt = (x, y), isOccupied e p pt]
    rejections e p = [(pl, d, either Just (const Nothing) (passAs e pl d p)) | pl <- [First, Second], d <- allDirections]
    showEither = either show (const "accepted")
    report passes why =
      "engines disagree on " <> sizeName s <> " after " <> show (length passes) <> " passes\n  "
        <> why
        <> "\n  replay: replayWith engine Size"
        <> sizeName s
        <> " "
        <> show passes

-- | A full random game (to its end) from a seed, chosen with the reference
-- engine.
seededGame :: Size -> Int -> [Direction]
seededGame s seed = go (mkSMGen (fromIntegral seed)) (newGame readable s)
  where
    go g p = case legalPasses readable p of
      [] -> []
      ds ->
        let (n, g') = nextInt g
            d = ds !! (n `mod` length ds)
         in d : either (const []) (go g') (passAs readable (toMove readable p) d p)
