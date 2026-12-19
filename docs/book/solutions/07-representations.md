# Solutions to chapter 7: Representations and features

The pen-and-paper and code exercises of [chapter 7](../07-representations.md). The check-yourself answers are in the chapter, under each question.

## Exercise 7.7

(a) The first pass lands on $(5, 4)$, a free point on the empty board: no bounce, the first player's move ends. The second player then passes from $(5, 4)$ to $(4, 4)$, also free: no bounce. The first player passes from $(4, 4)$ to $(4, 5)$, the kick-off point, which is touched (the first segment ends there): it **bounces**, and the first player must pass again.

(b) Each of the three points is an inner point ($c_0 = 8$) with two drawn segments: $(4, 5)$ has the segments to $(5, 4)$ and to $(4, 4)$; $(5, 4)$ those to $(4, 5)$ and $(4, 4)$; $(4, 4)$ those to $(5, 4)$ and $(4, 5)$. So $v = 8 - 2 = 6$ at all three, and 8 at every other inner point. Handshake: $\sum c_0 - \sum v = 3 \times 2 = 6 = 2 \times 3$ segments.

(c) Every count $e_s(u)$ is even (2 or 0), so the parity rule finds no odd point: this is the exception of [section 7.3.2](../07-representations.md#732-the-mathematics-degrees-a-handshake-count-and-what-is-lost), a ball back on the kick-off point. The line is closed (a triangle), its two ends coincide, and the matrix cannot say where the ball is.

(d) No. Every other point has its empty-board value, so no drawn segment touches it; any drawing with this matrix uses only segments between the three points $(4, 5)$, $(5, 4)$, $(4, 4)$. Those three are pairwise neighbours, so there are exactly three possible segments (one diagonal, one horizontal, one vertical). Each point needs two segments, so $2 \times 3 / 2 = 3$ segments are needed: all three. The drawing is unique. (The matrix still does not say whose turn it is or that the mover is in the middle of a move.)

## Exercise 7.8

(a) With the formula $(d + 2) h + 1$ for the network plus four seal states times (inputs of the linear part + 1):

- B64: $d = 303$, $h = 64$: $305 \times 64 + 1 = 19\,521$, plus $4 \times (2 + 1) = 12$: **19 533** parameters.
- C128: $d = 305$, $h = 128$: $307 \times 128 + 1 = 39\,297$, plus $4 \times (4 + 1) = 20$: **39 317** parameters.

(b) Per training game: $19\,533 / 10\,964 = 1.78$ for B64 and $39\,317 / 10\,964 = 3.59$ for C128 (against 0.25 for the 15-feature network at 128 units, `worked.py` example 7.2).

(c) The about 40 rows of a game share one label, the game's result, and most of their drawn lines. The label is the only information about the result, and it is drawn once per game; so a model can fit a game's rows by recognising the game. The number of independent results is the number of games, which is why the comparisons split and resample by game ([section 4.5.2](../04-supervised-learning.md#452-the-mathematics-held-out-estimates-cross-validation-and-leakage)).

## Exercise 7.9

(a) Let the goal be open and take a shortest path in passes, of $\delta$ passes. It visits $\delta - 1$ field points between the ball and the goal (the ball's own point is not a stop, and the last pass enters the goal, which costs nothing). Its cost in moves is the number of those points that are free, at most $\delta - 1$. $\mu$ is the least cost over all paths, so $\mu \le \delta - 1$. Since $\delta \ge 1$, $r = \mu / \delta \le (\delta - 1)/\delta < 1$, and $r \ge 0$ because $\mu \ge 0$.

(b) The path up the middle reaches row 0 on a post, $(3, 0)$ or $(5, 0)$. A post is a side point, occupied from the start, so the ball bounces there and passes into the goal at no cost; only the free points of rows 4, 3, 2 and 1 are stops: $\mu = 4$. If the posts were free points, the last field point before the goal (a post or the middle of the goal line, the only points from which a pass enters the goal) would be free on every path, a fifth stop: $\mu = 5$. That needs one more check, that no path saves a stop before that last point. A path must land at least once in each of rows 4, 3, 2 and 1 (a pass changes $y$ by at most 1), and there only the side points $x = 0$ and $x = 8$ bounce. A path that never lands on one of them pays a stop in each of the four rows. One that does must first land on the free columns between the centre and that side (three stops going out to $x = 0$ or $x = 8$) and, since no pass runs along the goal line outside the goal, land on a free point again on the way back to a post or the middle. Either way at least four stops come before the last field point. The 0-1 search of section 7.5.2, run on the empty board with the posts counted as free, confirms $\mu = 5$, which the path up the middle attains.

(c) Empty board: $r = 4/6 = 0.6667$, $q = 4/65 = 0.0615$ (`worked.py` example 7.5). Running example, the bot's own goal: $\mu = 0$, so $r = 0/6 = 0$ and $q = 0/14 = 0$: a bounce route to the bot's own goal exists in the relaxed graph, which is exactly the danger of the position.

## Exercise 7.10

(a) Suppose $a\mu + bN + c = \mu/N$ at the four points. At $(\mu, N) = (0, 1)$: $b + c = 0$. At $(0, 2)$: $2b + c = 0$. Subtracting, $b = 0$, so $c = 0$. At $(1, 1)$: $a = 1$. At $(1, 2)$: $a = 1/2$. Contradiction: no such $a, b, c$ exist. A linear model cannot represent the ratio, nor any product of two inputs.

(b) Through the $q$ term, $\partial z / \partial \mu = w_q / N_{\text{free}}$: at $N_{\text{free}} = 40$, $4.0881 / 40 = 0.1022$; at 20, $0.2044$: twice as much logit when half as many free points are left. With the model's own weight on $\mu_{\text{own}}$, $-0.1231$, the total effect is $-0.0209$ at 40 and $+0.0813$ at 20.

(c) Since $N_{\text{free}}$ is the move number in this data, $q$ hands the linear model a product of distance and time that it cannot form from $\mu$ and a clock separately (part a). A network with hidden units can approximate such interactions from its inputs; and the network on the set with $\mu/\delta$, which has no clock at all, was level with the one on $q$. So the gain of $q$ appears in the linear model and vanishes in the network.

## Exercise 7.11

| Rule | Quantity | Threshold | Value | Verdict |
|---|---|---|---|---|
| 1. holds (network) | upper end of $\mathrm{LL}(NQ128) - \mathrm{LL}(A128)$ | $\le 0.00283$ | 0.00290 | no, narrowly |
| 2. holds (linear) | upper end of $\mathrm{LL}(\text{linear-NQ}) - \mathrm{LL}(\text{linear-A})$ | $\le 0.00283$ | 0.00050 | holds |
| 3. the 21 add | upper end of $\mathrm{LL}(AQ128) - \mathrm{LL}(A128)$ | $< 0$ | −0.00308 | adds |
| 4. the reading (network) | interval of $\mathrm{LL}(NQ128) - \mathrm{LL}(NB128)$ | contains 0? | −0.00063 to +0.00129 | level |
| 4. the reading (linear, reported) | interval of $\mathrm{LL}(\text{linear-NQ}) - \mathrm{LL}(\text{linear-NB})$ | below 0? | −0.00362 to −0.00100 | $\mu/N_{\text{free}}$ better |

The gain of the 21: $0.00422 / 0.00849 = 0.50$ of the linear-to-network gap; at about 110 Elo per gap, about 55 Elo. Why this is not a measurement: (1) the exchange rate comes from one pair of models (the linear model and the network), and the 110 Elo itself has an interval; (2) log-loss averages over all positions while a search needs the order of close alternatives, and the chapter shows offline and in-play results parting (the linear models on the new features matched or beat the linear model on the 15 offline, yet their bots played 78 and 95 Elo below the first linear learned evaluation); (3) the test is off-policy: a bot on the new features would play other positions.

## Exercise 7.12

It needs the library built at the book pin (`cabal build lib:paper-soccer`, [Appendix E](../appendix-e-running-the-code.md#e6-building-the-engine)). Start `cabal repl -v0 lib:paper-soccer` in the repository and type the first lines of the session of [section 4.2.3](../04-supervised-learning.md#423-case-study-the-running-example-under-the-first-linear-learned-evaluation) up to the definitions of `p`, `ms` and `safe` (the imports of `Board`, `Bitboard as B` and `Ladder as L`, `toks`, `dir`, `at`, `p`, `ms`, `safe`), then:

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

Reading it: the matrix is Figure 7.1's, row by row; $626 - 330 = 296 = 2 \times 148$. On the empty board $\kappa = 5, 5$, $\mu = 4, 4$, $\delta = 6, 6$ and 65 free points (all reachable). In the running example the bot's own goal has $\kappa = 5$, $\mu = 0$, $\delta = 6$, the attacked goal is sealed (zeros), and 14 free points remain, all reachable. Of the 134 moves that do not end the game, the 15 safe ones all leave the owner $\mu = 1$ and the 119 others $\mu = 0$; the owner's pass distance is 3 to 6 after the safe moves and 1 to 6 after the others (`worked.py` example 7.6).

## Exercise 7.13

In the temporary copy, `python3 gen.py` prints the three matrices and writes SVG and HTML files there (not in the repository); `python3 count.py` takes about a second. The relevant lines:

```text
Position 1: 12 segments, ball at x=3, y=0
  check: empty-board sum - this sum = 24 = 2 x 12 segments
Position 2: 30 segments, ball at x=1, y=8
  check: empty-board sum - this sum = 60 = 2 x 30 segments
Position 3: 57 segments, ball at x=1, y=0
  check: empty-board sum - this sum = 114 = 2 x 57 segments
Position 1: candidate segments 21, segment sets with this matrix: 32; odd-degree nodes [(3, 0), (4, 5)]
   connected through the kick-off point (reachable in play): 32
Position 2: candidate segments 48, segment sets with this matrix: 342; odd-degree nodes [(1, 8), (4, 5)]
   connected through the kick-off point (reachable in play): 336
Position 3: candidate segments 84, segment sets with this matrix: 5540; odd-degree nodes [(1, 0), (4, 5)]
   connected through the kick-off point (reachable in play): 5540
```

The handshake count holds in all three ($24 = 2 \times 12$, $60 = 2 \times 30$, $114 = 2 \times 57$). The odd points are always the kick-off point $(4, 5)$ and the ball. The counts of drawings are those of [section 7.3.2](../07-representations.md#732-the-mathematics-degrees-a-handshake-count-and-what-is-lost): 32, 342, 5,540, of which 32, 336, 5,540 are reachable in play. In position 3 the ball is at $(1, 0)$ and the matrix there shows 0: no pass is left, the player to pass is stuck (the random walk stopped after 57 passes for that reason).

## Exercise 7.14

A solution, written for this exercise and not from the repository (illustration). Run it from the repository's root; it needs Python 3 only and takes well under a second:

```python
import json
r = json.load(open(".ai/specs/research/2026-12-13-relative-distance-m-over-n/out/report.json"))
for name, m in sorted(r["models"].items(), key=lambda kv: kv[1]["test"]):
    print(f"{name:12s} {m['test']:.5f}")
c = r["calibration"]
delta = c["diff"] / 3
print(f"gap {c['diff']:.5f} ({c['low']:.5f} to {c['high']:.5f}), margin {delta:.5f}")
p = r["primary"]
for key, rule in (("N128-A128", "hold"), ("linear-N-linear-A", "hold"), ("AN128-A128", "add")):
    d = p[key]
    ok = d["high"] <= delta if rule == "hold" else d["high"] < 0
    print(f"{key:18s} {d['diff']:+.5f} ({d['low']:+.5f} to {d['high']:+.5f}) {rule}: {'yes' if ok else 'no'}")
```

It prints the 23 models from best to worst test log-loss (`AQ128` 0.62787 first, `hand-NQ` 0.73182 last; `A128` 0.63209, `linear-A` 0.64079), then:

```text
gap 0.00849 (0.00582 to 0.01112), margin 0.00283
N128-A128          +0.00071 (-0.00173 to +0.00304) hold: no
linear-N-linear-A  +0.00077 (-0.00169 to +0.00317) hold: no
AN128-A128         -0.00419 (-0.00538 to -0.00304) add: yes
```

The verdicts match the note's verdicts 1–3 of [section 7.5.3](../07-representations.md#753-case-study-six-features-in-place-of-fifteen-2026-12-12): the six do not hold (narrowly, network and linear), and added to the 15 they help. (The file of the later note carries the earlier note's predictions unchanged, since both use the same cache and calibration; its `primary` entries are those of the move-feature experiment.)

## Proof: the 0-1 search and the lower bound (section 7.5.2)

**A point's layer is its least cost.** Write $\text{cost}(u)$ for the least cost of a path from the ball to $u$ in the graph of section 7.5.2.

- *Every point placed in layer $c$ has a path of cost $c$.* By construction: a point of layer 0 is reached from the ball by bounces, which cost 0; a point that enters layer $c$ is either a free point one step from a point of layer $c - 1$ (one more stop) or a point reached from such a free point by bounces (no more stops). So $\text{cost}(u) \le$ the layer of $u$.
- *A point of least cost $c$ is in a layer $\le c$.* By induction on $c$. For $c = 0$ a cheapest path uses bounces only, so it never leaves layer 0. For $c \ge 1$ take a cheapest path to $u$ and let $w$ be the last free point on it, its $c$-th stop. The part of the path before $w$ costs $c - 1$, so its last point $v$ has $\text{cost}(v) \le c - 1$ and, by induction, lies in a layer $\le c - 1$. Then $w$, a free neighbour of $v$, is in a layer $\le c$; and from $w$ to $u$ the path only bounces, so closing $w$'s layer under bounces reaches $u$.

Together the layer of $u$ is at least and at most $\text{cost}(u)$.

**Why $\mu$ is a lower bound.** Take any sequence of passes that brings the ball from its point into goal $g$, as real play would.

1. Every pass uses a segment that is undrawn when it is played, hence undrawn in $s$, and allowed by the geometry: the route is a walk in the graph of section 7.5.2, which ends at its first step into the goal.
2. Only the ball draws segments, so a point that is free in $s$ is still free when the ball first lands on it, and the move ends there: the route's real stops are at least the number of distinct points free in $s$ that it visits after leaving its start. (Later visits bounce, because the first one touched the point; that is the self-blocking $\mu$ ignores.)
3. Cut the loops out of the walk: whenever it returns to a point, drop the part between the two visits. What remains is a path from the ball into $g$ that visits only points the walk visits, so its cost, the number of its points free in $s$, is at most the number in step 2.
4. $\mu_g(s)$ is the least cost of any such path, so $\mu_g(s) \le$ the route's real stops before the goal.

In particular a route that scores within the current move has no stop before the goal, so it can exist only if $\mu_g(s) = 0$.
