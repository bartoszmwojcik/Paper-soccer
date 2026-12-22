-- | The opening book of level 5 (E50-S02, issue #268, brief
-- @.ai/specs/briefs/2026-12-15-opening-book.md@, step 2): a map from a
-- position to the move a much deeper search of the same level chose there,
-- built offline by @bot-tune@ and read by the server at start.
--
-- __The key.__ The position's Zobrist hash ('B.hash': ball, drawn segments
-- and side to move), on one board size. Not canonicalised by the left-right
-- mirror: the search is not mirror-symmetric (moves are generated and tied
-- in direction order, so the mirror image of a position can get a move that
-- is not the mirror image of the first's), and a mirrored entry would then
-- not be the move the deep search plays in that position, which is what the
-- book promises (acceptance 1) and what @book-verify@ checks. The mirror
-- would halve the build; it would also change level 5's play in half the
-- book's positions away from its own search. A lookup checks that the
-- stored move is a complete legal move in the position ('legalMove'), so a
-- hash collision with an unrelated position can never play an illegal move.
--
-- __The file.__ Text, one entry per line, sorted by hash:
--
-- > paper-soccer-book 1
-- > level search-learned-mlp
-- > nodes 8000000
-- > size 10x8
-- > count 2
-- > 0123456789abcdef 2
-- > fedcba9876543210 34
-- > checksum 1f2e3d4c5b6a7980
--
-- The move is its passes as direction digits (@0@ = N, @1@ = NE, …, @7@ =
-- NW, 'directionIndex'). The checksum is FNV-1a 64 over every line before it
-- (each with its newline), so a cut or changed file is refused
-- ('parseBook' returns 'Left'); the server then plays without the book.
--
-- __The build__ (see @docs/engine.md@, "The opening book"): layers of
-- positions where level 5 is to move ('Layer', 'PositionLine'), the entries
-- of a layer searched in shards ('EntryLine'), packed into a book. This
-- module holds the pure parts; @bot-tune@ runs them.
module PaperSoccer.Book
  ( -- * The book
    Book (..)
  , bookFormat
  , emptyBook
  , bookSize
  , bookMove
  , legalMove
  , withBook
  , renderBook
  , parseBook
  , bookChecksum
    -- * Moves as text
  , renderMoveDigits
  , parseMoveDigits
  , hex16
  , parseHex16
    -- * Positions files
  , PositionLine (..)
  , renderPositionLine
  , parsePositionLine
  , parsePositions
  , replayMoves
  , linesInRange
    -- * Entries files
  , EntryLine (..)
  , entriesHeader
  , parseEntriesHeader
  , renderEntryLine
  , parseEntryLine
  , parseEntries
  , packEntries
    -- * Layers
  , Source (..)
  , Node (..)
  , rootNode
  , childNode
  , plyPositions
  , layerPlies
  , dedupeNodes
  , ownMoveIndex
  , nodeLine
  , lineNode
    -- * People's games (the server's records)
  , HumanGame (..)
  , humanGameOf
  , splitMoves
  , renderHumanGame
  , parseHumanGames
  , humanReplies
  ) where

import Data.Aeson (Value, eitherDecode, withObject, (.:))
import Data.Aeson.Key qualified as Key
import Data.Aeson.Types (Parser, parseEither)
import Data.Bits (xor)
import Data.ByteString.Lazy qualified as BL
import Data.Char (intToDigit, isHexDigit)
import Data.List (intercalate, sortOn)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Set qualified as Set
import Data.Text qualified as T
import Data.Word (Word64)
import Numeric (readHex, showEFloat, showHex)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Move, completeMoves)
import PaperSoccer.History (Body (..), Entry (..), GameDoc (..), decodeEntry)
import Text.Read (readMaybe)

-- The book --------------------------------------------------------------------------

-- | A book: the level that searched it, its node budget, the board size and
-- the move per position hash.
data Book = Book
  { bkLevel :: String
  -- ^ the level's id without the budget, e.g. @search-learned-mlp@
  , bkNodes :: Int
  , bkSize :: Size
  , bkEntries :: Map Word64 Move
  }
  deriving (Eq, Show)

