# Solutions to chapter 2

Solutions to the pen-and-paper and code exercises of [chapter 2](../02-evaluation-by-hand.md). The check-yourself answers are in the chapter, under each question.

## Exercise 2.6

**(a) The features.** The first player defends the bottom line, so $\rho(y) = 10 - y$. The ball is at $(4, 5)$.

1. Progress: $\rho(5) - (10 - \rho(5)) = 5 - 5 = 0$.
2. Centre: $-\lvert 4 - 4 \rvert = 0$.
3. Mobility: no segment is drawn and the centre is far from the sides, so all **8** passes are legal.
4. The flood fill: each of the eight neighbours is free (no segment touches it, none is on a side), so each is an end point and the fill goes no further. Their rows and $\rho$ values: $(3, 4), (4, 4), (5, 4)$ in row 4, $\rho = 6$; $(3, 5), (5, 5)$ in row 5, $\rho = 5$; $(3, 6), (4, 6), (5, 6)$ in row 6, $\rho = 4$. Best end: **6**.
5. Average end: the sum of $\rho$ is $3 \cdot 6 + 2 \cdot 5 + 3 \cdot 4 = 18 + 10 + 12 = 40$, and $\lfloor 4 \cdot 40 / 8 \rfloor = \mathbf{20}$.
6. Few ends: $\max(0, 3 - 8) = 0$.
7. All own half: the best end, 6, is not below 5, so 0.
8. and 9. Densities: no point is touched, so both are **0**.
10. Tempo: 1.

So $\mathbf{x} = (0, 0, 8, 6, 20, 0, 0, 0, 0, 1)$.

**(b) The scores.** Hand-picked: $10 \cdot 8 + 40 \cdot 6 + 6 \cdot 20 + 20 \cdot 1 = 80 + 240 + 120 + 20 = 460$. Fitted: $-114 \cdot 8 + 393 \cdot 6 - 18 \cdot 20 - 953 \cdot 1 = -912 + 2358 - 360 - 953 = 133$. (Both agree with the library: `E.score E.handWeights` and `E.score E.fittedWeights` of `B.newGame Size10x8` give 460 and 133.)

**(c) The probability.** $p(133) = 1/(1 + 10^{-133/6000}) = 1/(1 + 10^{-0.02217}) = 1/(1 + 0.9502) = 0.5128$. The fitted evaluation gives the first player a very slight edge on the empty board, about 51%: the large best-end term (+2358) nearly cancels the negative mobility (−912), average-end (−360) and tempo (−953) terms.

## Exercise 2.7

**(a)** Since $10 = e^{\ln 10}$, we have $10^{-f/K} = e^{-f \ln 10 / K}$. So

$$
p(f) = \frac{1}{1 + e^{-f \ln 10 / K}} = \sigma\!\left(\frac{f \ln 10}{K}\right).
$$

The project's logistic is the standard sigmoid of a rescaled score; [chapter 4](../04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient) uses the sigmoid directly.

**(b)** With weights $c\,\mathbf{w}$ and scale $cK$, the exponent is $-(c\,\mathbf{w})^\top \mathbf{x} / (cK) = -\mathbf{w}^\top\mathbf{x}/K$, the same as before, so every $p_i$, and therefore $E$, is unchanged.

**(c)** Write $a = \ln 10 / K$, so $p(f) = \sigma(a f)$. The sigmoid satisfies $\sigma'(z) = \sigma(z)(1 - \sigma(z))$: from $\sigma(z) = (1 + e^{-z})^{-1}$,

$$
\sigma'(z) = \frac{e^{-z}}{(1 + e^{-z})^2} = \frac{1}{1 + e^{-z}} \cdot \frac{e^{-z}}{1 + e^{-z}} = \sigma(z)\,\bigl(1 - \sigma(z)\bigr).
$$

By the chain rule, $dp/df = a\,p(1 - p)$. Since $p(1 - p) = \tfrac14 - (p - \tfrac12)^2$, the product is largest, $\tfrac14$, exactly at $p = \tfrac12$; and because $p(f)$ is strictly increasing with $p(0) = \tfrac12$, that happens only at $f = 0$; there $dp/df = a/4 = \ln 10 / (4K)$, about $9.6 \times 10^{-5}$ per point at $K = 6000$. Far from $f = 0$ the curve is flat.

