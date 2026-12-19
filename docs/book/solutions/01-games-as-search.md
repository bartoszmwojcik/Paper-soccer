# Solutions to chapter 1

Solutions to the pen-and-paper and code exercises of [chapter 1](../01-games-as-search.md), and the script behind the chapter's numbers about the running example. The check-yourself answers are in the chapter, under each question.

## Exercise 1.6

**1. Minimax.** The opponent picks the smallest value under each of our moves: under $m_1$, $\min(2, 5, 3) = 2$; under $m_2$, $\min(1, 8, 6) = 1$; under $m_3$, $\min(4, 0, 7) = 0$. We pick the largest: $\max(2, 1, 0) = 2$. **The value is 2 and the best move is $m_1$.**

**2. Alpha-beta, left to right.** In negamax form the root searches each move with the window $(-\beta, -\alpha)$ seen from the opponent; it is easier to follow in our own view, with $\alpha$ the best we are guaranteed so far.

- Move $m_1$ is searched with $\alpha = -\infty$: nothing can be cut, so all three replies are evaluated (2, 5, 3) and $m_1$ is worth 2. Now $\alpha = 2$.
- Move $m_2$: the first reply gives 1. The opponent can hold us to at most 1 under $m_2$, and $1 \le \alpha = 2$, so $m_2$ cannot beat $m_1$: **cut-off**. The leaves 8 and 6 are never evaluated.
- Move $m_3$: the first reply gives 4, which is above $\alpha$, so no cut yet; the second gives 0, and $0 \le 2$: **cut-off**. The leaf 7 is never evaluated.

**The leaves never evaluated are 8 and 6 under $m_2$, and 7 under $m_3$**: 6 of the 9 leaves are evaluated.

**3. Best order.** The best move $m_1$ is already first, and under it every reply must be evaluated whatever the order (to prove that $a$ is worth *at least* 2, all of the opponent's replies must be seen). Under $m_2$ the refutation 1 is already first. Under $m_3$, put the refutation 0 first: then $m_3$ is cut after one leaf. Alpha-beta evaluates $3 + 1 + 1 = 5$ leaves, exactly $b^{\lceil d/2 \rceil} + b^{\lfloor d/2 \rfloor} - 1 = 3^1 + 3^1 - 1 = 5$ for $b = 3$, $d = 2$: the minimal tree.

## Exercise 1.7

**1.** For $d = 3$, $\lceil 3/2 \rceil = 2$ and $\lfloor 3/2 \rfloor = 1$, so the best case is $12^2 + 12^1 - 1 = 144 + 12 - 1 = 155$ leaves, against minimax's $12^3 = 1728$: about 9.0% of the tree ($155 / 1728 = 0.0897$).

**2.** The iterations to depths $1, \dots, d$ cost $\sum_{k=1}^d b^k$ leaves. Factor out $b$ and sum the geometric series:

$$
\sum_{k=1}^d b^k = b \sum_{k=0}^{d-1} b^k = b \cdot \frac{b^d - 1}{b - 1} < b \cdot \frac{b^d}{b - 1} = b^d \cdot \frac{b}{b - 1}.
$$

The last iteration alone costs $b^d$, so the total is less than $b/(b-1)$ times it. For $b = 185$: $185 / 184 = 1.005$, an overhead of about half a per cent.

**3.** Minimax with $L$ leaves reaches depth $d$ with $b^d = L$. Perfectly ordered alpha-beta reaches depth $d'$ with $b^{d'/2} = L = b^d$, so $d' = 2d$: **about twice as deep**.

## Exercise 1.8

**1.** The pass moves the ball from $i$ to $j$ and draws $e$; it bounces, so the side to move does not change. Hence

$$
h' = h \oplus Z_{\text{ball}}(i) \oplus Z_{\text{ball}}(j) \oplus Z_{\text{seg}}(e).
$$

Undoing it removes $e$ and moves the ball from $j$ back to $i$, which XORs the same three keys in again: $h' \oplus Z_{\text{ball}}(j) \oplus Z_{\text{ball}}(i) \oplus Z_{\text{seg}}(e) = h$, because XOR is commutative and associative and $x \oplus x = 0$ for each of the three keys.

