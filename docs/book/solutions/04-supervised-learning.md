# Solutions to chapter 4

Solutions to the pen-and-paper and code exercises of [chapter 4](../04-supervised-learning.md). The check-yourself answers are in the chapter, under each question.

## Exercise 4.2

**(a)** By section 4.2.2, $\partial \ell/\partial z = p - y$ for either label $y$. The label is a constant, so differentiating once more gives

$$
\frac{\partial^2 \ell}{\partial z^2} = \frac{dp}{dz} = \sigma'(z) = \sigma(z)\bigl(1 - \sigma(z)\bigr) = p(1 - p),
$$

using $\sigma' = \sigma(1 - \sigma)$ (section 4.2.2, and the example of [Appendix A.3](../appendix-a-mathematics.md#a3-partial-derivatives-and-gradients)). Since $`0 < p < 1`$, the second derivative is positive for every $z$, whatever the label: the log-loss is convex in $z$, and the same for $y = 0$, $y = 1$ or $y = \tfrac12$.

**(b)** Take $y = 1$ and $g(z) = (1 - \sigma(z))^2$. Then $g' = -2(1 - \sigma)\sigma(1 - \sigma) = -2\sigma(1 - \sigma)^2$, and

$$
g'' = -2\bigl[\sigma'(1 - \sigma)^2 - 2\sigma(1 - \sigma)\sigma'\bigr] = -2\sigma'(1 - \sigma)(1 - 3\sigma) = -2\sigma(1 - \sigma)^2(1 - 3\sigma).
$$

For $`\sigma < 1/3`$, that is $`z < -\ln 2`$, the last factor is positive and $`g'' < 0`$: the function is concave there, so not convex. (It also flattens towards a constant as $z \to -\infty$, the vanishing gradient of section 4.2.2.)

The two derivatives also say how fast each loss pushes. For a confidently wrong position, $y = 1$ and $z$ far below 0, the squared error's slope is $g' = -2\sigma(1-\sigma)^2 \approx -2\sigma \approx -2e^{z}$, which vanishes as $z \to -\infty$; the log-loss slope is $p - 1 \to -1$. At $z = -5$, for example, $p = 0.0067$: $g' = -0.0132$ against $-0.9933$, a factor of 75.

**(c)** Chapter 2's prediction $p(f) = 1/(1 + 10^{-f/K})$ is $\sigma(z)$ with $z = f \ln 10 / K$, a positive multiple of the score, so (b) applies to it with the axis rescaled. Suppose chapter 2's coordinate descent starts from weights under which some positions are confidently wrong: a won position with a score far below 0, or a lost one far above. On those positions the squared error sits on the flat, concave part of (b): almost $(1 - 0)^2 = 1$, and changing the score by a step barely changes it. So a trial step of a weight is judged almost only by the positions the weights already predict roughly right, and the positions that most need correcting have almost no say. The descent can therefore stop, with every single step rejected, while those positions are still confidently wrong: since the error is not convex in the scores, a point where no step helps need not be the best fit, and there may be several such points, reached from different starts. The log-loss has neither problem: its slope for a confident mistake is close to $\pm 1$, and its convexity (a) makes every point where no direction helps a global minimum (section 4.2.2).

## Exercise 4.3

**(a)** With every $y_i = 1$, each row's log-loss is $\ell_i = -\ln p_i = \ln(1 + e^{-z_i})$. Take all standardised weights 0 and the bias $b$: then $z_i = b$, and the summed loss $m \ln(1 + e^{-b})$ falls towards 0 as $b \to \infty$ but never reaches 0, because $`e^{-b} > 0`$. The loss is positive at every finite point, and points with a loss as close to 0 as we like exist, so no finite point is a minimum.

**(b)** The trainer fits, for this state, the standardised columns $a_{ij} = (x_{ij} - \mu_j)/s_j$ (section 4.4.2), with $\mu_j$ and $s_j$ the mean and the standard deviation over the state's rows. So $\sum_i a_{ij} = (\sum_i x_{ij} - m \mu_j)/s_j = 0$ for every live feature $j$. The penalised loss is

$$
F(b, \mathbf{w}) = \sum_i \ln\bigl(1 + e^{-z_i}\bigr) + \tfrac{10}{2}\lVert \mathbf{w} \rVert^2 + \tfrac{10^{-6}}{2} b^2, \qquad z_i = b + \sum_j w_j a_{ij},
$$