-- | The version of the file format.
bookFormat :: Int
bookFormat = 1

emptyBook :: String -> Int -> Size -> Book
emptyBook l n s = Book l n s Map.empty

bookSize :: Book -> Int
bookSize = Map.size . bkEntries

-- | The book's move in a position: an entry under its hash that is a
-- complete legal move there ('legalMove'); 'Nothing' outside the book, on
-- another board size, or when the game is over.
bookMove :: Book -> B.Position -> Maybe Move
bookMove b p
  | B.size p /= bkSize b || isJust (B.ending p) = Nothing
  | otherwise = case Map.lookup (B.hash p) (bkEntries b) of
      Just m | legalMove p m -> Just m
      _ -> Nothing

-- | Whether the passes are one complete move of the side to move: each pass
-- legal, every one but the last a bounce, the last one ending the move (the
-- other side to move, or the game over).
legalMove :: B.Position -> Move -> Bool
legalMove p0 m = not (null m) && go p0 m
  where
    me = B.toMove p0
    go _ [] = False
    go p (d : ds)
      | isJust (B.ending p) || B.toMove p /= me = False
      | d `notElem` B.legalPasses p = False
      | otherwise =
          let q = B.passUnchecked d p
              over = isJust (B.ending q) || B.toMove q /= me
           in if null ds then over else not over && go q ds

-- | A way of choosing a move (the shape of @PaperSoccer.Api.Thinker@ and of
-- 'PaperSoccer.Bot.chooseMove' lifted to IO) with the book in front: in a
-- book position the book's move, otherwise the given way, unchanged. Only
-- the levels the predicate accepts consult the book.
withBook :: (l -> Bool) -> Maybe Book -> (l -> Int -> B.Position -> IO (Maybe Move)) -> l -> Int -> B.Position -> IO (Maybe Move)
withBook _ Nothing think l seed p = think l seed p
withBook uses (Just b) think l seed p
  | uses l, Just m <- bookMove b p = pure (Just m)
  | otherwise = think l seed p

-- | The file of a book ('parseBook' reads it back).
renderBook :: Book -> String
renderBook b = body <> "checksum " <> hex16 (bookChecksum body) <> "\n"
  where
    body =
      unlines $
        [ "paper-soccer-book " <> show bookFormat
        , "level " <> bkLevel b
        , "nodes " <> show (bkNodes b)
        , "size " <> sizeName (bkSize b)
        , "count " <> show (bookSize b)
        ]
          <> [hex16 h <> " " <> renderMoveDigits m | (h, m) <- Map.toAscList (bkEntries b)]

-- | FNV-1a 64 over the characters of the text.
bookChecksum :: String -> Word64
bookChecksum = foldl' (\h c -> (h `xor` fromIntegral (fromEnum c)) * 0x100000001b3) 0xcbf29ce484222325

-- | Reads a book file: the header, the entries in ascending hash order, as
-- many as the count says, each a complete legal-looking move, and the
-- checksum. Anything else is refused with what is wrong.
parseBook :: String -> Either String Book
parseBook txt = do
  (body, sumLine) <- case reverse (lines txt) of
    s : rest | not (null txt), last txt == '\n' -> Right (unlines (reverse rest), s)
    _ -> Left "not a book file (empty or cut short)"
  case words sumLine of
    ["checksum", h] | Just v <- parseHex16 h -> if v == bookChecksum body then Right () else Left "the checksum does not match: the file is corrupt"
    _ -> Left "the last line is not the checksum: the file is cut short"
  case lines body of
    l0 : l1 : l2 : l3 : l4 : es -> do
      fmt <- field "paper-soccer-book" l0 >>= num
      if fmt /= bookFormat then Left ("book format " <> show fmt <> ", this build reads " <> show bookFormat) else Right ()
      lvl <- field "level" l1
      nodes <- field "nodes" l2 >>= num
      sz <- field "size" l3 >>= \s -> maybe (Left ("unknown size " <> s)) Right (parseSize s)
      count <- field "count" l4 >>= num
      kvs <- mapM entry (zip [6 :: Int ..] es)
      if length kvs /= count then Left ("count says " <> show count <> " entries, the file has " <> show (length kvs)) else Right ()
      if and (zipWith (<) (map fst kvs) (drop 1 (map fst kvs))) then Right () else Left "entries are not in ascending hash order (or a hash is there twice)"
      Right (Book lvl nodes sz (Map.fromDistinctAscList kvs))
    _ -> Left "the header is cut short"
  where
    field name l = case words l of
      [k, v] | k == name -> Right v
      _ -> Left ("expected " <> name <> " VALUE, got " <> show l)
    num s = maybe (Left ("not a number: " <> s)) Right (readMaybe s :: Maybe Int)
    entry (n, l) = case words l of
      [h, m] | Just v <- parseHex16 h, Just mv <- parseMoveDigits m -> Right (v, mv)
      _ -> Left ("line " <> show n <> ": expected HASH MOVE, got " <> show l)

