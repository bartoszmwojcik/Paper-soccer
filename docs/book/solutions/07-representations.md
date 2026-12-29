# Solutions to chapter 7: Representations and features

The pen-and-paper and code exercises of [chapter 7](../07-representations.md). The check-yourself answers are in the chapter, under each question.

## Exercise 7.3

(a) Each of the three points is an inner point ($c_0 = 8$) with two drawn segments: $(4, 5)$ has the segments to $(5, 4)$ and to $(4, 4)$; $(5, 4)$ those to $(4, 5)$ and $(4, 4)$; $(4, 4)$ those to $(5, 4)$ and $(4, 5)$. So $v = 8 - 2 = 6$ at all three, and every other point keeps its empty-board value. Handshake: $\sum c_0 - \sum v = 3 \times 2 = 6 = 2 \times 3$ segments.

(b) Every count $e_s(u)$ is even (2 or 0), so the parity rule finds no odd point: this is the exception of [section 7.3.2](../07-representations.md#732-the-mathematics-degrees-a-handshake-count-and-what-is-lost), a ball back on the kick-off point. The line is closed (a triangle), its two ends coincide, and the matrix cannot say where the ball is.

(c) No. Every other point has its empty-board value, so no drawn segment touches it; any drawing with this matrix uses only segments between the three points $(4, 5)$, $(5, 4)$, $(4, 4)$. Those three are pairwise neighbours, so there are exactly three possible segments (one diagonal, one horizontal, one vertical). Each point needs two segments, so $2 \times 3 / 2 = 3$ segments are needed: all three. The drawing is unique. (The matrix still does not say whose turn it is, nor, as (b) showed, where the ball is.)

## Exercise 7.4

(a) Suppose $a\mu + bN + c = \mu/N$ at the four points. At $(\mu, N) = (0, 1)$: $b + c = 0$. At $(0, 2)$: $2b + c = 0$. Subtracting, $b = 0$, so $c = 0$. At $(1, 1)$: $a = 1$. At $(1, 2)$: $a = 1/2$. Contradiction: no such $a, b, c$ exist. A linear model cannot represent the ratio, nor any product of two inputs.

(b) The model's logit has the terms $`4.0881\, \mu_{\text{own}}/N_{\text{free}} - 0.1231\, \mu_{\text{own}}`$, and no other term contains $\mu_{\text{own}}$, so ([A.3](../appendix-a-mathematics.md#a3-partial-derivatives-and-gradients))

$$
\frac{\partial z}{\partial \mu_{\text{own}}} = \frac{4.0881}{N_{\text{free}}} - 0.1231.
$$

It is zero at $N_{\text{free}} = 4.0881 / 0.1231 = 33.2$. With $N_{\text{free}} + \text{ply} \approx 60$, that is about ply $60 - 33 = 27$, the 27th counted move of a game. Before it ($`N_{\text{free}} > 33`$, early in the game) the effect is negative but small: at $N_{\text{free}} = 60$ it is $-0.0550$, so a ball one move further from the side to move's own goal lowers its predicted chance very slightly. After it the effect is positive and grows: $+0.0813$ at 20 and $+0.1689$ at 14. Late in a game, distance from one's own goal counts more and more *for* the side to move. In effect the model has a weight on $\mu_{\text{own}}$ that depends on the clock, which is what a linear model on $\mu$ and the move number cannot have (part a).

(c) Since $N_{\text{free}}$ is the move number in this data, $q$ hands the linear model a product of distance and time that it cannot form from $\mu$ and a clock separately (part a). A network with hidden units can approximate such interactions from its inputs; and the network on the set with $\mu/\delta$, which has no clock at all, was level with the one on $q$. So the gain of $q$ appears in the linear model and vanishes in the network.

## Exercise 7.5

(a) The mirror moves the value at point $\mathrm{mir}(i)$ to point $i$: $v_{\mathrm{mir}(s)}(i) = v_s(\mathrm{mir}(i))$. So

```math
\bar z(s) = \tfrac12\big(z(s) + z(\mathrm{mir}(s))\big) = \tfrac12 \sum_i w_i\, v_s(i) + \tfrac12 \sum_i w_i\, v_s(\mathrm{mir}(i)) + b.
```

In the second sum put $j = \mathrm{mir}(i)$; since $\mathrm{mir}$ is its own inverse, $i = \mathrm{mir}(j)$, and as $i$ runs over all 99 points so does $j$. The sum becomes $`\sum_j w_{\mathrm{mir}(j)}\, v_s(j)`$, and

```math
\bar z(s) = \sum_i \tfrac12 \big(w_i + w_{\mathrm{mir}(i)}\big)\, v_s(i) + b = \sum_i \bar w_i\, v_s(i) + b,
```

a linear model with weights $\bar w_i$ and the same bias.

(b) The averaged weights are symmetric: $\bar w_{\mathrm{mir}(i)} = \bar w_i$. Group the points into mirror pairs $`\{i, \mathrm{mir}(i)\}`$ with $i \ne \mathrm{mir}(i)$, and the points with $\mathrm{mir}(i) = i$, those of the middle column $x = 4$. A pair contributes $`\bar w_i\,(v_s(i) + v_s(\mathrm{mir}(i)))`$, a middle point $`\bar w_i\, v_s(i)`$. So $\bar z$ is a linear model on the pair sums and the middle values, each of which is mirror-invariant. The board has 11 rows ($y = 0, \dots, 10$) of 9 points ($x = 0, \dots, 8$); in each row $x = 0, 1, 2, 3$ pair with $8, 7, 6, 5$, and $x = 4$ is alone. That gives $11 \times (4 + 1) = 55$ invariant inputs instead of 99.

(c) For a linear model the two remedies coincide: averaging a model on the raw matrix gives exactly a model on the 55 invariant inputs, and every linear model on those inputs is the average of some model on the matrix (take $w_i = \bar w_i$). Building the invariant inputs first is the better way to get there, since it halves the number of weights to learn, so the 11 000 games are spread over 56 parameters instead of 100.

For a network it does not hold. The averaged network $\tfrac12(z(s) + z(\mathrm{mir}(s)))$ is invariant, but it is not, in general, a function of the 55 invariants: the ReLU does not commute with the averaging. Take two hidden units with weights $+1$ on point $i$ and $-1$ on point $\mathrm{mir}(i)$, and the reverse, with equal output weights. Their averaged output is proportional to $\mathrm{ReLU}(v_i - v_{\mathrm{mir}(i)}) + \mathrm{ReLU}(v_{\mathrm{mir}(i)} - v_i) = \lvert v_i - v_{\mathrm{mir}(i)} \rvert$: it is unchanged by the mirror, yet no function of the sum $v_i + v_{\mathrm{mir}(i)}$ can compute it (the pairs of values 2, 8 and 5, 5 have the same sum and different differences). Averaging still forces invariance, but a network on the matrix keeps all its parameters to learn; the invariant inputs would also throw away what $\lvert v_i - v_{\mathrm{mir}(i)} \rvert$ tells. Which is better is a question for data.

## Exercise 7.6

(a) Take an unsafe move: after it, the owner has a move that scores, that is a sequence of passes that brings the ball into the goal it attacks within its next move. Within one move the ball stops on no free point before the goal: every landing before the last pass is a bounce. By the lower bound of section 7.5.2 (proved [below](#proof-the-0-1-search-and-the-lower-bound-section-752)), any real route needs at least $\mu$ stops before the goal, so this route's 0 stops give $\mu \le 0$, and since $\mu \ge 0$, $\mu = 0$. So "unsafe implies $\mu = 0$" is a theorem, and nothing had to be run to know it: all 119 unsafe moves must show $\mu = 0$.

The other half, "safe implies $\mu \ge 1$" (here, all 15 safe moves show $\mu = 1$), is not implied by anything: $\mu$ ignores that a chain uses up its own segments, so a route can exist in the relaxed graph and be blocked in reality. It is an empirical finding about this position. A single safe move with $\mu = 0$, a bounce route to the goal that the owner cannot actually follow, would have broken it. Only that half carries information that the search's threat check does not already guarantee.

(b) It needs the library built at the book pin (`cabal build lib:paper-soccer`, [Appendix E](../appendix-e-running-the-code.md#e6-building-the-engine)). Start `cabal repl -v0 lib:paper-soccer` in the repository and type the first lines of the session of [section 4.2.3](../04-supervised-learning.md#423-case-study-the-running-example-under-the-first-linear-learned-evaluation) up to the definitions of `p`, `ms` and `safe` (the imports of `Board`, `Bitboard as B` and `Ladder as L`, `toks`, `dir`, `at`, `p`, `ms`, `safe`), then:

```text
import qualified PaperSoccer.MoveFeatures as MF
import qualified Data.List
let tally xs = map (\g -> (head g, length g)) (Data.List.group (Data.List.sort xs))
let e = at 0
B.nodeMatrix p
(sum (B.nodeMatrix e), sum (B.nodeMatrix p))
MF.moveRow e
MF.moveRow p
let open = [(m, q) | (m, q) <- ms, B.ending q == Nothing]
length open
tally [MF.moveRow q !! 3 | (m, q) <- open, m `elem` safe]
tally [MF.moveRow q !! 3 | (m, q) <- open, not (m `elem` safe)]
tally [MF.moveRow q !! 5 | (m, q) <- open, m `elem` safe]
tally [MF.moveRow q !! 5 | (m, q) <- open, not (m `elem` safe)]
```

`MF.moveRow q` lists, for the side to move in `q`: $\kappa$ capped at 5 for the own and the attacked goal, $\mu$ for both, $\delta$ (uncapped) for both, the reachable free points and the free field points. After a bot move the owner is to move, so element 3 is the owner's $\mu$ and element 5 its $\delta$ to the goal it attacks. Besides warnings, the session prints (5 seconds on a laptop):

```text
[1,1,1,2,4,2,1,1,1,1,2,0,2,0,0,0,4,1,1,2,2,0,0,0,0,2,1,1,4,2,0,0,2,4,2,1,3,6,2,2,0,2,6,4,3,3,8,7,2,3,4,4,4,1,3,8,4,2,2,8,8,4,1,3,8,4,4,2,6,6,8,3,3,8,6,4,4,2,4,8,3,3,8,8,6,8,8,6,8,3,1,3,3,6,8,6,3,3,1]
(626,330)
[5,5,4,4,6,6,65,65]
[5,0,0,0,6,0,14,14]
134
[(1,15)]
[(0,119)]
[(3,3),(4,4),(5,7),(6,1)]
[(1,2),(2,9),(3,4),(4,2),(5,87),(6,15)]
```

The output above was recorded at the book pin when the exercise was first written; it was not re-run when the exercise was rewritten (no Haskell source has changed since the pin). The session also prints the move-feature rows, which section 7.5.2 quotes, and the pass distances.

Reading it: the matrix is Figure 7.1's, row by row; $626 - 330 = 296 = 2 \times 148$, the handshake count of 148 drawn segments. On the empty board $\kappa = 5, 5$, $\mu = 4, 4$, $\delta = 6, 6$ and 65 free points (all reachable). In the running example the bot's own goal has $\kappa = 5$, $\mu = 0$, $\delta = 6$, the attacked goal is sealed (zeros), and 14 free points remain, all reachable. Of the 134 moves that do not end the game, the 15 safe ones all leave the owner $\mu = 1$ and the 119 others $\mu = 0$; the owner's pass distance is 3 to 6 after the safe moves and 1 to 6 after the others (`worked.py` example 7.6).

So the empirical half holds: no safe move leaves the owner a relaxed bounce route. In this position the relaxation lost nothing that mattered, which one position cannot show in general.

## Proof: the 0-1 search and the lower bound (section 7.5.2)

**A point's layer is its least cost.** Write $\text{cost}(u)$ for the least cost of a path from the ball to $u$ in the graph of section 7.5.2.

- *Every point placed in layer* $`c`$ *has a path of cost* $`c`$. By construction: a point of layer 0 is reached from the ball by bounces, which cost 0; a point that enters layer $`c`$ is either a free point one step from a point of layer $c - 1$ (one more stop) or a point reached from such a free point by bounces (no more stops). So $\text{cost}(u) \le$ the layer of $u$.
- *A point of least cost $`c`$ is in a layer $`\le c`$.* By induction on $c$. For $c = 0$ a cheapest path uses bounces only, so it never leaves layer 0. For $c \ge 1$ take a cheapest path to $u$ and let $w$ be the last free point on it, its $c$-th stop. The part of the path before $w$ costs $c - 1$, so its last point $v$ has $\text{cost}(v) \le c - 1$ and, by induction, lies in a layer $\le c - 1$. Then $w$, a free neighbour of $v$, is in a layer $\le c$; and from $w$ to $u$ the path only bounces, so closing $w$'s layer under bounces reaches $u$.

Together the layer of $u$ is at least and at most $\text{cost}(u)$.

**Why $\mu$ is a lower bound.** Take any sequence of passes that brings the ball from its point into goal $g$, as real play would.

1. Every pass uses a segment that is undrawn when it is played, hence undrawn in $s$, and allowed by the geometry: the route is a walk in the graph of section 7.5.2, which ends at its first step into the goal.
2. Only the ball draws segments, so a point that is free in $s$ is still free when the ball first lands on it, and the move ends there: the route's real stops are at least the number of distinct points free in $s$ that it visits after leaving its start. (Later visits bounce, because the first one touched the point; that is the self-blocking $\mu$ ignores.)
3. Cut the loops out of the walk: whenever it returns to a point, drop the part between the two visits. What remains is a path from the ball into $g$ that visits only points the walk visits, so its cost, the number of its points free in $s$, is at most the number in step 2.
4. $\mu_g(s)$ is the least cost of any such path, so $\mu_g(s) \le$ the route's real stops before the goal.

In particular a route that scores within the current move has no stop before the goal, so it can exist only if $\mu_g(s) = 0$.