and its gradient, by section 4.2.2 with $y_i = 1$, has the components

```math
\frac{\partial F}{\partial w_j} = \sum_i (p_i - 1)\, a_{ij} + 10\, w_j, \qquad \frac{\partial F}{\partial b} = \sum_i (p_i - 1) + 10^{-6} b.
```

At $\mathbf{w} = 0$ every row has the same logit $b$, so the same $p = \sigma(b)$, and $\partial F/\partial w_j = (p - 1)\sum_i a_{ij} + 0 = 0$. The bias component is zero when $`m\,(\sigma(b) - 1) + 10^{-6} b = 0`$, that is $`m\,(1 - \sigma(b)) = 10^{-6} b`$. The left side falls from $m/2$ at $b = 0$ towards 0 and the right side rises from 0, so exactly one $`b > 0`$ solves it. The log-loss is convex (section 4.2.2) and the penalties are convex, so $F$ is convex, and a point where its gradient is zero is its minimum: the trainer returns $\mathbf{w} = 0$ and this $b$.

**(c)** For large $b$, $1 - \sigma(b) = 1/(1 + e^{b}) \approx e^{-b}$, so the equation becomes $m e^{-b} = 10^{-6} b$, or $b = \ln\bigl(m/(10^{-6} b)\bigr)$. With $m = 1778$, start from the guess $b = 20$:

| guess $b$ | $10^{-6} b$ | next guess $\ln(1778/(10^{-6} b))$ |
|---|---|---|
| 20 | $2.0 \times 10^{-5}$ | $\ln(8.89 \times 10^{7}) = 18.303$ |
| 18.303 | $1.8303 \times 10^{-5}$ | 18.392 |
| 18.392 | $1.8392 \times 10^{-5}$ | 18.387 |
| 18.387 | $1.8387 \times 10^{-5}$ | 18.387 |

So $b \approx 18.387$. (The exact equation, without the approximation, gives the same to five digits, 18.3871: at $e^{b} \approx 10^{8}$, the 1 dropped from $1 + e^{b}$ does not matter.) Every position of the state gets $p = \sigma(18.387) = 1 - 1.03 \times 10^{-8}$, and the leaf score is $\mathrm{round}(1000 \cdot 18.387) =$ **18 387**, well below the cap of 100 000. A finite, large score: the search treats these positions as almost won, but still distinguishes them from a goal.

The lesson: in a state with one result only, the data say "more confident is always better", and the tiny penalty $10^{-6}$, not the data, sets how confident the model is. A penalty ten times smaller would add only about $\ln 10 = 2.3$ to $b$: the dependence is logarithmic, which is why so small a number does the job without harming the bias of the normal states.

## Exercise 4.4

**(a)** From $b = 0$, $w = 0.125$ the gradient is $(0.2143, 0.5149)$ (`worked.py` example 4.6). With $\eta = 0.1$: $b = -0.02143$, $w = 0.125 - 0.05149 = 0.07351$. The logits are $-0.02143 + 5 \cdot 0.07351 = 0.3461$ and $-0.02143 + 10 \cdot 0.07351 = 0.7137$, the probabilities $0.5857$ and $0.6712$, and the loss $\tfrac12(-\ln(1 - 0.5857) - \ln 0.6712) = \tfrac12(0.8811 + 0.3987) = 0.6399$, lower than 0.6528.

**(b)** With $\eta = 1$ the first step gives $b = 0$, $w = 1.25$: logits 6.25 and 12.5, probabilities 0.9981 and 1.0000, and a loss of 3.126 (the first position, a loss for the bot, is now predicted as a near-certain win). The second step gives $b = -0.4990$, $w = -1.2452$ and a loss of 6.4759. The loss rises at every step: the step is too long for the curvature, as in the quadratic of section 4.3.2 with $`\eta > 2/c`$. (Here $c = \tfrac14 \cdot \tfrac12(5^2 + 10^2) = 15.6$ in the direction of $w$, so $\eta$ must be below about 0.13; 0.1 was safe, 1 is not.)

