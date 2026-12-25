# Solutions to chapter 1

Solutions to the pen-and-paper and code exercises of [chapter 1](../01-games-as-search.md), and the script behind the chapter's numbers about the running example. The check-yourself answers are in the chapter, under each question.

## Exercise 1.3

**1. Minimax.** The opponent picks the smallest value under each of our moves: under $m_1$, $\min(2, 5, 3) = 2$; under $m_2$, $\min(1, 8, 6) = 1$; under $m_3$, $\min(4, 0, 7) = 0$. We pick the largest: $\max(2, 1, 0) = 2$. **The value is 2 and the best move is $m_1$.**

**2. Alpha-beta, left to right.** In negamax form the root searches each move with the window $(-\beta, -\alpha)$ seen from the opponent; it is easier to follow in our own view, with $\alpha$ the best we are guaranteed so far.

- Move $m_1$ is searched with $\alpha = -\infty$: nothing can be cut, so all three replies are evaluated (2, 5, 3) and $m_1$ is worth 2. Now $\alpha = 2$.
- Move $m_2$: the first reply gives 1. The opponent can hold us to at most 1 under $m_2$, and $1 \le \alpha = 2$, so $m_2$ cannot beat $m_1$: **cut-off**. The leaves 8 and 6 are never evaluated.
- Move $m_3$: the first reply gives 4, which is above $\alpha$, so no cut yet; the second gives 0, and $0 \le 2$: **cut-off**. The leaf 7 is never evaluated.

**The leaves never evaluated are 8 and 6 under $m_2$, and 7 under $m_3$**: 6 of the 9 leaves are evaluated.

