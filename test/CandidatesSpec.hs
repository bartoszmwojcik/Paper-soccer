-- | The two retreat follow-ups (spec
-- @.ai/specs/2026-11-29-phase-aware-and-safe-retreat-bots.md@): E17-S01
-- (issue #79) the phase-aware evaluation and @ab-phase:D@; E18-S01 (issue
-- #80) the stuck-trap filter and @ab-retreat-safe:D@. No strength
-- assertions here: the battle test (E19, issue #81) runs offline with
-- @bot-tune@ and is recorded in @docs/engine.md@. That the older levels
-- play exactly as before (R4) is checked by the pinned moves in
-- @test/BotSpec.hs@ and @test/RetreatSpec.hs@.
module CandidatesSpec (tests) where

import Data.Maybe (isNothing)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot
import PaperSoccer.Engine (bitboard)
import PaperSoccer.Eval (escapeFeatures, fAllOwnHalf, fFewReplies, features)
import PaperSoccer.Ladder (TacticCase (..), casePosition, catalogueLevel, isSafeChoice, parseCases, parseLevel)
import PaperSoccer.Search (stuckTrap)
import RetreatSpec (oneSafe, oneSafeMove)
import RulesSpec (randomGame)
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))

tests :: TestTree
tests =
  testGroup
    "the retreat follow-ups (E17, E18)"
    [ phaseTests
    , safeTests
    ]

bb :: Size -> [Direction] -> B.Position
bb s ds = either (error . show) id (B.replay s ds)

level :: String -> IO Level
level i = maybe (assertFailure ("no level " <> i) >> error i) pure (parseLevel i)

-- | Positions along random games, as (size, passes).
randomPositionGen :: QC.Gen (Size, [Direction])
randomPositionGen = do
  s <- QC.elements allSizes
  cs <- QC.listOf1 (QC.choose (0, 7 :: Int))
  let ds = map snd (randomGame bitboard s (cycle cs))
  k <- QC.choose (0, length ds)
  pure (s, take k ds)

noEscape :: Int -> PhaseConfig
noEscape t = PhaseConfig {phT = t, phEscape = False}