**(c)** The two positions are *separable*: any $`w > 0`$ with $b = -7.5 w$ gives the first a logit of $-2.5w$ and the second $+2.5w$. As $w \to \infty$ both predictions go to the correct label and the loss $\ln(1 + e^{-2.5w})$ goes to 0, without ever reaching it. For any $`\varepsilon > 0`$, $`w > \ln(1/(e^{\varepsilon} - 1))/2.5`$ gives a loss below $\varepsilon$. So the minimum does not exist, and gradient descent with a small step would grow $w$ for ever, ever more slowly. An L2 penalty $\tfrac{\lambda}{2}w^2$ grows without limit as $w$ grows, so the penalised loss has a finite minimum. With 2 positions and 2 parameters the data can be fitted perfectly; [chapter 2](../02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation)'s fit to four games, ten weights reaching the thousands, is the same phenomenon in a softer form: too few rows for the parameters.

## Exercise 4.5

**(a)** The AUC is the share of win–loss pairs in which the win has the higher prediction, ties counted half (section 4.7.2). For $`a > 0`$, $`\sigma(a z_i) > \sigma(a z_k)`$ exactly when $`a z_i > a z_k`$, exactly when $`z_i > z_k`$, because $\sigma$ is increasing and multiplying by a positive number keeps the order. Every pair is ordered (or tied) in the same way for every $`a > 0`$, so every pair counts the same, and the AUC does not depend on $a$. (At $`a < 0`$ the order would reverse and the AUC become $1 - \mathrm{AUC}$.)

**(b)** The mean log-loss is $L(a) = \frac1m \sum_i \ell(y_i, \sigma(a z_i))$. By the chain rule, with $u_i = a z_i$, $\partial\ell/\partial u_i = p_i - y_i$ (section 4.2.2) and $du_i/da = z_i$, so

```math
\frac{dL}{da} = \frac1m \sum_i (p_i - y_i)\, z_i, \qquad p_i = \sigma(a z_i).
```

(The same derivation, applied twice, gives $`d^2L/da^2 = \frac1m \sum_i p_i(1 - p_i)\, z_i^2 \ge 0`$: $L$ is convex in $a$, so the sign of the slope at $a = 1$ tells on which side of 1 the best $a$ lies.)

**(c)** Sort the terms $(p_i - y_i) z_i$ by the bins of the reliability table of section 4.7.3. In a bin, the sum of $p_i - y_i$ is the number of positions times (mean prediction − share won), and $z$ has the sign of $p - \tfrac12$.

- Top bins: $`z > 0`$, and the mean prediction exceeds the share won (0.960 against 0.921 in 0.9–1.0, with 4 511 positions; 0.820 against 0.672 in 0.8–0.9; 0.760 against 0.694 in 0.7–0.8). So $`p - y > 0`$ on average and $`(p - y) z > 0`$.
- Bottom bin: $`z < 0`$ (for $p = 0.044$, $z \approx -3$), and the mean prediction is below the share won (0.044 against 0.082, 4 543 positions). So $`p - y < 0`$ on average, and again $`(p - y)z > 0`$.
- The middle bins, where most positions are, have $z$ close to 0 and predictions within 0.016 of the share won, so they add little. Two smaller bins point the other way, 0.2–0.3 and 0.6–0.7 (the model is not confident enough there), but they hold 2 905 positions with moderate $z$, against the 9 000 confident ones at the ends, where $\lvert z \rvert$ is about 3.

So $`dL/da > 0`$ at $a = 1$: the loss falls as $a$ decreases, and by the convexity of (b) the best $a$ is below 1. Shrinking every logit towards 0 is exactly the cure for overconfidence at both ends. (On the 43 816 rows, a few lines of NumPy, computed for this solution, give $dL/da = 0.0350$ at $a = 1$ and a best $a$ of 0.770, where the mean log-loss falls from 0.5958 to 0.5914.)

**The search.** The search compares leaf scores $`\mathrm{round}(1000\, a z)`$ (section 4.2.3). For $`a > 0`$ these are in the same order as $`\mathrm{round}(1000\,z)`$, apart from rounding (two scores that differ by less than one point at $a = 1$ may become equal) and the cap of 100 000 (which $`a < 1`$ reaches less often). Since alpha-beta search only compares scores, and every leaf is scaled by the same $a$, it chooses the same moves, apart from those ties. Recalibration changes the probabilities the model *reports*, which matter to anyone who reads them as chances; it does not change the *ranking* a bot plays by (section 4.8.3: a bot needs to rank).

## Exercise 4.6

