-- | Goal access (spec @.ai/specs/2026-11-29-goal-access-bot.md@): E20-S01
-- (issue #85) the primitives 'B.goalSealed', 'B.goalPaths' and
-- 'B.goalDistance', checked against an independent reference built on the
-- readable engine's segment set (P5); E21-S01 (issue #86) the level
-- @ab-access:D@. No strength assertions: strength is measured offline with
-- @bot-tune@ and recorded in @docs/engine.md@.
module AccessSpec (tests, refGraph, randomPositionGen, botPositions, both) where

import Data.Map.Strict qualified as Map
import Data.Maybe (isNothing)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Engine (bitboard)
import PaperSoccer.Bot
import PaperSoccer.Ladder (grPasses, parseLevel, parsePasses, playGameRecord)
import PaperSoccer.Readable qualified as R
import RulesSpec (randomGame)
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))

tests :: TestTree
tests =
  testGroup
    "goal access (E20, E21)"
    [ primitiveTests
    , levelTests
    ]

-- The reference -------------------------------------------------------------------

-- | The goal-access graph of a readable position, built from scratch: every
-- segment the geometry allows from a field point, minus the drawn ones, as
-- an adjacency map. Goal points are sinks: they have no edges of their own
-- in the map, only the arriving ones.
refGraph :: R.Position -> Map.Map Point [Point]
refGraph pos =
  Map.fromListWith (<>) [(a, [b]) | (a, b) <- arcs, goalOf s a == Nothing]
  where
    s = R.size pos
    pts = [(x, y) | x <- [0 .. sizeWidth s], y <- [0 .. sizeLength s]]
    segs =
      Set.fromList
        [ R.segment p (step d p)
        | p <- pts
        , d <- allDirections
        , geometryReason s p d == Nothing
        , not (Set.member (R.segment p (step d p)) (R.usedSegments pos))
        ]
    arcs = concat [[(a, b), (b, a)] | (a, b) <- Set.toList segs]

isGoalPoint :: Size -> Goal -> Point -> Bool
isGoalPoint s g p = goalOf s p == Just g