-- Moves as text ------------------------------------------------------------------------

-- | A move as its direction digits, e.g. @[N, NE, E]@ as @012@.
renderMoveDigits :: Move -> String
renderMoveDigits = map (intToDigit . directionIndex)

parseMoveDigits :: String -> Maybe Move
parseMoveDigits s
  | null s = Nothing
  | otherwise = traverse (\c -> if c >= '0' && c <= '7' then Just (directionFromIndex (fromEnum c - fromEnum '0')) else Nothing) s

-- | 16 lowercase hex digits.
hex16 :: Word64 -> String
hex16 w = let s = showHex w "" in replicate (16 - length s) '0' <> s

parseHex16 :: String -> Maybe Word64
parseHex16 s
  | length s == 16, all isHexDigit s, [(v, "")] <- readHex s = Just v
  | otherwise = Nothing

-- Positions files ------------------------------------------------------------------------

-- | Where a position of a layer came from: @x@ every move of the first plies,
-- @b@ a bot level's reply, @h@ a reply people played (with how many games).
data Source = Exhaustive | BotReply | HumanReply
  deriving (Eq, Ord, Show, Enum, Bounded)

sourceChar :: Source -> Char
sourceChar s = case s of
  Exhaustive -> 'x'
  BotReply -> 'b'
  HumanReply -> 'h'

-- | One line of a positions file (@bot-tune book-frontier@): the ply (complete
-- moves from the empty board), the position's hash, where it came from, in
-- how many people's games it was reached as a reply, its weight, and the
-- complete moves from the empty board. One position per line and no header,
-- so a file can be split by line ranges.
--
-- The weight is the chance of reaching the position from a start of the
-- exhaustive plies (weight 1 each) when every opponent reply is drawn from
-- the bot replies of the build (each level and jitter seed equally likely;
-- a reply several of them chose counts that often), summed over the ways
-- of reaching it. A reply people played keeps its parent's weight. It is
-- what @book-frontier --min-weight@ cuts on.
--
-- > 3,0123456789abcdef,bh,2,0.2,2 34 6
data PositionLine = PositionLine
  { plPly :: Int
  , plHash :: Word64
  , plSources :: Set.Set Source
  , plHumans :: Int
  , plWeight :: Double
  , plMoves :: [Move]
  }
  deriving (Eq, Show)

renderPositionLine :: PositionLine -> String
renderPositionLine l =
  intercalate ","
    [show (plPly l), hex16 (plHash l), map sourceChar (Set.toAscList (plSources l)), show (plHumans l), showWeight (plWeight l), unwords (map renderMoveDigits (plMoves l))]

-- | A weight with 9 significant digits (the same text on every host).
showWeight :: Double -> String
showWeight w = showEFloat (Just 8) w ""

parsePositionLine :: String -> Either String PositionLine
parsePositionLine l = case splitComma l of
  [ply, h, src, hum, wt, ms]
    | Just n <- readMaybe ply
    , Just w <- readMaybe wt
    , Just v <- parseHex16 h
    , Just ss <- traverse (\c -> lookup c [(sourceChar s, s) | s <- [minBound .. maxBound]]) src
    , Just k <- readMaybe hum
    , Just mvs <- traverse parseMoveDigits (words ms) ->
        Right (PositionLine n v (Set.fromList ss) k w mvs)
  _ -> Left ("expected ply,hash,sources,humans,weight,moves, got " <> show l)