The session of section 4.2.3 prints the features, the logits and the ranks given there. For the safe move, add:

```text
let q = either (error . show) id (B.replay Size10x8 (map dir (take 148 toks) ++ [SE,S,S,E,NE,E,NW]))
F.featureVector q
uncurry (Ln.modelLogit g3) (F.featureVector q)
```

which prints

```text
(SealOwn,[2,-1,7,7,24,0,0,15,7,0,3,0,6,149,1])
2.6575503785015
```

in agreement with `worked.py` example 4.3 (z = 2.6576, p = 0.9345). The position after `N SW` has the features `[0,-3,7,10,31,0,0,15,7,0,3,0,6,154,0]` and logit 3.1733. Six features differ; with the weights of the set `own`, their contributions to the change of the owner's logit are:

| Feature | Change | Weight | Contribution |
|---|---|---|---|
| progress | +2 | −0.1543 | −0.3085 |
| centre | +2 | −0.1107 | −0.2213 |
| reply_best | −3 | −0.1963 | +0.5889 |
| reply_average | −7 | 0.0341 | −0.2384 |
| space | −5 | −0.0005 | +0.0025 |
| space_parity | +1 | −0.3389 | −0.3389 |

They sum to −0.5157, which is $2.6576 - 3.1733$. The signs are not a player's: in this state the model gives the owner *less* for a ball further forward (`progress`, negative weight) and *less* for a further reachable end point (`reply_best`), and the largest single term in the bot's favour is the parity of the free space. The model's reasons are not a player's reasons: it fitted the averages of the nine tenths of the 20 868 positions it was fitted on with the owner's goal sealed, not this position.

## Exercise 4.7

A script (illustration), not from the repository, run from the repository root as `python3 judge.py learn/runs/g3-sanity/models/it02.json learn/runs/linear/models/it24.json learn/runs/linear/models/it00.json`:

```python
"""Exercise 4.7: log-loss, AUC and calibration of a linear model on the bot-game rows."""
import csv, gzip, json, sys
import numpy as np

STATES = ["neither", "own", "attacked", "both"]
with gzip.open(".ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz", "rt", newline="") as f:
    r = csv.reader(f)
    h = next(r)
    rows = list(r)
fi, si = h.index("progress"), h.index("seal")
X = np.array([row[fi:fi + 15] for row in rows], dtype=float)
seal = np.array([row[si] for row in rows], dtype=int)
y = np.array([row[-1] for row in rows], dtype=float)

def auc(z, y):
    order = np.argsort(z, kind="stable")
    zs = z[order]
    ranks = np.empty(len(z))
    i = 0
    while i < len(z):                      # average ranks over ties
        j = i
        while j < len(z) and zs[j] == zs[i]:
            j += 1
        ranks[order[i:j]] = (i + 1 + j) / 2
        i = j
    n1, n0 = y.sum(), len(y) - y.sum()
    return (ranks[y == 1].sum() - n1 * (n1 + 1) / 2) / (n1 * n0)

for path in sys.argv[1:]:
    m = json.load(open(path))
    b = np.array([m["sets"][s]["bias"] for s in STATES])
    W = np.array([m["sets"][s]["weights"] for s in STATES])
    z = b[seal] + np.einsum("ij,ij->i", W[seal], X)
    p = 1 / (1 + np.exp(-z))
    print(f"{path}: log-loss {np.mean(np.logaddexp(0, z) - y * z):.4f}, AUC {auc(z, y):.4f}")
    k = np.minimum((p * 10).astype(int), 9)
    for i in range(10):
        if (k == i).any():
            print(f"  {i / 10:.1f}-{(i + 1) / 10:.1f}: {int((k == i).sum()):6d} rows, predicted {p[k == i].mean():.3f}, won {y[k == i].mean():.3f}")
```

The function `auc` is the formula of the exercise: `ranks` are the average ranks, and the last line is $(R_1 - n_1(n_1+1)/2)/(n_1 n_0)$, here with $`n_1 = 22\,041`$ wins and $`n_0 = 21\,775`$ losses, about $4.8 \times 10^8$ pairs that the formula never lists.

It prints, in under a second:

