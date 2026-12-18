# Solutions to chapter 8

Solutions to the pen-and-paper and code exercises of [chapter 8](../08-diagnosing-a-model.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; the Python commands need numpy and each ran in under ten seconds, and the GHCi session (Exercise 8.12) needs the build of section 2.2.2 ([Appendix E](../appendix-e-running-the-code.md#e6-building-the-engine) describes it) and runs in a few seconds once built.

## Exercise 8.6

**(a)** Given the position, the number of wins is binomial with $n$ trials and probability $v$, so $E[\bar y] = v$ and $\mathrm{Var}(\bar y) = v(1-v)/n$. Since $\mathrm{Var}(\bar y) = E[\bar y^2] - (E[\bar y])^2$, we have $E[\bar y^2] = v^2 + v(1-v)/n$. Then

$$
E[\bar y(1-\bar y)] = E[\bar y] - E[\bar y^2] = v - v^2 - \frac{v(1-v)}{n} = v(1-v) - \frac{v(1-v)}{n} = v(1-v)\,\frac{n-1}{n}.
$$

Dividing by $n - 1$: $E[\bar y(1-\bar y)]/(n-1) = v(1-v)/n$, which is exactly the binomial part of $\mathrm{Var}(\bar y)$. Averaging over positions, $\overline{\bar y(1-\bar y)}/(n-1)$ estimates $E[v(1-v)]/n$ without bias.

**(b)** $\hat\sigma_v^2 = 0.1322 - 0.0050 = 0.1272$, so $\hat\sigma_v = \sqrt{0.1272} = 0.357$, the note's late spread (`worked.py` example 8.1).

**(c)** The binomial part for a 50/50 position is $0.25/n$. Setting $0.25/n = 0.0025$ (a tenth of 0.0250) gives $n = 100$ playouts per position. With the study's 24 it is $0.25/24 = 0.0104$, about 42% of the signal variance: hence the need to subtract it.

## Exercise 8.7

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

## Exercise 8.8

**(a)** The floor is the average binary entropy. $H(0.2) = -0.2 \ln 0.2 - 0.8 \ln 0.8 = 0.2 \times 1.6094 + 0.8 \times 0.2231 = 0.3219 + 0.1785 = 0.5004$, and $H(0.8) = H(0.2)$, so the floor is 0.5004.

**(b)** A model that always says 0.5 pays $\ln 2 = 0.6931$ on every row, whatever the label. A perfect model can remove $0.6931 - 0.5004 = 0.1927$, the average Kullback–Leibler divergence of 0.5 from the true values.

**(c)** $\bar v = 0.5$, so $\mathrm{Var}(y) = 0.25$. $\mathrm{Var}(v) = 0.3^2 = 0.09$ (each value is 0.3 from the mean). The share of signal is $0.09/0.25 = 0.36$, against about 0.10 for the project's early positions (`worked.py` example 8.2): these labels would be more than three times as informative per row, and the gap between a coin and the floor almost four times the 0.0508 of `worked.py` example 8.3.

## Exercise 8.9

$\lVert \mathbf{g}_v \rVert^2 = 2^2 + 1^2 = 5$ and $\mathbf{g}_v^\top \mathbf{g}_x = 2 \times (-2) + 1 \times 1 = -3$.

**(a)** $\Delta L_v \approx -\eta(5 + \omega \times (-3)) = -0.01 (5 - 3\omega)$:

| $\omega$ | $5 - 3\omega$ | $\Delta L_v$ |
|---|---|---|
| 0.1 | 4.7 | −0.047 |
| 1 | 2 | −0.02 |
| 3 | −4 | +0.04 |

**(b)** $\Delta L_v > 0$ when $5 - 3\omega < 0$, that is $\omega > 5/3 \approx 1.67$. Below that, the step still lowers the value loss, but by less than without the extra task.

**(c)** The gradients here conflict ($\mathbf{g}_v^\top \mathbf{g}_x < 0$), so any $\omega > 0$ slows the value's progress, and more weight slows it more. In section 8.6.3 the test loss of the value rises monotonically with $\omega$ (+0.00079 at 0.1 up to +0.00273 at 3), as if the extra targets pulled against the value on average. The real fit is not one small step, and the "pull" also includes the competition for 64 units, so this is an illustration of the mechanism, not a measurement of it.

## Exercise 8.10

The command prints a JSON report. Its key parts:

```text
"depths": [ { "nodes": 200000, "early": { "positions": 100, "forced": 7,
    "correlation": 0.6493716897904908, "mean_abs_prediction": 0.04648483999999999,
    "correlation_without_forced": 0.08392220953436913, "mean_abs_without_forced": 0.012349290322580635,
    "a128_correlation_without_forced": 0.026191669445761376, ... }, ..., "passes": true },
  { "nodes": 1000000, "early": { "correlation": 0.652..., "mean_abs_prediction": 0.0459... }, ..., "passes": true } ],
"verdict": { "chosen_nodes": 200000, "stage1": "pass" }
```

(The fields named `a128_…` are the wider refitted network's numbers, which the research notes call A128.) Both depths pass (above 0.4622 and 0.0200); the verdict chooses 200 000 nodes. Without the 7 forced positions the teacher's early correlation is 0.084, against 0.026 for the wider refitted network: both a coin.

A recomputation with the standard library, written for this solution and run from the repository root (illustration):

```python
import csv, statistics as st
E = ".ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/playouts.csv"
S = ".ai/specs/research/2026-12-13-search-score-step0/score-200k.csv"
w = {}
for r in csv.DictReader(open(E)):
    if r["arm"] == "BotFirst":
        w.setdefault((r["seed"], r["k"]), []).append(float(r["result"]))
rows = [r for r in csv.DictReader(open(S)) if r["group"] == "early" and r["forced"] == "0"]
p = [float(r["p"]) for r in rows]
y = [st.mean(w[(r["seed"], r["k"])]) for r in rows]
print(len(rows), round(st.correlation(p, y), 4))
```

It prints `93 0.0839` (`statistics.correlation` is Pearson's $r$; Python 3.10 or later).

## Exercise 8.11

The section 8.4 command prints the committed report: ceiling 0.2382, static 0.0431, 10 000 nodes 0.0117, 200 000 nodes 0.0946, verdict `"ranking gap in both"`. With the two more-data fits added (about 9 seconds):

```bash
M=.ai/specs/research/2026-12-13-move-ranking
A=.ai/specs/research/2026-12-13-a-more/s01
python3 learn/early_positions.py ranking $M/playouts.csv static=$M/score-static.csv \
    10k=$M/score-10k.csv 200k=$M/score-200k.csv \
    base64=$A/score-base-64.csv more=$A/score-more3-22-64.csv
```

the new scorers get tau 0.021 (interval −0.057 to 0.097, 0.09 of the ceiling) for the base fit and −0.022 (−0.103 to 0.054, −0.09) for the more-data fit. The point estimates equal the more-data note's (0.021 and −0.022); the intervals differ a little from the note's because the bootstrap seeds follow the order in which the scorers are given. The verdict, computed from `static` and `200k` only, is unchanged. More data did not close the ranking gap: both intervals contain 0, and the more-data fit is, if anything, lower.

## Exercise 8.12

With `learn/runs/linear/models/it24.json` in place of the network, the session prints `185`, `134`, the safe ranks `[1,40,55,73,82,90,91,93,100,101,107,113,117,120,123]`, the three best moves `[(-2383,[SE,S,SW,SE,S,NW]),(-2461,[SE,S,SW,SE,W]),(-2476,[SE,S,SW,SE,E])]`, `[25]` for `N SW`, and `(597.5,0.33473389355742295)`: 593 (safe, unsafe) pairs ordered right and 9 tied, an AUC of 0.3347.

| model | safe ranks | `N SW` | AUC |
|---|---|---|---|
| first linear learned evaluation | 1, then 49 to 133 | 101 | 0.2560 |
| linear loop's last champion | 1, then 40 to 123 | 25 | 0.3347 |
| released network | 3 to 35 | 109 | 0.9070 |

The champion, a linear model trained from zero by self-play, also puts one safe move first and also ranks the rest worse than chance, and it likes the losing `N SW` far more (25th). So the gain on this position is not from the self-play data alone: the two linear models, with the same 15 features and the same form, both fail to separate the safe moves, while the network, with the same features and more capacity, does. This is one position, so it illustrates chapter 5's conclusion that the network's gain was capacity; it does not prove it.
