# Solutions to chapter 4

Solutions to the pen-and-paper and code exercises of [chapter 4](../04-supervised-learning.md). The check-yourself answers are in the chapter, under each question.

## Exercise 4.6

**(a)** Write $u = 1 + e^{-z}$, so $\sigma = u^{-1}$ and $du/dz = -e^{-z}$. By the chain rule $\sigma' = -u^{-2} \cdot (-e^{-z}) = e^{-z}/u^2 = \sigma \cdot (e^{-z}/u)$, and $e^{-z}/u = (u - 1)/u = 1 - \sigma$. So $\sigma' = \sigma(1 - \sigma)$.

For the log-loss, $\partial \ell / \partial p = -y/p + (1 - y)/(1 - p) = \dfrac{-y(1 - p) + (1 - y)p}{p(1 - p)} = \dfrac{p - y}{p(1 - p)}$. Multiplying by $dp/dz = p(1 - p)$ gives $\partial \ell / \partial z = p - y$: the factor $p(1 - p)$ cancels, which is why the log-loss gradient never vanishes for a confident mistake.

**(b)** $\partial \ell_i / \partial \theta = (p_i - y_i)\tilde{\mathbf{x}}_i$. Differentiating again, only $p_i$ depends on $\theta$, with $\partial p_i / \partial \theta = p_i(1 - p_i)\tilde{\mathbf{x}}_i$, so the Hessian of $\ell_i$ is $p_i(1 - p_i)\tilde{\mathbf{x}}_i\tilde{\mathbf{x}}_i^\top$ and that of $L$ is the average $H = \frac1m\sum_i p_i(1 - p_i)\tilde{\mathbf{x}}_i\tilde{\mathbf{x}}_i^\top$. For any $\mathbf{v}$, $\mathbf{v}^\top H \mathbf{v} = \frac1m \sum_i p_i(1 - p_i)(\mathbf{v}^\top\tilde{\mathbf{x}}_i)^2 \ge 0$, since $0 < p_i < 1$ and a square is not negative.

**(c)** Take $y = 1$ and $g(z) = (1 - \sigma(z))^2$. Then $g' = -2(1 - \sigma)\sigma(1 - \sigma) = -2\sigma(1 - \sigma)^2$, and

$$
g'' = -2\bigl[\sigma'(1 - \sigma)^2 - 2\sigma(1 - \sigma)\sigma'\bigr] = -2\sigma'(1 - \sigma)(1 - 3\sigma) = -2\sigma(1 - \sigma)^2(1 - 3\sigma).
$$

For $\sigma < 1/3$, that is $z < -\ln 2$, the last factor is positive and $g'' < 0$: the function is concave there, so not convex. (It also flattens towards a constant as $z \to -\infty$, the vanishing gradient of section 4.2.2.)

## Exercise 4.7

