# Solutions to chapter 3

Solutions to the pen-and-paper and code exercises of [chapter 3](../03-measuring-strength.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; each command ran in under ten seconds once `bot-tune` was built.

## Exercise 3.7

**(a)** Let $p = E(D) = 1/(1 + 10^{-D/400})$. Then $1 + 10^{-D/400} = 1/p$, so $10^{-D/400} = 1/p - 1 = (1 - p)/p$. Take $\log_{10}$ of both sides: $-D/400 = \log_{10}\frac{1-p}{p}$, so $D = -400 \log_{10}\frac{1-p}{p} = 400 \log_{10}\frac{p}{1-p}$.

**(b)**

- 59%: $400 \log_{10}(0.59/0.41) = 400 \log_{10} 1.4390 = 400 \cdot 0.15807 = 63.2$ Elo.
- 70%: $400 \log_{10}(0.7/0.3) = 400 \log_{10} 2.3333 = 400 \cdot 0.36798 = 147.2$ Elo, the chapter's bar.
- 220/376: $p/(1-p) = 220/156 = 1.4103$, $400 \log_{10} 1.4103 = 59.7$ Elo.

Note that the rounded 59% gives +63.2, while the exact score 220/376 = 58.5% gives +59.7: near 60% one percentage point is about 7 Elo, so rounding the score before converting costs several Elo.

**(c)** $E(-D) = \dfrac{1}{1 + 10^{D/400}}$. Multiply numerator and denominator by $10^{-D/400}$: $E(-D) = \dfrac{10^{-D/400}}{10^{-D/400} + 1}$. Adding $E(D) = \dfrac{1}{1 + 10^{-D/400}}$ gives $\dfrac{1 + 10^{-D/400}}{1 + 10^{-D/400}} = 1$.

## Exercise 3.8

With strengths $\pi_1, \pi_2$, $k_1$ wins of player 1 and $k_2$ of player 2, the log-likelihood is

$$
\ln \mathcal{L} = k_1 \ln \pi_1 + k_2 \ln \pi_2 - (k_1 + k_2) \ln(\pi_1 + \pi_2).
$$

Only the ratio $\pi_1/\pi_2$ matters; fix $\pi_2 = 1$ and write $\ln \mathcal{L}(\pi_1) = k_1 \ln \pi_1 - (k_1 + k_2)\ln(1 + \pi_1)$. Its derivative, $k_1/\pi_1 - (k_1 + k_2)/(1 + \pi_1) = 0$, gives $k_1(1 + \pi_1) = (k_1 + k_2) \pi_1$, so $k_1 = k_2 \pi_1$ and $\pi_1 = k_1/k_2$. The second derivative, $-k_1/\pi_1^2 + (k_1+k_2)/(1+\pi_1)^2$, equals $-k_2^2/k_1 + k_2^2/(k_1+k_2) < 0$ at $\pi_1 = k_1/k_2$, so this is a maximum. The Elo difference is $400 \log_{10} (\pi_1/\pi_2) = 400 \log_{10}(k_1/k_2)$.

**One MM round.** From $\pi = (1, 1)$ the denominators are $n_{12}/(\pi_1 + \pi_2) = (k_1+k_2)/2$, so $\pi_1^{\text{new}} = k_1 / ((k_1+k_2)/2) = 2k_1/(k_1+k_2)$ and $\pi_2^{\text{new}} = 2k_2/(k_1+k_2)$. Their ratio is already $k_1/k_2$; rescaling to geometric mean 1 does not change the ratio. One more round leaves the ratio unchanged, so the iteration stops: with two players MM converges in one step.

**When $k_2 = 0$.** Then $\ln \mathcal{L}(\pi_1) = k_1 \ln \pi_1 - k_1 \ln(1+\pi_1) = k_1 \ln\frac{\pi_1}{1+\pi_1}$, which increases for every $\pi_1$ and approaches 0 as $\pi_1 \to \infty$: there is no maximum, and the rating would be infinite. Adding half a win each way replaces $k_1, k_2$ by $k_1 + \frac12, \frac12$, so $\pi_1/\pi_2 = 2k_1 + 1$ is finite. For a 20–0 sweep, $400 \log_{10} 41 = 645.1$ Elo, which is what the project's test "a clean sweep stays finite" checks (`test/TournamentEloSpec.hs`, the case with `400 * logBase 10 41`).

## Exercise 3.9

**(a)** With $X \sim \text{Binomial}(20, p)$:

- $p = 0.5$: $P(X \ge 14) = \sum_{j=14}^{20}\binom{20}{j}/2^{20} = (38760 + 15504 + 4845 + 1140 + 190 + 20 + 1)/1048576 = 60460/1048576 = 0.0577$.
- $p = 0.8$: $P(X \le 13) = 1 - P(X \ge 14) = 0.0867$. A level that truly wins 80% fails the test about one time in twelve.

**(b)** $\lfloor (7 \cdot 40 + 9)/10 \rfloor = \lfloor 289/10 \rfloor = 28$ wins of 40. For $p = 0.5$, $P(X \ge 28) = 0.0083$ with $X \sim \text{Binomial}(40, 0.5)$. A longer series separates equal levels from clearly different ones much better: the false-pass rate falls from 5.8% to 0.8%.

**(c)** Because the bots are deterministic at their budgets and the seeds are fixed: each run plays exactly the same 20 games. The probabilities in (a) describe the chance over *choices of openings*, which the test makes once and freezes. A change to a bot can change some of the games and so flip the result; that is why the project re-measures a pair with a longer match before it touches the bar.

## Exercise 3.10

**(a)** At $p = 0.5$ the slope is $694.9$ Elo per unit of score and $\mathrm{SE}(\hat p) = \sqrt{0.25/100} = 0.05$. The half-width is $1.96 \cdot 694.9 \cdot 0.05 = 68.1$ Elo. (Check: a quarter of the 400 games doubles the 34.0 of the chapter.)

**(b)** At $p = 0.75$, $p(1-p) = 0.1875$. The slope is $400/(\ln 10 \cdot 0.1875) = 926.5$. The half-width is $1.96 \cdot 926.5 \cdot \sqrt{0.1875/n}$. Setting it to 35: $\sqrt{0.1875/n} = 35/(1.96 \cdot 926.5) = 0.019274$, so $n = 0.1875 / 0.019274^2 = 504.7$, that is **505 games**.

**(c)** In Elo, the half-width is $1.96 \cdot \frac{400}{\ln 10} \cdot \frac{1}{\sqrt{n\,p(1-p)}}$: it grows as $p(1-p)$ shrinks. At 75% the score's standard error is smaller than at 50% (the factor $\sqrt{p(1-p)}$), but each point of score is worth more Elo (the factor $1/(p(1-p))$), and the second effect wins. Lopsided matches measure Elo differences less precisely, game for game, than even ones.

## Exercise 3.11

The difference is $D = 242.88 - 181.17 = 61.71$. The expected score: $E = 1/(1 + 10^{-61.71/400}) = 1/(1 + 10^{-0.15428}) = 1/(1 + 0.70100) = 0.5879$. Expected wins: $94 \cdot 0.5879 = 55.26$ (the tournament record's win matrix, and `bot-tune elo`, print it rounded, 55). Standard deviation: $\sqrt{94 \cdot 0.5879 \cdot 0.4121} = 4.77$. Residual: $z = (50 - 55.26)/4.77 = -1.10$.

$\lvert z \rvert = 1.10 < 2$, so the pair is not among those beyond 2σ. The goal-access search beat the phase-aware alpha-beta less often than its rating predicts, which the project called an intransitivity, but by a margin chance explains easily. Its squared residual, 1.22, is one of the fifteen terms of $\chi^2 = 18.66$.

## Exercise 3.12

The commands, from the repository root:

```bash
T=.ai/specs/research/2026-11-30-bot-tournament
cabal run -v0 bot-tune -- elo $T/round1.csv $T/round2.csv
cabal run -v0 bot-tune -- elo --boot 200 $T/round1.csv $T/round2.csv
cabal run -v0 bot-tune -- elo --boot 5000 $T/round1.csv $T/round2.csv
```

The first prints the published table exactly. The rating tables of the three runs:

```text
--boot 1000 (the default)
| 1 | `search-access:200000` | +243 | +197 … +292 | 322/470 (69%) |
| 2 | `ab-phase:4` | +181 | +140 … +226 | 276/470 (59%) |
| 3 | `ab-access:4` | +138 | +98 … +177 | 242/470 (51%) |
| 4 | `strong` | +107 | +67 … +150 | 218/470 (46%) |
| 5 | `ab-trap:4` | +102 | +57 … +151 | 214/470 (46%) |

--boot 200
| 1 | `search-access:200000` | +243 | +199 … +291 | 322/470 (69%) |
| 2 | `ab-phase:4` | +181 | +141 … +231 | 276/470 (59%) |
| 3 | `ab-access:4` | +138 | +101 … +178 | 242/470 (51%) |
| 4 | `strong` | +107 | +69 … +158 | 218/470 (46%) |
| 5 | `ab-trap:4` | +102 | +62 … +153 | 214/470 (46%) |

--boot 5000
| 1 | `search-access:200000` | +243 | +198 … +291 | 322/470 (69%) |
| 2 | `ab-phase:4` | +181 | +140 … +226 | 276/470 (59%) |
| 3 | `ab-access:4` | +138 | +99 … +178 | 242/470 (51%) |
| 4 | `strong` | +107 | +67 … +151 | 218/470 (46%) |
| 5 | `ab-trap:4` | +102 | +56 … +152 | 214/470 (46%) |
```

The ratings, scores, win matrix and χ² (the other tables the command prints) do not change: they come from the fit on the data, not from the resamples. Only the interval ends change, by up to 8 Elo between 200 and 1000 resamples and by at most 1 between 1000 and 5000. That is the Monte Carlo error of the bootstrap: with few resamples the 2.5% and 97.5% points are estimated from few values (with 200, from the 6th and 196th). More resamples make the interval *stable*, not *narrower*: its width is set by the 47 seeds, which no number of resamples can increase.

## Exercise 3.13

```bash
T=.ai/specs/research/2026-11-30-bot-tournament
F=.ai/specs/research/2026-12-learned-eval/final
cabal run -v0 bot-tune -- elo $T/round1.csv
cabal run -v0 bot-tune -- elo $T/round1.csv $T/round2.csv $F/counts-learned.csv $F/counts-g3.csv
```

The three fits, for the three close bots:

| bot | round 1 alone (5 bots) | the tournament (6 bots) | with the learned bots (8 bots) |
|---|---|---|---|
| alpha-beta, goal access (`ab-access:4`) | +130 | +138 | +124 |
| the trap-aware search (`strong`) | +103 | +107 | +109 |
| alpha-beta, trap-aware (`ab-trap:4`) | +99 | +102 | +135 |

Round 1 alone prints `ab-phase:4` +167, `ab-access:4` +130, `strong` +103, `ab-trap:4` +99, the numbers in the record. The games among these bots are *the same games* in all three fits (the later files only add games with new bots), yet the trap-aware alpha-beta bot rises from last of the three to first when the learned bots join. The reason is the blind spot of [section 3.8.3](../03-measuring-strength.md#383-case-study-styles-hidden-behind-one-number): it beat the learned bots far more often than its rating predicted (42 and 45 of 94), and the fit, which must give it one number, raises that number. When the model fits poorly (χ² = 51.7 on 21 here, and already 15.8 on 6 degrees of freedom for round 1 alone), the ratings of bots within a few dozen Elo of each other depend on the panel, and "which of these is stronger" has no panel-free answer.

## Exercise 3.14

A solution script, not part of the repository; save it anywhere and run it from the repository root (illustration):

```python
import csv, math, random
from collections import defaultdict

rows = list(csv.DictReader(open(".ai/specs/research/2026-12-16-faster-l5-release/match/match.csv")))
by = defaultdict(list)
for r in rows:
    by[int(r["seed"])].append(r)
seeds = sorted(s for s, g in by.items() if any(int(r["moves"]) > 1 for r in g))
games = [r for s in seeds for r in by[s]]

def elo(sample):
    w = sum(r["winner"] == "l5-new" for r in sample)
    return 400 * math.log10((w + 0.5) / (len(sample) - w + 0.5))

def interval(draw):
    rng = random.Random(1)
    xs = sorted(elo(draw(rng)) for _ in range(1000))
    return xs[25], xs[975]

by_seed = interval(lambda rng: [r for _ in seeds for r in by[rng.choice(seeds)]])
by_game = interval(lambda rng: [rng.choice(games) for _ in games])
print(f"{len(games)} games on {len(seeds)} seeds, Elo {elo(games):+.1f}")
print(f"by seed: {by_seed[0]:+.1f} to {by_seed[1]:+.1f}")
print(f"by game: {by_game[0]:+.1f} to {by_game[1]:+.1f}")
```

It prints, in under a second:

```text
376 games on 188 seeds, Elo +59.6
by seed: +27.7 to +98.4
by game: +24.0 to +94.4
```

The seed-level interval is the published +28 … +98 exactly, because the script draws seeds as the project's tool does (`random.Random(1).choice`, 188 draws per resample, the 26th and 976th of 1000 sorted values). The game-level interval has almost the same width (70.4 against 70.7 Elo) but sits a few Elo lower: its random draws are different, so its Monte Carlo error differs. Resampling seeds instead of games changes little here, because the two games of a seed are close to independent. But [section 3.5.3](../03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) shows that the seed itself is not independent in this match: seeds 56 apart usually share their opening, and resampling the 57 groups of seeds with a common opening gives +13 … +109, much wider. The unit to resample is a question of how the data were produced: it must be the largest group within which games may depend on each other.

## Exercise 3.15

```text
47 seeds, 1000 resamples
search-access:200000 - strong: +136 (95% +89 to +181), above in 100.0% of the resamples
search-access:200000 - ab-phase:4: +62 (95% +18 to +106), above in 99.4% of the resamples
```

(About 6 seconds.) In the tournament table the goal-access search has +197 … +292, the trap-aware search +67 … +150 and the phase-aware alpha-beta +140 … +226.

- Goal-access search against the trap-aware search: the individual intervals do not overlap (150 < 197), and the difference's interval, +89 to +181, is far from 0. Both views agree.
- Goal-access search against the phase-aware alpha-beta: the individual intervals **overlap** (from +197 to +226), yet the difference's interval, +18 to +106, lies wholly above 0, and the goal-access search is ahead in 99.4% of the resamples. The difference is clear.

Why the intervals mislead ([section 3.5.3](../03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5), the pitfall on overlapping intervals): each individual interval contains noise that both bots share, because both are measured against the same anchor on the same resampled openings, so from resample to resample they move up and down together. The difference cancels that shared noise. Comparing intervals by overlap throws this away, so it is too cautious; compute the difference.

## Derivations referred to from the chapter

### Why the Bradley–Terry condition gives the maximum

[Section 3.3.2](../03-measuring-strength.md#332-the-mathematics-the-likelihood-and-its-maximum) shows that at an interior maximum every player's actual wins equal its expected wins. Here is the converse: any strengths that satisfy that condition are a maximum-likelihood fit.

Write the log-likelihood in the log-strengths $\beta_i = \ln \pi_i$. Since $\pi_i = e^{\beta_i}$, the pair $\{i, j\}$ contributes

$$
w_{ij}\beta_i + w_{ji}\beta_j - n_{ij}\ln\left(e^{\beta_i} + e^{\beta_j}\right).
$$

The first two terms are linear in β. The function $h(a, b) = \ln(e^a + e^b)$ is convex. Write $q = e^a/(e^a + e^b)$. Then $\partial h/\partial a = q$ and $\partial h/\partial b = 1 - q$, and since $dq/da = q(1-q)$ and $dq/db = -q(1-q)$, its matrix of second derivatives is

$$
q(1-q)\begin{pmatrix} 1 & -1 \\ -1 & 1 \end{pmatrix}, \qquad
\mathbf{v}^\top q(1-q)\begin{pmatrix} 1 & -1 \\ -1 & 1 \end{pmatrix}\mathbf{v} = q(1-q)(v_1 - v_2)^2 \ge 0
$$

for every vector $\mathbf{v}$: positive semi-definite. So each pair's term, a linear function minus $n_{ij}$ times a convex one, is concave in β, and so is their sum, $\ln \mathcal{L}$. A differentiable concave function lies below each of its tangent planes, so at a point where its gradient is zero it reaches its global maximum.

By the chain rule, $\partial \ln\mathcal{L}/\partial\beta_i = \frac{\partial \ln\mathcal{L}}{\partial \pi_i}\cdot\frac{d\pi_i}{d\beta_i} = \pi_i\,\partial \ln\mathcal{L}/\partial \pi_i$, and $\pi_i > 0$, so the gradient in β is zero exactly when the condition of section 3.3.2 holds. Any strengths that satisfy it are therefore a maximum-likelihood fit. If every two players are linked by a chain of pairs that played, the fit is also unique up to the common factor: the quadratic form above vanishes only for directions with $v_i = v_j$ for every pair that played, that is, only along "add the same number to every $\beta_i$", which multiplies every $\pi_i$ by the same factor. The same concavity is why MM, which never decreases $\ln\mathcal{L}$, cannot stop at a wrong stationary point.

### Why a 1–1 result in every pair keeps the order of a round robin

In a round robin where every pair played the same number $n$ of games, the condition of section 3.3.2 reads $W_i = n\sum_{j \ne i} \pi_i/(\pi_i + \pi_j)$. Suppose $\pi_i < \pi_k$. Compare $W_i$ and $W_k$ term by term:

- for each third player $j$, $\frac{\pi_i}{\pi_i + \pi_j} < \frac{\pi_k}{\pi_k + \pi_j}$, because $x/(x + \pi_j)$ increases with $x$;
- the remaining terms are $i$'s against $k$ and $k$'s against $i$: $\frac{\pi_i}{\pi_i + \pi_k} < \frac12 < \frac{\pi_k}{\pi_k + \pi_i}$.

So $W_i < W_k$: the fitted strengths are in the same order as the total wins. A 1–1 result added to every pair adds the same number, $m - 1$ for $m$ players, to every $W_i$, and keeps every pair's number of games equal, so the order of the totals, and with it the order of the ratings, does not change. With an uneven schedule this argument fails, and so can the order.
