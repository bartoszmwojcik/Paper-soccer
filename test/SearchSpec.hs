-- | E07-S01 (issues #33, #41, #42, #43): the Zobrist hash, the full move
-- generator and the new search. The search finds forced wins, sees
-- one-move traps at its leaves, and with depth fixed and no reductions it
-- gives the same values as a plain minimax over the same moves.
module SearchSpec (tests, solverTests, samplePositions) where

import Data.Maybe (isJust, isNothing)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import GHC.Clock (getMonotonicTime)
import Control.Exception qualified as X
import PaperSoccer.Bot (Algorithm (..), Level (..), SearchConfig, TimedAnswer (..), chooseMoveTimed, chooseMoveTimedWith, completeMoves, evaluate, levelById, masterLevel, moveCapMs, searchOptions, strongLevel)
import System.Timeout (timeout)
import PaperSoccer.Engine (bitboard)
import PaperSoccer.Ladder (TacticCase (..), casePosition, exhaustiveMoves, forcedWin)
import TacticsSpec (loadSuite)
import PaperSoccer.Search
import RulesSpec (randomGame)
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))
import Test.QuickCheck qualified as QC

bb :: Size -> [Direction] -> B.Position
bb s ds = either (error . show) id (B.replay s ds)

-- | Positions from real games: prefixes of the tactical suite's games (the
-- owner's game and bot-vs-bot games), cut at seeded points where the game
-- is still on. Random play is far denser than real games, so it would
-- measure the wrong thing here.
samplePositions :: Size -> Int -> Int -> IO [[Direction]]
samplePositions s seed count = do
  cs <- loadSuite
  let games = [tcHistory c | c <- cs, tcSize c == s]
      cuts =
        [ take k h
        | i <- [0 .. count * 6]
        , let h = games !! ((i * 5 + seed) `mod` length games)
        , let k = (i * 13 + seed * 7) `mod` max 1 (length h + 1)
        ]
  pure (take count [h | h <- cuts, isNothing (B.ending (bb s h))])

-- | The former public level 4, in the catalogue since 2026-12-05.
strong :: Level
strong = strongLevel

searchAccess :: Level
searchAccess = maybe (error "no search-access level") id (levelById "search-access")

searchLearnedMlp :: Level
searchLearnedMlp = maybe (error "no search-learned-mlp level") id (levelById "search-learned-mlp")

searchConfig :: Level -> SearchConfig
searchConfig l = case levelAlgorithm l of
  Search c -> c
  _ -> error (levelId l <> " is not a search level")