What it means for the fit: by the chain rule, $\partial Q/\partial w_j = -\tfrac{2}{m}\sum_i (r_i - p_i)\, p'(f_i)\, x_{ij}$, so each position pulls on weight $j$ in proportion to its error $r_i - p_i$, its feature $x_{ij}$ and the slope $p'(f_i)$. For a given error, positions whose score is near 0 (predicted near 50%) have the largest slope, and so they pull the weights most. Positions with very large scores barely change their prediction whatever the weights do, so they hardly influence the fit, even when the prediction is confidently wrong. [Chapter 4](../04-supervised-learning.md#422-the-mathematics-the-sigmoid-the-likelihood-and-the-gradient) shows that the log-loss fixes this last weakness of the squared error.

## Exercise 2.8

**(a)** With the extra edge $c$-$t$: the source $s$ has only two edges, $s$-$a$ and $s$-$c$, so $\{s\text{-}a, s\text{-}c\}$ is a cut of size 2 and $\kappa \le 2$. Two edge-disjoint paths exist, for example $s$-$a$-$b$-$t$ and $s$-$c$-$t$ (or $s$-$a$-$d$-$t$ and $s$-$c$-$t$). So $\kappa = 2$, with the minimum cut $\{s\text{-}a, s\text{-}c\}$. The new edge does not raise $\kappa$: the bottleneck is at the source, not near the goal.

**(b)** Without $s$-$c$, the source has the single edge $s$-$a$. Removing it disconnects $s$, so $\{s\text{-}a\}$ is a cut of size 1, and any one path (say $s$-$a$-$b$-$t$) shows $\kappa \ge 1$. So $\kappa = 1$: the goal sits behind a bottleneck.

**(c)** A path that passes *through* a point arrives along one edge and leaves along another, and edge-disjoint paths never reuse an edge, so the point must have at least two open edges. A point with one open edge can therefore only be the start or the end of a path. The start is the ball and the end is a goal point; any other point with one open edge is a dead end that no path to a goal can use. This is the passability rule $\lfloor d/2 \rfloor$ for $d = 1$.

## Exercise 2.9

Both goals are sealed, so no pass can enter a goal (there is no open edge into one from the ball's region), and a game can end only by a player being stuck. Recall that a move ends exactly when the ball lands on a point that was free before the pass, and that the fresh points of the region are the free points the ball can still reach.

**(a) $\phi = 0$.** Every pass of the side to move lands on an occupied point, so it bounces and must pass again. Each pass draws one segment, and there are finitely many open segments, so the chain cannot go on for ever; it can never end the move, because there is no free point to land on. Sooner or later the ball stands on a point with no open edge: the side to move is stuck and loses.

**(b) $\phi = 1$.** The side to move can always reach the fresh point. By the definition of the region (below) there is a path along open segments from the ball to it; take a shortest one, which repeats no point and so no segment. Every other point of the region is occupied, since $\phi = 1$, and no goal point is reachable, since both goals are sealed. So every pass of the path except the last lands on an occupied point and bounces, and the last lands on the fresh point and ends the move: the path is a legal move, and the question's assumption always holds. The move ends there, and the point is now touched. Points only ever become touched, never untouched, so no new fresh point can appear: the opponent faces $\phi = 0$ and, by (a), loses. The side to move wins.

**The region** is the set of field points the ball can still reach along open segments ([section 2.5.2](../02-evaluation-by-hand.md#252-the-mathematics-reachability-edge-disjoint-paths-and-max-flow), the note on parity).

**(c) $\phi = 2$.** Call the fresh points $P_1$ and $P_2$. If the side to move ends on $P_1$ and the opponent can still reach $P_2$, the opponent ends there and the first player faces $\phi = 0$ and loses: "even $\phi$ loses", as the parity rule says. But the chain that reaches $P_1$ draws segments as it goes. If those segments cut every remaining route from $P_1$ to $P_2$, the opponent's region after the move contains no fresh point, so the opponent faces $\phi = 0$ and loses: the side to move wins with $\phi$ even. A player with the wrong parity will look for exactly such a cutting move. The parity rule counts points, but the game is decided by which points stay reachable, which is why the draft specification treats the rule as a heuristic to be measured.

## Exercise 2.10

With $T = 120$ and $\text{prog} = 4$, the ball term is $100 \cdot 4 \cdot \operatorname{clamp}(\lvert\mathcal{E}\rvert - 120, -120, 120) / 120 = \tfrac{10}{3} \operatorname{clamp}(\cdot)$:

| Drawn segments | Clamp | Ball term (first player) |
|---|---|---|
| 0 | −120 | −400 |
| 60 | −60 | −200 |
| 120 | 0 | 0 |
| 180 | 60 | 200 |
| 240 | 120 | 400 |
| 300 | 120 (clamped) | 400 |

At 60 segments the second player's progress is $-4$, so its term is $100 \cdot (-4) \cdot (-60)/120 = +200$, minus the first player's: zero-sum.

At 101 segments the clamp gives $-19$. The exact values are $100 \cdot 4 \cdot (-19)/120 = -63.33$ for the first player and $+63.33$ for the second. Rounding down gives $\lfloor -63.33 \rfloor = -64$ and $\lfloor 63.33 \rfloor = 63$: they sum to $-1$, not zero-sum. Rounding towards zero gives $-63$ and $63$, which sum to 0.

(Progress $\pm(\mathrm{length} - 2y)$ is always even on these boards, which is why the exercise uses 4 and not an odd value.)

## Exercise 2.11

The output (the "missed" lines list the cases each bot got wrong; they are shortened here):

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

## Exercise 2.12

GHCi prints (warnings omitted):

```text
((1,4),Second)
Features {fProgress = -2, fCentre = -3, fMobility = 7, fReplyBest = 6, fReplyAverage = 22, fFewReplies = 0, fAllOwnHalf = 0, fOwnGoalDensity = 15, fTheirGoalDensity = 7, fTempo = 1}
(142,599)
[(TopGoal,(0,Nothing)),(BottomGoal,(3,Just 7))]
```

for the commands `(B.ball p, B.toMove p)`, `E.features p`, `(E.score E.handWeights p, E.score E.fittedWeights p)` and `[(g, B.goalAccess 3 p g) | g <- [TopGoal, BottomGoal]]`.

The owner (the second player) is to move, with the ball at $(1, 4)$. Check of the fitted score: $-3 \cdot (-2) = 6$; $139 \cdot (-3) = -417$; $-114 \cdot 7 = -798$; $393 \cdot 6 = 2358$; $-18 \cdot 22 = -396$; $337 \cdot 0 = 0$; $-395 \cdot 0 = 0$; $78 \cdot 15 = 1170$; $-53 \cdot 7 = -371$; $-953 \cdot 1 = -953$. The sum is $6 - 417 - 798 + 2358 - 396 + 1170 - 371 - 953 = 599$. The hand-picked score: $-200 - 24 + 70 + 240 + 132 + 0 + 0 - 180 + 84 + 20 = 142$.

Note the goal access: the top goal, which is the *owner's own* goal, is already sealed three passes before the running example, and the bottom goal, which the owner attacks, is open with at least 3 edge-disjoint paths at distance 7. The goal-access evaluation would give the owner $+S = +20\,000$: the owner can no longer lose by a goal, and the bot can no longer score. The bot's position was already very difficult before its mistake.

## Exercise 2.13

The command prints the three lines shown in [section 2.6.3](../02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation) for 20 games:

```text
900 positions from 20 games; scale k = 3000
hand-picked error 0.23404, fitted error 0.22640
fitted weights: [144,-2,-46,381,-69,122,305,43,-39,-733]
```

With these weights and $\mathbf{x} = (0, -2, 7, 5, 9, 0, 0, 7, 15, 1)$: $144 \cdot 0 = 0$; $-2 \cdot (-2) = 4$; $-46 \cdot 7 = -322$; $381 \cdot 5 = 1905$; $-69 \cdot 9 = -621$; $122 \cdot 0 = 0$; $305 \cdot 0 = 0$; $43 \cdot 7 = 301$; $-39 \cdot 15 = -585$; $-733 \cdot 1 = -733$. The sum is $4 - 322 + 1905 - 621 + 301 - 585 - 733 = -51$.

At $K = 3000$: $p(-51) = 1/(1 + 10^{51/3000}) = 1/(1 + 10^{0.017}) = 1/(1 + 1.0399) = 0.4902$.

The 240-game weights gave $-475$ at $K = 6000$, $p = 0.4546$. Both fits put the running example slightly below even for the bot, but they disagree on how much, and on several weights (progress +144 against −3, centre −2 against +139, all own half +305 against −395; the densities keep their signs but not their sizes, +43 and −39 against +78 and −53). Across the four fits of [section 2.6.3](../02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation) only the best end point (420, 381, 411, 393) and the negative tempo keep their sign (the best end point also its rough size; tempo ranges from −3537 to −733); mobility is negative from 20 games on but +28 with 4. Those stable weights are the ones the data determine; the others are poorly determined by 20 games. [Chapter 4](../04-supervised-learning.md#462-the-mathematics-a-decomposition-and-a-penalty) makes this precise with held-out data and the variance of an estimate.
