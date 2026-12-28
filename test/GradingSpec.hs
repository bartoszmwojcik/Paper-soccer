{-# LANGUAGE OverloadedStrings #-}

-- | The training-mode grader of step 1 ("PaperSoccer.Grading", brief
-- @.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md@): the
-- verdict thresholds and exact verdicts, the games file, and whole games
-- graded at a small budget.
module GradingSpec (tests) where

import Data.Aeson (Value (..), object, (.=))
import Data.Aeson qualified as A
import Data.ByteString.Lazy qualified as BL
import Data.ByteString.Lazy.Char8 qualified as BLC
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KM
import Data.Either (isLeft)
import Data.Maybe (isJust, isNothing)
import Data.Time (UTCTime (..), fromGregorian)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Level (..), completeMoves, levelById)
import PaperSoccer.Grading
import PaperSoccer.History (Body (..), Entry (..), GameDoc (..), MatchDoc (..), newMeta)
import PaperSoccer.Learned.Mlp (releaseModel)
import PaperSoccer.Search qualified as S
import Test.Tasty
import Test.Tasty.HUnit

th :: Thresholds
th = defaultThresholds

open :: Double -> (Double, Fact)
open w = (w, FactOpen)

-- | A seeded game of complete moves from the empty board, to its end or
-- @cap@ moves: at each position the move at a seeded index.
seededGame :: Int -> Int -> [Move']
seededGame seed cap = go (B.newGame Size10x8) (0 :: Int)
  where
    go p k
      | isJust (B.ending p) || k >= cap = []
      | otherwise = case completeMoves p of
          [] -> []
          ms -> let (mv, q) = ms !! ((seed * 7919 + k * 104729) `mod` length ms) in mv : go q (k + 1)

type Move' = [Direction]

record :: [Move'] -> GameRecord
record = GameRecord "bot-bot" "a|b" "none" Size10x8 0

budget :: Int
budget = 2000

rungs :: [Rung]
rungs = case levelById "ab2" of
  Just l -> [Rung "ab2" l True]
  Nothing -> error "ab2"

lookupKey :: String -> A.Object -> Maybe Value
lookupKey k = KM.lookup (Key.fromString k)

assertFailure' :: String -> IO a
assertFailure' e = assertFailure e >> error e

tests :: TestTree
tests =
  testGroup
    "training-mode grader (step 1)"
    [ testCase "the drop bands: best <= 2% or the search's move, good < 5%, inaccuracy < 10%, mistake < 20%, blunder from 20%" $ do
        fst (verdictOf th False (open 0.6) (open 0.59)) @?= Best
        fst (verdictOf th False (open 0.6) (open 0.58)) @?= Best
        fst (verdictOf th True (open 0.6) (open 0.30)) @?= Best
        fst (verdictOf th False (open 0.6) (open 0.57)) @?= Good
        fst (verdictOf th False (open 0.6) (open 0.55)) @?= Inaccuracy
        fst (verdictOf th False (open 0.6) (open 0.51)) @?= Inaccuracy
        fst (verdictOf th False (open 0.6) (open 0.45)) @?= Mistake
        fst (verdictOf th False (open 0.6) (open 0.40)) @?= Blunder
        fst (verdictOf th False (open 0.6) (open 0.10)) @?= Blunder
        -- a move cannot be worse than nothing: a rise is best
        verdictOf th False (open 0.4) (open 0.7) @?= (Best, False)
    , testCase "exact verdicts: already lost, missed win, a proven loss from a position that was not lost" $ do
        verdictOf th False (0, FactLoss) (0, FactLoss) @?= (Lost, True)
        verdictOf th True (1, FactWin) (0.9, FactOpen) @?= (MissedWin, True)
        verdictOf th True (1, FactWin) (0, FactLoss) @?= (MissedWin, True)
        verdictOf th False (1, FactWin) (1, FactWin) @?= (Best, False)
        verdictOf th True (open 0.5) (0, FactLoss) @?= (Blunder, True)
        verdictOf th False (open 0.03) (0, FactLoss) @?= (Blunder, True)
        assertBool "lost is not a grade" (not (graded Lost) && not (graded Single) && all graded [Best, Good, Inaccuracy, Mistake, Blunder, MissedWin])
    , testCase "an only move: every alternative drops at least 20%" $ do
        assertBool "0.25" (isOnlyMove th 0.6 0.35)
        assertBool "0.20" (isOnlyMove th 0.7 0.5)
        assertBool "0.19" (not (isOnlyMove th 0.6 0.41))
    , testCase "a games-file line reads back; a bad one is refused" $ do
        let g = GameRecord "human-bot" "ab4" "second" Size10x8 0 (seededGame 3 6)
        parseGameLine (renderGameLine g) @?= Right g
        length (gameId g) @?= 12
        assertBool "bad source" (isLeft (parseGameLine ("robot,ab4,first,10x8,0," <> unwords ["0"])))
        assertBool "bad move" (isLeft (parseGameLine "bot-bot,a|b,none,10x8,0,09"))
    , testCase "a saved record: a person's game keeps its seat and level; a match skips its seeded opening" $ do
        let ds = [E, N, W, N]
            pts = scanl (flip step) (centre Size10x8) ds
            pass' op (a, b) = object (["from" .= pt a, "to" .= pt b, "bounce" .= False] <> ["opening" .= True | op])
            pt (x, y) = object ["x" .= x, "y" .= y]
            meta = newMeta (UTCTime (fromGregorian 2026 12 1) 0) False Nothing
            steps = zip pts (drop 1 pts)
            game = Entry "g1" meta (BGame (GameDoc Size10x8 "ab4" Second (map (pass' False) steps) False Null Nothing))
            match = Entry "m1" meta (BMatch (MatchDoc Size10x8 "ab-phase:4" "search-learned-mlp" 1 1 (zipWith pass' [True, False, False, False] steps) Null Nothing))
        recordOf game @?= Right (Just (GameRecord "human-bot" "ab4" "second" Size10x8 0 [[E], [N], [W], [N]]))
        recordOf match @?= Right (Just (GameRecord "bot-bot" "ab-phase:4|search-learned-mlp" "none" Size10x8 1 [[E], [N], [W], [N]]))
        let short = Entry "g2" meta (BGame (GameDoc Size10x8 "ab4" Second (map (pass' False) (take 1 steps)) False Null Nothing))
        recordOf short @?= Right Nothing
    , testCase "a whole game at 2000 nodes: one row per move from the start, the same twice, the last move's result exact" $ do
        let g = (record (seededGame 11 400)) {grStart = 2}
        ps <- either assertFailure' pure (gamePositions g)
        rows <- either assertFailure' pure (gradeGame Scheme1 th releaseModel budget rungs g)
        length rows @?= length (grMoves g) - 2
        map mgK rows @?= [2 .. length (grMoves g) - 1]
        gradeGame Scheme1 th releaseModel budget rungs g @?= Right rows
        let final = last ps
        case B.ending final of
          Just e -> do
            let r = last rows
            mgAfter r @?= (if winner e == mgSide r then 1 else 0)
            mgFactAfter r @?= (if winner e == mgSide r then FactWin else FactLoss)
          Nothing -> pure ()
        mapM_
          ( \r -> do
              assertBool "rungs only for an only move" (null (mgRungs r) /= mgOnly r)
              assertBool "brilliant is an only move" (not (mgBrilliant r) || mgOnly r)
              assertBool "an alternative only for a best move" (isNothing (mgAlt r) || mgVerdict r == Best)
              assertBool "chances in [0, 1]" (all (\w -> w >= 0 && w <= 1) [mgBefore r, mgAfter r])
          )
          rows
        let singles = [k | (k, p) <- zip [0 :: Int ..] ps, k >= 2, k < length ps - 1, length (S.genMoves (S.moves p)) == 1, not (S.genWins (S.moves p))]
        [mgK r | r <- rows, mgVerdict r == Single] @?= singles
    , testCase "a goal that was there and not taken is a missed win, unless the move still wins by force" $ do
        let pick = [ (pre, other') | sd <- [1 .. 40 :: Int], let mvs = seededGame sd 120, k <- [0 .. length mvs - 1], let pre = take k mvs, Right ps <- [gamePositions (record pre)], let p = last ps, isNothing (B.ending p), S.genWins (S.moves p), (other', q) <- take 1 [x | x@(_, q') <- completeMoves p, isNothing (B.ending q')], not (null [q])]
        case pick of
          (pre, mv) : _ -> do
            let g = (record (pre <> [mv])) {grStart = length pre}
            case gradeGame Scheme1 th releaseModel budget rungs g of
              Right [r] -> do
                mgFactBefore r @?= FactWin
                if mgFactAfter r == FactWin then mgVerdict r @?= Best else mgVerdict r @?= MissedWin
              other' -> assertFailure (show other')
          [] -> assertFailure "no position with a goal on and another move"
    , testCase "scheme 1b: the same moves; verdicts differ from scheme 1 only at a missed win; a 1b missed win is proven or drops at least 20%" $ do
        let gs' = [(record (seededGame sd 400)) {grStart = 1} | sd <- [11, 12, 13]]
        mapM_
          ( \g -> do
              one <- either assertFailure' pure (gradeGame Scheme1 th releaseModel budget rungs g)
              b <- either assertFailure' pure (gradeGame Scheme1b th releaseModel budget rungs g)
              map mgK b @?= map mgK one
              mapM_
                ( \(r1, rb) -> do
                    assertBool "only a missed win changes" (mgVerdict r1 == MissedWin || mgVerdict rb == mgVerdict r1)
                    assertBool "a 1b missed win is proven or clear" (mgVerdict rb /= MissedWin || mgExact rb || mgBefore rb - mgAfter rb >= 0.2 - 1e-9)
                    assertBool "a recheck only adds nodes" (mgNodes rb >= mgNodes r1 || mgOnly r1 /= mgOnly rb)
                )
                (zip one b)
              gradeGame Scheme1b th releaseModel budget rungs g @?= Right b
          )
          gs'
    , testCase "the split: each row is verdictOf' over evalAt of the positions before and after the move (E59-S01)" $ do
        let g = (record (seededGame 12 400)) {grStart = 1}
        ps <- either assertFailure' pure (gamePositions g)
        (rows, evs) <- either assertFailure' pure (gradeGameEvals Scheme1b th releaseModel budget rungs g)
        [k | (k, _, _) <- evs] @?= [1 .. length ps - 1]
        let evAt k = case [e | (k', _, e) <- evs, k' == k] of
              e : _ -> e
              [] -> error "no evaluation"
        mapM_
          ( \r -> do
              let k = mgK r
                  p = ps !! k
                  q = ps !! (k + 1)
              before <- maybe (assertFailure' "no evaluation before the move") pure (evAt k)
              before @?= evalAt releaseModel budget p
              let v = verdictOf' Scheme1b th releaseModel budget (p, before) (q, evAt (k + 1))
                  lastExtra = if k == length ps - 2 then maybe 0 peNodes (evAt (k + 1)) else 0
              (mvSide v, mvBefore v, mvAfter v, mvFactBefore v, mvFactAfter v, mvTop v) @?= (mgSide r, mgBefore r, mgAfter r, mgFactBefore r, mgFactAfter r, mgTop r)
              (mvVerdict v, mvExact v, mvAlt v, mvOnly v, mvNodes v + lastExtra, mvDepth v) @?= (mgVerdict r, mgExact r, mgAlt r, mgOnly r, mgNodes r, mgDepth r)
          )
          rows
    , testCase "no ladder (bot-tune grade --no-ladder): the same rows without the rungs, nothing brilliant (E59-S01)" $ do
        let gs' = [(record (seededGame sd 400)) {grStart = 1} | sd <- [11, 13]]
        mapM_
          ( \g -> do
              with <- either assertFailure' pure (gradeGame Scheme1b th releaseModel budget rungs g)
              without <- either assertFailure' pure (gradeGame Scheme1b th releaseModel budget [] g)
              assertBool "nothing brilliant" (not (any mgBrilliant without))
              assertBool "no rung asked" (all (null . mgRungs) without)
              map (\r -> r {mgRungs = [], mgBrilliant = False}) with @?= without
          )
          gs'
    , testCase "the fixture game of the wasm identity test: its passes replay to its moves, and native grades it at 20 000 nodes as committed (E59-S03)" $ do
        line <- readFile "test/fixtures/training-game.txt"
        g <- either assertFailure' pure (parseGameLine (takeWhile (/= '\n') line))
        ps <- either assertFailure' pure (gamePositions g)
        raw <- BL.readFile "test/fixtures/training-game.json"
        (sz, passesV, counts) <- case A.decode raw of
          Just (Object o) | Just (String sz) <- lookupKey "size" o, Just pv <- lookupKey "passes" o, Just (A.Array ns) <- lookupKey "moves" o -> pure (sz, pv, [n | Number n <- foldr (:) [] ns])
          _ -> assertFailure' "training-game.json"
        pts <- either assertFailure' pure (parsePasses (A.encode passesV))
        show sz @?= show (sizeName (grSize g))
        map round counts @?= map length (grMoves g)
        let bounds = scanl (+) 0 (map length (grMoves g))
        mapM_
          ( \(k, p) -> case replayPasses (grSize g) (take (bounds !! k) pts) of
              Right (q, k', atStart) -> do
                assertBool ("position " <> show k) (q == p && B.hash q == B.hash p)
                (k', atStart) @?= (k, True)
              Left e -> assertFailure e
          )
          (zip [0 ..] ps)
        mapM_
          ( \k -> playMove (ps !! k) (take (bounds !! (k + 1) - bounds !! k) (drop (bounds !! k) pts)) @?= Right (ps !! (k + 1))
          )
          [0 .. length (grMoves g) - 1]
        (rows, evs, sugg) <- either assertFailure' pure (gradeGameAll Scheme2 th releaseModel 20000 [] g)
        csv <- readFile "test/fixtures/training-game-20000.csv"
        unlines (gradeHeader : map renderGrade rows) @?= csv
        jsonl <- readFile "test/fixtures/training-game-20000.jsonl"
        unlines
          ( ["{\"game\":\"" <> gameId g <> "\",\"k\":" <> show k <> ",\"eval\":" <> renderEval p e <> "}" | (k, p, e) <- evs]
              <> ["{\"game\":\"" <> gameId g <> "\",\"k\":" <> show k <> ",\"suggested\":true,\"eval\":" <> renderEval p e <> "}" | (k, p, e) <- sugg]
          )
          @?= jsonl
    , testCase "scheme 2 (#400): the issue's move 44 (k = 43) is best at 20k and 200k; move 30, where the engine's move is really better, stays an inaccuracy" $ do
        line <- readFile "test/fixtures/issue-400-game.txt"
        g <- either assertFailure' pure (parseGameLine (takeWhile (/= '\n') line))
        ps <- either assertFailure' pure (gamePositions g)
        let at n k =
              let p = ps !! k
                  q = ps !! (k + 1)
                  e = evalAt releaseModel n p
                  ev x = if isJust (B.ending x) then Nothing else Just (evalAt releaseModel n x)
                  sg = fmap (\s' -> (s', ev s')) (suggestedAfter p e)
               in (verdictWith Scheme2 th releaseModel n (p, e) (q, ev q) sg, verdictOf' Scheme1b th releaseModel n (p, e) (q, ev q))
        mapM_
          ( \n -> do
              let (v, old) = at n 43
              assertBool ("1b called it worse than best at " <> show n) (mvVerdict old /= Best)
              assertBool "the played move is not the engine's" (not (mvTop v))
              (mvVerdict v, mvExact v) @?= (Best, False)
              -- the engine's move leaves the same win chance: nothing to suggest
              fmap (\w -> abs (w - mvAfter v) <= 0.02) (mvSuggested v) @?= Just True
          )
          [20000, 200000]
        let (v29, old29) = at 20000 29
        (mvVerdict v29, mvVerdict old29) @?= (Inaccuracy, Inaccuracy)
        fmap (\w -> w - mvAfter v29 > 0.05) (mvSuggested v29) @?= Just True
    , testCase "scheme 2 (#400): each row is verdictWith over the evaluations before and after the move and after the engine's move; the drop is suggested - after" $ do
        let gs' = [(record (seededGame sd 400)) {grStart = 1} | sd <- [11, 12, 13]]
        mapM_
          ( \g -> do
              ps <- either assertFailure' pure (gamePositions g)
              (rows, evs, sugg) <- either assertFailure' pure (gradeGameAll Scheme2 th releaseModel budget rungs g)
              b <- either assertFailure' pure (gradeGame Scheme1b th releaseModel budget rungs g)
              map mgK rows @?= map mgK b
              let evAt k = case [e | (k', _, e) <- evs, k' == k] of
                    e : _ -> e
                    [] -> error "no evaluation"
              mapM_
                ( \(r, rb) -> do
                    let k = mgK r
                        p = ps !! k
                        q = ps !! (k + 1)
                        sg = [(s', x) | (k', s', x) <- sugg, k' == k]
                    before <- maybe (assertFailure' "no evaluation before the move") pure (evAt k)
                    -- the engine's move as the line's first move is the one the reactor finds by the hash
                    case sg of
                      [(s', x)] -> do
                        assertBool "only a move that is not the engine's has one" (not (mgTop r))
                        Just (B.hash s') @?= fmap B.hash (suggestedAfter p before)
                        x @?= (if isJust (B.ending s') then Nothing else Just (evalAt releaseModel budget s'))
                        let v = verdictWith Scheme2 th releaseModel budget (p, before) (q, evAt (k + 1)) (Just (s', x))
                        (mvVerdict v, mvExact v, mvSuggested v) @?= (mgVerdict r, mgExact r, mgSuggested r)
                      [] -> assertBool "only the engine's own move has none" (mgTop r || null (peLine before))
                      _ -> assertFailure "two positions after the engine's move"
                    (mgBefore r, mgAfter r, mgFactBefore r, mgFactAfter r, mgTop r) @?= (mgBefore rb, mgAfter rb, mgFactBefore rb, mgFactAfter rb, mgTop rb)
                    assertBool "the engine's own move: the same position" (not (mgTop r) || mgSuggested r == Just (mgAfter r))
                    case (mgVerdict r, mgSuggested r) of
                      (vd, Just w)
                        | not (mgExact r), vd `elem` [Best, Good, Inaccuracy, Mistake, Blunder] -> do
                            let d = max 0 (w - mgAfter r)
                                band
                                  | d <= 0.02 + 1e-9 = Best
                                  | d < 0.05 - 1e-9 = Good
                                  | d < 0.10 - 1e-9 = Inaccuracy
                                  | d < 0.20 - 1e-9 = Mistake
                                  | otherwise = Blunder
                            vd @?= band
                      (_, Nothing) -> assertFailure "a scheme 2 row without the chance after the engine's move"
                      _ -> pure ()
                    assertBool "a move into a proven loss from a lost position is lost" (not (mgFactAfter r == FactLoss && mgFactBefore r == FactLoss) || mgVerdict r == Lost)
                )
                (zip rows b)
          )
          gs'
    , testCase "an Eval reads back: the chance from the score and the fact, no line; a game over reads as none (E59-S03)" $ do
        let g = record (seededGame 5 60)
        ps <- either assertFailure' pure (gamePositions g)
        mapM_
          ( \p -> case B.ending p of
              Just _ -> parseEval (BLC.pack (renderEval p Nothing)) @?= Right Nothing
              Nothing -> do
                let e = evalAt releaseModel budget p
                parseEval (BLC.pack (renderEval p (Just e))) @?= Right (Just e {peLine = []})
          )
          ps
        assertBool "an error is not an Eval" (isLeft (parseEval (BLC.pack (renderError "x"))))
    , testCase "a proven Eval says in how many complete moves the game ends; an open one does not (#380)" $ do
        let g = record (seededGame 5 60)
        ps <- either assertFailure' pure (gamePositions g)
        let evs = [evalAt releaseModel budget p | p <- ps, isNothing (B.ending p)]
        mapM_
          ( \e -> case (peFact e, peEnd e) of
              (FactOpen, end) -> end @?= Nothing
              (_, Just k) -> assertBool ("a proof in " <> show k <> " complete moves") (k >= 1)
              (_, Nothing) -> assertBool "only a single move whose game goes on has no length" (peSingle e)
          )
          evs
        assertBool "the seeded game reaches a proven position" (any (\e -> peFact e /= FactOpen && peEnd e /= Nothing) evs)
        -- a goal on the board: proven in one move, and the field is on the wire
        let won = [e | e <- evs, peEnd e == Just 1, peFact e == FactWin]
        assertBool "a position with a goal in one" (not (null won))
    , testCase "the scheme names read back" $
        mapM_ (\x -> parseScheme (schemeName x) @?= Just x) [minBound .. maxBound :: Scheme]
    , testCase "the rung ab2 is the public level 1" $
        map (levelRank . rungLevel) rungs @?= [1]
    ]
