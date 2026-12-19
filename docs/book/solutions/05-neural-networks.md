# Solutions to chapter 5

Solutions to the pen-and-paper and code exercises of [chapter 5](../05-neural-networks.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; the Python commands run in under a second, and the GHCi session starts in a few seconds once the library is built.

## Exercise 5.6

**Parameters.** A dense layer with $n$ inputs and $n_h$ outputs has $n\,n_h + n_h$ parameters.

| Layer | Count |
|---|---|
| first hidden layer, 19 → 32: $19 \times 32 + 32$ | 640 |
| second hidden layer, 32 → 32: $32 \times 32 + 32$ | 1056 |
| output layer, 32 → 1: $32 + 1$ | 33 |
| the network | 1729 |
| with the four linear weight sets ($4 \times 16 = 64$) | 1793 |

So the fallback has about 380 more parameters than the 19 → 64 → 1 network (1345, or 1409 with the linear sets), although it has half as many units per layer: the 32 × 32 middle layer is the expensive part.

**Multiplications.** One per weight: $19 \times 32 + 32 \times 32 + 32 = 608 + 1024 + 32 = 1664$ for the plain pass. With the one-hot shortcut the first layer needs only the 15 feature columns: $15 \times 32 + 1024 + 32 = 1536$. The 19 → 64 → 1 network needs 1280 and 1024.

**Against the measurement.** The fallback does about 30% more multiplications per call, and its call was indeed a little dearer: 18.3 µs against 17.5 µs (section 5.8.3). Both are small next to the 13.7 µs of a linear call, which is almost all the features' cost. Per *node*, however, the fallback's search was cheaper (10.66 µs against 13.26 µs), because a different network gives different leaf scores and so a different search tree. The cost per node is a property of the whole search, not of the forward pass alone.

## Exercise 5.7

Forward: as in the chapter, $u_1 = 1$, $u_2 = -0.5$, $h = (1, 0)$, $z = 0.5$ and $p = 0.6225$. With $y = 0$ the loss is $L = -\ln(1 - p) = -\ln 0.3775 = 0.9741$.

Backward:

- $\delta_z = p - y = 0.6225$;
- $\partial L / \partial o_1 = \delta_z h_1 = 0.6225$, $\partial L / \partial o_2 = 0$, $\partial L / \partial c = 0.6225$;
- $\delta_{h_1} = \delta_z o_1 = 0.3112$, $\delta_{h_2} = 0.3112$;
- $\delta_{u_1} = 0.3112$ (unit 1 active), $\delta_{u_2} = 0$ (unit 2 inactive);
- $\partial L / \partial w_{11} = \delta_{u_1} x_1 = 0.3112$, $\partial L / \partial w_{12} = \delta_{u_1} x_2 = 0.6225$, $\partial L / \partial b_1 = 0.3112$;
- $\partial L / \partial w_{21} = \partial L / \partial w_{22} = \partial L / \partial b_2 = 0$.

Every gradient has the opposite sign of the chapter's, because $\delta_z = p - y$ changed sign: the model now predicted too high, so the step pushes the logit down.

One step with $\eta = 0.5$: $w_{11} = 0.5 - 0.1556 = 0.3444$, $w_{12} = 0.25 - 0.3112 = -0.0612$, $b_1 = -0.1556$, $o_1 = 0.5 - 0.3112 = 0.1888$, $c = -0.3112$; $w_{21}$, $w_{22}$, $b_2$ and $o_2$ unchanged.

Forward again: $u_1 = 0.3444 \cdot 1 + (-0.0612) \cdot 2 - 0.1556 = 0.0663$, still active; $u_2 = -0.5$; $z = 0.1888 \cdot 0.0663 + 0.5 \cdot 0 - 0.3112 = -0.2987$; $p = \sigma(-0.2987) = 0.4259$; the loss falls from 0.9741 to $-\ln(1 - 0.4259) = 0.5549$.

Which parameters move: everything on the path through the active unit 1 ($w_{11}, w_{12}, b_1, o_1$) and the output bias $c$, all downwards. Nothing of unit 2 moves.

**Finite difference.** With $w_{11} = 0.501$: $u_1 = 1.001$, $z = 0.5005$, $p = 0.6225768$, $L = -\ln(1 - p) = 0.9743882$. With $w_{11} = 0.499$: $u_1 = 0.999$, $z = 0.4995$, $p = 0.6223418$, $L = 0.9737658$. The quotient is $(0.9743882 - 0.9737658) / 0.002 = 0.3112$, the backpropagated value. With the losses rounded to four decimals, $(0.9744 - 0.9738)/0.002 = 0.30$: the difference of two nearly equal numbers keeps only the digits they do not share, which is why the exercise asks for seven.

## Exercise 5.8

**The claim.** In a position where a complete move starts, other than the empty board, the ball has exactly 7 legal passes. (On the empty board the ball is on the centre, no segment is drawn, and it has 8.)

**Proof.** Let $P$ be the ball's point. The position is not the empty board, so there was a previous move, and it ended with a pass onto $P$, and a move ends only when a pass lands on a point that was *not occupied* before that pass (rule R03). So before that pass no drawn segment touched $P$, and $P$ is not a side point. (The middle of a goal line is the one point of a goal line that is not occupied at the start, by rule R12; it is covered below.)

- **Drawn segments.** Before the last pass none of the 8 segments at $P$ was drawn; the last pass drew exactly one. So 7 are undrawn.
- **Side segments.** A side segment joins two neighbouring points of the same side. $P$ is not a side point, so none of its segments is a side segment. At the middle of a goal line, the two segments along the goal line are side segments but the rules allow them (R12).
- **Targets.** If $P$ is not on a goal line, then $1 \le x \le 7$ and $1 \le y \le 9$, so all 8 neighbours are field points. If $P$ is the middle of a goal line, its 8 neighbours are the two posts, three points of the next row, and the three goal points, which a pass may enter from the middle.

So all 8 segments are allowed except the one just drawn: 7 legal passes. (In the middle of a move mobility can be anything from 0 to 8, but the training rows are positions where a move starts.)

**Why the weights.** The exactly-zero linear weight says that mobility had zero spread in the training rows of every seal state: every row had mobility 7. So no training row was the empty board; by the claim, every other position where a move starts has mobility 7.

- *Linear part.* The trainer marks a feature whose spread is at most $10^{-9}$ as not live (`live` = 0, `learn/train_mlp.py`, lines 152–158): its standardised weight is multiplied by 0 in the model and in the export, so the exported weight is exactly 0.0 in all four seal states.
- *Network.* For the network the trainer replaces a zero spread by 1, so the standardised input is $(7 - 7)/1 = 0$ in every row. By section 5.4.2, $\partial L / \partial W^{(1)}_{jk} = \delta_{u_j} a_k = 0$: the data never pushes these 64 weights. Their only gradient is the weight decay, $10^{-4} \theta$. With plain gradient descent that would shrink a weight by a factor $(1 - \eta \lambda')^{t}$, only about 0.13% in the roughly 12 770 steps ($26 \times 491$) up to the chosen epoch 26. Adam behaves differently. At first $\hat m_t / \sqrt{\hat v_t} \approx 1$, so the weight moves towards zero by about $\eta = 10^{-3}$ per step and reaches the neighbourhood of zero after a few hundred steps. From then on its gradient $\lambda' \theta$ is tiny next to the larger gradients that $v_t$ still remembers (it forgets them only slowly, $\beta_2 = 0.999$), so the step is about $\eta \lambda' \theta / \sqrt{\hat v_t}$: proportional to $\theta$, a geometric shrinkage whose rate grows as $\sqrt{\hat v_t}$ itself decays with $\theta$. A simulation of one such weight (illustration, a few lines of Python with the update of section 5.5.2) from 0.2 gives about 0.11 after 100 steps, $9.3 \times 10^{-9}$ after 1 000 and $5.7 \times 10^{-99}$ after 5 000. The weights in the file, below $10^{-270}$, are of this kind: tiny, and not exactly zero, because a geometric shrinkage never reaches zero exactly (until it underflows). At export they are divided by the replaced spread 1, and the bias absorbs $-W \times 7$, which is negligible.

The lesson: a feature that never varies costs computation and teaches the model nothing; the trainer recognised it, and the network let it fade.

## Exercise 5.9

With $\mathbf{D} = \mathrm{diag}(\sigma_1, \dots, \sigma_{15})$,

$$
\mathbf{u} = \mathbf{W} \mathbf{D}^{-1} (\mathbf{x} - \boldsymbol{\mu}) + \mathbf{b} = (\mathbf{W} \mathbf{D}^{-1}) \mathbf{x} + (\mathbf{b} - \mathbf{W} \mathbf{D}^{-1} \boldsymbol{\mu}),
$$

so $\mathbf{W}' = \mathbf{W} \mathbf{D}^{-1}$ and $\mathbf{b}' = \mathbf{b} - \mathbf{W} \mathbf{D}^{-1} \boldsymbol{\mu}$. Multiplying by $\mathbf{D}^{-1}$ from the right divides column $k$ of $\mathbf{W}$ by $\sigma_k$, and $\mathbf{D}^{-1}\boldsymbol{\mu}$ is the vector of $\mu_k / \sigma_k$.

In the `export` excerpt, line 14 is `lb = lb - lw[:, :n] @ (mu / sd)`, which is $\mathbf{b}' = \mathbf{b} - \mathbf{W} (\boldsymbol{\mu} / \boldsymbol{\sigma})$, and line 15 is `lw[:, :n] = lw[:, :n] / sd`, which divides each of the 15 feature columns by its $\sigma_k$ (numpy divides each row by the vector `sd` element by element, that is column $k$ by $\sigma_k$). The order matters: line 14 uses the weights before line 15 rescales them, as the formula needs. The four seal columns are not standardised, so they are not touched.

If $\sigma_k = 0$ the formula divides by zero. The feature is then constant, $x_k = \mu_k$ in every row, so $(x_k - \mu_k)$ is 0 whatever we divide it by. The trainer replaces such a spread by 1 for the network (`learn/train_mlp.py`, lines 166–167) and, for the linear part, marks the feature as not live and fixes its weight at 0 (exercise 5.8).

## Exercise 5.10

**First step.** With $m_0 = v_0 = 0$: $m_1 = (1 - \beta_1) g_1$ and $v_1 = (1 - \beta_2) g_1^2$. The bias corrections give $\hat m_1 = m_1 / (1 - \beta_1) = g_1$ and $\hat v_1 = v_1 / (1 - \beta_2) = g_1^2$, so $\sqrt{\hat v_1} = \lvert g_1 \rvert$ and

$$
\lvert \theta_1 - \theta_0 \rvert = \eta \frac{\lvert g_1 \rvert}{\lvert g_1 \rvert + \epsilon}.
$$

For $\lvert g_1 \rvert \gg \epsilon = 10^{-8}$ the fraction is almost exactly 1, so the step is $\eta$.

**The bias correction at every step.** Unrolling $m_t = \beta_1 m_{t-1} + (1 - \beta_1) g_t$ from $m_0 = 0$ gives

$$
m_t = (1 - \beta_1) \sum_{i=1}^{t} \beta_1^{t-i} g_i ,
$$

a weighted sum of the gradients so far, whose weights add up to $(1 - \beta_1)(1 + \beta_1 + \dots + \beta_1^{t-1}) = 1 - \beta_1^t$ (a geometric series). Dividing by $1 - \beta_1^t$ makes the weights add up to 1, so $\hat m_t$ is a true weighted average of the gradients. The same argument with $\beta_2$ and $g_i^2$ gives $\hat v_t$. As $t$ grows, $\beta^t \to 0$ and the corrections fade: for $\beta_1 = 0.9$ within a few dozen steps ($0.9^{30} = 0.04$), for $\beta_2 = 0.999$ only after a few thousand ($0.999^{3000} = 0.05$).

**Constant gradient.** If $g_t = g$ for every $t$, then by induction $m_t = (1 - \beta_1^t)\, g$: true for $t = 1$, and $m_{t+1} = \beta_1 (1 - \beta_1^t) g + (1 - \beta_1) g = (1 - \beta_1^{t+1}) g$. In the same way $v_t = (1 - \beta_2^t)\, g^2$. So $\hat m_t = g$ and $\hat v_t = g^2$ at every step, and every step has the size of the first, $\eta \lvert g \rvert / (\lvert g \rvert + \epsilon)$.

**Tiny gradients.** A parameter with a small but consistent gradient moves almost as fast as one with a large gradient: Adam normalises the step by the gradient's own recent size. That helps weights that the data pushes only weakly, such as those of a unit that is active in few positions. It also means that Adam keeps moving parameters whose gradient is pure noise of a small size, which is one reason a small learning rate and weight decay go with it. Only when $\lvert g \rvert$ is comparable to $\epsilon$ does the step shrink, to about $\eta \lvert g \rvert / \epsilon$.

## Exercise 5.11

```console
$ for s in 0 1 2 3; do
>   python3 learn/mlp.py logit learn/runs/mlp-a/models/it08.json $s 0 -2 7 5 9 0 0 7 15 3 0 6 0 156 0
> done
1.1586650343069305 1159
0.6017120075270551 602
-2.560375921577421 -2560
-3.3836271315926814 -3384
```

| Seal state | Logit | $p = \sigma(z)$ |
|---|---|---|
| 0, neither sealed | 1.1587 | 0.7611 |
| 1, own sealed | 0.6017 | 0.6460 |
| 2, attacked sealed (the real one) | −2.5604 | 0.0717 |
| 3, both sealed | −3.3836 | 0.0328 |

The real state is 2, "attacked": the goal the bot attacks is sealed, which is why `k_attacked` and `d_attacked` are 0.

The other three are impossible with these features. "Neither" and "own" say the attacked goal is open, but then `k_attacked` would be at least 1 and `d_attacked` positive. "Own" and "both" say the own goal is sealed, but `k_own` is 3 and `d_own` is 6. The network has never seen a training row with such contradictory inputs, so its output there is an *extrapolation*: a value of the fitted function where no data constrained it. The change from −2.56 to +1.16 does not say "the bot would be favourite if its attacked goal were open"; it says what this particular function does in a region it was never trained on. To ask that question properly you would need a real position whose attacked goal is open.

## Exercise 5.12

A script written for this exercise, not part of the repository (illustration), run from the repository's root:

```python
import json, sys
import numpy as np
sys.path.insert(0, "learn")
import mlp
m = json.load(open("learn/runs/mlp-a/models/it08.json"))
x = np.array([0, -2, 7, 5, 9, 0, 0, 7, 15, 3, 0, 6, 0, 156, 0], dtype=float)
z0 = mlp.logits(m, np.array([2]), x[None, :])[0]
for k, name in enumerate(mlp.FEATURES):
    up = x.copy(); up[k] += 1
    dz = mlp.logits(m, np.array([2]), up[None, :])[0] - z0
    print(f"{name:20s} {dz:+.4f}")
(w1, b1), (w2, b2) = mlp.check(m)
a = np.concatenate([x, np.eye(4)[2]])
u = w1 @ a + b1
print("active", int((u > 0).sum()), "logit", z0)
```

It prints:

```console
progress             -0.0839
centre               -0.0743
mobility             +0.0000
reply_best           +0.5450
reply_average        -0.0347
few_replies          -0.0889
all_own_half         +0.1955
own_goal_density     +0.1246
their_goal_density   -0.0110
k_own                -0.9720
k_attacked           -0.3935
d_own                -0.0397
d_attacked           -0.0434
space                +0.0174
space_parity         -0.1476
active 36 logit -2.560375921577421
```

(a) 36 of the 64 hidden units are active, as in section 5.3.3.

(b) The three largest changes are `k_own` (−0.9720), `reply_best` (+0.5450) and `k_attacked` (−0.3935).

The response to `k_own` is not trustworthy. `k_own` is capped at 3 (section 5.2.3), so the value 4 never occurs: the network is being asked about an input outside its training data, an extrapolation as in exercise 5.11. The same holds for `k_attacked` = 1 in the seal state "attacked", which says the attacked goal is sealed and so forces `k_attacked` = 0. Raising `reply_best` (the best reachable end point, [chapter 2](../02-evaluation-by-hand.md#222-the-mathematics-ten-features-of-the-running-example)) from 5 to 6 is a realistic change, and the network says it helps the bot: a move that can retreat further from its own goal line is better, which is plausible in a position where the bot cannot score. A unit step is also not the same as the gradient: because the network is piecewise linear, a step of 1 can switch units on or off. Mobility changes nothing, as exercise 5.8 explains.

Then:

```console
$ python3 learn/test_mlp.py
.....
----------------------------------------------------------------------
Ran 5 tests in 0.027s

OK
```

Its first test, `test_fixture_logits_match_a_plain_loop`, reads the two committed fixture models and their 200-row logit files (the files `cabal test` checks the Haskell forward pass against) and checks, on the first 40 rows of each, that the stored logits equal a forward pass written out as plain Python loops. So the fixture the Haskell test relies on is itself checked against the simplest possible implementation.

## Exercise 5.13

```console
$ cabal test --test-options='-p "/forward pass/"'
```

The pattern selects every test whose name, or whose group's name, contains "forward pass": the group of property tests of the fast forward pass and the group of the network's file format and forward pass. The output ends (timings vary; lines shortened):

```text
paper-soccer
  the MLP forward pass without lists (E48-S04)
    random nets and inputs (zero and negative-zero weights, cancelling sums): bit-identical to the reference: OK
      +++ OK, passed 5000 tests.
    nets built so that sums are signed zeros (all features 0, mostly negative weights): bit-identical, the sign of zero included: OK
      +++ OK, passed 5000 tests.
    the shipped MLPs (it08, mlp-g3) on random positions: bit-identical to the reference: OK
      +++ OK, passed 500 tests.
    the shipped MLPs along the bot games, every seal state that occurs: bit-identical: OK
    a zero seal weight after a negative-zero sum: +0 as the one-hot products give, not the -0 of adding the weight alone (negative): OK
    another input shape (a feature list one too long or short) takes the reference path: OK
  E29 learned evaluation and self-play
    the MLP: format 2, the forward pass, the level (E34 addendum N1-N6)
      the forward pass agrees with numpy (learn/mlp.py) within 1e-9, one and two hidden layers: OK
      …
All 14 tests passed (6.10s)
```

The first build of the test suite took under a minute on the project's machine (the library was already built), and the selected tests about 6 seconds.

A row of `test/fixtures/mlp-1x64-logits.csv` holds a seal state (0–3), the 15 feature values and the logit that numpy's forward pass (`learn/mlp.py fixture`) computed for them, for example the first row:

```csv
seal,progress,centre,mobility,reply_best,reply_average,few_replies,all_own_half,own_goal_density,their_goal_density,k_own,k_attacked,d_own,d_attacked,space,space_parity,logit
0,-1,0,0,-29,24,0,0,0,10,1,3,11,20,160,0,-2.2036105615989943
```

The feature values are drawn at random in the ranges self-play produces, not from real positions, and the model `mlp-1x64.json` is a start model with a random network, not the released one. The test checks every row of both fixtures to within a relative $10^{-9}$.

In the GHCi session of section 5.3.3, after the lines of the box:

```text
let Just net = mdNet Mlp.releaseModel
(netOutput net s xs, netOutputReference net s xs, netOutput net s xs == netOutputReference net s xs)
```

prints, after a warning that the pattern `Just net` does not cover `Nothing` (harmless here),

```text
(-1.8666331470234212,-1.8666331470234212,True)
```

The two forward passes agree exactly, as the property tests of `test/NetOutputSpec.hs` require for random networks and for the shipped ones. The value is the network's output of section 5.3.3, −1.8666; added to the linear part, −0.6937, it gives the logit −2.5604.

## Proof: a threshold on one weighted sum (section 5.1.2)

Section 5.1.2 proves that no perceptron computes XOR. Take any model that answers 1 when $f(z) > c$, where $z = w_1 x_1 + w_2 x_2 + w_0$ and $f$ is non-decreasing. Because $f$ never decreases, the set $\{z : f(z) > c\}$ is an interval that runs to $+\infty$: either $(t, \infty)$ or $[t, \infty)$ for some threshold $t$ (or empty, or everything, and then the model answers the same on all four points and is wrong on two). So the model answers 1 exactly when $z > t$ (or $z \ge t$), that is when $w_1 x_1 + w_2 x_2 + (w_0 - t) > 0$ (or $\ge 0$). In the first case it is a perceptron with bias $w_0 - t$, which section 5.1.2 ruled out. In the second the same argument works with $\ge$ and $<$ in place of $>$ and $\le$: from $(0, 0)$, $w_0' < 0$; adding the conditions of $(1, 0)$ and $(0, 1)$ gives $w_1 + w_2 + w_0' \ge -w_0' > 0$; but $(1, 1)$ needs $w_1 + w_2 + w_0' < 0$. Logistic regression with the rule $p > 1/2$ is the case $f = \sigma$, $c = 1/2$, $t = 0$.
