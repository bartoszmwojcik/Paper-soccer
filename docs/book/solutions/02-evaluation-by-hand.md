# Solutions to chapter 2

Solutions to the pen-and-paper and code exercises of [chapter 2](../02-evaluation-by-hand.md). The check-yourself answers are in the chapter, under each question.

## Exercise 2.2

**1. The logistic as a sigmoid, and its slope.** Since $10 = e^{\ln 10}$, we have $10^{-f/K} = e^{-f \ln 10 / K}$ ([Appendix A.1](../appendix-a-mathematics.md#a1-logarithms-and-exponentials)). So

$$
p(f) = \frac{1}{1 + e^{-f \ln 10 / K}} = \sigma(a f), \qquad a = \frac{\ln 10}{K}.
$$

The sigmoid's derivative is $\sigma'(z) = \sigma(z)\bigl(1 - \sigma(z)\bigr)$ ([Appendix A.2](../appendix-a-mathematics.md#a2-derivatives-and-the-chain-rule)). By the chain rule, with the inner function $z = af$ whose derivative is $a$,

```math
\frac{dp}{df} = a\,\sigma'(af) = a\,\sigma(af)\bigl(1 - \sigma(af)\bigr) = a\,p(1 - p).
```

Completing the square, $p(1 - p) = p - p^2 = \tfrac14 - (p - \tfrac12)^2$, which is largest, $\tfrac14$, exactly when $p = \tfrac12$. Since $p(f)$ is strictly increasing with $p(0) = \tfrac12$, that happens only at $f = 0$, where $dp/df = a/4 = \ln 10 / (4K)$. At $K = 6000$, $a = 2.303 / 6000 = 3.84 \times 10^{-4}$ and the largest slope is $9.6 \times 10^{-5}$ per point of score.

**2. The gradient of $Q$.** $Q$ is a sum of terms $(r_i - p_i)^2$, and only $p_i$ depends on the weights, through $`f_i = \mathbf{w}^\top\mathbf{x}_i = \sum_k w_k x_{ik}`$, whose partial derivative with respect to $w_j$ is $x_{ij}$ ([Appendix A.3](../appendix-a-mathematics.md#a3-partial-derivatives-and-gradients)). The chain rule, applied twice, gives

```math
\frac{\partial}{\partial w_j} (r_i - p_i)^2 = 2 (r_i - p_i) \cdot \Bigl(-\frac{\partial p_i}{\partial w_j}\Bigr) = -2 (r_i - p_i) \cdot \frac{dp}{df}(f_i) \cdot x_{ij} = -2a\,(r_i - p_i)\,p_i(1 - p_i)\,x_{ij}.
```

Averaging over the $m$ positions,

```math
\frac{\partial Q}{\partial w_j} = -\frac{2a}{m} \sum_{i=1}^m (r_i - p_i)\, p_i (1 - p_i)\, x_{ij}.
```

So position $i$ pulls on weight $j$ in proportion to its feature $x_{ij}$ and to the factor $`(r_i - p_i)\,p_i(1 - p_i)`$: its error, damped by the slope of the logistic at its score.

**3. Three positions at $K = 6000$.**

| Position | $f$ | $r$ | $p = p(f)$ | Error $r - p$ | $p(1 - p)$ | Factor $`(r - p)\,p(1 - p)`$ |
|---|---|---|---|---|---|---|
| the running example | −475 | 0 | 0.4546 | −0.4546 | 0.2479 | −0.1127 |
| after `N SW` | 2003 | 1 | 0.6832 | +0.3168 | 0.2164 | +0.0686 |
| imagined | −6000 | 1 | 0.0909 | +0.9091 | 0.0826 | +0.0751 |

The first two values of $p$ are those of section 2.6.2. For the third, $p(-6000) = 1/(1 + 10^{6000/6000}) = 1/(1 + 10) = 0.0909$.

*Relative to its error*, each position pulls with weight $p(1 - p)$, the last column divided by the error column: 0.248 for the running example, 0.216 after `N SW`, and only 0.083 for the imagined position. **The running example, scored near 0, pulls hardest per unit of error; the imagined position, scored far from 0, pulls least**, three times less than the running example. In absolute terms the imagined position's prediction is wrong by 0.909, almost three times the 0.317 of the position after `N SW`, yet it pulls about as hard (0.075 against 0.069).

**The weakness.** Squared error almost ignores *confident* mistakes: once a score is far from 0, the logistic is flat, $p(1 - p)$ is small, and moving the weights hardly changes the prediction, so the fit has little reason to correct it, however wrong it is. But a position scored −6000 that its side to move went on to win is exactly the kind the evaluation most needs to learn from. [Chapter 4](../04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient) shows that the log-loss has gradient factor $p - r$, without the $p(1 - p)$, so confident mistakes pull hardest there.

## Exercise 2.3

The graph now has the edges $`s`$-$`a`$, $`s`$-$`c`$, $`s`$-$`e`$, $`a`$-$`b`$, $`c`$-$`b`$, $`a`$-$`d`$, $`e`$-$`d`$, $`b`$-$`t`$ and $`d`$-$`t`$.

**1. Augmenting paths.**

- *Round 1.* As given, the first search finds $`s`$-$`a`$-$`b`$-$`t`$. Push one unit: flow $`s \to a \to b \to t`$.
- *Round 2.* Breadth-first search in the residual graph from $s$. The edge $`s`$-$`a`$ carries flow away from $`s`$, so it cannot be crossed from $`s`$; the first layer is $`\{c, e\}`$. From $c$: $b$. From $e$: $d$. That is layer 2, $`\{b, d\}`$. From $d$, the edge $`d`$-$`t`$ carries no flow, so $`t`$ is reached at layer 3. (From $b$, the edge $`b`$-$`t`$ carries flow towards $t$ and is closed; $b$ could reach $a$ by cancelling $a \to b$, but that path to $t$, $`s`$-$`c`$-$`b`$-$`a`$-$`d`$-$`t`$, has 5 edges, and breadth-first search finds the 3-edge one first.) **Second path: $`s`$-$`e`$-$`d`$-$`t`$.** Push one unit.
- *Round 3.* The flow is now $s \to a \to b \to t$ and $s \to e \to d \to t$. From $s$, only $`s`$-$`c`$ can be crossed ($`s`$-$`a`$ and $`s`$-$`e`$ carry flow away from $s$). From $c$: $b$. From $b$: $`b`$-$`t`$ is used; $a$ by crossing $`a`$-$`b`$ backwards, cancelling flow. From $a$: $d$ along the unused $`a`$-$`d`$ ($s$ is already reached). From $d$: $`d`$-$`t`$ is used; $e$ by crossing $`e`$-$`d`$ backwards. From $e$: only $s$, already reached. The search stops without reaching $t$: **no augmenting path is left.**

So $\kappa = 2$, with the two edge-disjoint paths $`s`$-$`a`$-$`b`$-$`t`$ and $`s`$-$`e`$-$`d`$-$`t`$.

**2. The cut from the last search.** The last search reached $`\{s, c, b, a, d, e\}`$: every point but $t$. The edges of the graph that leave this set are $`b`$-$`t`$ and $`d`$-$`t`$, two edges. Removing them leaves $t$ with no edge at all, so they form a cut, of size $2 = \kappa$. A cut of size $\kappa$ and $\kappa$ edge-disjoint paths prove each other optimal (Menger's theorem, section 2.5.2): no third path exists, and no cut of one edge does.

Compare the worked example of Figure 2.2, where the last search could not leave $s$ and the cut was $`\{s\text{-}a, s\text{-}c\}`$, at the ball. Here the residual graph lets the search go all the way to the goal's doorstep, and the cut it reads off is there.

**3. The bottleneck.** The bottleneck is **at the goal**: $t$ has only two edges, $`b`$-$`t`$ and $`d`$-$`t`$, and every path must end with one of them. More open edges at $s$ cannot raise $\kappa$, since $\kappa$ is the size of the *smallest* cut and the cut $`\{b\text{-}t, d\text{-}t\}`$ stays whatever happens near the ball; indeed the new edge $`s`$-$`e`$ left $\kappa$ at 2, as in Figure 2.2. It only changed *where* the smallest cut is: without $e$, both $`\{s\text{-}a, s\text{-}c\}`$ and $`\{b\text{-}t, d\text{-}t\}`$ were cuts of size 2; with it, only the second is.

Sealing this goal would take drawing the two segments $`b`$-$`t`$ and $`d`$-$`t`$. But a segment is drawn only by passing the ball along it, and a pass along $`b`$-$`t`$ enters the goal. So $\kappa$ is a measure of how narrow the way to the goal is, not a count of the moves needed to close it, as section 2.5.2 warns.

## Exercise 2.4

Both goals are sealed, so no pass can enter a goal (there is no open edge into one from the ball's region), and a game can end only by a player being stuck. Recall that a move ends exactly when the ball lands on a point that was free before the pass, and that the fresh points of the region are the free points the ball can still reach.

**(a) $\phi = 0$.** Every pass of the side to move lands on an occupied point, so it bounces and must pass again. Each pass draws one segment, and there are finitely many open segments, so the chain cannot go on for ever; it can never end the move, because there is no free point to land on. Sooner or later the ball stands on a point with no open edge: the side to move is stuck and loses.

**(b) $\phi = 1$.** The side to move can always reach the fresh point. By the definition of the region (below) there is a path along open segments from the ball to it; take a shortest one, which repeats no point and so no segment. Every other point of the region is occupied, since $\phi = 1$, and no goal point is reachable, since both goals are sealed. So every pass of the path except the last lands on an occupied point and bounces, and the last lands on the fresh point and ends the move: the path is a legal move, and the question's assumption always holds. The move ends there, and the point is now touched. Points only ever become touched, never untouched, so no new fresh point can appear: the opponent faces $\phi = 0$ and, by (a), loses. The side to move wins.

**The region** is the set of field points the ball can still reach along open segments ([section 2.5.2](../02-evaluation-by-hand.md#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow), the note on parity).

**(c) $\phi = 2$.** Call the fresh points $P_1$ and $P_2$. If the side to move ends on $P_1$ and the opponent can still reach $P_2$, the opponent ends there and the first player faces $\phi = 0$ and loses: "even $\phi$ loses", as the parity rule says. But the chain that reaches $P_1$ draws segments as it goes. If those segments cut every remaining route from $P_1$ to $P_2$, the opponent's region after the move contains no fresh point, so the opponent faces $\phi = 0$ and loses: the side to move wins with $\phi$ even. A player with the wrong parity will look for exactly such a cutting move. The parity rule counts points, but the game is decided by which points stay reachable, which is why the draft specification treats the rule as a heuristic to be measured.

## Exercise 2.5

**The prediction.** The ablation of [section 2.3.3](../02-evaluation-by-hand.md#233-case-study-the-retreat-experiment-of-2026-11-28) found, at depth 4, that the guard carried most of the tactical gain: progress *with* the guard solved 40 cases, retreat *without* it only 14. So a reasonable prediction is: `ab:2`, plain alpha-beta with the progress evaluation and no guard, solves very few (chapter 0 says the plain alpha-beta bot plays the safe move in 2 of the 44); `ab-retreat:2` and `ab-guard:2` both solve about 40, and about the same number, since the guard is what they share.

**The run.** The output (the "missed" lines list the cases each bot got wrong; they are shortened here):

```text
ab:2         2 /  44 safe (5%)
  missed: owner-trap-1-148 ab2-ab4-s1-161 ab2-ab4-s3-97 … (42 cases)
ab-retreat:2  41 /  44 safe (93%)
  missed: ab2-ab4-s5-145 ab4-ab2-s6-114 mcts-ab4-s2-148
ab-guard:2  41 /  44 safe (93%)
  missed: ab2-ab4-s5-145 ab4-ab2-s6-114 mcts-ab4-s2-148
```

The progress bot without the guard plays the safe move in 2 cases, the running example (`owner-trap-1-148`) not among them. The guard with *no evaluation at all* solves 41, exactly as many as retreat with the guard, and misses the same three cases. So at depth 2 the evaluation contributes nothing to the tactical score: the guard (and the threat check at the leaves) does all of it. This matches the ablation of [section 2.3.3](../02-evaluation-by-hand.md#233-case-study-the-retreat-experiment-of-2026-11-28), where progress with the guard solved 40 cases at depth 4 and retreat without the guard 14. The project's notes (`docs/engine.md`, the two follow-ups of the retreat evaluation) identify two of the three missed cases, `ab2-ab4-s5-145` and `mcts-ab4-s2-148`, as stuck traps (`docs/engine.md`, line 221 at the pin); the guard only covers "the opponent scores next move", not "the opponent leaves us stuck".

If you have about a minute more on a 4-core machine, the same command with `ab-retreat:4 ab-guard:4 ab-trap:4 ab-phase:4 ab-access:4` prints 42, 42, 42, 41 and 41 of 44: at depth 4 too, the guard-only bot does as well as any evaluation on this suite. The evaluations differ in games, not in these one-reply traps.

## Exercise 2.6

**The prediction.** In the running example, after 148 passes, the goal the bot attacks, the top one, is sealed ([section 2.5.2](../02-evaluation-by-hand.md#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow)). The top goal is the owner's *own* goal, since the owner is the second player and attacks the bottom one. Sealing is permanent, so the only question is when it happened. Between pass 145 and pass 148 only the owner's own three-pass move was played, so there are two possibilities: the top goal was sealed already, or the owner's move sealed it, which would have been good play, since a player whose own goal is sealed can no longer concede a goal. Either way, from pass 148 on the bot can no longer score. The run decides between the two.

**The run.** GHCi prints (warnings omitted):

```text
Features {fProgress = -2, fCentre = -3, fMobility = 7, fReplyBest = 6, fReplyAverage = 22, fFewReplies = 0, fAllOwnHalf = 0, fOwnGoalDensity = 15, fTheirGoalDensity = 7, fTempo = 1}
(142,599)
[(TopGoal,(0,Nothing)),(BottomGoal,(3,Just 7))]
```

for the commands `E.features p`, `(E.score E.handWeights p, E.score E.fittedWeights p)` and `[(g, B.goalAccess 3 p g) | g <- [TopGoal, BottomGoal]]`. The top goal is `Nothing`: it was sealed already, three passes before the running example, before the owner's move. The bottom goal, which the owner attacks, is open, with at least 3 edge-disjoint paths and 7 passes away.

**1. The fitted score as a probability.** The fitted score is 599, for the owner, who is to move. At $K = 6000$:

$$
p(599) = \frac{1}{1 + 10^{-599/6000}} = \frac{1}{1 + 10^{-0.0998}} = \frac{1}{1 + 0.7946} = 0.557.
$$

The fitted evaluation gives the owner a 56% chance: a slight edge, barely better than a coin.

**2. The goal-access evaluation.** From the owner's view, the own goal (top) is sealed and the attacked goal (bottom) is open, the tier "own sealed, attacked open" of Figure 2.3: $`+S = +20\,000`$, just below a win.

**3. Which evaluation sees the danger.** Goal access does. With its own goal sealed, the owner can no longer concede a goal; it can lose only by getting stuck. The bot can no longer score, and must avoid both a goal against it and being stuck: it can win only by leaving the owner stuck. The game was already very hard for the bot before its mistake at pass 148, and goal access says so with a score just below a win.

The fitted ten-feature evaluation cannot say it, whatever its weights. Its features are local counts (the ball's row and column, the number of passes, the end points of a flood fill near the ball, the densities near each goal, the tempo), and each changes by small steps as segments are drawn. Sealing is a global, all-or-nothing property of the whole graph: one drawn segment can cut the last route to a goal, while every local count barely moves. A weighted sum of features that barely move cannot jump when a goal is sealed, so positions just before and just after sealing get almost the same score. Chapter 4 draws the consequence: its learned model keeps one weight set per seal state ([section 4.8](../04-supervised-learning.md#48-a-piecewise-model-one-weight-set-per-seal-state)), so the jump is part of the model rather than something the features must express.
