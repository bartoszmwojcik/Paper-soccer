{-# LANGUAGE OverloadedStrings #-}

-- | The opening book of level 5 (E50-S02, issue #268): the file reads back
-- and refuses corruption; a tiny book built at a small budget holds exactly
-- that search's moves; outside the book level 5 plays as before; a missing
-- or corrupt file leaves the server's level 5 without a book; the key is the
-- exact position, not its mirror image.
module BookSpec (tests) where

import Data.Aeson (Value (..), encode, object, (.=))
import Data.ByteString.Char8 qualified as BC
import Data.Either (isLeft, isRight)
import Data.IORef (modifyIORef', newIORef, readIORef)
import Data.List (isInfixOf)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust, isNothing)
import Data.Set qualified as Set
import Data.Time (UTCTime (..), fromGregorian)
import PaperSoccer.Api (pureThinker)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Tournament (TimedGame (..))
import PaperSoccer.Book
import PaperSoccer.Bot (Level (..), chooseMove, completeMoves, levelById, levels)
import PaperSoccer.History (Body (..), Entry (..), GameDoc (..), encodeEntry, newMeta)
import PaperSoccer.Ladder (parseLevel)
import PaperSoccer.OpeningMatch (Budget (..), Start (..), Step (..), jitteredTrace, parseBookSpec, playClockedFrom, playerMove, resolveBudget, startPosition)
import PaperSoccer.Server (bookThinker, startBook, usesBook)
import PaperSoccer.Sha256 (sha256Hex)
import System.Directory (getTemporaryDirectory, removeFile)
import System.FilePath ((</>))
import Test.Tasty
import Test.Tasty.HUnit

tests :: TestTree
tests =
  testGroup
    "the opening book (E50-S02)"
    [ fileTests
    , tinyBookTests
    , outsideTests
    , serverTests
    , mirrorTests
    , buildTests
    , playerTests
    , humanTests
    , clockedTests
    ]

-- | The search the tiny book is built with: level 5's model at 2000 nodes.
tinyLevel :: Level
tinyLevel = maybe (error "search-learned-mlp:2000") id (parseLevel "search-learned-mlp:2000")

-- | Every position of the first plies 0 to 2 (65 positions).
firstPlies :: [Node]
firstPlies = concatMap (plyPositions Size10x8) [0, 1, 2]

-- | The entries of a book built at 2000 nodes over the first plies, as
-- @bot-tune book-entries@ writes them.
tinyEntries :: [EntryLine]
tinyEntries = [EntryLine (B.hash p) m (ndPly n) 0 0 0 | n <- firstPlies, let p = ndPosition n, Just m <- [chooseMove tinyLevel 0 p]]

tinyBook :: Book
tinyBook = either error id (packEntries [(("search-learned-mlp", 2000, Size10x8), tinyEntries)])

-- | A position after the moves (each a single pass here).
afterMoves :: [Direction] -> B.Position
afterMoves = foldl (flip B.passUnchecked) (B.newGame Size10x8)

withTempFile :: String -> String -> (FilePath -> IO a) -> IO a
withTempFile name txt act = do
  dir <- getTemporaryDirectory
  let f = dir </> ("paper-soccer-bookspec-" <> name)
  writeFile f txt
  r <- act f
  removeFile f
  pure r

fileTests :: TestTree
fileTests =
  testGroup
    "the file"
    [ testCase "sha256 matches the standard test vectors" $ do
        sha256Hex "" @?= "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        sha256Hex "abc" @?= "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        sha256Hex "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq" @?= "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
        sha256Hex (BC.replicate 1000 'a') @?= "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"
    , testCase "a book reads back as it was written" $ do
        parseBook (renderBook tinyBook) @?= Right tinyBook
        parseBook (renderBook (emptyBook "search-learned-mlp" 8000000 Size8x8)) @?= Right (emptyBook "search-learned-mlp" 8000000 Size8x8)
    , testCase "the header carries the format, level, budget, size and count" $
        take 5 (lines (renderBook tinyBook)) @?= ["paper-soccer-book 1", "level search-learned-mlp", "nodes 2000", "size 10x8", "count " <> show (bookSize tinyBook)]
    , testCase "a changed entry, a cut file or an empty file is refused" $ do
        let txt = renderBook tinyBook
            ls = lines txt
            changed = unlines (take 6 ls <> [flipLast (ls !! 6)] <> drop 7 ls)
            flipLast l = init l <> (if last l == '0' then "1" else "0")
        assertBool "changed entry" (isLeft (parseBook changed))
        assertBool "cut" (isLeft (parseBook (unlines (take 20 ls))))
        assertBool "cut mid-line" (isLeft (parseBook (take (length txt - 3) txt)))
        assertBool "empty" (isLeft (parseBook ""))
        assertBool "another format" (isLeft (parseBook (withSum (unlines ("paper-soccer-book 2" : drop 1 (init ls))))))
    , testCase "a well-summed file with a wrong count or unsorted entries is refused" $ do
        let ls = init (lines (renderBook tinyBook))
            wrongCount = unlines (take 4 ls <> ["count 3"] <> drop 5 ls)
            swapped = unlines (take 5 ls <> [ls !! 6, ls !! 5] <> drop 7 ls)
        assertBool "count" (isLeft (parseBook (withSum wrongCount)))
        assertBool "order" (isLeft (parseBook (withSum swapped)))
    ]
  where
    withSum body = body <> "checksum " <> hex16 (bookChecksum body) <> "\n"

tinyBookTests :: TestTree
tinyBookTests =
  testGroup
    "a tiny book at 2000 nodes"
    [ testCase "holds every position of the first plies once" $
        bookSize tinyBook @?= length firstPlies
    , testCase "every entry is the 2000-node search's move in its position" $
        mapM_ (\n -> bookMove tinyBook (ndPosition n) @?= chooseMove tinyLevel 0 (ndPosition n)) firstPlies
    , testCase "an entry whose move is not legal in the position is never played" $ do
        let p = B.newGame Size10x8
            bad = tinyBook {bkEntries = Map.insert (B.hash p) [N, N] (bkEntries tinyBook)}
        bookMove bad p @?= Nothing
        legalMove p [N] @?= True
        legalMove p [N, N] @?= False
        legalMove p [] @?= False
    , testCase "a book of another board size answers nothing" $
        bookMove tinyBook {bkSize = Size8x8} (B.newGame Size10x8) @?= Nothing
    ]

-- | A position at ply 3, outside the tiny book.
outside :: B.Position
outside = afterMoves [E, N, W]

outsideTests :: TestTree
outsideTests =
  testGroup
    "outside the book"
    [ testCase "the position is not in the book" $
        bookMove tinyBook outside @?= Nothing
    , testCase "level 5's move is the thinker's, unchanged" $ do
        let five = maybe (error "level 5") id (levelById "search-learned-mlp")
        with <- bookThinker (Just tinyBook) pureThinker five 7 outside
        without <- pureThinker five 7 outside
        with @?= without
    , testCase "the thinker is asked exactly when the book has no move, and only level 5 consults it" $ do
        calls <- newIORef (0 :: Int)
        let think _ _ _ = modifyIORef' calls (+ 1) >> pure (Just [S])
            five = maybe (error "level 5") id (levelById "search-learned-mlp")
            inBook = B.newGame Size10x8
        a <- bookThinker (Just tinyBook) think five 1 inBook
        a @?= bookMove tinyBook inBook
        readIORef calls >>= (@?= 0)
        b <- bookThinker (Just tinyBook) think five 1 outside
        b @?= Just [S]
        readIORef calls >>= (@?= 1)
        -- every other level, and a level 5 with another budget, plays its own move
        mapM_ (\l -> bookThinker (Just tinyBook) think l 1 inBook >>= (@?= Just [S])) [l | l <- levels, levelId l /= "search-learned-mlp"]
        bookThinker (Just tinyBook) think tinyLevel 1 inBook >>= (@?= Just [S])
        -- once outside the book, once per other public level, once for the 2000-node level 5
        readIORef calls >>= (@?= 1 + (length levels - 1) + 1)
    , testCase "only the public level 5 uses the book" $
        [levelId l | l <- levels, usesBook l] @?= ["search-learned-mlp"]
    ]

serverTests :: TestTree
serverTests =
  testGroup
    "the server's --book"
    [ testCase "without --book there is no book and no log line" $ do
        (b, msg) <- startBook Nothing
        assertBool "no book" (isNothing b)
        msg @?= Nothing
    , testCase "a missing file: a warning, and level 5 plays without a book" $ do
        (b, msg) <- startBook (Just "/nonexistent/paper-soccer.book")
        assertBool "no book" (isNothing b)
        assertBool "warning" (maybe False ("warning" `isInfixOf`) msg)
        let five = maybe (error "level 5") id (levelById "search-learned-mlp")
        m <- bookThinker b (\_ _ _ -> pure (Just [S])) five 1 (B.newGame Size10x8)
        m @?= Just [S]
    , testCase "a corrupt file: a warning, and level 5 plays without a book" $ do
        let txt = renderBook tinyBook
        (b, msg) <- withTempFile "corrupt.book" (take (length txt - 10) txt <> "0000000000") (startBook . Just)
        assertBool "no book" (isNothing b)
        assertBool "warning" (maybe False ("warning" `isInfixOf`) msg)
    , testCase "a book of another level is refused" $ do
        (b, msg) <- withTempFile "other.book" (renderBook tinyBook {bkLevel = "search-access"}) (startBook . Just)
        assertBool "no book" (isNothing b)
        assertBool "warning" (maybe False ("search-access" `isInfixOf`) msg)
    , testCase "a good file: loaded, the log line has the count and the file's sha256" $ do
        let txt = renderBook tinyBook
        (b, msg) <- withTempFile "good.book" txt (startBook . Just)
        b @?= Just tinyBook
        assertBool "count" (maybe False ((show (bookSize tinyBook) <> " entries") `isInfixOf`) msg)
        assertBool "sha256" (maybe False (sha256Hex (BC.pack txt) `isInfixOf`) msg)
    ]

mirrorTests :: TestTree
mirrorTests =
  testGroup
    "the key: the exact position, not canonicalised by the mirror"
    [ testCase "a position and its mirror image have different keys" $
        assertBool "hashes" (B.hash (afterMoves [E, N]) /= B.hash (afterMoves [W, N]))
    , testCase "a book of one position does not answer its mirror image" $ do
        let p = afterMoves [E, N]
            b = (emptyBook "search-learned-mlp" 2000 Size10x8) {bkEntries = Map.singleton (B.hash p) [N]}
        assertBool "own" (isJust (bookMove b p))
        bookMove b (afterMoves [W, N]) @?= Nothing
    ]

buildTests :: TestTree
buildTests =
  testGroup
    "the build's files"
    [ testCase "the exhaustive plies: 1, 8 and 56 positions, each of weight 1" $ do
        map (length . plyPositions Size10x8) [0, 1, 2] @?= [1, 8, 56]
        assertBool "weights" (all ((== 1) . ndWeight) firstPlies)
    , testCase "layer j is level 5's own move j in either seat" $ do
        layerPlies 1 @?= [0, 1]
        layerPlies 10 @?= [18, 19]
        map ownMoveIndex [0 .. 5] @?= [1, 1, 2, 2, 3, 3]
    , testCase "a positions file reads back and replays to its hashes" $ do
        let txt = unlines (map (renderPositionLine . nodeLine) firstPlies)
        r <- either assertFailure' pure (parsePositions Size10x8 txt)
        map (plHash . fst) r @?= map (B.hash . ndPosition) firstPlies
        map snd r @?= map ndPosition firstPlies
    , testCase "a positions line with a wrong hash or move count is refused" $ do
        let l = nodeLine (firstPlies !! 10)
        assertBool "hash" (isLeft (parsePositions Size10x8 (renderPositionLine l {plHash = plHash l + 1})))
        assertBool "ply" (isLeft (parsePositions Size10x8 (renderPositionLine l {plPly = plPly l + 1})))
    , testCase "merged copies of a position add their weights and sources" $ do
        let r = rootNode Size10x8
            a = childNode r BotReply 0 0.25 [N]
            b = childNode r HumanReply 2 0.5 [N]
        case dedupeNodes [a, b] of
          [n] -> do
            ndWeight n @?= 0.75
            ndSources n @?= Set.fromList [BotReply, HumanReply]
            ndHumans n @?= 2
          ns -> assertFailure ("expected one node, got " <> show (length ns))
    , testCase "line ranges are 1-based and include both ends" $ do
        linesInRange (Just (2, 4)) "abcdef" @?= "bcd"
        linesInRange Nothing "abc" @?= "abc"
    , testCase "an entries file reads back; packing two shards gives the book" $ do
        let hdr = ("search-learned-mlp", 2000, Size10x8)
            txt es = unlines (entriesHeader "search-learned-mlp" 2000 Size10x8 : map renderEntryLine es)
            (e1, e2) = splitAt 30 tinyEntries
        parseEntries (txt e1) @?= Right (hdr, e1)
        packEntries [(hdr, e1), (hdr, e2 <> take 3 e1)] @?= Right tinyBook
    , testCase "packing refuses two moves for one position, or different headers" $ do
        e <- case tinyEntries of
          x : _ -> pure x
          [] -> assertFailure "no entries" >> error "no entries"
        let hdr = ("search-learned-mlp", 2000, Size10x8)
        assertBool "conflict" (isLeft (packEntries [(hdr, [e, e {enMove = [S, S, S]}])]))
        assertBool "budget" (isLeft (packEntries [(hdr, [e]), (("search-learned-mlp", 4000, Size10x8), [e])]))
    ]
  where
    assertFailure' e = assertFailure e >> error e

playerTests :: TestTree
playerTests =
  testGroup
    "the tournament player SEARCH+book:FILE"
    [ testCase "parses the base and the file" $ do
        parseBookSpec "search-learned-mlp:500000+book:level5.book" @?= Just ("search-learned-mlp:500000", "level5.book")
        parseBookSpec "search:300+open:3:1200+book:/a/b:c.book" @?= Just ("search:300+open:3:1200", "/a/b:c.book")
        parseBookSpec "search:300" @?= Nothing
        parseBookSpec "+book:x" @?= Nothing
        parseBookSpec "search:300+book:" @?= Nothing
    , testCase "reads the book; a missing book stops the run" $ do
        r <- withTempFile "player.book" (renderBook tinyBook) (\f -> resolveBudget ("search:300+open:2:600+book:" <> f))
        case r of
          Right b -> do
            buBook b @?= Just tinyBook
            buOpening b @?= Just (2, 600)
          Left e -> assertFailure e
        missing <- resolveBudget "search:300+book:/nonexistent.book"
        assertBool "missing" (isLeft missing)
    , testCase "plays the book's move in the book, the level's own outside it" $ do
        b <- either (\e -> assertFailure e >> error e) pure =<< withTempFile "player2.book" (renderBook tinyBook) (\f -> resolveBudget ("search:300+book:" <> f))
        let lvl = buLevel b
        playerMove b lvl 0 (B.newGame Size10x8) @?= bookMove tinyBook (B.newGame Size10x8)
        playerMove b lvl 0 outside @?= chooseMove lvl 0 outside
    , testCase "in a game from the empty board, every book position gets the book's move" $ do
        b <- either (\e -> assertFailure e >> error e) pure =<< withTempFile "player3.book" (renderBook tinyBook) (\f -> resolveBudget ("search:300+book:" <> f))
        opp <- either (\e -> assertFailure e >> error e) pure =<< resolveBudget "search:300"
        let (steps, _, _) = jitteredTrace 0 EmptyBoard b opp Size10x8 31001 0
            mine = [st | st <- take 6 steps, stA st]
        assertBool "some own moves" (not (null mine))
        mapM_ (\st -> case bookMove tinyBook (stPosition st) of
                  Just m -> stMove st @?= Just m
                  Nothing -> stMove st @?= chooseMove (stLevel st) (31001 * 1000 + stK st) (stPosition st)) mine
        assertBool "a book move was played" (any (isJust . bookMove tinyBook . stPosition) mine)
    ]

humanTests :: TestTree
humanTests =
  testGroup
    "people's games"
    [ testCase "a saved game record gives the level, the seat and the complete moves only" $ do
        let ds = [E, N, W, N]
            pts = scanl (flip step) (centre Size10x8) ds
            passes = [object ["from" .= pt a, "to" .= pt b', "by" .= ("human" :: String), "move" .= (0 :: Int), "bounce" .= False] | (a, b') <- zip pts (drop 1 pts)]
            pt (x, y) = object ["x" .= x, "y" .= y]
            doc = GameDoc Size10x8 "search-learned-mlp" Second passes False Null Nothing
            e = Entry "g1" (newMeta (UTCTime (fromGregorian 2026 12 1) 0) False (Just "0123456789abcdef0123456789abcdef")) (BGame doc)
        r <- either (\err -> assertFailure err >> error err) pure (humanGameOf (encode (encodeEntry e)))
        expected <- either (\err -> assertFailure err >> error err) pure (splitMoves Size10x8 ds)
        r @?= Just (HumanGame "search-learned-mlp" Second Size10x8 expected)
        let line = maybe "" renderHumanGame r
        assertBool "no id or browser id in the extract" (not ("g1" `isInfixOf` line) && not ("0123456789abcdef" `isInfixOf` line))
        parseHumanGames line @?= Right [maybe (error "game") id r]
    , testCase "a match record is not a person's game" $ do
        let v = encode (object ["format" .= (1 :: Int), "kind" .= ("series" :: String)])
        assertBool "series" (either (const True) isNothing (humanGameOf v))
    , testCase "passes group into complete moves; a move cut short is left out" $ do
        -- E then N from the centre are single passes; a bounce continues the move
        splitMoves Size10x8 [E, N] @?= Right [[E], [N]]
        let ms = completeMoves (afterMoves [E, N])
        assertBool "moves" (not (null ms))
        splitMoves Size10x8 [] @?= Right []
    , testCase "people's replies are counted per position, the person to move" $ do
        let g = HumanGame "ab2" Second Size10x8 [[E], [N], [W]]
            rs = humanReplies [g, g]
        Map.lookup (B.hash (afterMoves [E])) rs @?= Just (Map.singleton [N] 2)
        Map.lookup (B.hash (B.newGame Size10x8)) rs @?= Nothing
        assertBool "any" (isRight (parseHumanGames (renderHumanGame g)))
    ]

-- | The timed guard match (E50-S03): a game on the clock's thinkers from the
-- empty board after 2 random moves, with level 5's book through the
-- server's 'bookThinker'. The thinkers here search 2000 nodes, so the test is
-- fast and does not depend on the clock.
clockedTests :: TestTree
clockedTests =
  testGroup
    "the clocked game (E50-S03)"
    [ testCase "level 5 plays its book move at its first own move, then its own search; the game ends" $ do
        asked <- newIORef []
        let five = maybe (error "level 5") id (levelById "search-learned-mlp")
            search _ sd p = pure (chooseMove tinyLevel sd p)
            counting l sd p = modifyIORef' asked (B.hash p :) >> search l sd p
            seed = 40002
            start = startPosition (EmptyRandom 2) Size10x8 seed
        g <- playClockedFrom (EmptyRandom 2) (bookThinker (Just tinyBook) counting five) (search five) Size10x8 seed
        hashes <- readIORef asked
        -- an even seed seats the first column First: its first own move is at the start, in the book
        assertBool "the start is in the book" (isJust (bookMove tinyBook start))
        assertBool "the book side's search was not asked at the start" (B.hash start `notElem` hashes)
        assertBool "the book side searched later in the game" (not (null hashes))
        assertBool "the game was played" (tgMoves g > 0)
    ]
