-- | Where level 5 went wrong and what the search's shortcuts had to do with
-- it (E49-S02, issue #298, research note
-- @.ai/specs/research/2026-12-20-move-order-lmr/@): the diagnostic of
-- @bot-tune blindspots@.
--
-- The search ("PaperSoccer.Search") has no beam, but it orders the moves of
-- an inner node by the old 'evaluate' (table move and killers first) and
-- searches every move from index 'S.reducedFrom' on one ply shallower first
-- (late-move reductions), at a remaining depth of at least 3. The root has no
-- reductions. A learned bot's first iteration also drops the leaf threat
-- check once it has spent 20 times the budget
-- ('S.soFirst').
--
-- For one position where a search level moved, 'probe' searches again: at
-- the level's own (jittered) budget, to read its depth and whether the first
-- iteration passed 'S.soFirst'; with a much deeper search; and, where the
-- two moves differ, the deeper search's value and best reply after the move
-- played (its refutation), and the level's move with 'scReductions' off and
-- with 'scLeafOrder' on. The ranks are those of 'S.staticOrder': the order
-- of an inner node when neither the table nor a killer moves a move ahead,
-- 1 the first. Everything here is pure.
module PaperSoccer.BlindSpots
  ( Probe (..)
  , probe
  , probeHeader
  , renderProbe
  , orderRank
  , lastOwnSteps
  ) where

import Data.List (findIndex, intercalate)
import Data.Maybe (isJust)
import PaperSoccer.Bitboard qualified as B
import PaperSoccer.Board
import PaperSoccer.Bot (Move, SearchConfig (..), evaluate, searchOptions)
import PaperSoccer.OpeningMatch (Step (..), renderMove)
import PaperSoccer.Search qualified as S

-- | One probed position. Moves are compared by the position they end on
-- (two pass orders to the same end are the same move).
data Probe = Probe
  { prMoves :: Int
  -- ^ the distinct complete moves at the position
  , prPlayed :: Move
  -- ^ the move the level played in the game
  , prReplayed :: Bool
  -- ^ the level's search again at the same budget ends where the played move ends
  , prDepth :: Int
  -- ^ the level's last finished iteration
  , prNodes :: Int
  , prFirstCut :: Bool
  -- ^ the level's first iteration spent more than 'S.soFirst' nodes, so its
  -- later leaves had no threat check
  , prDeepMove :: Move
  , prDeepScore :: Int
  -- ^ the deeper search's root value, from the mover's view
  , prDeepDepth :: Int
  , prDiffer :: Bool
  -- ^ the deeper search's move ends elsewhere than the played one; the
  -- fields below are only filled then
  , prPlayedValue :: Maybe Int
  -- ^ the deeper search's value of the played move, from the mover's view
  -- (its search after the move, negated; a finished game its result)
  , prRefutation :: Maybe Move
  -- ^ the deeper search's best reply to the played move
  , prRefWins :: Bool
  -- ^ that reply scores at once (the generator stops there: rank 1 of 1)
  , prReplies :: Maybe Int
  , prRefRank :: Maybe Int
  -- ^ the refutation's rank among the replies by 'evaluate' (the order of
  -- the level's search), from 1
  , prRefRankLeaf :: Maybe Int
  -- ^ the same by the level's leaf evaluation
  , prDeepRank :: Maybe Int
  -- ^ the deeper move's rank among the position's moves by 'evaluate'
  , prDeepRankLeaf :: Maybe Int
  , prNoLmr :: Maybe Move
  -- ^ the level's move at the same budget with 'scReductions' off
  , prLeafOrder :: Maybe Move
  -- ^ the same with 'scLeafOrder' on
  }
  deriving (Eq, Show)

