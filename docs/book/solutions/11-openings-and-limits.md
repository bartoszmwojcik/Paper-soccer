# Solutions to chapter 11

Solutions to the pen-and-paper and code exercises of [chapter 11](../11-openings-and-limits.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; once `bot-tune` was built, each command ran in about a second.

## Exercise 11.7

**(a)** Number the games $1, \dots, n$ and let cluster $j$ hold $m_j$ of them. $\mathrm{Var}\left(\sum_i X_i\right) = \sum_i \sum_{i'} \mathrm{Cov}(X_i, X_{i'})$, a sum of $n^2$ terms. Sort them:

- $i = i'$: $n$ terms, each $\mathrm{Var}(X_i) = \sigma^2$. Total $n\sigma^2$.
- $i \ne i'$, same cluster $j$: $m_j$ choices of $i$ and $m_j - 1$ of $i'$, so $m_j(m_j - 1)$ ordered pairs, each $\rho\sigma^2$. Over all clusters: $\rho\sigma^2 \sum_j (m_j^2 - m_j) = \rho\sigma^2\left(\sum_j m_j^2 - n\right)$, because $\sum_j m_j = n$.
- $i$ and $i'$ in different clusters: covariance 0.

So $\mathrm{Var}\left(\sum_i X_i\right) = \sigma^2\left[n + \rho\left(\sum_j m_j^2 - n\right)\right]$, and dividing by $n^2$,

$$
\mathrm{Var}(\hat p) = \frac{\sigma^2}{n}\left[1 + \rho\left(\frac{\sum_j m_j^2}{n} - 1\right)\right] = \frac{\sigma^2}{n}\left[1 + \rho(\tilde m - 1)\right].
$$

**(b)** Each cluster has $m_j = 2$, so $\tilde m = \sum_j 4 / 400 = 800/400 = 2$, and $\mathrm{DEFF} = 1 + (-0.1)(2 - 1) = 0.9$. The effective number of games is $400 / 0.9 = 444.4$: pairing the colours makes the 400 games worth more than 400 independent ones.