-- | Every line of a positions file, replayed from the empty board: each must
-- be complete legal moves, as many as its ply, to a position with its hash
-- where the game goes on.
parsePositions :: Size -> String -> Either String [(PositionLine, B.Position)]
parsePositions s txt = mapM one [(n, l) | (n, l) <- zip [1 :: Int ..] (lines txt), not (null l)]
  where
    one (n, l) = either (\e -> Left ("line " <> show n <> ": " <> e)) Right $ do
      pl <- parsePositionLine l
      p <- replayMoves s (plMoves pl)
      if length (plMoves pl) /= plPly pl then Left "the ply is not the number of moves" else Right ()
      if B.hash p /= plHash pl then Left "the hash is not the position's" else Right ()
      if isJust (B.ending p) then Left "the game is over there" else Right ()
      Right (pl, p)

-- | The position after complete moves from the empty board; each must be a
-- complete legal move ('legalMove').
replayMoves :: Size -> [Move] -> Either String B.Position
replayMoves s = go (0 :: Int) (B.newGame s)
  where
    go _ p [] = Right p
    go k p (m : ms)
      | legalMove p m = go (k + 1) (foldl' (flip B.passUnchecked) p m) ms
      | otherwise = Left ("move " <> show (k + 1) <> " (" <> renderMoveDigits m <> ") is not a complete legal move")

-- | The lines @a .. b@ of a list (1-based, both included); all of it without
-- a range.
linesInRange :: Maybe (Int, Int) -> [a] -> [a]
linesInRange Nothing xs = xs
linesInRange (Just (a, b)) xs = take (b - a + 1) (drop (a - 1) xs)

-- Entries files ----------------------------------------------------------------------------

-- | One entry as @bot-tune book-entries@ writes it: the position's hash, the
-- move, the ply, and the search's root score, depth and nodes (for the
-- record; the book keeps only the move).
data EntryLine = EntryLine
  { enHash :: Word64
  , enMove :: Move
  , enPly :: Int
  , enScore :: Int
  , enDepth :: Int
  , enNodes :: Int
  }
  deriving (Eq, Show)

-- | The first line of an entries file: the level (without budget), the node
-- budget and the board size, which every file packed into one book must
-- share.
entriesHeader :: String -> Int -> Size -> String
entriesHeader l n s = "# book-entries " <> l <> " " <> show n <> " " <> sizeName s

parseEntriesHeader :: String -> Either String (String, Int, Size)
parseEntriesHeader l = case words l of
  ["#", "book-entries", lvl, n, s] | Just nodes <- readMaybe n, Just sz <- parseSize s -> Right (lvl, nodes, sz)
  _ -> Left ("expected the header # book-entries LEVEL NODES SIZE, got " <> show l)

renderEntryLine :: EntryLine -> String
renderEntryLine e = intercalate "," [hex16 (enHash e), renderMoveDigits (enMove e), show (enPly e), show (enScore e), show (enDepth e), show (enNodes e)]

parseEntryLine :: String -> Either String EntryLine
parseEntryLine l = case splitComma l of
  [h, m, ply, sc, d, n]
    | Just v <- parseHex16 h
    , Just mv <- parseMoveDigits m
    , Just ply' <- readMaybe ply
    , Just sc' <- readMaybe sc
    , Just d' <- readMaybe d
    , Just n' <- readMaybe n ->
        Right (EntryLine v mv ply' sc' d' n')
  _ -> Left ("expected hash,move,ply,score,depth,nodes, got " <> show l)

-- | An entries file: its header and its entries.
parseEntries :: String -> Either String ((String, Int, Size), [EntryLine])
parseEntries txt = case [(n, l) | (n, l) <- zip [1 :: Int ..] (lines txt), not (null l)] of
  (_, h) : rest -> do
    hdr <- parseEntriesHeader h
    es <- mapM (\(n, l) -> either (\e -> Left ("line " <> show n <> ": " <> e)) Right (parseEntryLine l)) rest
    Right (hdr, es)
  [] -> Left "empty entries file (no header)"