```text
learn/runs/g3-sanity/models/it02.json: log-loss 0.5958, AUC 0.7246
  0.0-0.1:   4543 rows, predicted 0.044, won 0.082
  0.1-0.2:    303 rows, predicted 0.149, won 0.165
  0.2-0.3:   1388 rows, predicted 0.264, won 0.336
  0.3-0.4:   2463 rows, predicted 0.347, won 0.331
  0.4-0.5:  10869 rows, predicted 0.467, won 0.466
  0.5-0.6:  15099 rows, predicted 0.538, won 0.523
  0.6-0.7:   1517 rows, predicted 0.640, won 0.711
  0.7-0.8:   2252 rows, predicted 0.760, won 0.694
  0.8-0.9:    871 rows, predicted 0.820, won 0.672
  0.9-1.0:   4511 rows, predicted 0.960, won 0.921
learn/runs/linear/models/it24.json: log-loss 0.5951, AUC 0.7196
  0.0-0.1:   4079 rows, predicted 0.051, won 0.075
  0.1-0.2:    656 rows, predicted 0.134, won 0.145
  0.2-0.3:    634 rows, predicted 0.263, won 0.300
  0.3-0.4:   2471 rows, predicted 0.358, won 0.326
  0.4-0.5:  11168 rows, predicted 0.468, won 0.461
  0.5-0.6:  16031 rows, predicted 0.535, won 0.524
  0.6-0.7:   1125 rows, predicted 0.653, won 0.718
  0.7-0.8:   2174 rows, predicted 0.761, won 0.691
  0.8-0.9:   1174 rows, predicted 0.833, won 0.700
  0.9-1.0:   4304 rows, predicted 0.956, won 0.924
learn/runs/linear/models/it00.json: log-loss 0.6404, AUC 0.6243
  0.0-0.1:    964 rows, predicted 0.051, won 0.043
  0.1-0.2:   1614 rows, predicted 0.154, won 0.093
  0.2-0.3:   1577 rows, predicted 0.248, won 0.135
  0.3-0.4:   5485 rows, predicted 0.372, won 0.508
  0.4-0.5:  11096 rows, predicted 0.449, won 0.538
  0.5-0.6:  13607 rows, predicted 0.553, won 0.490
  0.6-0.7:   5960 rows, predicted 0.626, won 0.499
  0.7-0.8:   1047 rows, predicted 0.753, won 0.906
  0.8-0.9:   1320 rows, predicted 0.851, won 0.903
  0.9-1.0:   1146 rows, predicted 0.945, won 0.966
```

The numbers agree with section 4.7.3 and `worked.py` example 4.13. The loop's first model (`it00`) is furthest from the diagonal in the 0.7–0.8 bin (0.906 won, 0.753 predicted), and almost as far in the middle bins: of the positions it gives 0.3–0.4, the side to move won 0.508 (predicted 0.372), and of those it gives 0.6–0.7 only 0.499 (predicted 0.626). It has learned the extremes (sealed goals, bins 0.0–0.1 and 0.9–1.0, are close) but its middle-game judgement is close to noise, which its AUC of 0.6243 also shows. It was fitted to the games of a bot whose search used zero weights, which teach little about ordinary positions.

## Exercise 4.8

A script (illustration), not from the repository, run from the repository root:

```python
import csv, gzip
import numpy as np

with gzip.open(".ai/specs/research/2026-12-13-a-more/s02/bots.csv.gz", "rt", newline="") as f:
    r = csv.reader(f); h = next(r); rows = list(r)
fi, si = h.index("progress"), h.index("seal")
X = np.array([row[fi:fi + 15] for row in rows], dtype=float)
seal = np.array([row[si] for row in rows], dtype=int)
y = np.array([row[-1] for row in rows], dtype=float)
_, game = np.unique(np.array([",".join(row[:3]) for row in rows]), return_inverse=True)
A = np.zeros((len(y), 64))                 # one (bias, 15 weights) block per seal state
for s in range(4):
    A[seal == s, 16 * s] = 1.0
    A[seal == s, 16 * s + 1:16 * s + 16] = X[seal == s]
BIAS = [0, 16, 32, 48]

def run(test, scale=True, eta=1.0, steps=300):
    train, S = ~test, A
    if scale:                              # standardise on the training rows, not the bias columns
        mu, sd = A[train].mean(0), A[train].std(0)
        sd[sd < 1e-9] = 1.0; mu[BIAS], sd[BIAS] = 0.0, 1.0
        S = (A - mu) / sd
    w = np.zeros(64)
    for _ in range(steps):
        p = 1.0 / (1.0 + np.exp(-(S[train] @ w)))
        w -= eta * S[train].T @ (p - y[train]) / train.sum()
    loss = lambda m: float(np.mean(np.logaddexp(0.0, S[m] @ w) - y[m] * (S[m] @ w)))
    return loss(train), loss(test)

games = game.max() + 1
print(f"{len(y)} rows, {games} games")
for seed in range(1, 6):
    rng = np.random.default_rng(seed)
    g = run(np.isin(game, rng.choice(games, games // 5, replace=False)))
    r_ = run(rng.random(len(y)) < 0.2)
    print(f"split {seed}: by game train {g[0]:.4f} test {g[1]:.4f} | by row train {r_[0]:.4f} test {r_[1]:.4f}")
test = np.isin(game, np.random.default_rng(1).choice(games, games // 5, replace=False))
for eta in (1e-4, 1e-5):
    print(f"raw features, eta {eta:g}: train %.4f test %.4f" % run(test, scale=False, eta=eta))
```