-- | A dense position from a seeded random game on 10x8 (#154): about 16 000
-- complete moves, generated in a few hundredths of a second, but the first
-- iteration of @strong@ and @search-access@ checks the threats after each of
-- them and takes about 18 s (without the threat check about 2 s).
slowPosition :: [Direction]
slowPosition =
  [ SE, E, SW, SW, W, NE, S, NW, N, NW, N, SE, NE, N, SE, S, NW, NE, E, N, W, SW, E
  , NE, E, N, SE, SW, SE, SW, S, S, NE, NW, SW, S, W, W, W, W, SW, W, SE, W, NE, N
  ]

-- | Is the move a legal complete move at @p@: every pass legal, the game on
-- and the same player to move between passes, and the move over at the end?
legalComplete :: B.Position -> [Direction] -> Bool
legalComplete p0 m0 = not (null m0) && go p0 m0
  where
    me = B.toMove p0
    over q = isJust (B.ending q) || B.toMove q /= me
    go _ [] = False
    go p (d : ds)
      | d `notElem` B.legalPasses p = False
      | otherwise =
          let q = B.passUnchecked d p
           in if null ds then over q else not (over q) && go q ds

-- | Sampled positions on both sizes.
samples :: Int -> Int -> IO [(Size, [Direction])]
samples seed count = concat <$> mapM (\s -> map ((,) s) <$> samplePositions s seed count) allSizes

opts :: SearchOptions
opts = defaultOptions evaluate 200000

endKeys :: [(m, B.Position)] -> Set.Set B.StateKey
endKeys ms = Set.fromList [B.stateKey q | (_, q) <- ms]

-- | The player to move at @p@ wins within @k@ moves (the exhaustive proof).
provedWin :: Int -> B.Position -> Bool
provedWin k p = maybe False fst (forcedWin k 10000000 p)

randomGameGen :: QC.Gen (Size, [Direction])
randomGameGen = do
  s <- QC.elements allSizes
  cs <- QC.listOf1 (QC.choose (0, 7 :: Int))
  pure (s, map snd (randomGame bitboard s (cycle cs)))

tests :: TestTree
tests =
  testGroup
    "search (E07-S01)"
    [ testProperty "the incremental Zobrist hash equals the hash from scratch over random games, both sizes" $
        QC.forAll randomGameGen $ \(s, ds) ->
          QC.conjoin
            [ QC.counterexample (show (take k ds)) (B.hash p === B.hashFromScratch p)
            | k <- [0 .. length ds]
            , let p = bb s (take k ds)
            ]
    , testCase "equal positions reached by different pass orders hash equal, different ones differ" $ do
        -- both end at (5,3) with the first player to move, over different segments
        B.ball (bb Size10x8 [N, NE]) @?= B.ball (bb Size10x8 [NE, N])
        B.hash (bb Size10x8 [N, NE]) /= B.hash (bb Size10x8 [NE, N]) @? "different segments, same hash"
        mapM_
          ( \(s, h) ->
              let p = bb s h
               in mapM_ (\(m, q) -> B.hash (foldl (flip B.passUnchecked) p m) @?= B.hash q) (completeMoves p)
          )
          =<< samples 5 10
    , testCase "the full generator gives the same end positions as completeMoves without a cap, a superset with one" $
        mapM_
          ( \(s, h) -> do
              let p = bb s h
                  g = moves p
                  old = completeMoves p
                  uncapped = isJust (exhaustiveMoves (const False) 1500 p)
                  me = B.toMove p
              if genWins g
                then case genMoves g of
                  [(m, q)] -> do
                    fmap winner (B.ending q) @?= Just me
                    B.stateKey (foldl (flip B.passUnchecked) p m) @?= B.stateKey q
                  other' -> assertFailure ("a win is one move, got " <> show (length other'))
                else
                  if uncapped
                    then endKeys (genMoves g) @?= endKeys old
                    else assertBool ("not a superset after " <> show h) (endKeys old `Set.isSubsetOf` endKeys (genMoves g))
              mapM_ (\(m, q) -> B.stateKey (foldl (flip B.passUnchecked) p m) @?= B.stateKey q) (genMoves g)
          )
          =<< samples 17 40
    , testCase "the cheap threat tests agree with the generator: no reachable goal means no scoring move, a quiet pass means a safe move, roomy end points leave the opponent a quiet pass" $
        mapM_
          ( \(s, h) -> do
              let p = bb s h
                  me = B.toMove p
                  ms = genMoves (moves p)
                  scores = any (\(_, q) -> fmap winner (B.ending q) == Just me) ms
                  holds = any (\(_, q) -> isNothing (B.ending q)) ms
              if scores then assertBool ("a scoring move but no reachable goal after " <> show h) (B.goalMaybeReachable p) else pure ()
              if B.hasQuietPass p then assertBool ("a quiet pass but every move loses after " <> show h) holds else pure ()
              if B.noStuckReply p
                then mapM_ (\(_, q) -> assertBool ("a reply leaves no quiet pass after " <> show h) (isJust (B.ending q) || B.hasQuietPass q)) ms
                else pure ()
          )
          =<< samples 47 80
    , testCase "the generator stops at a scoring chain (R04)" $ do
        -- First to move at (5,1): NW bounces on (4,0), then N scores.
        let p = bb Size10x8 [N, N, N, N, N, E, S]
            g = moves p
        genWins g @?= True
        map (fmap winner . B.ending . snd) (genMoves g) @?= [Just First]
    , testCase "finds a win in one move in every sampled position that has one" $
        mapM_
          ( \(s, h) -> do
              let p = bb s h
                  me = B.toMove p
              if any (\(_, q) -> fmap winner (B.ending q) == Just me) (completeMoves p)
                then case bestAtBudget opts p of
                  Just it -> fmap winner (B.ending (foldl (flip B.passUnchecked) p (itMove it))) @?= Just me
                  Nothing -> assertFailure "no move"
                else pure ()
          )
          =<< samples 23 80
    , testCase "finds forced wins in two moves (a move after which every reply loses)" $ do
        pool <- samples 29 150
        let cases =
              take 6
                [ p
                | (s, h) <- pool
                , let p = bb s h
                , not (provedWin 1 p)
                , provedWin 2 p
                ]
        assertBool "found positions with a forced win in two" (length cases >= 3)
        mapM_
          ( \p -> case bestAtBudget (defaultOptions evaluate 3000000) p of
              Nothing -> assertFailure "no move"
              Just it -> do
                assertBool ("not scored as a win: " <> show (itScore it) <> " at depth " <> show (itDepth it) <> ", " <> show (itNodes it) <> " nodes") (itScore it > winScore - 100)
                let q = foldl (flip B.passUnchecked) p (itMove it)
                -- after the move the opponent has no defence: every reply
                -- loses at once or allows a win in one
                case exhaustiveMoves (const False) 10000000 q of
                  Nothing -> assertFailure "proof cap"
                  Just (rs, _) ->
                    assertBool "a reply holds" $
                      all (\(_, r) -> maybe (provedWin 1 r) ((== B.toMove p) . winner) (B.ending r)) rs
          )
          cases
    , testCase "sees a one-move trap at the leaves: depth 1 never walks into a reply that scores" $
        mapM_
          ( \(s, h) -> do
              let p = bb s h
                  me = B.toMove p
                  o1 = (defaultOptions evaluate 0) {soMaxDepth = 1}
                  safe (_, q) = case B.ending q of
                    Just e -> winner e == me
                    Nothing -> not (any (\(_, r) -> fmap winner (B.ending r) == Just (other me)) (genMoves (moves q)))
                  ms = genMoves (moves p)
              if any safe ms
                then case bestAtBudget o1 p of
                  Just it -> assertBool ("walked into a goal after " <> show h) (safe (itMove it, foldl (flip B.passUnchecked) p (itMove it)))
                  Nothing -> assertFailure "no move"
                else pure ()
          )
          =<< samples 31 40
    , testCase "with depth fixed and no reductions the values equal plain minimax (table on and off)" $
        mapM_
          ( \(d, s, h) -> do
              let p = bb s h
                  plain = minimaxValue evaluate d p
                  o = (defaultOptions evaluate maxBound) {soReductions = False}
              searchValue o d p @?= plain
              searchValue o {soTable = False} d p @?= plain
          )
          =<< ((<>) <$> (map (\(s, h) -> (1, s, h)) <$> samples 37 10) <*> (map (\(s, h) -> (2, s, h)) <$> samples 41 4))
    , testCase "the same position and budget give the same move (determinism)" $
        mapM_
          ( \h -> let p = bb Size10x8 h in fmap itMove (bestAtBudget opts p) @?= fmap itMove (bestAtBudget opts p)
          )
          =<< samplePositions Size10x8 43 3
    , testCase "iterationsAmong over every move is iterations; without the best move it never plays that move (training-mode grader, step 1)" $
        mapM_
          ( \h -> do
              let p = bb Size10x8 h
                  g = moves p
                  o = opts {soNodes = 20000}
              case genMoves g of
                ms@(_ : _ : _) | not (genWins g) -> do
                  iterationsAmong o (genExpanded g) ms p @?= iterations o p
                  case bestAtBudget o p of
                    Just it -> do
                      let rest = [x | x@(m, _) <- ms, m /= itMove it]
                      assertBool "an alternative comes back" (not (null (iterationsAmong o 0 rest p)))
                      assertBool "the excluded move is not played" (all ((/= itMove it) . itMove) (iterationsAmong o 0 rest p))
                    Nothing -> assertFailure "no iteration"
                _ -> pure ()
          )
          =<< samplePositions Size10x8 47 4
    , testCase "iterationsWithLine: the iterations of iterations; each line starts from itMove's child and every move in it is legal (E59-S02)" $ do
        let o = (searchOptions (searchConfig searchLearnedMlp) 20000) {soNodes = 20000}
            -- each reply a complete move of the side to move, from the position before it
            legalLine q [] = pure q
            legalLine q (mv : rest) = do
              assertBool "the line goes on past the end of the game" (isNothing (B.ending q))
              case [r | (m, r) <- genMoves (moves q), m == mv] of
                r : _ -> legalLine r rest
                [] -> assertFailure ("not a complete move of the position: " <> show mv) >> pure q
        hs <- samplePositions Size10x8 59 12
        lens <-
          mapM
            ( \h -> do
                let p = bb Size10x8 h
                    wl = iterationsWithLine o p
                map fst wl @?= iterations o p
                mapM
                  ( \(it, line) -> do
                      assertBool "at most 4 replies" (length line <= 4)
                      _ <- legalLine (foldl (flip B.passUnchecked) p (itMove it)) line
                      pure (length line)
                  )
                  wl
            )
            hs
        assertBool "some line has a reply" (any (> 0) (concat lens))
    , testCase "iterationsWithLine: no table entry, no line (negative, E59-S02)" $ do
        let o = (searchOptions (searchConfig searchLearnedMlp) 20000) {soNodes = 20000, soTable = False}
        hs <- samplePositions Size10x8 61 4
        mapM_
          ( \h -> do
              let p = bb Size10x8 h
              map fst (iterationsWithLine o p) @?= iterations o p
              assertBool "an empty line" (all (null . snd) (iterationsWithLine o p))
          )
          hs
    , testCase "strong under the clock answers within 1 s plus 20% on 10x8 (R11a)" $ do
        hs <- samplePositions Size10x8 53 4
        mapM_
          ( \h -> do
              let p = bb Size10x8 h
              t0 <- getMonotonicTime
              m <- chooseMoveTimed strong 1 p
              t1 <- getMonotonicTime
              assertBool "no move" (isJust m)
              assertBool ("took " <> show (t1 - t0) <> " s after " <> show h) (t1 - t0 <= 1.2)
          )
          hs
    , testCase "search-access and search-learned-mlp under the clock answer within 1 s plus 20% on 10x8 (E26, P4; 2026-12-05)" $ do
        hs <- samplePositions Size10x8 53 4
        mapM_
          ( \(sa, h) -> do
              let p = bb Size10x8 h
              t0 <- getMonotonicTime
              m <- chooseMoveTimed sa 1 p
              t1 <- getMonotonicTime
              assertBool "no move" (isJust m)
              assertBool (levelId sa <> " took " <> show (t1 - t0) <> " s after " <> show h) (t1 - t0 <= 1.2)
          )
          [(sa, h) | sa <- [searchAccess, searchLearnedMlp], h <- hs]
    , testCase "master (catalogue since E26) under the clock answers within 5 s plus 20% on 10x8 (R11b)" $ do
        hs <- samplePositions Size10x8 59 3
        let master = masterLevel
        mapM_
          ( \h -> do
              t0 <- getMonotonicTime
              m <- chooseMoveTimed master 1 (bb Size10x8 h)
              t1 <- getMonotonicTime
              assertBool "no move" (isJust m)
              assertBool ("took " <> show (t1 - t0) <> " s after " <> show h) (t1 - t0 <= 6)
          )
          hs
    , testCase "a slow first iteration: under the hard cap strong, search-access and search-learned-mlp still answer in time with a legal move (#154)" $ do
        let p = bb Size10x8 slowPosition
            o = searchOptions (searchConfig strong) 2000000000
        -- the position really is slow: the first iteration does not finish in 0.3 s
        first <- timeout 300000 (X.evaluate (case iterations o p of (it : _) -> it `seq` True; [] -> False))
        first @?= Nothing
        mapM_
          ( \lvl -> do
              t0 <- getMonotonicTime
              r <- chooseMoveTimedWith 300 lvl 1 p
              t1 <- getMonotonicTime
              case r of
                Nothing -> assertFailure "no move"
                Just (m, how) -> do
                  how @?= QuickMove
                  assertBool ("not a legal complete move: " <> show m) (legalComplete p m)
              -- generous for a loaded machine (the suite runs in parallel);
              -- without the cap this move takes about 18 s
              assertBool (levelId lvl <> " took " <> show (t1 - t0) <> " s under a 0.3 s cap") (t1 - t0 <= 1.5)
          )
          [strong, searchAccess, searchLearnedMlp]
    , testCase "the hard cap leaves ordinary moves to the level's own search (#154)" $ do
        hs <- samplePositions Size10x8 53 2
        mapM_
          ( \h -> do
              r <- chooseMoveTimedWith moveCapMs strong 1 (bb Size10x8 h)
              fmap snd r @?= Just Searched
          )
          hs
        moveCapMs @?= 10000
    , testCase "quickMove gives a legal complete move, a scoring one when there is one, and none when the game is over (#154)" $ do
        mapM_
          ( \(s, h) -> do
              let p = bb s h
                  me = B.toMove p
                  scores = any (\(_, q) -> fmap winner (B.ending q) == Just me) (genMoves (moves p))
              case quickMove opts p of
                Nothing -> assertFailure ("no quick move after " <> show h)
                Just m -> do
                  assertBool ("not a legal complete move after " <> show h) (legalComplete p m)
                  if scores
                    then fmap winner (B.ending (foldl (flip B.passUnchecked) p m)) @?= Just me
                    else pure ()
          )
          =<< samples 61 40
        quickMove opts (bb Size10x8 [NW, NW, NW, N, NW]) @?= Nothing
        assertBool "a legal move on the slow position" (maybe False (legalComplete (bb Size10x8 slowPosition)) (quickMove opts (bb Size10x8 slowPosition)))
    , testCase "no move when the game is over or the mover is stuck (R07)" $ do
        let p = bb Size10x8 [NW, NW, NW, N, NW]
        B.ending p @?= Just (Stuck First)
        bestAtBudget opts p @?= Nothing
        genMoves (moves p) @?= []
    ]