**3. Best order.** The best move $m_1$ is already first, and under it every reply must be evaluated whatever the order (to prove that $m_1$ is worth *at least* 2, all of the opponent's replies must be seen). Under $m_2$ the refutation 1 is already first. Under $m_3$, put the refutation 0 first: then $m_3$ is cut after one leaf. Alpha-beta evaluates $3 + 1 + 1 = 5$ leaves, exactly $b^{\lceil d/2 \rceil} + b^{\lfloor d/2 \rfloor} - 1 = 3^1 + 3^1 - 1 = 5$ for $b = 3$, $d = 2$: the minimal tree.

## Exercise 1.4

**1. The leaves as a function of $r^\ast$.** Count the leaves alpha-beta evaluates under each kind of root move, with the best move $m^\ast$ first.

- **The 51 moves that end the game at once.** Each is a terminal position at depth 1, so it is a leaf and is scored as it stands (a loss for the bot). That is 51 leaves, whatever the order.
- **The best move $m^\ast$.** It is searched first, with the infinite window, so no reply under it can be cut off: by proof 1 of section 1.3.2 ("all replies at the opponent's nodes"), every reply must be seen to show that $m^\ast$ is worth at least its value $v$. That is $r^\ast$ leaves.
- **The other 133 open moves.** After $m^\ast$, $\alpha = v$. Take another open move $m$; its value is $\min$ over its replies, and $m$ is not better than $m^\ast$, so that minimum is at most $v$. Hence some reply $r$ of $m$ has a value (from the bot's view) of at most $v = \alpha$: a refutation always exists. Searched first, it makes the opponent's node reach its own $\beta = -\alpha$ in negamax terms, and the node is cut off after that one leaf. That is 1 leaf for each of the 133 moves.

The total is

$$
L(r^\ast) = 51 + r^\ast + 133 = 184 + r^\ast.
$$

(The principal variation, $m^\ast$ followed by its best reply, is one of the $r^\ast$ leaves, counted once, as in the minimal-tree formula's $-1$.)

**2. The range.** The best move is one of the 134 open moves (none of the 185 wins at once, and a move that loses at once cannot be best while safe moves exist), so $r^\ast$ lies between the smallest and the largest reply count of section 1.1.3, 12 and 9 708:

```math
184 + 12 = 196 \;\le\; L \;\le\; 184 + 9\,708 = 9\,892.
```

The full depth-2 tree has $`51 + 135\,225 = 135\,276`$ leaves, so alpha-beta at its best evaluates between $`196 / 135\,276 = 0.14\%`$ and $`9\,892 / 135\,276 = 7.3\%`$ of them. The uniform formula with $b = 185$, $d = 2$ gives $185^1 + 185^1 - 1 = 369$, close to $`\sqrt{135\,276} = 367.8`$: that is what the "square root" rule predicts. The real best case is anywhere from about half of 369 to about 27 times it, a range of a factor of $`9\,892 / 196 = 50`$.

**3. What it says.** On a uniform tree the minimal tree has the same size whichever move is best. On a real tree it does not: proof 1 needs *all* the replies to the best move, so the cost of the best case is dominated by $r^\ast$, the reply count of the one move the search cannot choose to make cheap. If the best move is a quiet one with 12 replies, alpha-beta's best case is tiny; if it is a move that opens a crowded area with 9 708 replies, the best case is already 7% of the tree, and every worse ordering costs more. "About the square root" is a statement about uniform trees; in paper soccer, where reply counts range over three orders of magnitude, the best case is "about $r^\ast$ plus one leaf per other move".

## Exercise 1.5

**1. One segment of difference.** Let $s_1$ have the segments $\mathcal{E}$ and $s_2$ the segments $`\mathcal{E} \cup \{e\}`$, with the same ball point and the same side to move. Every key other than $Z_{\text{seg}}(e)$ appears in both hashes, so

$$
h(s_1) \oplus h(s_2) = \bigl(X \bigr) \oplus \bigl(X \oplus Z_{\text{seg}}(e)\bigr) = Z_{\text{seg}}(e),
$$

where $X$ is the XOR of the shared keys, using $X \oplus X = 0$ and $0 \oplus y = y$. The hashes are equal exactly when $h(s_1) \oplus h(s_2) = 0$, that is when $Z_{\text{seg}}(e) = 0$. A uniform 64-bit key is 0 with probability $2^{-64}$; and since the project's keys are fixed, one could check once that no segment key is 0. So two such positions never collide in practice.

**2. The fourth component.** Let $p$ be the ball's point, and suppose the last pass arrived at $p$. By rule R03 the mover must pass again exactly when $p$ was *occupied before that pass*: a side point, or touched by a drawn segment. The pass itself drew a segment ending at $p$. So:

- if $p$ was touched before the pass, at least one older segment touches it, and now the new one does too: **at least two** drawn segments touch $p$;
- if $p$ was free before the pass (not a side point, touched by no segment), now **exactly one** drawn segment touches it, the new one.

So the rule, computed from the drawn segments and the ball's point alone: **the mover must pass again if and only if $p$ is a side point or at least two drawn segments touch $p$.** (The goal-line middles are not side points, R12, so they follow the count like any field point.)

On the empty board the ball is on the centre, which is not a side point and is touched by no segment, so the rule says that the mover need not pass again: correct, the first player simply starts a move. Since the flag is a function of the drawn segments and the ball's point, two positions that agree on those (and on the side to move) agree on the flag too, and the hash needs no key for it.

**3. Tables until a collision.** With $n = 2^{20}$, the bound of section 1.6.2 is

$$
q = \frac{n(n-1)}{2} \cdot 2^{-64} = 2.98 \times 10^{-8}.
$$

Let $I_k$ be 1 if table $k$ contains a collision, 0 otherwise; $\mathbb{E}[I_k] = q$. After $k$ tables the number of tables with a collision is $I_1 + \dots + I_k$, and by linearity of expectation ([Appendix A.8](../appendix-a-mathematics.md#a8-random-variables-expectation-and-variance)) its expectation is $kq$. It reaches 1 at

$$
k = \frac{1}{q} = \frac{2^{65}}{2^{20}(2^{20} - 1)} \approx 2^{25} \approx 3.36 \times 10^{7},
$$

about **34 million full tables**. (The tables are not really independent, since they all use the same fixed keys; this is a model, as section 1.6.2 says of the bound itself.) Each table is filled by one search, so a collision in a table is a rare event on any time scale the project runs.

## Exercise 1.6

**1. The next child.** With $N = 100$, $\ln 100 = 4.605$. The scores $W/n + 0.7\sqrt{\ln N / n}$:

| Child | Mean $W/n$ | Bonus $0.7\sqrt{4.605/n}$ | Score |
|---|---|---|---|
| $A$ (22 of 40) | 0.55 | 0.2375 | 0.7875 |
| $B$ (30 of 50) | 0.60 | 0.2124 | 0.8124 |
| $C$ (4 of 10) | 0.40 | 0.4750 | 0.8750 |

With $c = 0.7$, **UCT selects $C$**: its mean is the worst, but it has been tried least, so its bonus is largest. With $c = 0$ only the mean counts, and it selects **$B$**, the best so far.

**2. How long $C$ keeps the turn.** Each visit to $C$ is a loss, so after it $C$ has 4 wins and one more visit, and $N$ grows by one. Recompute the three scores before each selection:

| $N$ | $\ln N$ | $A$ | $B$ | $C$ | Selected |
|---|---|---|---|---|---|
| 100 | 4.605 | 0.7875 | 0.8124 | $4/10 + 0.4750 = 0.8750$ | $C$ |
| 101 | 4.615 | 0.7878 | 0.8127 | $4/11 + 0.7\sqrt{4.615/11} = 0.3636 + 0.4534 = 0.8170$ | $C$ |
| 102 | 4.625 | 0.7880 | 0.8129 | $4/12 + 0.7\sqrt{4.625/12} = 0.3333 + 0.4346 = 0.7679$ | $B$ |

So $C$ gets **two visits in a row**, then $B$ takes over. Two losses are enough because they hit $C$ twice: its mean falls (0.40, 0.36, 0.33) and its bonus shrinks with its own $n$, while the bonuses of $A$ and $B$ hardly move (their $n$ is large, and $\ln N$ grows slowly). Exploration spends a visit or two to check a doubtful arm, then gives up on it, until $\ln N$ has grown enough for it to be checked again.

**3. The cost of exploration in the Monte Carlo bot.** With $c = 0.7$, $\Delta = 0.2$ and $N = 3000$ ($\ln 3000 = 8.006$):

$$
n_i \le \frac{c^2 \ln N}{\Delta^2} = \frac{0.49 \cdot 8.006}{0.04} = \frac{3.923}{0.04} \approx 98.
$$

A root child 0.2 below the best would get about 98 visits, about a third of the 300 of an even share among the 10 root children. Exploration at $c = 0.7$ is cheap but not free: such a child still takes about 3% of the 3000 iterations.

It was not the reason the bot lost. Section 1.9.3 shows that the bot cut every node to the 10 moves the simple static score liked best, and in the running example those 10 are all unsafe. Exploration decides how the 3000 iterations are shared *among* the 10 children; no sharing among 10 losing moves can find a safe one.

## Exercise 1.7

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

## Proof: what alpha-beta returns (section 1.3.2)

The claim, from [section 1.3.2](../01-games-as-search.md#132-the-mathematics-the-window-the-cut-off-and-the-best-case): let $x$ be the depth-limited negamax value of a node and $u$ what the sketch `alphabeta` returns with window $(\alpha, \beta)$. If $x \le \alpha$, then $x \le u \le \alpha$; if $x \ge \beta$, then $\beta \le u \le x$; if $`\alpha < x < \beta`$, then $u = x$.

*Proof*, by induction on depth. At a leaf $u = x$. At an inner node, number the children $1, 2, \dots$ in search order. Let $y_i$ be child $i$'s value, so $x = \max_i(-y_i)$; let $\alpha_i$ be the alpha when child $i$ is searched ($\alpha_1 = \alpha$, and alpha only rises); and let $u_i$ be what the child returns with window $(-\beta, -\alpha_i)$. The claim holds for the child by induction. Negating it gives three facts about our candidate $-u_i$:

- (A) if $-y_i \le \alpha_i$, then $-y_i \le -u_i \le \alpha_i$;
- (B) if $`\alpha_i < -y_i < \beta`$, then $-u_i = -y_i$;
- (C) if $-y_i \ge \beta$, then $\beta \le -u_i \le -y_i$.

As long as there has been no cut-off, $`\alpha_i < \beta`$. So a candidate reaches $\beta$ only in case (C), and the loop cuts off exactly at the first child in case (C).

*If $`x \ge \beta`$:* some child has $-y_i = x \ge \beta$, which is case (C). So the loop cuts off at the first child $j$ in case (C), and $u \ge -u_j \ge \beta$. Every candidate is at most $x$: in (C) and (B) it is at most $-y_i \le x$, and in (A) it is at most $\alpha_i$, which is either $`\alpha < \beta \le x`$ or an earlier candidate, already at most $x$. So $\beta \le u \le x$.

*If $`x < \beta`$:* no child is in case (C), so all children are searched and $u = \max_i(-u_i)$. Every child is in case (A) or (B), where $-u_i \ge -y_i$, so $u \ge \max_i(-y_i) = x$.

- If moreover $x \le \alpha$: case (B) would need $`-y_i > \alpha_i \ge \alpha \ge x`$, which is impossible since $-y_i \le x$. So every child is in case (A), alpha never rises, every candidate is at most $\alpha$, and $x \le u \le \alpha$.
- If $`\alpha < x < \beta`$: every candidate is at most $\max(\alpha, x) = x$, by the same reasoning as in the case $x \ge \beta$, so $u \le x$. Together with $u \ge x$, this gives $u = x$. $\square$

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