**(c)** With seeds as clusters, $\tilde m = 2$ again, so $0.97 = 1 + \rho(2 - 1)$ and $\rho = -0.03$: a slight negative correlation between the two games of a seed. (With the unrounded design effect 0.967, seeds as the unit as `worked.py` example 11.6 computes it, $\rho = -0.033$; the script of exercise 11.14 groups by start clusters instead and prints 1.059.) It is small, and with 200 seeds it is within noise of 0; but it has the sign [chapter 3](../03-measuring-strength.md#342-the-mathematics-pairing-and-its-variance) predicts for colours swapped.

## Exercise 11.8

**(a)** From the empty board all 8 passes from the centre are one-pass moves, so there are **8 starts**. `N` and `S` are their own mirror images; `NE`/`NW`, `E`/`W` and `SE`/`SW` are three mirror pairs. Clusters: $2 + 3 = $ **5**. (`bot-tune starts --random 1` prints "8 distinct starts, 5 clusters".)

**(b)** With $N = 8$ and $n = 200$: a given start is missed with probability $(7/8)^{200} = 2.5 \times 10^{-12}$, so the expected number of distinct starts is $8\,(1 - 2.5 \times 10^{-12})$, which is 8 to eleven decimal places. By the union bound, the probability that *some* start is missed is at most $8 \cdot (7/8)^{200} = 2.0 \times 10^{-11}$. 200 seeds reach every one-move start.

**(c)** After the first move the segment from the centre is drawn, and a pass may not reuse a drawn segment, so the ball has 7 passes, not 8 (and, as the chapter shows, each ends at a fresh point, so each is a one-pass move): $8 \cdot 7 = 56$. The clusters are not $56/2 = 28$ because two starts, `N N` and `S S`, are their own mirror images: each forms a cluster alone. The other 54 form 27 pairs: $2 + 27 = 29$. (This is a small case of Burnside's lemma: the number of orbits is the average number of fixed points, $(56 + 2)/2 = 29$.)

## Exercise 11.9

**(a)** At 800 independent games, $\mathrm{SE} = 347.4/\sqrt{800} = 12.28$ Elo.

- For +17: $17/12.28 = 1.384$, and $\Phi(1.384 - 1.96) = \Phi(-0.576) = 0.282$.
- For +30: $30/12.28 = 2.442$, and $\Phi(2.442 - 1.96) = \Phi(0.482) = 0.685$.

**(b)** For 90% power the gain must lie $1.96 + 1.2816$ standard errors above 0: $n = \left((1.96 + 1.2816) \cdot 347.4 / 30\right)^2 = (37.54)^2 \approx 1409$ games.

**(c)** With the design effect 1.29, $\mathrm{SE} = 347.4 \cdot \sqrt{1.29/800} = 13.95$, and the power for +17 falls from 0.282 to $\Phi(17/13.95 - 1.96) = 0.229$, as in the chapter (`worked.py` example 11.7). The follow-up's pooled run had less than one chance in four of showing a true +17.

## Exercise 11.10

**(a)** $\mathit{sd}' = 31\,\mathit{sd} + 7$. Modulo 7, $31 \equiv 3$ and $7 \equiv 0$, so $\mathit{sd}' \equiv 3\,\mathit{sd} \pmod 7$. Then $\mathit{sd}'' = 31\,\mathit{sd}' + 7 \equiv 3\,\mathit{sd}' \equiv 9\,\mathit{sd} \equiv 2\,\mathit{sd} \pmod 7$. Both depend on $\mathit{sd}$ only through $\mathit{sd} \bmod 7$. (The same holds for $\mathit{sd}''' \equiv 6\,\mathit{sd}$.)

**(b)** With moduli 8, 7, 7, 7, the first pass is chosen by $\mathit{sd} \bmod 8$ and the other three by $\mathit{sd} \bmod 7$ (part a; the position after each pass is itself determined by the earlier choices). By the Chinese remainder theorem, since 8 and 7 are coprime, the pair $(\mathit{sd} \bmod 8, \mathit{sd} \bmod 7)$ determines and is determined by $\mathit{sd} \bmod 56$. So the opening depends only on $\mathit{sd} \bmod 56$, and there are at most 56 such openings.

**(c)** With $\mathit{sd}' = 28\,\mathit{sd} + 7$: $28 \equiv 0$ and $7 \equiv 0 \pmod 7$, so $\mathit{sd}' \equiv 0 \pmod 7$ for every seed, and likewise $\mathit{sd}''$ and $\mathit{sd}'''$. Every pass with 7 choices would take index 0, the first legal pass in the list. The opening would depend only on $\mathit{sd} \bmod 8$: at most **8** openings for all seeds. A multiplier that shares a factor with a modulus throws that modulus's information away.

## Exercise 11.11

With $\delta_{\text{eq}} = 35$:

| interval | verdict | why |
|---|---|---|
| (a) +63 (+37 … +92) | gain shown | $\theta_- = 37 > 0$; not equivalence, since $\theta_+ > 35$ |
| (b) +44 (−2 … +86) | not proven | $\theta_- \le 0 \le \theta_+$, and $\theta_+ = 86 > 35$ |
| (c) +17 (−10 … +44) | not proven | $\theta_+ = 44 > 35$ |
| (d) −2 (−21 … +15) | equivalence | $-35 < -21$ and $15 < 35$ |
| (e) +30 (−5 … +66) | not proven | $\theta_+ = 66 > 35$ |

(Verdict (a) is from the ceiling match, whose interval [section 11.2](../11-openings-and-limits.md#112-games-that-do-not-vary) showed to be too narrow; the classification applies the rule to the interval as given.)

With a margin of 50 instead, (c) would become **equivalence** ($-50 < -10$ and $44 < 50$); (b) and (e) stay "not proven" (86 and 66 exceed 50). A wide enough margin turns any interval into "equivalence". That is why the margin must be fixed before the data, from what matters for the decision (here, for example, the Elo a product change would have to gain to be worth its cost), not chosen afterwards to fit the interval.

## Exercise 11.12

The six commands print:

```text
200 seeds (9201 to 9400), 1 random complete moves from the empty board: 8 distinct starts, 5 clusters (a start and its mirror image), largest cluster 56 seeds
200 seeds (9201 to 9400), 2 random complete moves from the empty board: 54 distinct starts, 29 clusters (a start and its mirror image), largest cluster 13 seeds
200 seeds (9201 to 9400), 3 random complete moves from the empty board: 175 distinct starts, 144 clusters (a start and its mirror image), largest cluster 5 seeds
200 seeds (9201 to 9400), 4 random complete moves from the empty board: 197 distinct starts, 191 clusters (a start and its mirror image), largest cluster 2 seeds
10000 seeds (1 to 10000), 2 random complete moves from the empty board: 56 distinct starts, 29 clusters (a start and its mirror image), largest cluster 389 seeds
10000 seeds (1 to 10000), 3 random complete moves from the empty board: 512 distinct starts, 257 clusters (a start and its mirror image), largest cluster 67 seeds
```

- One move: 8 starts and 5 clusters, as in exercise 11.8. Two moves: 54 of the 56 starts on 200 seeds, all 56 on 10 000, and 29 clusters, as in [section 11.3.2](../11-openings-and-limits.md#1132-the-mathematics-starts-clusters-and-the-design-effect).
- Three moves: 175 starts on 200 seeds and 512 on 10 000. Three moves have hundreds of starts, so 200 seeds land mostly on different ones (a cluster holds at most 5 seeds). Their clusters are about half the starts ($257 \approx (512 + 2)/2$), as the mirror pairing predicts.
- Four moves: 197 distinct starts in 200 seeds, almost one per seed.

So the number of clusters stops growing with the seeds only when the seeds outnumber the starts many times over: for two moves, at about 200 seeds; for three, far beyond 200; for four, far beyond any match the project played. With three or more random moves, every new seed is almost always a new cluster, and the design effect is close to 1 (worked example 11.6). (Note that a different seed range gives slightly different counts: the last run's seeds 10001–10200 gave 154 starts in 131 clusters for three moves.)

## Exercise 11.13

The pooled command prints, among its lines:

```text
files: .ai/specs/research/2026-12-16-opening-confirmation/oc.csv, .ai/specs/research/2026-12-16-opening-random3/oc3.csv
games: 800 on 400 seeds (9201-9800); dropped degenerate seeds: none (0 games); cut off at 300 moves: 0
| 1 | `search-learned-mlp:250000+open:10:1000000` | +17 | -8 … +43 | 420/800 (52%) |
## Elo, 95% bootstrap over clusters of seeds (156 clusters, largest 13 seeds, 1000 resamples)
| `search-learned-mlp:250000+open:10:1000000` | +17 | -10 … +44 |
```

and the new games alone:

```text
| 2 | `search-learned-mlp:250000+open:10:1000000` | -9 | -44 … +23 | 195/400 (49%) |
## Elo, 95% bootstrap over clusters of seeds (127 clusters, largest 4 seeds, 1000 resamples)
| `search-learned-mlp:250000+open:10:1000000` | -9 | -42 … +28 |
```

For the new games alone the two intervals have about the same width (67 over seeds, 70 over clusters): the clusters hold at most 4 seeds, so the design effect is 1.05 (worked example 11.6), close to the seeds' 1.01. The pooled games include the confirmation run's 29 large clusters (up to 13 seeds); its design effect rises from 1.08 (seeds) to 1.29 (clusters), and the interval widens from 51 to 54 Elo. The widening is smaller than in the confirmation run alone (74 to 88) because in the pooled run the 127 small clusters carry half the games. The bootstrap widths and the design effects are two views of the same fact, and their agreement is only approximate: the bootstrap's percentile ends have Monte Carlo error, and the formula uses the normal approximation.

## Exercise 11.14

A possible script, standard library only (illustration):

```python
import csv, math, sys
from collections import defaultdict
games, starts = sys.argv[1], sys.argv[2]
rows = list(csv.DictReader(open(games)))
cluster = {int(r["seed"]): r["cluster"] for r in csv.DictReader(open(starts))}
deep = next(i for i in sorted({r["a"] for r in rows}) if "+open:" in i)
n = len(rows)
k = sum(r["winner"] == deep for r in rows)
p = k / n
tot = defaultdict(lambda: [0, 0])          # cluster -> [wins, games]
for r in rows:
    c = tot[cluster[int(r["seed"])]]
    c[0] += r["winner"] == deep
    c[1] += 1
G = len(tot)
var = G / (G - 1) * sum((y - p * m) ** 2 for y, m in tot.values()) / n ** 2
se_b = math.sqrt(p * (1 - p) / n)
se_c = math.sqrt(var)
deff = var / se_b ** 2
slope = 400 / (math.log(10) * p * (1 - p))
print(f"score {k}/{n} = {p:.4f}, Elo {400 * math.log10(p / (1 - p)):+.1f}, {G} clusters")
print(f"SE binomial {se_b:.5f}, clustered {se_c:.5f}, design effect {deff:.3f}, effective games {n / deff:.1f}")
print(f"95% half-width in Elo: independent ±{1.96 * slope * se_b:.1f}, clustered ±{1.96 * slope * se_c:.1f}")
```

Run as `python3 deff.py .ai/specs/research/2026-12-16-opening-clock4/oc.csv .ai/specs/research/2026-12-16-opening-clock4/starts.csv`, it prints:

```text
score 217/400 = 0.5425, Elo +29.6, 131 clusters
SE binomial 0.02491, clustered 0.02563, design effect 1.059, effective games 377.7
95% half-width in Elo: independent ±34.2, clustered ±35.2
```

The bootstrap interval −5 … +66 around +30 has half-width 35.5 (35 below the estimate, 36 above): the formula's ±35.2 agrees to within a point.

`classes.py` on the four match files:

| run | classes | largest class | Kish's $n^2/\sum m^2$ |
|---|---|---|---|
| ceiling match (empty board) | 38 | 123 (30.8%) | 7.82 |
| confirmation (2 moves) | 94 | 15 (3.8%) | 58.35 |
| follow-up, new games (3 moves) | 97 | 16 (4.0%) | 58.27 |
| last run (3 moves) | 105 | 14 (3.5%) | 62.11 |

(Kish's numbers come from the class sizes: for the ceiling match, $400^2 / 20\,462$; the others the same way, from `collections.Counter` over (first, winner, moves).)

Kish's number estimates the distinct games only if a class's games are copies of one game. That is nearly true in the ceiling match, where 40 distinct positions in 1 200 show that the games followed a few lines. In the later runs it is false: their starts differ, their opening positions are mostly distinct (811 of 1 199 in the confirmation run), and two games that share (first mover, winner, length) are usually different games that happen to agree on three numbers. There, about 100 classes is simply what 400 games of lengths 18–63 by two winners and two seats produce, and Kish's 58–62 badly understates the evidence. That is the note's own warning: counting classes once "undercounts when games differ".