-- | E09-S01 (issue #39): the endgame solver proves forced results and never
-- returns a wrong proof. Proofs are checked against the exhaustive proof in
-- "PaperSoccer.Ladder" (every complete move, no shortcuts).
solverTests :: TestTree
solverTests =
  testGroup
    "endgame solver (E09-S01)"
    [ testCase "every proof it gives on sampled late positions is right" $ do
        proved <- provedSamples
        assertBool ("only " <> show (length proved) <> " proofs to check") (length proved >= 4)
        assertBool "a proved loss among them" (not (null [() | (_, _, ProvenLoss _ _) <- proved]))
        mapM_ check proved
    , testCase "it proves positions with a known forced win" $ do
        pool <- samples 29 150
        let known = take 4 [p | (s, h) <- pool, let p = bb s h, not (provedWin 1 p), provedWin 2 p]
        assertBool "found positions with a forced win in two" (length known >= 3)
        mapM_
          ( \p -> case solvedProof (solve 2000000 p) of
              ProvenWin _ k -> assertBool ("a win in " <> show k) (k <= 2)
              other' -> assertFailure ("not proved: " <> show other')
          )
          known
    , testCase "with the cap hit it answers unknown, never a guess (negative)" $ do
        proved <- provedSamples
        let costly = [p | (_, p, _) <- proved, solvedNodes (solve 100000 p) > 50]
        assertBool "some proofs need more than a tiny cap" (not (null costly))
        mapM_ (\p -> solvedProof (solve 50 p) @?= Unknown) costly
    , testCase "master plays a proved win at once, well inside its 5 s (R11b)" $ do
        proved <- provedSamples
        let master = masterLevel
            wins = [(h, p) | (h, p, ProvenWin _ _) <- proved, B.segmentCount p >= 40]
        assertBool "a dense position with a proved win" (not (null wins))
        mapM_
          ( \(h, p) -> do
              t0 <- getMonotonicTime
              m <- chooseMoveTimed master 1 p
              t1 <- getMonotonicTime
              assertBool ("took " <> show (t1 - t0) <> " s after " <> show h) (t1 - t0 < 2.5)
              case m of
                Nothing -> assertFailure "no move"
                Just mv -> do
                  let q = foldl (flip B.passUnchecked) p mv
                  -- the move keeps the forced win (it may also score at once)
                  assertBool ("the move gives the win away after " <> show h) (wonFor (B.toMove p) 2 q)
          )
          (take 3 wins)
    , testCase "no proof when the game is over (R07)" $
        solvedProof (solve 1000 (bb Size10x8 [NW, NW, NW, N, NW])) @?= Unknown
    ]
  where
    -- proofs on the tactical suite's positions (late, dense, from real games)
    provedSamples = do
        cs <- loadSuite
        let found =
              [ (tcHistory c, p, r)
              | c <- cs
              , let p = casePosition c
              , let r = solvedProof (solve 100000 p)
              , r /= Unknown
              , short r
              ]
        -- up to six of each kind, so proved losses are checked too
        pure (take 6 [x | x@(_, _, ProvenWin _ _) <- found] <> take 6 [x | x@(_, _, ProvenLoss _ _) <- found])
    check (h, p, r) = do
      -- the proof's length in complete moves of both sides (#380)
      let plies = solvedPlies (solve 100000 p)
      case r of
        ProvenWin _ k -> assertEqual ("own moves of a win in " <> show plies <> " plies after " <> show h) k ((plies + 1) `div` 2)
        ProvenLoss _ n -> plies @?= n
        Unknown -> plies @?= 0
      checkProof (h, p, r)
    checkProof (h, p, r) = case r of
      ProvenWin m k -> do
        assertBool ("not a forced win in " <> show k <> " after " <> show h) (provedWin k p)
        -- the fastest win: none in fewer moves
        assertBool ("a faster win exists after " <> show h) (k <= 1 || not (provedWin (k - 1) p))
        -- the move itself keeps the win: after it the opponent cannot hold
        let q = foldl (flip B.passUnchecked) p m
        assertBool ("the proving move does not win after " <> show h) (wonFor (B.toMove p) (k - 1) q)
      ProvenLoss _ n ->
        -- every move loses: at once, or the opponent wins within n/2 of its moves
        mapM_
          ( \(_, q) -> case B.ending q of
              Just e -> winner e @?= other (B.toMove p)
              Nothing -> assertBool ("a move escapes the proved loss after " <> show h) (provedWin (max 1 (n `div` 2)) q)
          )
          (maybe [] fst (exhaustiveMoves (const False) 10000000 p))
      Unknown -> pure ()
    short (ProvenWin _ k) = k <= 2
    short (ProvenLoss _ n) = n <= 4
    short Unknown = False
    -- the player pl wins from q (pl just moved, the opponent is to move) within
    -- k more of pl's moves, or has already won
    wonFor pl k q = case B.ending q of
      Just e -> winner e == pl
      Nothing -> case exhaustiveMoves (const False) 10000000 q of
        Nothing -> False
        Just (rs, _) -> all (\(_, r) -> maybe (k >= 1 && provedWin k r) ((== pl) . winner) (B.ending r)) rs