**2.** If two positions differ only in whether segment $e$ is drawn, every other key appears in both hashes and cancels, so $h(s_1) \oplus h(s_2) = Z_{\text{seg}}(e)$. The hashes are equal exactly when that key is 0. The key is a 64-bit pseudo-random number, 0 with probability $2^{-64}$; and since the project's 641 keys are fixed, one could simply check that no segment key is 0. So in practice such positions always have different hashes.

**3.** The bound for one full table is $\frac{n(n-1)}{2} \cdot 2^{-64}$ with $n = 2^{20}$, that is about $2.98 \times 10^{-8}$ ([section 1.6.2](../01-games-as-search.md#162-the-mathematics-zobrist-hashing-and-what-the-table-stores)). Treating it as the exact probability $q$ of a collision per table, and the tables as independent trials (a second model: all tables share the same fixed keys), the number of tables until the first collision is geometric with mean $1/q = 2^{65} / (2^{20}(2^{20} - 1)) \approx 2^{25}$, **about 33.6 million full tables**.

## Exercise 1.9

With $N = 100$, $\ln 100 = 4.605$. The scores $W/n + 0.7\sqrt{\ln N / n}$:

| Child | Mean $W/n$ | Bonus $0.7\sqrt{4.605/n}$ | Score |
|---|---|---|---|
| $A$ (22 of 40) | 0.55 | 0.2375 | 0.7875 |
| $B$ (30 of 50) | 0.60 | 0.2124 | 0.8124 |
| $C$ (4 of 10) | 0.40 | 0.4750 | 0.8750 |

With $c = 0.7$, **UCT selects $C$**: its mean is the worst, but it has been tried least, so its bonus is largest. With $c = 0$ only the mean counts and it selects **$B$**, the best so far. With $c = 0$ the search would never revisit $C$ unless $B$'s mean fell, which is the trap of pure exploitation.

## Exercise 1.10

**1.** A win at ply $t$ scores $\mathrm{winScore} - t$, so $t = 1\,000\,000 - 999\,995 = 5$. The side to move plays at plies 1, 3 and 5, so the winner needs $\lfloor (5 + 1)/2 \rfloor = 3$ of its own complete moves (the solver's formula $(\mathrm{winScore} - v + 1)$ `div` 2 $= 6$ `div` $2 = 3$).

**2.** The table stores a win relative to the node: $999\,995 + 2 = 999\,997$, which says "a win 3 plies below this node". Read at a node at ply 4: $999\,997 - 4 = 999\,993$, a win at ply $4 + 3 = 7$ from the root. The distance below the position (3 plies) is kept; only its depth from the root changes.

## Exercise 1.11

The command (a few seconds once built) prints:

```text
ab2          0 /   1 safe (0%)
  missed: owner-trap-1-148
ab:3         0 /   1 safe (0%)
  missed: owner-trap-1-148
ab4          0 /   1 safe (0%)
  missed: owner-trap-1-148
ab:6         0 /   1 safe (0%)
  missed: owner-trap-1-148
mcts         0 /   1 safe (0%)
  missed: owner-trap-1-148
search-old:1   1 /   1 safe (100%)
search:2000   1 /   1 safe (100%)
strong       1 /   1 safe (100%)
```

- **The alpha-beta levels at any depth** search only the 12 moves the simple static score likes best at each node ([section 1.3.3](../01-games-as-search.md#133-case-study-levels-1-and-2-and-the-15-moves-the-simple-score-liked)). In the running example the 15 best moves by that score, all tied at -24, are all unsafe, so the 12 moves at the root are unsafe whatever the depth. More depth searches those 12 more carefully; it cannot bring in a move that was cut.
- **The Monte Carlo bot** keeps the 10 best moves by the same score at each node ([section 1.9.3](../01-games-as-search.md#193-case-study-the-monte-carlo-bot-and-the-running-example)), all unsafe for the same reason.
- **`search-old:1`** is the engine's search with the simple score at its leaves and a budget of one node. Its root trap filter gets a quarter of the budget, which is 0 nodes, so it gives up after its first check; its first iteration (depth 1) always completes. At depth 1, the 51 moves that lose at once are terminal leaves, and the threat check at each of the other 134 leaves sees whether the owner can score; the 119 moves after which the owner can are scored as losses. Only the 15 safe moves are left with ordinary scores, so the search plays one of them.
- **`search:2000`** and **`strong`** (the trap-aware search at 2000 and 200 000 nodes) do the same and more: they also have the trap filter and, for `strong`, a second iteration.

## Exercise 1.12

The command (about 10 seconds) prints:

```text
mcts         2 /  44 safe (5%)
  missed: owner-trap-1-148 ab2-ab4-s1-161 ab2-ab4-s3-97 ab2-mcts-s1-99 ab2-mcts-s2-73 ab2-mcts-s3-54 ab2-mcts-s4-186 ab2-mcts-s5-160 ab2-mcts-s6-99 ab4-ab2-s1-88 ab4-ab2-s2-63 ab4-ab2-s3-78 ab4-ab2-s4-164 ab4-ab2-s5-158 ab4-ab2-s6-114 ab4-mcts-s1-96 ab4-mcts-s2-109 ab4-mcts-s6-165 mcts-ab2-s4-146 mcts-ab4-s2-148 mcts-ab4-s3-127 mcts-ab4-s3-141 8x8-ab2-ab4-s1-28 8x8-ab2-ab4-s3-78 8x8-ab2-ab4-s4-57 8x8-ab2-mcts-s2-31 8x8-ab2-mcts-s3-96 8x8-ab2-mcts-s4-47 8x8-ab4-ab2-s2-66 8x8-ab4-ab2-s3-60 8x8-ab4-ab2-s4-69 8x8-ab4-mcts-s1-89 8x8-ab4-mcts-s2-80 8x8-ab4-mcts-s3-136 8x8-ab4-mcts-s4-47 8x8-mcts-ab2-s1-108 8x8-mcts-ab2-s2-120 8x8-mcts-ab2-s3-41 8x8-mcts-ab2-s4-34 8x8-mcts-ab4-s1-92 8x8-mcts-ab4-s2-54 8x8-mcts-ab4-s3-68
search:2000  42 /  44 safe (95%)
  missed: ab2-ab4-s5-145 mcts-ab4-s3-127
search:20000  42 /  44 safe (95%)
  missed: ab2-ab4-s5-145 mcts-ab4-s3-127
strong      43 /  44 safe (98%)
  missed: ab2-ab4-s5-145
```

The Monte Carlo bot's 2 of 44 and the trap-aware search's 43 of 44 agree with the table of [section 1.8.3](../01-games-as-search.md#183-case-study-the-running-example-and-the-tactical-suite). Every budget of the search misses **`ab2-ab4-s5-145`**. Its line in `test/fixtures/tactics.txt` lists 15 safe moves out of 120.

[Section 1.8.2](../01-games-as-search.md#182-the-mathematics-the-leaf-value-and-cheap-proofs) says what to suspect: a trap of type (ii), a reply after which every one of our moves loses at once (a *stuck trap*), which the threat check sees only at depth 2 and the root trap filter sees only if it does not run out of nodes first. Classifying that case's moves with the script of the last section of this file, with the case name changed, confirms it:

```text
:set -Wno-incomplete-uni-patterns -Wno-x-partial -Wno-unused-matches
import qualified PaperSoccer.Bitboard as B
import qualified PaperSoccer.Search as S
import qualified PaperSoccer.Bot as Bot
import qualified PaperSoccer.Ladder as L
import PaperSoccer.Board
cs <- fmap (either error id . L.parseCases) (readFile "test/fixtures/tactics.txt")
let [c] = [x | x <- cs, L.tcName x == "ab2-ab4-s5-145"]; p = L.casePosition c; me = B.toMove p; ms = S.genMoves (S.moves p)
let kind q = case B.ending q of { Just e | winner e == me -> "wins at once"; Just _ -> "loses at once"; Nothing | S.scoresWithin 10000000 q == Just True -> "a reply scores" | S.stuckTrap 10000000 me q == Just True -> "a reply traps"; _ -> "safe" }
let ks = [kind q | (_, q) <- ms]
mapM_ (\k -> putStrLn (k ++ ": " ++ show (length (filter (== k) ks)))) ["wins at once", "loses at once", "a reply scores", "a reply traps", "safe"]
mapM_ (\r -> putStrLn ("depth " ++ show (S.itDepth r) ++ " after " ++ show (S.itNodes r) ++ ": " ++ L.renderPasses (S.itMove r) ++ " " ++ kind (either undefined id (B.replay (L.tcSize c) (L.tcHistory c ++ S.itMove r))))) (S.iterations (Bot.searchOptions (let Bot.Search x = Bot.levelAlgorithm Bot.strongLevel in x) 200000) p)
```

```text
wins at once: 0
loses at once: 32
a reply scores: 40
a reply traps: 33
safe: 15
depth 1 after 125324: N SW N SE S NW E SW NW a reply traps
```

The position has 33 stuck traps. The trap-aware search at 200 000 nodes finishes only depth 1, after 125 324 nodes, and plays a move after which the opponent has a reply that leaves us only losing moves. Its root trap filter, whose cap is a quarter of the budget (50 000 nodes), did not remove that move: most likely it gave up, as the project's notes record ("the filter gives up on the largest case at that budget"), although a reply whose generation hit the safety cap would also count as no trap. And depth 1 cannot see a stuck trap. The search with the endgame solver, at 1 000 000 nodes, passes all 44 cases ([section 1.8.3](../01-games-as-search.md#183-case-study-the-running-example-and-the-tactical-suite)).

## Exercise 1.13

The part of the script's output that counts the moves at each static score (last section of this file) shows 15 moves at -24, none safe, then 37 moves at -208, of which 4 are safe. The beam takes the 15 moves at -24 first, then the moves at -208 in the generator's order.

- **Smallest $k$ that could include a safe move: 16**, if a safe move is the first of the 37 tied at -208.
- **Smallest $k$ sure to include one: 49**, if the 33 unsafe moves at -208 all come before the 4 safe ones: $15 + 33 + 1 = 49$.

In the engine's actual order the first safe move is at rank 16. To see it, add these lines to the end of the script (it already imports `sortOn` and `Down`; `orderedMoves` of `Bot.hs` sorts the moves of `completeMoves` the same way):

```text
let ranked = sortOn (Down . Bot.evaluate me . snd) (Bot.completeMoves p)
mapM_ (\k -> putStrLn ("best " ++ show k ++ ": " ++ show (length (filter (L.isSafeChoice c . fst) (take k ranked))) ++ " safe")) [10, 12, 15, 16, 20, 40]
putStrLn ("first safe move at rank " ++ show (1 + length (takeWhile (not . L.isSafeChoice c . fst) ranked)))
```

They print:

```text
best 10: 0 safe
best 12: 0 safe
best 15: 0 safe
best 16: 1 safe
best 20: 4 safe
best 40: 4 safe
first safe move at rank 16
```

Searching a safe move is not choosing it: the bot would still need its search, with a score that dislikes stepping back, to prefer that move.

## Proof: what alpha-beta returns (section 1.3.2)

The claim, from [section 1.3.2](../01-games-as-search.md#132-the-mathematics-the-window-the-cut-off-and-the-best-case): let $x$ be the depth-limited negamax value of a node and $u$ what the sketch `alphabeta` returns with window $(\alpha, \beta)$. If $x \le \alpha$, then $x \le u \le \alpha$; if $x \ge \beta$, then $\beta \le u \le x$; if $\alpha < x < \beta$, then $u = x$.

*Proof*, by induction on depth. At a leaf $u = x$. At an inner node, number the children $1, 2, \dots$ in search order. Let $y_i$ be child $i$'s value, so $x = \max_i(-y_i)$; let $\alpha_i$ be the alpha when child $i$ is searched ($\alpha_1 = \alpha$, and alpha only rises); and let $u_i$ be what the child returns with window $(-\beta, -\alpha_i)$. The claim holds for the child by induction. Negating it gives three facts about our candidate $-u_i$:

- (A) if $-y_i \le \alpha_i$, then $-y_i \le -u_i \le \alpha_i$;
- (B) if $\alpha_i < -y_i < \beta$, then $-u_i = -y_i$;
- (C) if $-y_i \ge \beta$, then $\beta \le -u_i \le -y_i$.

As long as there has been no cut-off, $\alpha_i < \beta$. So a candidate reaches $\beta$ only in case (C), and the loop cuts off exactly at the first child in case (C).

*If $x \ge \beta$:* some child has $-y_i = x \ge \beta$, which is case (C). So the loop cuts off at the first child $j$ in case (C), and $u \ge -u_j \ge \beta$. Every candidate is at most $x$: in (C) and (B) it is at most $-y_i \le x$, and in (A) it is at most $\alpha_i$, which is either $\alpha < \beta \le x$ or an earlier candidate, already at most $x$. So $\beta \le u \le x$.

*If $x < \beta$:* no child is in case (C), so all children are searched and $u = \max_i(-u_i)$. Every child is in case (A) or (B), where $-u_i \ge -y_i$, so $u \ge \max_i(-y_i) = x$.

- If moreover $x \le \alpha$: case (B) would need $-y_i > \alpha_i \ge \alpha \ge x$, which is impossible since $-y_i \le x$. So every child is in case (A), alpha never rises, every candidate is at most $\alpha$, and $x \le u \le \alpha$.
- If $\alpha < x < \beta$: every candidate is at most $\max(\alpha, x) = x$, by the same reasoning as in the case $x \ge \beta$, so $u \le x$. Together with $u \ge x$, this gives $u = x$. $\square$

## How the running example's numbers were produced

Every number the chapter gives about the running example's tree, beyond the 185 moves and the 15 safe ones of the tactical suite, comes from this script, run at the book pin. It loads the running example from the first case of `test/fixtures/tactics.txt`, so it needs no seed, and nothing in it is random (the Monte Carlo bot's seeds are fixed in the script).

Save these lines as `/tmp/running-example.ghci`:

```text
:set -Wno-incomplete-uni-patterns -Wno-x-partial -Wno-unused-matches -Wno-type-defaults
import qualified PaperSoccer.Bitboard as B
import qualified PaperSoccer.Search as S
import qualified PaperSoccer.Bot as Bot
import qualified PaperSoccer.Ladder as L
import PaperSoccer.Board
import Data.List (sortOn, group, sort)
import Data.Ord (Down (..))
cs <- fmap (either error id . L.parseCases) (readFile "test/fixtures/tactics.txt")
let c = head cs; p = L.casePosition c; me = B.toMove p; g = S.moves p; ms = S.genMoves g
putStrLn (L.tcName c ++ ": " ++ show (length ms) ++ " moves, " ++ show (S.genExpanded g) ++ " positions expanded")
let kind q = case B.ending q of { Just e | winner e == me -> "wins at once"; Just _ -> "loses at once"; Nothing | S.scoresWithin 10000000 q == Just True -> "a reply scores" | S.stuckTrap 10000000 me q == Just True -> "a reply traps"; _ -> "safe" }
let ks = [kind q | (_, q) <- ms]
mapM_ (\k -> putStrLn (k ++ ": " ++ show (length (filter (== k) ks)))) ["wins at once", "loses at once", "a reply scores", "a reply traps", "safe"]
putStrLn ("safe by the suite: " ++ show (length [m | (m, _) <- ms, L.isSafeChoice c m]))
let replies = [length (S.genMoves (S.movesUntilCap S.safetyCap (const False) q)) | (_, q) <- ms, B.ending q == Nothing]
putStrLn ("replies to the " ++ show (length replies) ++ " open moves: " ++ show (sum replies) ++ " (from " ++ show (minimum replies) ++ " to " ++ show (maximum replies) ++ ")")
let sc = [(Bot.evaluate me q, L.isSafeChoice c m) | (m, q) <- Bot.completeMoves p]
putStrLn "static score: moves, safe"
mapM_ (\v -> putStrLn ("  " ++ show v ++ ": " ++ show (length [() | (x, _) <- sc, x == v]) ++ ", " ++ show (length [() | (x, True) <- sc, x == v]))) (map head (group (sort (map fst sc))))
let Right q = B.replay (L.tcSize c) (L.tcHistory c ++ [N, SW])
let gq = S.moves q
putStrLn ("after N SW: a scoring reply " ++ show (S.genWins gq) ++ " after " ++ show (S.genExpanded gq) ++ " positions expanded; the capped generator lists " ++ show (length (Bot.completeMoves q)) ++ " moves, " ++ show (length [() | (_, r) <- Bot.completeMoves q, fmap winner (B.ending r) == Just (other me)]) ++ " of them scoring")
let iters lvl = let Bot.Search sc' = Bot.levelAlgorithm lvl in mapM_ (\r -> putStrLn ("  depth " ++ show (S.itDepth r) ++ " after " ++ show (S.itNodes r) ++ " nodes: " ++ L.renderPasses (S.itMove r))) (S.iterations (Bot.searchOptions sc' 200000) p)
let Just l4 = Bot.levelById "search-access"; Just l5 = Bot.levelById "search-learned-mlp"
putStrLn "strong at 200 000 nodes:" >> iters Bot.strongLevel
putStrLn "level 4 at 200 000 nodes:" >> iters l4
putStrLn "level 5 at 200 000 nodes:" >> iters l5
mapM_ (\s -> putStrLn ("mcts, seed " ++ show s ++ ": " ++ maybe "none" L.renderPasses (Bot.chooseMove Bot.mctsLevel s p))) [1, 2, 3]
putStrLn ("solver, 200 000 nodes, running example: " ++ show (S.solvedProof (S.solve 200000 p)))
putStrLn ("solver, 200 000 nodes, after N SW: " ++ show (S.solve 200000 q))
```

Then, from the repository's root, after the build of [Appendix E](../appendix-e-running-the-code.md#e6-building-the-engine), run them in the Haskell interpreter with the library compiled (the first run compiles the library, about half a minute; later runs take a few seconds):

```bash
cabal repl lib:paper-soccer -v0 --repl-options=-fobject-code --repl-options=-O1 < /tmp/running-example.ghci
```

The interpreter also prints some compiler warnings; the script's own output is:

```text
owner-trap-1-148: 185 moves, 185 positions expanded
wins at once: 0
loses at once: 51
a reply scores: 119
a reply traps: 0
safe: 15
safe by the suite: 15
replies to the 134 open moves: 135225 (from 12 to 9708)
static score: moves, safe
  -1000000: 51, 0
  -1000: 2, 0
  -824: 2, 1
  -816: 5, 1
  -808: 1, 0
  -800: 4, 0
  -624: 4, 1
  -424: 6, 4
  -224: 7, 1
  -216: 51, 3
  -208: 37, 4
  -24: 15, 0
after N SW: a scoring reply True after 160 positions expanded; the capped generator lists 1544 moves, 18 of them scoring
strong at 200 000 nodes:
  depth 1 after 58743 nodes: SE S S E NE E NW
  depth 2 after 153089 nodes: SE S SW SE SW NW
level 4 at 200 000 nodes:
  depth 1 after 58743 nodes: SE S SW SE S NW
  depth 2 after 117557 nodes: SE S SW SE S NW
level 5 at 200 000 nodes:
  depth 1 after 58743 nodes: SE S SW SE S NW
  depth 2 after 120986 nodes: SE S SW SE SW NW
mcts, seed 1: N SW
mcts, seed 2: N SW
mcts, seed 3: N SW
solver, 200 000 nodes, running example: Unknown
solver, 200 000 nodes, after N SW: Solved {solvedProof = ProvenWin [N,N,E,SW,SE,SE,S,SW,SE,S,SE] 1, solvedNodes = 160}
```

How to read it:

- **Kinds of moves.** For each of the 185 moves: does it end the game (a win or a loss at once); otherwise, can the owner score with a reply (`Search.scoresWithin`), or leave the bot only losing moves (`Search.stuckTrap`), each with a cap of $10^7$ positions that is never reached here. The count of safe moves agrees with the tactical suite's own proof (`safe by the suite`).
- **Replies.** Every complete move of the owner after each of the 134 moves that keep the game on, with the generator's own cap (`Search.safetyCap`) and no early stop.
- **Static score.** `Bot.evaluate`, the simple score of levels 1 and 2 and of the Monte Carlo bot, for the position after each move of the older generator `Bot.completeMoves` (which lists the same 185 moves here), with the number of safe moves at each score.
- **After `N SW`.** The search's generator stops at the first scoring chain; the older generator, with its cap of 1500 expanded positions, lists 1 544 moves (branches open at the cap are finished greedily, so it lists more moves than it expanded positions), 18 of which score.
- **Iterations.** `Search.iterations` at 200 000 nodes for the trap-aware search (`strong`) and for levels 4 and 5: the depth, the nodes spent from the start, and the move of each finished iteration.
- **The Monte Carlo bot** at seeds 1, 2 and 3, and the **endgame solver** with a cap of 200 000 nodes, the share the search with the solver gives it at its test budget of 1 000 000.