-- | Entries files into one book: all must share the header; a position in
-- two files must have the same move in both (a rerun of a shard gives the
-- same entries), otherwise the pack is refused.
packEntries :: [((String, Int, Size), [EntryLine])] -> Either String Book
packEntries [] = Left "no entries files"
packEntries fs@(((lvl, n, s), _) : _) = do
  case [h | (h, _) <- fs, h /= (lvl, n, s)] of
    [] -> Right ()
    (l', n', s') : _ -> Left ("entries of " <> l' <> " at " <> show n' <> " nodes on " <> sizeName s' <> " with those of " <> lvl <> " at " <> show n <> " on " <> sizeName s)
  m <- foldl' add (Right Map.empty) (concatMap snd fs)
  Right (Book lvl n s m)
  where
    add (Left e) _ = Left e
    add (Right m) e = case Map.lookup (enHash e) m of
      Just old | old /= enMove e -> Left ("position " <> hex16 (enHash e) <> " has two moves, " <> renderMoveDigits old <> " and " <> renderMoveDigits (enMove e))
      _ -> Right (Map.insert (enHash e) (enMove e) m)

-- Layers ------------------------------------------------------------------------------------

-- | A position of the build with its moves from the empty board (newest
-- first) and where it came from.
data Node = Node
  { ndPly :: !Int
  , ndPosition :: !B.Position
  , ndMoves :: [Move]
  -- ^ newest first
  , ndSources :: Set.Set Source
  , ndHumans :: !Int
  , ndWeight :: !Double
  }

rootNode :: Size -> Node
rootNode s = Node 0 (B.newGame s) [] (Set.singleton Exhaustive) 0 1

