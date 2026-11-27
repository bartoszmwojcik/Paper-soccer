-- | E01 acceptance criteria as tests (issues #9, #10, #11). Every case runs
-- against both engines, so the bitboard engine passes the same hand-written
-- rule cases as the readable one (E02-S01, R10).
module RulesSpec (tests, randomGame, infiniteChoices) where

import Data.Either (isLeft)
import Data.List (sort)
import PaperSoccer.Board
import PaperSoccer.Engine
import Test.QuickCheck
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "rules (E01)"
    [ sizeTests
    , forEngine readable
    , forEngine bitboard
    ]

forEngine :: Engine p -> TestTree
forEngine e =
  testGroup
    (engineName e)
    [ setupTests e
    , moveTests e
    , endingTests e
    , propertyTests e
    ]

-- | Replays passes and fails the test on a rejected one.
play :: Engine p -> Size -> [Direction] -> IO p
play e s ds = case replayWith e s ds of
  Right p -> pure p
  Left (i, err) -> assertFailure ("pass " <> show i <> " " <> show (ds !! i) <> " rejected: " <> show err)

-- E01-S01 -------------------------------------------------------------------

sizeTests :: TestTree
sizeTests =
  testGroup
    "board sizes (R05)"
    [ testCase "10x8 is 10 squares goal to goal, 8 wide, goals 2 segments" $ do
        mkSize 10 8 @?= Right Size10x8
        sizeLength Size10x8 @?= 10
        sizeWidth Size10x8 @?= 8
        goalHigh Size10x8 - goalLow Size10x8 @?= 2
    , testCase "8x8 is square with 2-segment goals" $ do
        mkSize 8 8 @?= Right Size8x8
        sizeLength Size8x8 @?= 8
        sizeWidth Size8x8 @?= 8
        goalHigh Size8x8 - goalLow Size8x8 @?= 2
    , testCase "any other size is rejected (negative)" $ do
        mapM_
          (\(l, w) -> assertBool (show (l, w)) (isLeft (mkSize l w)))
          [(9, 8), (8, 10), (12, 8), (10, 10), (0, 0), (-10, 8), (10, 7)]
        parseSize "10x8" @?= Just Size10x8
        parseSize "8x8" @?= Just Size8x8
        parseSize "9x9" @?= Nothing
    ]

setupTests :: Engine p -> TestTree
setupTests e =
  testGroup
    "E01-S01 start position and legal passes"
    [ testCase "the ball starts at the centre point (R01)" $ do
        ballAt e (newGame e Size10x8) @?= (4, 5)
        ballAt e (newGame e Size8x8) @?= (4, 4)
    , testCase "the first player moves first and the game is on" $ do
        let p = newGame e Size10x8
        toMove e p @?= First
        ending e p @?= Nothing
    , testCase "the start position has exactly 8 passes, one per neighbour (R02)" $
        mapM_
          ( \s -> do
              let p = newGame e s
              sort (legalPasses e p) @?= allDirections
              length (map (`step` centre s) (legalPasses e p)) @?= 8
          )
          allSizes
    , testCase "from a side point no pass runs along the side (R02)" $ do
        -- W, W, W, W from the centre of 10x8 reaches (0, 5) on the left side.
        p <- play e Size10x8 [W, W, W, W]
        ballAt e p @?= (0, 5)
        sort (legalPasses e p) @?= [NE, SE]
        assertBool "no side segment" $
          all (\d -> not (isSideSegment Size10x8 (0, 5) (step d (0, 5)))) (legalPasses e p)
    , testCase "from the goal-line middle a pass may run along the goal line (R12)" $ do
        p <- play e Size10x8 [N, N, N, N, N]
        ballAt e p @?= (4, 0)
        sort (legalPasses e p) @?= sort [NW, N, NE, E, W, SE, SW]
    , testCase "from a goal post no pass runs along the side outside the goal (R02, R12)" $ do
        p <- play e Size10x8 [N, N, N, N, N, E]
        ballAt e p @?= (5, 0)
        assertBool "E along the side is not legal" (E `notElem` legalPasses e p)
        assertBool "NE outside the goal is not legal" (NE `notElem` legalPasses e p)
        assertBool "NW into the goal is legal" (NW `elem` legalPasses e p)
        assertBool "N into the goal is legal" (N `elem` legalPasses e p)
    , testCase "a used segment is rejected and the position is unchanged (R02, negative)" $ do
        p <- play e Size10x8 [N]
        passAs e (toMove e p) S p `assertLeft` SegmentUsed
        snapshot e p @?= snapshot e p
        ballAt e p @?= (4, 4)
    , testCase "a pass along a side is rejected (R02, negative)" $ do
        p <- play e Size10x8 [W, W, W, W]
        passAs e (toMove e p) N p `assertLeft` AlongSide
        passAs e (toMove e p) W p `assertLeft` OffBoard
    ]

assertLeft :: Either PassError a -> PassError -> Assertion
assertLeft (Left err) want = err @?= want
assertLeft (Right _) want = assertFailure ("expected " <> show want <> ", the pass was accepted")

-- E01-S02 -------------------------------------------------------------------

moveTests :: Engine p -> TestTree
moveTests e =
  testGroup
    "E01-S02 moves and bounces (R03)"
    [ testCase "a pass onto a free point ends the move" $ do
        p <- play e Size10x8 [N]
        toMove e p @?= Second
    , testCase "a pass onto a point an earlier segment touches keeps the turn" $ do
        -- First N to (4,4); Second E to (5,4); First SW back to (4,5), touched.
        p <- play e Size10x8 [N, E]
        toMove e p @?= First
        p' <- play e Size10x8 [N, E, SW]
        ballAt e p' @?= (4, 5)
        toMove e p' @?= First
    , testCase "a pass onto a side point keeps the turn" $ do
        p <- play e Size10x8 [W, W, W]
        toMove e p @?= Second
        p' <- play e Size10x8 [W, W, W, W]
        toMove e p' @?= Second
    , testCase "the goal-line middle is not occupied, so a move ends there (R12)" $ do
        p <- play e Size10x8 [N, N, N, N]
        toMove e p @?= First
        p' <- play e Size10x8 [N, N, N, N, N]
        toMove e p' @?= Second
        isOccupied e (newGame e Size10x8) (4, 0) @?= False
        isOccupied e (newGame e Size10x8) (3, 0) @?= True
    , testCase "a pass for the other player during a move is rejected (negative)" $ do
        p <- play e Size10x8 [N, E, SW]
        toMove e p @?= First
        passAs e Second N p `assertLeft` NotYourTurn
    , testCase "a pass for the player not to move is rejected (negative)" $
        passAs e Second N (newGame e Size8x8) `assertLeft` NotYourTurn
    ]

-- E01-S03 -------------------------------------------------------------------

endingTests :: Engine p -> TestTree
endingTests e =
  testGroup
    "E01-S03 endings (R04, R06, R07)"
    [ testCase "a pass into the opponent's goal wins at once" $ do
        -- First ends at (4,0); Second E to the post (bounce), S to (5,1);
        -- First NW back to (4,0) (touched: bounce), then N into the top goal.
        p <- play e Size10x8 [N, N, N, N, N, E, S, NW, N]
        ending e p @?= Just (Goal First)
        fmap winner (ending e p) @?= Just First
    , testCase "a pass along the goal line, then into the goal, counts as a goal pass (R12)" $ do
        p <- play e Size10x8 [N, N, N, N, N, E, NW]
        ending e p @?= Just (OwnGoal Second)
    , testCase "a pass into the passer's own goal loses at once" $ do
        p <- play e Size10x8 [N, N, N, N, N, N]
        ending e p @?= Just (OwnGoal Second)
        fmap winner (ending e p) @?= Just First
    , testCase "the bottom goal works the same way on 8x8" $ do
        p <- play e Size8x8 [S, S, S, S, E, N, SW, S]
        ending e p @?= Just (Goal Second)
        p' <- play e Size8x8 [S, S, S, S, S]
        ending e p' @?= Just (OwnGoal First)
    , testCase "a bounce that leaves the mover with no pass makes them stuck (R03, R07)" $ do
        -- Into the corner (0,0) along the only open diagonal: the corner is
        -- a side point (bounce) and its one segment is now used.
        p <- play e Size10x8 [NW, NW, NW, N, NW]
        ballAt e p @?= (0, 0)
        legalPasses e p @?= []
        ending e p @?= Just (Stuck First)
        fmap winner (ending e p) @?= Just Second
    , testCase "the stuck player is the player to move" $ do
        p <- play e Size8x8 [NW, NW, NW, NW]
        ballAt e p @?= (0, 0)
        ending e p @?= Just (Stuck Second)
        toMove e p @?= Second
    , testCase "a finished game rejects every pass (R06, negative)" $ do
        p <- play e Size10x8 [N, N, N, N, N, N]
        mapM_ (\d -> passAs e First d p `assertLeft` GameOver) allDirections
        mapM_ (\d -> passAs e Second d p `assertLeft` GameOver) allDirections
        legalPasses e p @?= []
    ]

-- Properties over random legal play --------------------------------------

-- | A random game: at each step the choice picks one of the legal passes.
randomGame :: Engine p -> Size -> [Int] -> [(p, Direction)]
randomGame e s = go (newGame e s)
  where
    go _ [] = []
    go p (c : cs) = case legalPasses e p of
      [] -> []
      ds ->
        let d = ds !! (c `mod` length ds)
         in case passAs e (toMove e p) d p of
              Right p' -> (p, d) : go p' cs
              Left _ -> []

propertyTests :: Engine p -> TestTree
propertyTests e =
  testGroup
    "properties over random play"
    [ testProperty "every listed pass is accepted, every other one rejected" $
        forAll (elements allSizes) $ \s -> \(NonNegative seed) -> forAllGame s seed $ \p ->
          let legal = legalPasses e p
              accepted = [d | d <- allDirections, either (const False) (const True) (passAs e (toMove e p) d p)]
           in sort legal === sort accepted
    , testProperty "no listed pass runs along a side (R02)" $
        forAll (elements allSizes) $ \s -> \(NonNegative seed) -> forAllGame s seed $ \p ->
          conjoin [not (isSideSegment s (ballAt e p) (step d (ballAt e p))) | d <- legalPasses e p]
    , testProperty "a move ends exactly when the pass lands on a free point (R03)" $
        forAll (elements allSizes) $ \s -> \(NonNegative seed) -> forAllGame s seed $ \p ->
          conjoin
            [ case passAs e (toMove e p) d p of
                Right p' | ending e p' == Nothing ->
                  let free = not (isOccupied e p (step d (ballAt e p)))
                   in counterexample (show d) ((toMove e p' /= toMove e p) === free)
                _ -> property True
            | d <- legalPasses e p
            ]
    , testProperty "every random game ends, and an ended game has no pass" $
        forAll (elements allSizes) $ \s -> \(NonNegative seed) ->
          let game = randomGame e s (infiniteChoices seed)
              final = case game of
                [] -> newGame e s
                _ -> let (p, d) = last game in either (error . show) id (passAs e (toMove e p) d p)
           in counterexample (show (map snd game)) $
                (ending e final =/= Nothing) .&&. (legalPasses e final === [])
    ]
  where
    forAllGame s seed f =
      let positions = map fst (randomGame e s (infiniteChoices seed))
       in conjoin (map f (take 200 positions))

-- | A deterministic stream of choices from a seed (a small LCG is enough).
infiniteChoices :: Int -> [Int]
infiniteChoices seed = drop 1 (iterate (\x -> (x * 1103515245 + 12345) `mod` 2147483648) (seed + 1))
