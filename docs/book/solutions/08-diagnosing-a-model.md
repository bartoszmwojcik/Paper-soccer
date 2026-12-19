# Solutions to chapter 8

Solutions to the pen-and-paper and code exercises of [chapter 8](../08-diagnosing-a-model.md). The check-yourself answer is in the chapter, under its question. The Python commands need numpy and each ran in under ten seconds; the outputs of Exercise 8.6 were re-run at the book pin for this solution. The GHCi session (Exercise 8.7) needs the build of section 2.2.2 ([Appendix E](../appendix-e-running-the-code.md#e6-building-the-engine) describes it) and runs in a few seconds once built; its output was recorded at the book pin on the project's development machine.

## Exercise 8.2

**(a)** If every position is worth $v = 0.5$, the true spread is 0 and the observed win rates vary only by the playouts: $\mathrm{Var}(\bar y) = 0 + 0.25/n$ (section 8.1.2, with $E[v(1-v)] = 0.25$). The sample variance with divisor $m - 1$ has expectation $\mathrm{Var}(\bar y)$, so $E[\widehat{\mathrm{Var}}(\bar y)] = 0.25/n$. For each position $`E[\bar y(1 - \bar y)] = 0.25\,(n-1)/n`$, so the average over positions has the same expectation, and

```math
E\Bigl[\frac{\overline{\bar y(1-\bar y)}}{n-1}\Bigr] = \frac{0.25\,(n-1)/n}{n-1} = \frac{0.25}{n}.
```

By linearity of expectation ([A.8](../appendix-a-mathematics.md#a8-random-variables-expectation-and-variance)) the estimate has expectation $0.25/n - 0.25/n = 0$: it is unbiased for the true $\sigma_v^2 = 0$. The factor $(n-1)/n$ is exactly what the division by $n - 1$ instead of $n$ undoes; with $n$ in its place the estimate would have expectation $`0.25/n^2 > 0`$ even here.

**(b)** Write $X$ for the unclipped estimate. It has expectation 0 but is random: in some samples the win rates happen to scatter more than the playouts explain ($`X > 0`$), in others less ($`X < 0`$). The code reports $\sqrt{\max(X, 0)}$. Now $\max(X, 0) \ge X$ always, with strict inequality whenever $`X < 0`$, which happens with positive probability, so $`E[\max(X, 0)] > E[X] = 0`$. And $\sqrt{\max(X, 0)}$ is never negative and is positive whenever $`X > 0`$, which also happens with positive probability, so $`E[\hat\sigma_v] > 0`$: a perfectly balanced set reports a small spread on average. (By simulation, for the early group's design of $m = 100$ positions and $n = 24$ playouts, all worth exactly 0.5: $`X > 0`$ in about half the samples, the reported $\hat\sigma_v$ averages about 0.016, and 5% of samples report more than 0.05.)

So a rule that called a group balanced only if its estimated spread were 0 would never fire, and a bar just above the spurious level would decide by luck. The bar of 0.10, with the *upper bound* of an interval required to be under it, sits well above the spread that noise alone produces. The late group, whose spread is known to be large, checks the other side (the control of section 8.1.3).

**(c)** The binomial part for a 50/50 position is $0.25/n$. Setting $0.25/n = 0.0025$ (a tenth of 0.0250) gives $n = 100$ playouts per position. With the study's 24 it is $0.25/24 = 0.0104$, about 42% of the signal variance: hence the need to subtract it.

## Exercise 8.3

**(a)** Moves 1 to 4 have $x = (3, 1, 2, 2)$ and $y = (0.6, 0.4, 0.5, 0.7)$.

| pair | $x$ | $y$ | kind |
|---|---|---|---|
| 1, 2 | 3 > 1 | 0.6 > 0.4 | concordant |
| 1, 3 | 3 > 2 | 0.6 > 0.5 | concordant |
| 1, 4 | 3 > 2 | 0.6 < 0.7 | discordant |
| 2, 3 | 1 < 2 | 0.4 < 0.5 | concordant |
| 2, 4 | 1 < 2 | 0.4 < 0.7 | concordant |
| 3, 4 | 2 = 2 | 0.5 < 0.7 | tied in $x$ |

**(b)** $n_{\mathrm{c}} = 4$, $n_{\mathrm{d}} = 1$, $n_{\mathrm{p}} = 6$, $n_x = 1$, $n_y = 0$. So $\tau_a = (4 - 1)/6 = 0.5$ and $\tau_b = 3/\sqrt{(6 - 1)(6 - 0)} = 3/\sqrt{30} = 0.548$. Tau-b is larger because the tied pair is removed from the score's side of the denominator.

**(c)** The truth orders the moves 2, 3, 1, 4. Raising move 4's score above 3 (for example to 4) gives $x = (3, 1, 2, 4)$, whose order 2, 3, 1, 4 matches the truth exactly: all six pairs concordant, no ties, $\tau_b = 1$. No other single change does as well: the pair (1, 4) is discordant and (3, 4) tied, and only a change of move 4's score fixes both.


## Exercise 8.4

**(a)** By [A.2](../appendix-a-mathematics.md#a2-derivatives-and-the-chain-rule), the derivative of $-v \ln v$ is $-\ln v - 1$ and that of $-(1-v)\ln(1-v)$ is $\ln(1-v) + 1$. So

$$
H'(v) = \ln\frac{1-v}{v}, \qquad H''(v) = -\frac1v - \frac{1}{1-v} = -\frac{1}{v(1-v)}.
$$

At $v = 0.5$: $H(0.5) = \ln 2$, $H'(0.5) = \ln 1 = 0$ and $H''(0.5) = -1/0.25 = -4$. The second-order Taylor approximation ([A.4](../appendix-a-mathematics.md#a4-taylors-approximation)) is

```math
H(0.5 + h) \approx \ln 2 + 0 \cdot h + \tfrac12(-4)\,h^2 = \ln 2 - 2h^2,
```

so $\ln 2 - H(0.5 + h) \approx 2h^2$.

**(b)** Write each true value as $v = 0.5 + h$. If the values average 0.5, then $E[h] = 0$ and $E[h^2] = \mathrm{Var}(v) = \sigma_v^2$. Averaging (a) over positions,

```math
E[\ln 2 - H(v)] \approx 2\,E[h^2] = 2\sigma_v^2 .
```

The share of signal of section 8.1.2 is $\mathrm{Var}(v)/(\bar v(1-\bar v)) = \sigma_v^2/0.25 = 4\sigma_v^2$, so the most a perfect model can gain over a coin is about half the share of signal, in nats. The two halves of section 8.1.2, the split of the label variance and the floor of the log-loss, are two views of one quantity.

**(c)** Early positions: $2 \times 0.158^2 = 0.0499$, against the exact 0.0508. Half at 0.2 and half at 0.8: $h = \pm 0.3$, so $2 \times 0.09 = 0.18$, against the exact 0.1927. The approximation is good for small $h$ and worse for large $h$, where the terms beyond the second order are no longer small. It always falls short: the next term of the expansion is $\tfrac43 h^4$, which adds 0.0108 at $h = 0.3$ (0.1908), and the later terms are positive too. A practical reading: a share of signal of 0.10, as early in this project's games, caps what any evaluation could gain over a coin at about 0.05 nats per position.

## Exercise 8.5

**Prediction.** A natural guess is that any conflict makes the value worse at once. It does not: to first order the extra target only subtracts from the value's own progress, and it reverses that progress only when its weight is large enough.

$\lVert \mathbf{g}_v \rVert^2 = 2^2 + 1^2 = 5$ and $\mathbf{g}_v^\top \mathbf{g}_x = 2 \times (-2) + 1 \times 1 = -3$.

**(a)** $\Delta L_v \approx -\eta(5 + \omega \times (-3)) = -0.01 (5 - 3\omega)$:

| $\omega$ | $5 - 3\omega$ | $\Delta L_v$ |
|---|---|---|
| 0.1 | 4.7 | −0.047 |
| 1 | 2 | −0.02 |
| 3 | −4 | +0.04 |

**(b)** $`\Delta L_v > 0`$ when $`5 - 3\omega < 0`$, that is $`\omega > 5/3 \approx 1.67`$. Below that, the step still lowers the value loss, but by less than without the extra task: the guess "any conflict hurts at once" is wrong, conflict first *slows* learning and only harms it past $\omega = 5/3$.

**(c)** The gradients here conflict ($`\mathbf{g}_v^\top \mathbf{g}_x < 0`$), so any $`\omega > 0`$ slows the value's progress, and more weight slows it more. In section 8.6.3 the test loss of the value rises monotonically with $\omega$ (+0.00079 at 0.1 up to +0.00273 at 3), as if the extra targets pulled against the value on average. The real fit is not one small step, and the "pull" also includes the competition for 64 units, so this is an illustration of the mechanism, not a measurement of it.


## Exercise 8.6

**(a)** Pearson's $r$ is built from products of deviations from the means. When 93 positions sit near a win rate of 0.5 and a score near 0.5, and 7 sit at (1, 1) far from both means, those 7 products are large and positive and dominate the sum: the correlation measures mostly "forced positions are both scored and won high". Tau-b only asks, pair by pair, whether the two orders agree, and every pair counts once, however far apart its points are. A forced position takes part in at most $7 \times 93 = 651$ pairs with an open position and in $\binom72 = 21$ pairs with another forced one: 672 of the 4 950 pairs, 14%. Even if each of those pairs turned from discordant into concordant, the numerator $n_{\mathrm{c}} - n_{\mathrm{d}}$ would change by at most $2 \times 672$, so tau-b could move by at most about $`1\,344/4\,950 = 0.27`$; and the pairs among the forced positions are tied in the score, so they add nothing. The prediction: tau-b falls much less than Pearson when the forced positions are removed.

**(b)** The command prints a JSON report in about 2 seconds. Its key parts:

```text
"depths": [ { "nodes": 200000, "early": { "positions": 100, "forced": 7,
    "correlation": 0.6493716897904908, "mean_abs_prediction": 0.04648483999999999,
    "correlation_without_forced": 0.08392220953436913, "mean_abs_without_forced": 0.012349290322580635,
    "a128_correlation_without_forced": 0.026191669445761376, ... }, ..., "passes": true },
  { "nodes": 1000000, "early": { "correlation": 0.652..., "mean_abs_prediction": 0.0459... }, ..., "passes": true } ],
"verdict": { "chosen_nodes": 200000, "stage1": "pass" }
```

The early correlation at 200 000 nodes is 0.649 with all 100 positions and 0.084 without the 7 forced ones. (The `a128_…` fields are the wider refitted network, which the research notes call A128: 0.026 without the forced positions.)

**(c)** A script written for this solution, not from the repository (illustration). Run it from the repository root:

```python
import csv, statistics as st, sys
sys.path.insert(0, "learn")
from early_positions import kendall_tau_b
E = ".ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/playouts.csv"
S = ".ai/specs/research/2026-12-13-search-score-step0/score-200k.csv"
w = {}
for r in csv.DictReader(open(E)):
    if r["arm"] == "BotFirst":
        w.setdefault((r["seed"], r["k"]), []).append(float(r["result"]))
rows = [r for r in csv.DictReader(open(S)) if r["group"] == "early"]
for name, sel in (("all", rows), ("open", [r for r in rows if r["forced"] == "0"])):
    p = [float(r["p"]) for r in sel]
    y = [st.mean(w[(r["seed"], r["k"])]) for r in sel]
    print(name, len(sel), round(st.correlation(p, y), 3), round(kendall_tau_b(p, y), 3))
```

It prints (`statistics.correlation` is Pearson's $r$, Python 3.10 or later; the import needs numpy):

```text
all 100 0.649 0.125
open 93 0.084 -0.013
```

Pearson fell by 0.565, from 0.649 to 0.084; tau-b by 0.138, from 0.125 to −0.013. As predicted, the rank measure was carried by the forced positions much less: they lifted it by about 0.14, within the bound of 0.27 (of their 672 pairs, 649 are concordant, none discordant and 23 tied, so they push tau-b up, but only by their share of the pairs). The second line is the finding: on the 93 open positions both measures are near 0, so the teacher's early scores order these positions no better than a coin, whichever measure you use. The first line shows why a single Pearson correlation of 0.649 must not be read as "the teacher sees early positions": on all 100 positions, tau-b is only 0.125. The win rates take only 17 distinct values over 24 playouts, so many pairs are tied in $y$, which is why tau-b, not tau-a, is the right measure here.

## Exercise 8.7

**Prediction.** The champion is a linear model on the same 15 features as the first linear learned evaluation, so if the network's advantage on this position comes from its capacity, the champion's AUC should stay near 0.2560; if it comes from the self-play data, it should move towards 0.9070.

With `learn/runs/linear/models/it24.json` in place of the network, the session prints `185`, `134`, the safe ranks `[1,40,55,73,82,90,91,93,100,101,107,113,117,120,123]`, the three best moves `[(-2383,[SE,S,SW,SE,S,NW]),(-2461,[SE,S,SW,SE,W]),(-2476,[SE,S,SW,SE,E])]`, `[25]` for `N SW`, and `(597.5,0.33473389355742295)`: 593 (safe, unsafe) pairs ordered right and 9 tied, an AUC of 0.3347.

| model | safe ranks | `N SW` | AUC |
|---|---|---|---|
| first linear learned evaluation | 1, then 49 to 133 | 101 | 0.2560 |
| linear loop's last champion | 1, then 40 to 123 | 25 | 0.3347 |
| released network | 3 to 35 | 109 | 0.9070 |

So the AUC lands near the first linear model, far below the network. The champion, a linear model trained from zero by self-play, also puts one safe move first and also ranks the rest worse than chance, and it likes the losing `N SW` far more (25th). So the gain on this position is not from the self-play data alone: the two linear models, with the same 15 features and the same form, both fail to separate the safe moves, while the network, with the same features and more capacity, does. This is one position, so it illustrates chapter 5's conclusion that the network's gain was capacity; it does not prove it.