-- | The node after a move, from the given source, with how many people's
-- games played it and its share of the node's weight.
childNode :: Node -> Source -> Int -> Double -> Move -> Node
childNode n src humans share m = Node (ndPly n + 1) (foldl' (flip B.passUnchecked) (ndPosition n) m) (m : ndMoves n) (Set.singleton src) humans (ndWeight n * share)

-- | Every position at ply @k@ (complete moves from the empty board) where the
-- game goes on, each once ('dedupeNodes'): the exhaustive first plies.
plyPositions :: Size -> Int -> [Node]
plyPositions s k = iterate expand [rootNode s] !! k
  where
    expand ns = map (\n -> n {ndWeight = 1}) (dedupeNodes [childNode n Exhaustive 0 1 m | n <- ns, (m, q) <- completeMoves (ndPosition n), B.ending q == Nothing])

-- | Each position once, in the order of first appearance, with the sources,
-- the human counts and the weights of all its copies merged (summed).
dedupeNodes :: [Node] -> [Node]
dedupeNodes ns = map snd (sortOn fst (Map.elems merged))
  where
    merged = Map.fromListWith keep [(B.stateKey (ndPosition n), (i, n)) | (i, n) <- zip [0 :: Int ..] ns]
    keep (i2, n2) (i1, n1) =
      let (a, b) = if i1 <= i2 then ((i1, n1), n2) else ((i2, n2), n1)
       in (fst a, (snd a) {ndSources = Set.union (ndSources (snd a)) (ndSources b), ndHumans = ndHumans (snd a) + ndHumans b, ndWeight = ndWeight (snd a) + ndWeight b})

-- | The plies of layer @j@ (from 1): level 5's own move @j@ in a game from
-- the empty board is ply @2j - 2@ in the first seat and @2j - 1@ in the
-- second.
layerPlies :: Int -> [Int]
layerPlies j = [2 * j - 2, 2 * j - 1]

-- | Level 5's own move (from 1) at a ply, in a game from the empty board.
ownMoveIndex :: Int -> Int
ownMoveIndex ply = ply `div` 2 + 1

-- People's games --------------------------------------------------------------------------

-- | What the build takes from a game a person played against a bot on the
-- server (a @game-*.json@ record of "PaperSoccer.History"): the bot's level,
-- the person's seat, the board size and the complete moves. Nothing else of
-- the record (no ids, browser ids or times) is kept. The extract stays on
-- the server and the job hosts, never in the repository.
data HumanGame = HumanGame
  { hgLevel :: String
  , hgHuman :: Player
  , hgSize :: Size
  , hgMoves :: [Move]
  }
  deriving (Eq, Show)

-- | A saved record as a person's game: @Right Nothing@ for another kind of
-- record (a match, a series), @Left@ for one that does not read or replay.
humanGameOf :: BL.ByteString -> Either String (Maybe HumanGame)
humanGameOf raw = do
  v <- eitherDecode raw
  e <- decodeEntry v
  case eBody e of
    BGame g -> do
      steps <- mapM (parseEither passStep) (gdPasses g)
      ds <- mapM direction steps
      ms <- splitMoves (gdSize g) ds
      Right (Just (HumanGame (T.unpack (gdLevel g)) (gdHuman g) (gdSize g) ms))
    _ -> Right Nothing
  where
    passStep :: Value -> Parser ((Int, Int), (Int, Int))
    passStep = withObject "pass" $ \o -> do
      f <- o .: Key.fromString "from"
      t <- o .: Key.fromString "to"
      (,) <$> point f <*> point t
    point = withObject "point" $ \o -> (,) <$> o .: Key.fromString "x" <*> o .: Key.fromString "y"
    direction ((x0, y0), (x1, y1)) = case [d | d <- allDirections, step d (x0, y0) == (x1, y1)] of
      d : _ -> Right d
      [] -> Left ("a pass from " <> show (x0, y0) <> " to " <> show (x1, y1) <> " is not one step")

-- | Passes from the empty board as complete moves; a move still in progress
-- at the end of the record (the person left mid-bounce) is left out.
splitMoves :: Size -> [Direction] -> Either String [Move]
splitMoves s = go (B.newGame s) []
  where
    go _ _ [] = Right []
    go p cur (d : ds) = case B.pass d p of
      Left e -> Left ("an illegal pass in the record: " <> show e)
      Right q
        | isJust (B.ending q) || B.toMove q /= B.toMove p -> (reverse (d : cur) :) <$> go q [] ds
        | otherwise -> go q (d : cur) ds

-- | One line of the extract: @level,human,size,moves@.
renderHumanGame :: HumanGame -> String
renderHumanGame g = intercalate "," [hgLevel g, if hgHuman g == First then "first" else "second", sizeName (hgSize g), unwords (map renderMoveDigits (hgMoves g))]

-- | The extract, every game replayed.
parseHumanGames :: String -> Either String [HumanGame]
parseHumanGames txt = mapM one [(n, l) | (n, l) <- zip [1 :: Int ..] (lines txt), not (null l)]
  where
    one (n, l) = either (\e -> Left ("line " <> show n <> ": " <> e)) Right $ case splitComma l of
      [lvl, h, sz, ms]
        | Just seat <- lookup h [("first", First), ("second", Second)]
        , Just size' <- parseSize sz
        , Just mvs <- traverse parseMoveDigits (words ms) -> do
            _ <- replayMoves size' mvs
            Right (HumanGame lvl seat size' mvs)
      _ -> Left ("expected level,human,size,moves, got " <> show l)

-- | Every move people played, by the hash of the position they played it
-- in, with how many games played it there.
humanReplies :: [HumanGame] -> Map Word64 (Map Move Int)
humanReplies gs = Map.fromListWith (Map.unionWith (+)) [(B.hash p, Map.singleton m 1) | g <- gs, (p, m) <- walk (B.newGame (hgSize g)) (hgMoves g), B.toMove p == hgHuman g]
  where
    walk _ [] = []
    walk p (m : ms) = (p, m) : walk (foldl' (flip B.passUnchecked) p m) ms

-- helpers ------------------------------------------------------------------------------------

splitComma :: String -> [String]
splitComma str = case break (== ',') str of
  (h, []) -> [h]
  (h, _ : t) -> h : splitComma t

-- | A node as a line of a positions file.
nodeLine :: Node -> PositionLine
nodeLine n = PositionLine (ndPly n) (B.hash (ndPosition n)) (ndSources n) (ndHumans n) (ndWeight n) (reverse (ndMoves n))

-- | A replayed line of a positions file as a node.
lineNode :: (PositionLine, B.Position) -> Node
lineNode (l, p) = Node (plPly l) p (reverse (plMoves l)) (plSources l) (plHumans l) (plWeight l)