-- | Probes position @p@ where a level with search configuration @plain@
-- (its budget as it was for that move) played @played@, against the deeper
-- configuration @deep@. 'Nothing' when either search has no move (the game
-- is over or the mover is stuck).
probe :: SearchConfig -> SearchConfig -> B.Position -> Move -> Maybe Probe
probe plain deep p played = do
  its@(first : _) <- nonEmpty (S.iterations plainO p)
  let lastIt = last its
  d <- S.bestAtBudget deepO p
  let deepMove = S.itMove d
      differ = not (sameEnd deepMove played)
      q = after played
      child
        | not differ = Nothing
        | Just e <- B.ending q = Just (Left e)
        | otherwise = fmap Right (S.bestAtBudget deepO q)
      replies = S.genMoves (S.moves q)
      rootMs = S.genMoves (S.moves p)
      leafPl = S.soEval plainO
      refMove = case child of
        Just (Right r) -> Just (S.itMove r)
        _ -> Nothing
  pure
    Probe
      { prMoves = length rootMs
      , prPlayed = played
      , prReplayed = sameEnd (S.itMove lastIt) played
      , prDepth = S.itDepth lastIt
      , prNodes = S.itNodes lastIt
      , prFirstCut = S.itNodes first > S.soFirst plainO
      , prDeepMove = deepMove
      , prDeepScore = S.itScore d
      , prDeepDepth = S.itDepth d
      , prDiffer = differ
      , prPlayedValue = case child of
          Just (Left e) -> Just (if winner e == me then S.winScore else negate S.winScore)
          Just (Right r) -> Just (negate (S.itScore r))
          Nothing -> Nothing
      , prRefutation = refMove
      , prRefWins = isJust refMove && S.genWins (S.moves q)
      , prReplies = fmap (const (length replies)) refMove
      , prRefRank = refMove >>= \m -> orderRank evaluate (other me) q m
      , prRefRankLeaf = refMove >>= \m -> orderRank leafPl (other me) q m
      , prDeepRank = if differ then orderRank evaluate me p deepMove else Nothing
      , prDeepRankLeaf = if differ then orderRank leafPl me p deepMove else Nothing
      , prNoLmr = if differ then fmap S.itMove (S.bestAtBudget (searchOptions plain {scReductions = False} (scNodes plain)) p) else Nothing
      , prLeafOrder = if differ then fmap S.itMove (S.bestAtBudget (searchOptions plain {scLeafOrder = True} (scNodes plain)) p) else Nothing
      }
  where
    me = B.toMove p
    plainO = searchOptions plain (scNodes plain)
    deepO = searchOptions deep (scNodes deep)
    after m = foldl (flip B.passUnchecked) p m
    sameEnd a b = B.stateKey (after a) == B.stateKey (after b)
    nonEmpty xs = if null xs then Nothing else Just xs

-- | The rank (from 1) of move @m@ among the complete moves of @p@ in the
-- static order of an inner node of the search with ordering score @ev@
-- ('S.staticOrder'), seen by @pl@, the player to move at @p@. 'Nothing'
-- when no move of @p@ ends where @m@ does.
orderRank :: S.Evaluator -> Player -> B.Position -> Move -> Maybe Int
orderRank ev pl p m = fmap (+ 1) (findIndex ((== key) . B.stateKey . snd) ordered)
  where
    key = B.stateKey (foldl (flip B.passUnchecked) p m)
    ordered = S.staticOrder (S.defaultOptions ev 1) pl (S.genMoves (S.moves p))

-- | The last @k@ calls of one side (@True@: column @a@) that gave a move.
lastOwnSteps :: Bool -> Int -> [Step] -> [Step]
lastOwnSteps isA k steps = reverse (take k (reverse [st | st <- steps, stA st == isA, isJust (stMove st)]))

probeHeader :: String
probeHeader = "seed,a,b,k,moves,played,replayed,depth,nodes,first_cut,deep,deep_score,deep_depth,differ,played_value,refutation,ref_wins,replies,ref_rank,ref_rank_leaf,deep_rank,deep_rank_leaf,nolmr,nolmr_changes,nolmr_deep,leaforder,leaforder_changes,leaforder_deep"

-- | One CSV row: the game (seed and columns), the call's k, and the probe.
-- @*_changes@: the variant's move ends elsewhere than the played move;
-- @*_deep@: where the deeper move ends.
renderProbe :: B.Position -> Int -> String -> String -> Int -> Probe -> String
renderProbe p seed a b k r =
  intercalate
    ","
    [ show seed
    , a
    , b
    , show k
    , show (prMoves r)
    , mv (prPlayed r)
    , flag (prReplayed r)
    , show (prDepth r)
    , show (prNodes r)
    , flag (prFirstCut r)
    , mv (prDeepMove r)
    , show (prDeepScore r)
    , show (prDeepDepth r)
    , flag (prDiffer r)
    , opt show (prPlayedValue r)
    , opt mv (prRefutation r)
    , flag (prRefWins r)
    , opt show (prReplies r)
    , opt show (prRefRank r)
    , opt show (prRefRankLeaf r)
    , opt show (prDeepRank r)
    , opt show (prDeepRankLeaf r)
    , opt mv (prNoLmr r)
    , opt (flag . not . same (prPlayed r)) (prNoLmr r)
    , opt (flag . same (prDeepMove r)) (prNoLmr r)
    , opt mv (prLeafOrder r)
    , opt (flag . not . same (prPlayed r)) (prLeafOrder r)
    , opt (flag . same (prDeepMove r)) (prLeafOrder r)
    ]
  where
    mv = renderMove . Just
    flag x = if x then "1" else "0"
    opt = maybe ""
    after m = foldl (flip B.passUnchecked) p m
    same x y = B.stateKey (after x) == B.stateKey (after y)
