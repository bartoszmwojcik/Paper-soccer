-- | Takebacks in a training game (E61-S03, issue #365, spec
-- @.ai/specs/2026-12-26-training-mode.md@, API Contracts): a takeback
-- equals replaying the prefix of the game's passes, on both engines (R10).
-- Games are played with random legal passes for both sides, through the
-- same functions the server uses ('humanPassOnly', 'applyBotMove').
module TakebackSpec (tests) where

import Data.Maybe (isJust, isNothing)
import Data.Text qualified as T
import PaperSoccer.Api
import PaperSoccer.Board
import PaperSoccer.Bot (defaultLevel)
import PaperSoccer.Engine
import PaperSoccer.Readable qualified as R
import Test.QuickCheck
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty)

tests :: TestTree
tests =
  testGroup
    "takeback in a training game (E61-S03)"
    [ testProperty "a takeback equals replaying the prefix, on both engines (R10), and leaves the human to move at the start of a move" $
        withNumTests 2000 $ \(Game sz seat cs end) ->
          let (g, states) = playOut sz seat cs end
           in counterexample (show (map prTo (reverse (grPasses g)), grResigned g)) $
                tabulate "case" [caseOf g] $ case takeback g of
                  Left NothingToTakeBack ->
                    counterexample "nothing-to-take-back with a human pass or a resignation" $
                      not (grResigned g) && all ((== Bot) . prBy) (grPasses g)
                  Left e -> counterexample ("unexpected " <> show e) False
                  Right g' -> checkTakeback g states g'
    , testCase "an ordinary game answers not-training and nothing else (negative)" $ do
        let (g, _) = playOut Size8x8 Human [3, 1, 4, 1, 5, 9, 2, 6] Nothing
        assertBool "passes" (not (null (grPasses g)))
        fmap (const ()) (takeback g {grTraining = False}) @?= Left NotTraining
    , testCase "a game that ended on the human's own move: only the human's passes go, there is no bot reply" $ do
        let found =
              [ g
              | k <- [1 .. 4000 :: Int]
              , let (g, _) = playOut Size8x8 Human (choices k) Nothing
              , isJust (R.ending (grPosition g))
              , case grPasses g of p : _ -> prBy p == Human; [] -> False
              ]
        case found of
          [] -> assertFailure "no seeded game ended on the human's move"
          g : _ -> do
            let n = takebackCount g
            assertBool "removed only the human's passes" (n > 0 && all ((== Human) . prBy) (take n (grPasses g)))
            g' <- either (assertFailure . show) pure (takeback g)
            isNothing (R.ending (grPosition g')) @?= True
            R.toMove (grPosition g') @?= grHuman g'
    , testCase "mid-move: the unfinished move's passes go, and nothing before them" $ do
        let found =
              [ g
              | k <- [1 .. 4000 :: Int]
              , let (g, _) = playOut Size10x8 Human (take (k `mod` 50 + 1) (choices k)) (Just Stop)
              , case grPasses g of p : _ -> prBy p == Human && prBounce p; [] -> False
              ]
        case found of
          [] -> assertFailure "no seeded game stopped in the middle of the human's move"
          g : _ -> do
            let n = takebackCount g
                m = case grPasses g of p : _ -> prMove p; [] -> -1
            assertBool "the unfinished move only" (all (\p -> prBy p == Human && prMove p == m) (take n (grPasses g)))
            g' <- either (assertFailure . show) pure (takeback g)
            grPasses g' @?= drop n (grPasses g)
            grMove g' @?= m
    ]

-- | How a generated game ends: played on until over or out of choices
-- ('Nothing'), stopped where it is ('Just Stop', possibly mid-move), or the
-- human resigning there ('Just Resign').
data End = Stop | Resign
  deriving (Show)

data Game = Game Size Side [Int] (Maybe End)
  deriving (Show)

instance Arbitrary Game where
  arbitrary = do
    sz <- elements [Size10x8, Size8x8]
    seat <- elements [Human, Bot]
    n <- frequency [(1, choose (0, 4)), (3, choose (5, 60)), (2, choose (60, 300))]
    cs <- vectorOf n (choose (0, 1000000))
    end <- elements [Nothing, Just Stop, Just Resign]
    pure (Game sz seat cs end)
  shrink (Game sz seat cs end) = [Game sz seat cs' end | cs' <- shrinkList (const []) cs]

choices :: Int -> [Int]
choices k = take 400 (drop 1 (iterate (\x -> (x * 1103515245 + 12345) `mod` 2147483648) (k * 7919 + 1)))

-- | A training game played with the choices: each choice picks one pass of
-- the side to move among the legal ones. The human plays pass by pass; the
-- bot's passes are gathered into one move and played as the bot's reply.
-- Also every state of the game at the start of one of the human's moves,
-- newest first (what a takeback must return to).
playOut :: Size -> Side -> [Int] -> Maybe End -> (GameRecord, [GameRecord])
playOut sz seat cs0 end = go g0 [] cs0
  where
    g0 = newRecord (T.pack "t") 1 (NewGame sz defaultLevel seat True)
    over g = grResigned g || isJust (R.ending (grPosition g))
    humans g = R.toMove (grPosition g) == grHuman g
    atMoveStart g = case grPasses g of
      p : _ -> not (prBounce p)
      [] -> True
    mark g st = if humans g && atMoveStart g && not (over g) then g : st else st
    go g st cs
      | over g = (g, st)
      -- the bot always answers (the server plays its move in the same request)
      | not (humans g) =
          let (move, rest') = botMove (grPosition g) cs
              (g', _) = applyBotMove g (Just move)
           in go g' st rest'
      | otherwise = case cs of
          [] -> finish g st
          c : rest
            | otherwise -> case R.legalPasses (grPosition g) of
                [] -> (g, st)
                ds ->
                  let d = ds !! (c `mod` length ds)
                      st' = mark g st
                   in case humanPassOnly (step d (R.ball (grPosition g))) g of
                        Right g' -> go g' st' rest
                        Left e -> error ("a legal pass was rejected: " <> show e)
    finish g st = case end of
      Just Resign -> (either (const g) id (resign g), st)
      _ -> (g, st)
    -- a whole move of the bot's: random legal passes until its turn ends
    botMove p cs = case R.legalPasses p of
      [] -> ([], cs)
      ds ->
        let (c, rest) = case cs of
              x : xs -> (x, xs)
              [] -> (0, [])
            d = ds !! (c `mod` length ds)
         in case R.pass d p of
              Right p'
                | isNothing (R.ending p') && R.toMove p' == R.toMove p ->
                    let (more, rest') = botMove p' rest in (d : more, rest')
              _ -> ([d], rest)

-- | The takeback of @g@ is the prefix state: the passes minus the newest
-- 'takebackCount', rebuilt on the readable engine, the same as the state
-- recorded when the human's move started, and the bitboard engine agrees.
checkTakeback :: GameRecord -> [GameRecord] -> GameRecord -> Property
checkTakeback g states g' =
  conjoin
    [ counterexample "the remaining passes are not the prefix" (grPasses g' == drop n (grPasses g) && grDirections g' == drop n (grDirections g))
    , counterexample "the removed passes are not the bot's after one human move" removedShape
    , counterexample "not the readable replay of the prefix" (fmap (snapshot readable) (replayWith readable sz prefix) == Right (snapshot readable (grPosition g')))
    , counterexample "the bitboard engine disagrees on the prefix (R10)" (fmap (snapshot bitboard) (replayWith bitboard sz prefix) == Right (snapshot readable (grPosition g')))
    , counterexample "not the human to move, at the start of a move, game on" (R.toMove (grPosition g') == grHuman g' && not (grResigned g') && isNothing (R.ending (grPosition g')) && inMoveStart)
    , counterexample "not the state when that move started" (matchesState (n == 0) states)
    , counterexample "id, level, seats or training changed" (grId g' == grId g && grHuman g' == grHuman g && grTraining g' && grSeed g' == grSeed g)
    ]
  where
    n = takebackCount g
    sz = R.size (grPosition g)
    prefix = reverse (drop n (grDirections g))
    removed = take n (grPasses g)
    (bots, mine) = span ((== Bot) . prBy) removed
    removedShape = case mine of
      [] -> n == 0
      m0 : _ ->
        all (\p -> prBy p == Human && prMove p == prMove m0) mine
          && all ((== Bot) . prBy) bots
          && case drop n (grPasses g) of
            p : _ -> not (prBy p == Human && prMove p == prMove m0)
            [] -> True
    inMoveStart = case grPasses g' of
      p : _ -> not (prBounce p)
      [] -> True
    -- the state recorded when the removed move started (or, for a
    -- resignation only, the game as it was): same passes, move and position
    matchesState onlyResign sts
      | onlyResign = grPasses g' == grPasses g && grMove g' == grMove g
      | otherwise = case [s | s <- sts, length (grPasses s) == length (grPasses g')] of
          s : _ -> grPasses s == grPasses g' && grMove s == grMove g' && snapshot readable (grPosition s) == snapshot readable (grPosition g')
          [] -> False

caseOf :: GameRecord -> String
caseOf g
  | grResigned g = "resigned"
  | isJust (R.ending (grPosition g)) = case grPasses g of
      p : _ | prBy p == Human -> "over on the human's move"
      _ -> "over on the bot's move"
  | otherwise = case grPasses g of
      p : _ | prBy p == Human && prBounce p -> "mid-move"
      [] -> "no pass"
      _ -> "human to move"