The weight set `own` of the first linear learned evaluation has bias 4.9422. The non-zero products of weight and feature (`mobility` has weight 0; `k_own` and `d_own` are 0 because the owner's own goal is sealed):

| Feature | Weight | Value | Product |
|---|---|---|---|
| centre | −0.1107 | −3 | 0.3320 |
| reply_best | −0.1963 | 10 | −1.9631 |
| reply_average | 0.0341 | 31 | 1.0557 |
| own_goal_density | −0.0076 | 15 | −0.1136 |
| their_goal_density | 0.0518 | 7 | 0.3627 |
| k_attacked | 0.3457 | 3 | 1.0370 |
| d_attacked | −0.4005 | 6 | −2.4033 |
| space | −0.0005 | 154 | −0.0764 |

Sum: $4.9422 + 0.3320 - 1.9631 + 1.0557 - 0.1136 + 0.3627 + 1.0370 - 2.4033 - 0.0764 = 3.1733$ (the products are rounded; the unrounded sum is 3.1732658…, as GHCi prints). So $p = \sigma(3.1733) = 1/(1 + e^{-3.1733}) = 1/(1 + 0.0419) = 0.9598$, and since the owner won, the log-loss is $-\ln 0.9598 = 0.0410$.

The bias, 4.9422, dominates: with its own goal sealed the owner cannot lose by a goal. Note the large negative term of `d_attacked`: each pass of distance to the goal it attacks costs the owner 0.4005 of logit, so being 6 passes away costs 2.4033. (In the actual game the owner scored with the next move.)

## Exercise 4.8

**(a)** The derivative of $L$ with respect to the bias is $\frac1m\sum_i (p_i - y_i)$ (section 4.2.2, with $\partial z/\partial w_0 = 1$). At an interior minimum of a differentiable function the gradient is zero, so $\sum_i p_i = \sum_i y_i$, and dividing by $m$, the mean prediction equals the mean label.

**(b)** If every row of a state has $y = 1$, the log-loss keeps falling as the bias grows: $\ln(1 + e^{-z}) \to 0$ as $z \to \infty$, so there is no minimum, and Newton's method would push the bias towards infinity (the model file would get an enormous or infinite number, which the engine refuses). A tiny penalty $\tfrac12 \cdot 10^{-6} w_0^2$ makes the penalised loss grow again for very large $w_0$, so a finite minimum exists; on normal data it moves the bias by a negligible amount. The project's test `test_one_sided_results_stay_finite` checks exactly this case.

## Exercise 4.9

**(a)** From $b = 0$, $w = 0.125$ the gradient is $(0.2143, 0.5149)$ (`worked.py` example 4.6). With $\eta = 0.1$: $b = -0.02143$, $w = 0.125 - 0.05149 = 0.07351$. The logits are $-0.02143 + 5 \cdot 0.07351 = 0.3461$ and $-0.02143 + 10 \cdot 0.07351 = 0.7137$, the probabilities $0.5857$ and $0.6712$, and the loss $\tfrac12(-\ln(1 - 0.5857) - \ln 0.6712) = \tfrac12(0.8811 + 0.3987) = 0.6399$, lower than 0.6528.

**(b)** With $\eta = 1$ the first step gives $b = 0$, $w = 1.25$: logits 6.25 and 12.5, probabilities 0.9981 and 1.0000, and a loss of 3.126 (the first position, a loss for the bot, is now predicted as a near-certain win). The second step gives $b = -0.4990$, $w = -1.2452$ and a loss of 6.4759. The loss rises at every step: the step is too long for the curvature, as in the quadratic of section 4.3.2 with $\eta > 2/c$. (Here $c = \tfrac14 \cdot \tfrac12(5^2 + 10^2) = 15.6$ in the direction of $w$, so $\eta$ must be below about 0.13; 0.1 was safe, 1 is not.)

**(c)** The two positions are *separable*: any $w > 0$ with $b = -7.5 w$ gives the first a logit of $-2.5w$ and the second $+2.5w$. As $w \to \infty$ both predictions go to the correct label and the loss $\ln(1 + e^{-2.5w})$ goes to 0, without ever reaching it. For any $\varepsilon > 0$, $w > \ln(1/(e^{\varepsilon} - 1))/2.5$ gives a loss below $\varepsilon$. So the minimum does not exist, and gradient descent with a small step would grow $w$ for ever, ever more slowly. An L2 penalty $\tfrac{\lambda}{2}w^2$ grows without limit as $w$ grows, so the penalised loss has a finite minimum. With 2 positions and 2 parameters the data can be fitted perfectly; [chapter 2](../02-evaluation-by-hand.md#263-case-study-the-fitted-weights-of-the-trap-aware-evaluation)'s fit to four games, ten weights reaching the thousands, is the same phenomenon in a softer form: too few rows for the parameters.

## Exercise 4.10

The probabilities $\sigma(z)$ are 0.5198, 0.4886, 0.5363, 0.4614, 0.5658, 0.4553 (bot, owner, bot, owner, bot, owner). The positives (the owner's positions, $y = 1$) have 0.4886, 0.4614, 0.4553; the negatives (the bot's, $y = 0$) 0.5198, 0.5363, 0.5658. Every one of the $3 \times 3 = 9$ pairs has the negative above the positive, so $\mathrm{AUC} = 0/9 = 0$: perfectly wrong.

The log-loss: for the bot's positions $-\ln(1 - p)$, for the owner's $-\ln p$: $0.7335, 0.7163, 0.7685, 0.7734, 0.8342, 0.7867$, mean **0.7688**, worse than a coin's 0.6931.

So in the opening the model leaned the wrong way: it slightly favoured the bot, who moved first, while the owner won. The margins are tiny (all six probabilities are within 0.07 of one half), and one game decides nothing: the chapter's AUC of 0.9423 for the whole game comes from the moves after the seal. It illustrates the project's finding ([chapter 8](../08-diagnosing-a-model.md#813-case-study-are-early-positions-decided)) that a static evaluation knows little in the early game.

## Exercise 4.11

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

## Exercise 4.12

A script (illustration), not from the repository, run from the repository root as `python3 judge.py learn/runs/g3-sanity/models/it02.json learn/runs/linear/models/it24.json learn/runs/linear/models/it00.json`:

```python
"""Exercise 4.12: log-loss, AUC and calibration of a linear model on the bot-game rows."""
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

## Exercise 4.13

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

## Exercise 4.14

```console
$ python3 learn/test_loop.py Train
.........
----------------------------------------------------------------------
Ran 9 tests in 6.286s

OK
```

The test `test_the_fit_is_the_minimum` fits `train.fit(x, y, 5.0)` to 400 random rows of four features on very different scales, and checks that

$$
\mathbf{a}^\top(\mathbf{p} - \mathbf{y}) + 5.0\, \mathbf{w} \odot \boldsymbol{\sigma} \approx \mathbf{0},
$$

where $\mathbf{a}$ holds the standardised features, $\mathbf{w}$ the raw weights, $\boldsymbol{\sigma}$ the standard deviations and $\odot$ the element-wise product. The trainer minimises the summed log-loss plus $\tfrac{\lambda}{2}\lVert\mathbf{w}'\rVert^2$ over the *standardised* weights $\mathbf{w}'$ (section 4.3.3). Its gradient with respect to $\mathbf{w}'$ is $\mathbf{a}^\top(\mathbf{p} - \mathbf{y}) + \lambda\mathbf{w}'$ (section 4.2.2, summed; plus the penalty's gradient), and at a minimum of a convex differentiable function the gradient is zero. The file stores raw weights, $w_j = w'_j / \sigma_j$ (section 4.4.2), so $\mathbf{w}' = \mathbf{w} \odot \boldsymbol{\sigma}$: that is why the test multiplies by the standard deviations. The bias is not in $\mathbf{a}$ here because its own condition is the one of Exercise 4.8. The test passes when every component is below $10^{-4}$, which shows the returned weights are the minimum, not merely a point with a low loss.