It prints, in under a minute on one core:

```text
43816 rows, 940 games
split 1: by game train 0.5804 test 0.6238 | by row train 0.5904 test 0.5817
split 2: by game train 0.5852 test 0.6034 | by row train 0.5891 test 0.5872
split 3: by game train 0.5855 test 0.6028 | by row train 0.5885 test 0.5898
split 4: by game train 0.5857 test 0.6024 | by row train 0.5892 test 0.5866
split 5: by game train 0.5828 test 0.6129 | by row train 0.5885 test 0.5896
raw features, eta 0.0001: train 0.6058 test 0.6379
raw features, eta 1e-05: train 0.6226 test 0.6404
```

**The split.** Split by game, the held-out loss is above the training loss in every one of the five splits (by 0.0434, 0.0182, 0.0173, 0.0167 and 0.0301), and it varies from 0.6024 to 0.6238 between splits. Split by row, the held-out and training losses are within 0.01 of each other, in both directions, and the held-out loss varies only from 0.5817 to 0.5898. A row split lets every held-out position have siblings of its own game in the training set; the model is judged partly on games it has seen (section 4.5.2), and the held-out loss looks both better and more precise than it is. With about 188 held-out games, the true uncertainty is that of 188 units, not of about 8 800 rows.

**The scaling.** On raw features the learning rate must stay below about 0.0001661 because of `space` (section 4.4.2). At $\eta = 10^{-4}$, 300 steps leave the training loss at 0.6058, well above the 0.5804 that standardised features reach on the same split; at $10^{-5}$, 0.6226. The weights of small-valued features (parity, the path counts) have hardly moved.

## Exercise 4.9

```console
$ python3 learn/test_loop.py Train
.........
----------------------------------------------------------------------
Ran 9 tests in 6.286s

OK
```

The test `test_the_fit_is_the_minimum` fits `train.fit(x, y, 5.0)` to 400 random rows of four features on very different scales, and checks that

```math
\mathbf{a}^\top(\mathbf{p} - \mathbf{y}) + 5.0\, \mathbf{w} \odot \boldsymbol{\sigma} \approx \mathbf{0},
```

where $\mathbf{a}$ holds the standardised features, $\mathbf{w}$ the raw weights, $\boldsymbol{\sigma}$ the standard deviations and $\odot$ the element-wise product. The trainer minimises the summed log-loss plus $\tfrac{\lambda}{2}\lVert\mathbf{w}'\rVert^2$ over the *standardised* weights $\mathbf{w}'$ (section 4.3.3). Its gradient with respect to $\mathbf{w}'$ is $\mathbf{a}^\top(\mathbf{p} - \mathbf{y}) + \lambda\mathbf{w}'$ (section 4.2.2, summed; plus the penalty's gradient), and at a minimum of a convex differentiable function the gradient is zero. The file stores raw weights, $w_j = w'_j / \sigma_j$ (section 4.4.2), so $\mathbf{w}' = \mathbf{w} \odot \boldsymbol{\sigma}$: that is why the test multiplies by the standard deviations. The bias is not in $\mathbf{a}$ here because its own condition is the one of Exercise 4.3. The test passes when every component is below $10^{-4}$, which shows the returned weights are the minimum, not merely a point with a low loss.