phaseTests :: TestTree
phaseTests =
  testGroup
    "E17-S01 the phase-aware evaluation and ab-phase:D"
    [ testCase "the ball term: retreat at 0 segments, zero at T, progress at 2T and beyond" $ do
        phaseBall 120 0 3 @?= -300
        phaseBall 120 0 (-3) @?= 300
        phaseBall 120 120 5 @?= 0
        phaseBall 120 240 3 @?= 300
        phaseBall 120 240 (-3) @?= -300
        -- clamped: the phase stays within 0..1
        phaseBall 120 400 3 @?= 300
        phaseBall 100 50 4 @?= -200
        phaseBall 100 150 4 @?= 200
    , testProperty "the ball term is odd in progress (zero-sum) and monotone in the segments" $
        \(QC.Positive t) (QC.NonNegative s) prog ->
          phaseBall t s (negate prog) === negate (phaseBall t s prog)
            QC..&&. QC.counterexample "monotone" (prog < 0 || phaseBall t s prog <= phaseBall t (s + 1) prog)
    , testProperty "on a position: zero at T = its segments, minus retreat at 2T = its segments" $
        QC.forAll randomPositionGen $ \(s, h) ->
          let p = bb s h
              n = B.segmentCount p
           in isNothing (B.ending p) && n > 0 QC.==>
                phaseAware (noEscape n) First p === 0
                  QC..&&. (even n QC.==> phaseAware (noEscape (n `div` 2)) First p === negate (retreat First p))
    , testProperty "is zero-sum on open positions, escape terms included (random games, both sizes)" $
        QC.forAll randomPositionGen $ \(s, h) ->
          let p = bb s h
           in isNothing (B.ending p) QC.==> phaseAware defaultPhase First p === negate (phaseAware defaultPhase Second p)
    , testProperty "the escape terms are Eval's fFewReplies and fAllOwnHalf" $
        QC.forAll randomPositionGen $ \(s, h) ->
          let p = bb s h
              f = features p
           in isNothing (B.ending p) QC.==> escapeFeatures p === (fFewReplies f, fAllOwnHalf f)
    , testCase "the escape terms are -100 per missing end point and -300 for all in the own half" $ do
        let p = bb Size10x8 oneSafe
            (few, allOwn) = escapeFeatures p
            me = B.toMove p
            withE = phaseAware defaultPhase me p
            withoutE = phaseAware defaultPhase {phEscape = False} me p
        withE - withoutE @?= negate (100 * few + 300 * allOwn)
    , testCase "is +-winScore on ended positions" $ do
        let won = bb Size10x8 [N, N, N, N, N, E, S, NW, N]
        B.ending won @?= Just (Goal First)
        phaseAware defaultPhase First won @?= 1000000
        phaseAware defaultPhase Second won @?= -1000000
        let stuck = bb Size10x8 [NW, NW, NW, N, NW]
        B.ending stuck @?= Just (Stuck First)
        phaseAware defaultPhase First stuck @?= -1000000
        phaseAware (noEscape 100) Second stuck @?= 1000000
    , testCase "ab-phase ids parse; malformed ones do not (negative)" $ do
        fmap levelAlgorithm (parseLevel "ab-phase:4") @?= Just (AlphaBetaPhase defaultPhase 4)
        defaultPhase @?= PhaseConfig 120 True
        fmap levelAlgorithm (parseLevel "ab-phase-t100:4") @?= Just (AlphaBetaPhase (PhaseConfig 100 False) 4)
        fmap levelAlgorithm (parseLevel "ab-phase-t140e:2") @?= Just (AlphaBetaPhase (PhaseConfig 140 True) 2)
        fmap levelId (parseLevel "ab-phase-t140e:2") @?= Just "ab-phase-t140e:2"
        mapM_ (\i -> fmap levelId (parseLevel i) @?= Nothing) ["ab-phase:x", "ab-phase", "ab-phase-t:4", "ab-phase-tx:4", "ab-phase-t100f:4", "ab-phase-t100ee:4"]
        fmap levelRank (parseLevel "ab-phase:4") @?= Just 0
    , testCase "the battle test's verdicts (E19): ab-phase:4 is in the catalogue (classic since E27), ab-retreat-safe is not" $ do
        [ceGroup e | e <- catalogue, ceId e == "ab-phase:4"] @?= [GroupClassic]
        fmap levelAlgorithm (catalogueLevel "ab-phase:4") @?= Just (AlphaBetaPhase defaultPhase 4)
        catalogueLevel "ab-retreat-safe:4" @?= Nothing
        catalogueLevel "ab-retreat-safe-root:4" @?= Nothing
        catalogueLevel "ab-phase-t100:4" @?= Nothing
        -- the public levels are unchanged
        map levelId levels @?= ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-mlp"]
    , testCase "is deterministic and plays a legal complete move, never conceding when a safe move exists" $ do
        lvl <- level "ab-phase:2"
        let p = bb Size10x8 oneSafe
        chooseMove lvl 3 p @?= chooseMove lvl 3 p
        chooseMove lvl 3 p @?= Just oneSafeMove
        let q = bb Size10x8 [N, E, SE]
        case chooseMove lvl 1 q of
          Nothing -> assertFailure "no move"
          Just m -> assertBool "a complete move" (m `elem` map fst (completeMoves q))
    ]

-- | The tactical suite's position @ab2-ab4-s5-145@: 48 of its moves do not
-- concede, 33 of those are stuck traps, and @ab-retreat:2@ and
-- @ab-retreat:4@ both play one.
trapCaseName :: String
trapCaseName = "ab2-ab4-s5-145"

loadCase :: String -> IO TacticCase
loadCase name = do
  txt <- readFile "test/fixtures/tactics.txt"
  cs <- either (assertFailure . ("tactics.txt: " <>)) pure (parseCases txt)
  case [c | c <- cs, tcName c == name] of
    (c : _) -> pure c
    [] -> assertFailure ("no case " <> name)

