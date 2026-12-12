-- | The node matrix (research note
-- @.ai/specs/research/2026-12-11-node-degree-matrix/README.md@, #202) and
-- the matrix rows of @bot-tune matrixrows@, for the offline comparison of
-- @.ai/specs/research/2026-12-11-node-matrix-offline-comparison/@ (#204).
module NodeMatrixSpec (tests) where

import AccessSpec (randomPositionGen)
import BotSpec (bb)
import Codec.Compression.GZip qualified as GZ
import Control.Exception qualified as X
import Control.Monad (forM_)
import Data.Bits (popCount)
import Data.ByteString.Lazy qualified as BL
import Data.ByteString.Lazy.Char8 qualified as BLC
import Data.List (intercalate)
import Data.Set qualified as Set
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (completeMoves)
import PaperSoccer.Learned (zeroModel)
import PaperSoccer.NodeMatrix
import PaperSoccer.SelfPlay
import System.Directory (createDirectoryIfMissing, getTemporaryDirectory, removePathForcibly)
import System.FilePath ((</>))
import Test.QuickCheck qualified as QC
import Test.Tasty
import Test.Tasty.HUnit
import Test.Tasty.QuickCheck (testProperty, (===))

tests :: TestTree
tests =
  testGroup
    "node matrix (offline comparison, #204)"
    [ testCase "the empty 10x8 board: corners 1, sides 3, posts 6, goal-line middles and the inside 8" $ do
        let edge = [1, 3, 3, 6, 8, 6, 3, 3, 1]
            inner = [3, 8, 8, 8, 8, 8, 8, 8, 3]
        B.nodeMatrix (B.newGame Size10x8) @?= concat ([edge] <> replicate 9 inner <> [edge])
        matrixPoints Size10x8 @?= 99
        matrixPoints Size8x8 @?= 81
    , testProperty "a drawn segment takes one from each of its ends; values stay in 0-8" $
        -- a game over by a goal has one segment with only one field end
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              m = B.nodeMatrix p
           in B.ending p == Nothing QC.==> (sum (B.nodeMatrix (B.newGame s)) - sum m === 2 * B.segmentCount p)
                QC..&&. QC.property (all (\v -> v >= 0 && v <= 8) m)
                QC..&&. length m === matrixPoints s
    , testProperty "the ball bounces on a point exactly when its value is under 8" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
           in [v < 8 | v <- B.nodeMatrix p] === [B.isOccupied p pt | pt <- fieldPoints s]
    , testProperty "the value at the ball is the number of legal passes" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
           in B.ending p == Nothing QC.==> B.nodeMatrix p !! pointIndex s (B.ball p) === popCount (B.legalMask p)
    , testProperty "the odd counts are the kick-off point and the ball, none when the ball is back on it" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              odd' = [pt | (pt, e, v) <- zip3 (fieldPoints s) (B.nodeMatrix (B.newGame s)) (B.nodeMatrix p), odd (e - v)]
              want
                | B.ball p == centre s = []
                | otherwise = filter (`elem` [centre s, B.ball p]) (fieldPoints s)
           in B.ending p == Nothing QC.==> odd' === want
    , testProperty "oriented: unchanged for the first player, rotated by 180 degrees for the second" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              m = B.nodeMatrix p
              rot (x, y) = (sizeWidth s - x, sizeLength s - y)
              want = case B.toMove p of
                First -> m
                Second -> [m !! pointIndex s (rot pt) | pt <- fieldPoints s]
           in orientedMatrix p === want
    , testProperty "the oriented ball index points at the ball's value" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
           in B.ending p == Nothing QC.==> orientedMatrix p !! orientedBall p === B.nodeMatrix p !! pointIndex s (B.ball p)
    , testCase "a second-player row of a game is the rotated board" $ do
        -- after one pass N from the kick-off the first player has moved; on
        -- the rotated board the ball is one row below the kick-off
        let p = bb Size10x8 [N]
        B.toMove p @?= Second
        orientedBall p @?= pointIndex Size10x8 (4, 6)
    , testCase "matrix rows: the leading columns are the rows of selfplay, then the ball and 99 values" $
        forM_ [100000 .. 100003] $ \sd -> do
          let (g, txt) = matrixGame lvl 2 Size10x8 sd
              ls = lines txt
          g @?= selfPlayGame lvl 2 Size10x8 sd
          length ls @?= length (spRows g)
          forM_ (zip ls (spRows g)) $ \(l, r) -> do
            let cols = splitComma l
            intercalate "," (take 20 cols) @?= renderRow r
            length cols @?= 20 + 1 + 99
          length (splitComma (matrixHeader Size10x8)) @?= 120
    , testCase "a matrix rows file: selfplay's bytes in its leading columns, resumable, refused by selfplay's index" $
        withTemp "matrix" $ \dir -> do
          let seeds = [100000 .. 100004]
              mf = dir </> "m.csv.gz"
              sf = dir </> "s.csv.gz"
              runM sds = runMatrixRows Size10x8 mcfg (matrixGame lvl 2 Size10x8) mf sds (const (pure ()))
          _ <- runSelfPlay scfg (selfPlayGame lvl 2 Size10x8) sf seeds (const (pure ()))
          _ <- runM (take 2 seeds)
          (n, _) <- runM seeds
          n @?= 3
          mtxt <- lines . BLC.unpack . GZ.decompress <$> BL.readFile mf
          stxt <- lines . BLC.unpack . GZ.decompress <$> BL.readFile sf
          drop 1 (map (intercalate "," . take 20 . splitComma) mtxt) @?= drop 1 stxt
          take 1 mtxt @?= [matrixHeader Size10x8]
          -- the self-play configuration may not resume a matrix file
          r <- tryAny (runSelfPlay scfg (selfPlayGame lvl 2 Size10x8) mf seeds (const (pure ())))
          either (const (pure ())) (const (assertFailure "a matrix file was resumed as self-play")) r
    , testCase "playouts: seeded, results for the side to move, the noise is the only difference between seeds" $ do
        let (_, ps) = selfPlayTrace lvl 2 Size10x8 100000
            p = ps !! 3
            one arm eps sd = playout lvl eps arm 7 sd p
        forM_ [BotFirst, RandomFirst] $ \arm -> forM_ [1, 2, 3] $ \sd -> do
          let (v, n) = one arm 0.1 sd
          one arm 0.1 sd @?= (v, n)
          assertBool "a result of 0, 0.5 or 1" (v `elem` [0, 0.5, 1])
          assertBool "at least one move" (n >= 1)
        -- without noise the seed changes nothing
        one BotFirst 0 1 @?= one BotFirst 0 2
        one RandomFirst 0 1 @?= one RandomFirst 0 2
        -- with noise, playouts differ
        assertBool "noise makes playouts differ" (length (Set.fromList [one BotFirst 0.3 sd | sd <- [1 .. 12]]) > 1)
    , testProperty "safeMoves: no move that loses at once while another exists" $
        QC.forAll randomPositionGen $ \(s, ds) ->
          let p = bb s ds
              loses q = maybe False ((/= B.toMove p) . winner) (B.ending q)
              ms = completeMoves p
           in B.ending p == Nothing && length ms <= 400 QC.==>
                if all (loses . snd) ms
                  then length (safeMoves p) === length ms
                  else QC.property (not (any (loses . snd) (safeMoves p)))
    ]
  where
    lvl = learnedLevel "z" 200 zeroModel
    scfg = selfPlayConfig 200 zeroModel 2 Size10x8
    mcfg = matrixConfig 200 zeroModel 2 Size10x8

fieldPoints :: Size -> [Point]
fieldPoints s = [(x, y) | y <- [0 .. sizeLength s], x <- [0 .. sizeWidth s]]

pointIndex :: Size -> Point -> Int
pointIndex s (x, y) = y * (sizeWidth s + 1) + x

splitComma :: String -> [String]
splitComma str = case break (== ',') str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitComma t

withTemp :: String -> (FilePath -> IO a) -> IO a
withTemp name act = do
  tmp <- getTemporaryDirectory
  let dir = tmp </> ("paper-soccer-nodematrix-" <> name)
  removePathForcibly dir
  createDirectoryIfMissing True dir
  r <- act dir
  removePathForcibly dir
  pure r

tryAny :: IO a -> IO (Either X.SomeException a)
tryAny = X.try