-- | Breadth-first distance from the ball to the goal over the reference
-- graph. A game that is over has no access to any goal.
refDistance :: R.Position -> Goal -> Maybe Int
refDistance pos g
  | R.ending pos /= Nothing = Nothing
  | otherwise = go 0 (Set.singleton (R.ball pos)) [R.ball pos]
  where
    gr = refGraph pos
    s = R.size pos
    go _ _ [] = Nothing
    go k seen frontier
      | any (isGoalPoint s g) frontier = Just k
      | otherwise =
          let next = Set.toList (Set.fromList [q | p <- frontier, goalOf s p == Nothing, q <- Map.findWithDefault [] p gr, not (Set.member q seen)])
           in go (k + 1) (foldl' (flip Set.insert) seen next) next

-- | Edge-disjoint paths from the ball to the goal, capped: Ford-Fulkerson
-- with depth-first augmenting paths over a 'Map' of flows (an undirected
-- unit edge carries -1, 0 or +1 from its first end to its second).
refPaths :: Int -> R.Position -> Goal -> Int
refPaths cap pos g = go (0 :: Int) Map.empty
  where
    gr = refGraph pos
    s = R.size pos
    src = R.ball pos
    flowOn :: Map.Map (Point, Point) Int -> Point -> Point -> Int
    flowOn fl a b = Map.findWithDefault 0 (a, b) fl
    residual fl a b = 1 - flowOn fl a b
    go k fl
      | R.ending pos /= Nothing = 0
      | k >= cap = k
      | otherwise = case fst (dfs fl (Set.singleton src) src) of
          Nothing -> k
          Just path -> go (k + 1) (foldl' (\m (a, b) -> Map.insert (b, a) (flowOn m b a - 1) (Map.insert (a, b) (flowOn m a b + 1) m)) fl path)
    -- depth first, a point visited once per search (the visited set is
    -- threaded through the siblings)
    dfs fl seen u
      | isGoalPoint s g u = (Just [], seen)
      | goalOf s u /= Nothing = (Nothing, seen)
      | otherwise = tryAll seen [v | v <- Map.findWithDefault [] u gr, residual fl u v > 0]
      where
        tryAll sn [] = (Nothing, sn)
        tryAll sn (v : vs)
          | Set.member v sn = tryAll sn vs
          | otherwise = case dfs fl (Set.insert v sn) v of
              (Just path, sn') -> (Just ((u, v) : path), sn')
              (Nothing, sn') -> tryAll sn' vs

-- | The degree of a field point in the reference graph.
refDegree :: R.Position -> Point -> Int
refDegree pos p = length (Map.findWithDefault [] p (refGraph pos))

-- Positions --------------------------------------------------------------------------

both :: Size -> [Direction] -> (R.Position, B.Position)
both s ds = (either (error . show) id (R.replay s ds), either (error . show) id (B.replay s ds))

-- | Positions along random games, the last one included (a game that ends
-- in a goal passes through the goal line first).
randomPositionGen :: QC.Gen (Size, [Direction])
randomPositionGen = do
  s <- QC.elements allSizes
  cs <- QC.listOf1 (QC.choose (0, 7 :: Int))
  let ds = map snd (randomGame bitboard s (cycle cs))
  k <- QC.frequency [(3, QC.choose (0, length ds)), (1, pure (max 0 (length ds - 1)))]
  pure (s, take k ds)

-- | Every position along a few bot games (ab2 against ab4, both colours),
-- on both sizes: dense positions with sealed goals and bottlenecks.
botPositions :: [(Size, [Direction])]
botPositions =
  [ (s, take k ps)
  | s <- allSizes
  , sd <- [1 .. 3 :: Int]
  , (a, b) <- [("ab2", "ab4"), ("ab4", "ab2")]
  , Just la <- [parseLevel a]
  , Just lb <- [parseLevel b]
  , let ps = grPasses (playGameRecord la lb s sd)
  , k <- [0 .. length ps - 1]
  ]

agrees :: (Size, [Direction]) -> Goal -> Bool
agrees (s, ds) g =
  let (r, b) = both s ds
   in B.goalDistance b g == refDistance r g
        && B.goalSealed b g == isNothing (refDistance r g)
        && B.goalPaths 3 b g == refPaths 3 r g
        && B.goalPaths 8 b g == refPaths 8 r g
        && B.goalAccess 3 b g == (refPaths 3 r g, refDistance r g)

primitiveTests :: TestTree
primitiveTests =
  testGroup
    "primitives (E20-S01, P1-P5)"
    [ testCase "empty board: both goals open, seven paths, distance to the goal line plus one" $ do
        let p10 = B.newGame Size10x8
            p8 = B.newGame Size8x8
        mapM_ (\g -> B.goalSealed p10 g @?= False) [TopGoal, BottomGoal]
        mapM_ (\g -> B.goalDistance p10 g @?= Just 6) [TopGoal, BottomGoal]
        mapM_ (\g -> B.goalDistance p8 g @?= Just 5) [TopGoal, BottomGoal]
        -- the seven passes into a goal (two from each post, three from the middle) are the cut
        mapM_ (\g -> B.goalPaths 10 p10 g @?= 7) [TopGoal, BottomGoal]
        mapM_ (\g -> B.goalPaths 3 p10 g @?= 3) [TopGoal, BottomGoal]
        B.goalPaths 0 p10 TopGoal @?= 0
    , testProperty "random openings and game ends agree with the reference" $
        QC.withNumTests 300 $
          QC.forAll randomPositionGen $ \sp -> agrees sp TopGoal && agrees sp BottomGoal
    , testCase "every position of six bot games per size agrees with the reference" $ do
        let bad = [(s, length ds, g) | (s, ds) <- botPositions, g <- [TopGoal, BottomGoal], not (agrees (s, ds) g)]
        bad @?= []
    , testCase "the bot games cover sealed goals, bottlenecks, the goal line and dead ends" $ do
        let rs = [(r, g) | (s, ds) <- botPositions, let r = fst (both s ds), g <- [TopGoal, BottomGoal]]
            ks = [refPaths 3 r g | (r, g) <- rs]
            count k = length (filter (== k) ks)
            onGoalLine r = let (_, y) = R.ball r in y == 0 || y == sizeLength (R.size r)
            -- a degree-1 point the ball's component touches: a dead end, no passage
            deadEnd r = any (\p -> refDegree r p == 1) (reachable r)
        assertBool ("sealed " <> show (count 0)) (count 0 > 20)
        assertBool ("k = 1: " <> show (count 1)) (count 1 > 20)
        assertBool ("k = 2: " <> show (count 2)) (count 2 > 20)
        assertBool "ball on a goal line" (length (filter (onGoalLine . fst) rs) > 4)
        assertBool "dead ends" (length (filter (deadEnd . fst) rs) > 20)
    , testProperty "a sealed goal stays sealed for the rest of the game" $
        QC.withNumTests 100 $
          QC.forAll ((,) <$> QC.elements allSizes <*> QC.listOf1 (QC.choose (0, 7 :: Int))) $ \(s, cs) ->
            let ps = map fst (randomGame bitboard s (cycle cs))
                sealedSeq g = map (`B.goalSealed` g) ps
                stays xs = and (zipWith (<=) xs (drop 1 xs))
             in stays (sealedSeq TopGoal) && stays (sealedSeq BottomGoal)
    , testProperty "the path count is capped and never above the cap" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let b = snd (both s ds)
           in QC.forAll (QC.choose (0, 5)) $ \cap ->
                B.goalPaths cap b TopGoal === min cap (B.goalPaths 9 b TopGoal)
    ]
  where
    reachable r =
      let gr = refGraph r
          go seen [] = seen
          go seen (p : rest) =
            let next = [q | q <- Map.findWithDefault [] p gr, not (Set.member q seen)]
             in go (foldl' (flip Set.insert) seen next) (next <> rest)
       in Set.toList (go (Set.singleton (R.ball r)) [R.ball r])

-- The level (E21-S01) -------------------------------------------------------------

-- | First to move on 10x8 after 45 passes (from an @ab-retreat:4@ game),
-- both goals open. Of its 40 complete moves, 2 seal its own goal (the
-- bottom one) and leave the attacked goal open, without conceding.
-- @ab-access@ plays one of them; @ab-retreat:4@ does not.
sealsOwn :: [Direction]
sealsOwn = maybe (error "sealsOwn") id (parsePasses "NE SE E NW W NW NE NW NW SW N SE W NW SW E E S NE E NE SE SW N NE S W SE NE N SE W S E NW W SE W W W N E SW NW S")

level :: String -> Level
level i = maybe (error ("no level " <> i)) id (parseLevel i)

-- | After the move, from the mover's view: its own goal sealed, the one it
-- attacks open, the game on.
sealsOwnGoal :: B.Position -> Move -> Bool
sealsOwnGoal p m =
  let me = B.toMove p
      q = foldl (flip B.passUnchecked) p m
   in B.ending q == Nothing && B.goalSealed q (attacks (other me)) && not (B.goalSealed q (attacks me))

levelTests :: TestTree
levelTests =
  testGroup
    "ab-access (E21-S01)"
    [ testCase "ab-access:D and the T4 variants parse; nothing else does" $ do
        fmap levelAlgorithm (parseLevel "ab-access:4") @?= Just (AlphaBetaAccess defaultAccess 4)
        fmap levelAlgorithm (parseLevel "ab-access/10000/1000/3:4") @?= Just (AlphaBetaAccess (AccessConfig 10000 1000 3) 4)
        defaultAccess @?= AccessConfig {acSealed = 20000, acBottleneck = 2000, acTarget = 2}
        mapM_ (\i -> fmap levelId (parseLevel i) @?= Nothing) ["ab-access", "ab-access:x", "ab-access/1/2:4", "ab-access/a/2/3:4"]
    , testCase "the fixed position: both goals open, a few moves seal the own goal" $ do
        let p = snd (both Size10x8 sealsOwn)
            ms = completeMoves p
        B.toMove p @?= First
        map (B.goalSealed p) [TopGoal, BottomGoal] @?= [False, False]
        length ms @?= 40
        length [m | (m, _) <- ms, sealsOwnGoal p m] @?= 2
    , testCase "ab-access prefers the move that seals its own goal; ab-retreat:4 does not" $ do
        let p = snd (both Size10x8 sealsOwn)
        mapM_
          ( \i -> case chooseMove (level i) 1 p of
              Just m -> assertBool (i <> " played " <> show m) (sealsOwnGoal p m)
              Nothing -> assertFailure (i <> ": no move")
          )
          ["ab-access:1", "ab-access:2", "ab-access:4"]
        fmap (sealsOwnGoal p) (chooseMove (level "ab-retreat:4") 1 p) @?= Just False
    , testCase "the evaluation's tiers on the fixed position" $ do
        let p = snd (both Size10x8 sealsOwn)
            me = B.toMove p
            sealing = [q | (m, q) <- completeMoves p, sealsOwnGoal p m]
        -- own goal sealed, the attacked one open: +S, and -S for the opponent
        map (accessEval defaultAccess me) sealing @?= map (const 20000) sealing
        map (accessEval defaultAccess (other me)) sealing @?= map (const (-20000)) sealing
        -- the start: both goals wide, the opening plan: dOwn 6, so -100 * |6 - 2|
        accessEval defaultAccess First (B.newGame Size10x8) @?= -400
        accessEval (defaultAccess {acTarget = 3}) First (B.newGame Size10x8) @?= -300
    , testProperty "deterministic, and a legal complete move" $
        QC.withNumTests 15 $
          QC.forAll randomPositionGen $ \(s, ds) ->
            let p = snd (both s ds)
                lvl = level "ab-access:2"
                mm = chooseMove lvl 7 p
             in B.ending p == Nothing QC.==> mm == chooseMove lvl 7 p && fmap (`elem` map fst (completeMoves p)) mm == Just True
    , testCase "E1-E3 are zero-sum: where they apply along the bot games, the two players' scores cancel" $ do
        let tiered p =
              let kT = B.goalPaths 3 p TopGoal
                  kB = B.goalPaths 3 p BottomGoal
               in B.ending p == Nothing && (kT == 0 || kB == 0 || (kT <= 2) /= (kB <= 2))
            ps = [p | (s, ds) <- botPositions, let p = snd (both s ds), tiered p]
            bad = [p | p <- ps, accessEval defaultAccess First p /= negate (accessEval defaultAccess Second p)]
        assertBool ("tiered positions: " <> show (length ps)) (length ps > 20)
        map B.ball bad @?= []
    ]