safeTests :: TestTree
safeTests =
  testGroup
    "E18-S01 the stuck-trap filter and ab-retreat-safe:D"
    [ testCase "ab-retreat-safe ids parse; malformed ones do not (negative)" $ do
        fmap levelAlgorithm (parseLevel "ab-retreat-safe:4") @?= Just (AlphaBetaRetreatSafe defaultSafeRows 4)
        defaultSafeRows @?= 3
        fmap levelAlgorithm (parseLevel "ab-retreat-safe-root:4") @?= Just (AlphaBetaRetreatSafe (-1) 4)
        fmap levelAlgorithm (parseLevel "ab-retreat-safe-r2:3") @?= Just (AlphaBetaRetreatSafe 2 3)
        mapM_ (\i -> fmap levelId (parseLevel i) @?= Nothing) ["ab-retreat-safe:x", "ab-retreat-safe-r0:4", "ab-retreat-safe-r-1:4", "ab-retreat-safe-rx:4", "ab-retreat-safe-root"]
        -- the older retreat ids are untouched
        fmap levelAlgorithm (parseLevel "ab-retreat:4") @?= Just (AlphaBetaRetreat 4)
    , testCase "the stuck-trap check: ended positions and the cheap proof are no trap; a capped check is Nothing" $ do
        let won = bb Size10x8 [N, N, N, N, N, E, S, NW, N]
        stuckTrap 1000 First won @?= Just False
        trapCheck True (B.newGame Size10x8) @?= Just False
        c <- loadCase trapCaseName
        let p = casePosition c
            traps = [q | (_, q) <- completeMoves p, isNothing (B.ending q), trapCheck True q == Just True]
        assertBool "some move is a trap" (not (null traps))
        -- with a cap of one position no full check finishes
        mapM_ (\q -> stuckTrap 1 (B.toMove p) q @?= Nothing) (take 3 traps)
    , testCase "agrees with the suite's proof: no stuck-trap move the filter keeps is unsafe for a stuck reason" $ do
        c <- loadCase trapCaseName
        let p = casePosition c
            kept = trapSafeFilter True [x | x@(_, q) <- completeMoves p, isNothing (B.ending q), not (concedes q)]
        assertBool "the filter keeps a move" (not (null kept))
        mapM_ (\(m, _) -> assertBool ("kept move " <> show m <> " is proved unsafe") (isSafeChoice c m)) kept
    , testCase "never plays a stuck-trap move when a safe one exists (ab-retreat plays one there)" $ do
        c <- loadCase trapCaseName
        let p = casePosition c
            reached m = foldl (flip B.passUnchecked) p m
            isTrap m = trapCheck True (reached m) == Just True
        plain <- level "ab-retreat:2"
        case chooseMove plain 1 p of
          Just m -> assertBool "ab-retreat:2 walks into the trap (the test bites)" (isTrap m)
          Nothing -> assertFailure "no move"
        mapM_
          ( \i -> do
              lvl <- level i
              case chooseMove lvl 1 p of
                Just m -> do
                  assertBool (i <> " plays a stuck trap " <> show m) (not (isTrap m))
                  assertBool (i <> " plays a move the suite proves unsafe") (isSafeChoice c m)
                Nothing -> assertFailure "no move"
          )
          ["ab-retreat-safe:2", "ab-retreat-safe-root:2", "ab-retreat-safe:4"]
    , testCase "is deterministic and keeps the guard" $ do
        lvl <- level "ab-retreat-safe:2"
        let p = bb Size10x8 oneSafe
        chooseMove lvl 7 p @?= chooseMove lvl 7 p
        chooseMove lvl 7 p @?= Just oneSafeMove
        c <- loadCase trapCaseName
        chooseMove lvl 5 (casePosition c) @?= chooseMove lvl 5 (casePosition c)
    ]
