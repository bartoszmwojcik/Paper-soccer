# Solutions to chapter 3

Solutions to the pen-and-paper and code exercises of [chapter 3](../03-measuring-strength.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; each command ran in under ten seconds once `bot-tune` was built.

## Exercise 3.3

With strengths $\pi_1, \pi_2$, $k_1$ wins of player 1 and $k_2$ of player 2, the log-likelihood is

$$
\ln \mathcal{L} = k_1 \ln \pi_1 + k_2 \ln \pi_2 - (k_1 + k_2) \ln(\pi_1 + \pi_2).
$$

Only the ratio $\pi_1/\pi_2$ matters; fix $\pi_2 = 1$ and write $\ln \mathcal{L}(\pi_1) = k_1 \ln \pi_1 - (k_1 + k_2)\ln(1 + \pi_1)$. Its derivative, $k_1/\pi_1 - (k_1 + k_2)/(1 + \pi_1) = 0$, gives $k_1(1 + \pi_1) = (k_1 + k_2) \pi_1$, so $k_1 = k_2 \pi_1$ and $\pi_1 = k_1/k_2$. The second derivative, $-k_1/\pi_1^2 + (k_1+k_2)/(1+\pi_1)^2$, equals $`-k_2^2/k_1 + k_2^2/(k_1+k_2) < 0`$ at $\pi_1 = k_1/k_2$, so this is a maximum. The Elo difference is $400 \log_{10} (\pi_1/\pi_2) = 400 \log_{10}(k_1/k_2)$.

**One MM round.** From $\pi = (1, 1)$ the denominators are $n_{12}/(\pi_1 + \pi_2) = (k_1+k_2)/2$, so $\pi_1^{\text{new}} = k_1 / ((k_1+k_2)/2) = 2k_1/(k_1+k_2)$ and $\pi_2^{\text{new}} = 2k_2/(k_1+k_2)$. Their ratio is already $k_1/k_2$; rescaling to geometric mean 1 does not change the ratio. One more round leaves the ratio unchanged, so the iteration stops: with two players MM converges in one step.

**When $k_2 = 0$.** Then $\ln \mathcal{L}(\pi_1) = k_1 \ln \pi_1 - k_1 \ln(1+\pi_1) = k_1 \ln\frac{\pi_1}{1+\pi_1}$, which increases for every $\pi_1$ and approaches 0 as $\pi_1 \to \infty$: there is no maximum, and the rating would be infinite. Adding half a win each way replaces $k_1, k_2$ by $k_1 + \frac12, \frac12$, so $\pi_1/\pi_2 = 2k_1 + 1$ is finite. For a 20–0 sweep, $400 \log_{10} 41 = 645.1$ Elo, which is what the project's test "a clean sweep stays finite" checks (`test/TournamentEloSpec.hs`, the case with `400 * logBase 10 41`).

## Exercise 3.4

Let $X$ be the number of wins, $X \sim \text{Binomial}(n, p)$ ([Appendix A.9](../appendix-a-mathematics.md#a9-the-bernoulli-and-binomial-distributions)).

**(a)** At $n = 20$ and $p = 0.8$ the level fails when $X \le 13$, so $P(\text{fail}) = 1 - P(X \ge 14)$. The seven terms $`\binom{20}{j} 0.8^j\, 0.2^{20-j}`$ for $j = 14, \dots, 20$ are

| $j$ | $\binom{20}{j}$ | term |
|---|---|---|
| 14 | 38 760 | 0.1091 |
| 15 | 15 504 | 0.1746 |
| 16 | 4 845 | 0.2182 |
| 17 | 1 140 | 0.2054 |
| 18 | 190 | 0.1369 |
| 19 | 20 | 0.0576 |
| 20 | 1 | 0.0115 |

They add up to $P(X \ge 14) = 0.9133$, so $P(\text{fail}) = 0.0867$: a level that truly wins 80% fails the test about one time in twelve.

**(b)** At $n = 40$ the count has mean $40p$ and standard deviation $`\sqrt{40\,p(1-p)}`$. "At least 28" becomes "more than 27.5" (continuity correction).

- $p = 0.5$: mean 20, standard deviation $\sqrt{10} = 3.162$, $z = (27.5 - 20)/3.162 = 2.37$. Interpolating in the table of Appendix A.10 between $\Phi(2.3) = 0.9893$ and $\Phi(2.4) = 0.9918$ gives $\Phi(2.37) \approx 0.9911$, so an equal level passes with probability about $1 - 0.9911 = 0.009$. (The exact binomial value is 0.0083.) At 20 games it was 0.0577 (section 3.1.3).
- $p = 0.8$: mean 32, standard deviation $\sqrt{6.4} = 2.530$, $z = (27.5 - 32)/2.530 = -1.78$. The level fails when the count is at most 27, with probability $\Phi(-1.78) = 1 - \Phi(1.78) \approx 1 - 0.9624 = 0.038$, interpolating between $\Phi(1.7) = 0.9554$ and $\Phi(1.8) = 0.9641$. (Exact: 0.0432.) At 20 games it was 0.0867, from (a).

Both error rates fall: the false pass by a factor of about six, the false fail by a factor of about two.

**(c)** At $p = 0.7$: mean 28, standard deviation $\sqrt{8.4} = 2.898$, $z = (27.5 - 28)/2.898 = -0.17$. The level passes with probability $`P(Z > -0.17) = \Phi(0.17) \approx 0.567`$, interpolating between $\Phi(0.1) = 0.5398$ and $\Phi(0.2) = 0.5793$. (Exact: 0.5772.) At 20 games it was 0.608.

**What more games buy.** A level that sits exactly at the bar passes about half the time however many games are played: the mean count sits on the bar, and more games only narrow the spread around it. (It is a little above one half because 70% of 40 is a count the level can reach, and "at least 28" includes it.) Doubling the games sharpens the test only for levels away from the bar, as in (b), where the distribution moves away from the bar by more standard deviations. More games cannot make a test decide a question its bar puts on the knife's edge; to separate levels near 70% one must move the bar or ask a different question.

## Exercise 3.5

**(a)** The delta method of section 3.6.2 multiplies the score's standard error by the slope of $D(p) = 400 \log_{10}\frac{p}{1-p}$, that is $`g'(p) = \frac{400}{\ln 10 \; p(1-p)}`$. At $p = 0.75$, $p(1-p) = 0.1875$ and the slope is $400/(2.302585 \cdot 0.1875) = 926.5$ Elo per unit of score. The half-width is $1.96 \cdot 926.5 \cdot \sqrt{0.1875/n}$. Setting it to 35: $\sqrt{0.1875/n} = 35/(1.96 \cdot 926.5) = 0.019274$, so $n = 0.1875/0.019274^2 = 504.7$, that is **505 games**, against about 400 at an even score.

**(b)** Multiply the slope by $\mathrm{SE}(\hat p) = \sqrt{p(1-p)/n}$:

```math
1.96 \cdot \frac{400}{\ln 10 \; p(1-p)} \cdot \sqrt{\frac{p(1-p)}{n}} = 1.96 \cdot \frac{400}{\ln 10} \cdot \frac{\sqrt{p(1-p)}}{p(1-p)\sqrt{n}} = 1.96 \cdot \frac{400}{\ln 10} \cdot \frac{1}{\sqrt{n\,p(1-p)}}.
```

The score's standard error carries the factor $\sqrt{p(1-p)}$, which is smaller at 75% than at 50% ($0.433$ against $0.5$). But the slope carries $1/(p(1-p))$: near an even score a point of score is worth about 695 Elo, at 75% about 927, because the curve $D(p)$ steepens towards 0 and 1. The slope's factor is the square of the other one, so it wins, and the product grows like $1/\sqrt{p(1-p)}$. At 400 games the half-width is 34.0 Elo at 50%, 39.3 at 75% and 56.7 at 90%.

**(c)** For a fixed number of games, the Elo difference is measured most precisely by opponents near the candidate's strength, where $p(1-p)$ is largest. A control match against a panel of much weaker (or much stronger) bots wastes games: at a 90% score it needs $0.25/0.09 = 2.8$ times as many games as an even match for the same half-width. A good control panel brackets the candidate closely, or the match must be made longer.

## Exercise 3.6

**(a)** In section 3.3.2, $P(i \text{ beats } j) = \pi_i/(\pi_i + \pi_j)$, so the odds are

$$
\frac{P(i \text{ beats } j)}{P(j \text{ beats } i)} = \frac{\pi_i/(\pi_i + \pi_j)}{\pi_j/(\pi_i + \pi_j)} = \frac{\pi_i}{\pi_j}.
$$

Then $\frac{\pi_A}{\pi_C} = \frac{\pi_A}{\pi_B} \cdot \frac{\pi_B}{\pi_C}$ is the chain of the exercise. Taking $400 \log_{10}$ of both sides and using $R_i - R_j = 400 \log_{10}(\pi_i/\pi_j)$ (section 3.3.2) gives $R_A - R_C = (R_A - R_B) + (R_B - R_C)$: Elo differences add. The model has no room for "$`A`$ beats $B$, $B$ beats $C$, $C$ beats $A$"; that is what one number per player means.

A 64% score is $400 \log_{10}(0.64/0.36) = 400 \log_{10} 1.7778 = 400 \cdot 0.24988 = 99.95$ Elo, so about +100. The two add to $+199.9$, and the predicted score of $A$ against $C$ is $E = 1/(1 + 10^{-199.9/400}) = 1/(1 + 0.31641) = 0.760$. Equivalently, the odds multiply: $1.7778^2 = 3.1605$, and $3.1605/4.1605 = 0.760$. Note that 76% is less than $`64\% + 14\%`$: scores do not add, odds multiply.

**(b)** The difference is $D = 242.88 - 181.17 = 61.71$. The expected score: $E = 1/(1 + 10^{-61.71/400}) = 1/(1 + 10^{-0.15428}) = 1/(1 + 0.70100) = 0.5879$. Expected wins: $94 \cdot 0.5879 = 55.26$ (the tournament record's win matrix, and `bot-tune elo`, print it rounded, 55). Standard deviation: $\sqrt{94 \cdot 0.5879 \cdot 0.4121} = 4.77$. Residual: $z = (50 - 55.26)/4.77 = -1.10$.

**(c)** No. $\lvert z \rvert = 1.10$, well inside what chance gives: about one pair in four of an exactly transitive tournament deviates this far, and the tournament has fifteen pairs. To lie beyond $-2\sigma$ the count would have to be below $55.26 - 2 \cdot 4.77 = 45.7$, that is **at most 45 wins** ($z = (45 - 55.26)/4.77 = -2.15$; 46 wins gives $-1.94$). Even then one pair beyond 2σ among fifteen is expected about half the time (section 3.7.2). The word "intransitivity" can rest only on evidence across the whole table: its χ² of 18.66, and the split of the scores by game length, which points to a difference of style (section 3.8.3). The single pair, seen alone, is noise.

## Exercise 3.7

**A prediction from section 3.5.2.** The ratings, scores, win matrix and χ² are computed from the data, not from the resamples, so they cannot change. Only the interval ends can. They are the 2.5% and 97.5% points of the resampled ratings, estimated from a finite number of resamples; with 200 resamples each end rests on the few values around the 6th and the 196th of 200, so it may move by several Elo, while at 5000 it rests on the 126th and 4876th of 5000 and should hardly move. The interval's *width* is set by the data, the 47 seeds of the tournament, and not by the number of resamples.

The commands, from the repository root:

```bash
T=.ai/specs/research/2026-11-30-bot-tournament
cabal run -v0 bot-tune -- elo $T/round1.csv $T/round2.csv
cabal run -v0 bot-tune -- elo --boot 200 $T/round1.csv $T/round2.csv
cabal run -v0 bot-tune -- elo --boot 5000 $T/round1.csv $T/round2.csv
```

The first prints the published table exactly (output from the book pin): The rating tables of the three runs:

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

The ratings, scores, win matrix and χ² (the other tables the command prints) do not change: they come from the fit on the data, not from the resamples. Only the interval ends change, by up to 8 Elo between 200 and 1000 resamples and by at most 1 between 1000 and 5000. That is the Monte Carlo error of the bootstrap: with few resamples the 2.5% and 97.5% points are estimated from few values (with 200, from the 6th and 196th). More resamples make the interval *stable*, not *narrower*: its width is set by the 47 seeds, which no number of resamples can increase. So 50 000 resamples would give ends within a fraction of an Elo of the 5000-resample ones, and the same width; only playing more seeds narrows the interval.

## Exercise 3.8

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

## Exercise 3.9

**From the table alone.** The goal-access search has +243 (+197 … +292) and the phase-aware alpha-beta +181 (+140 … +226). The two intervals overlap from +197 to +226, so a reader who compares intervals by eye would say "not clearly stronger". The point estimates differ by 62 Elo, and each interval is about ±45 wide, so the table alone cannot settle it.

**The run** (about 6 seconds, re-run for this solution):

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

Write the log-likelihood in the log-strengths $\beta_i = \ln \pi_i$. Since $\pi_i = e^{\beta_i}$, the pair $`\{i, j\}`$ contributes

$$
w_{ij}\beta_i + w_{ji}\beta_j - n_{ij}\ln\left(e^{\beta_i} + e^{\beta_j}\right).
$$

The first two terms are linear in β. The function $h(a, b) = \ln(e^a + e^b)$ is convex. Write $q = e^a/(e^a + e^b)$. Then $\partial h/\partial a = q$ and $\partial h/\partial b = 1 - q$, and since $dq/da = q(1-q)$ and $dq/db = -q(1-q)$, its matrix of second derivatives is

```math
q(1-q)\begin{pmatrix} 1 & -1 \\ -1 & 1 \end{pmatrix}, \qquad
\mathbf{v}^\top q(1-q)\begin{pmatrix} 1 & -1 \\ -1 & 1 \end{pmatrix}\mathbf{v} = q(1-q)(v_1 - v_2)^2 \ge 0
```

for every vector $\mathbf{v}$: positive semi-definite. So each pair's term, a linear function minus $n_{ij}$ times a convex one, is concave in β, and so is their sum, $\ln \mathcal{L}$. A differentiable concave function lies below each of its tangent planes, so at a point where its gradient is zero it reaches its global maximum.

By the chain rule, $`\partial \ln\mathcal{L}/\partial\beta_i = \frac{\partial \ln\mathcal{L}}{\partial \pi_i}\cdot\frac{d\pi_i}{d\beta_i} = \pi_i\,\partial \ln\mathcal{L}/\partial \pi_i`$, and $`\pi_i > 0`$, so the gradient in β is zero exactly when the condition of section 3.3.2 holds. Any strengths that satisfy it are therefore a maximum-likelihood fit. If every two players are linked by a chain of pairs that played, the fit is also unique up to the common factor: the quadratic form above vanishes only for directions with $v_i = v_j$ for every pair that played, that is, only along "add the same number to every $\beta_i$", which multiplies every $\pi_i$ by the same factor. The same concavity is why MM, which never decreases $\ln\mathcal{L}$, cannot stop at a wrong stationary point.

### Why a 1–1 result in every pair keeps the order of a round robin

In a round robin where every pair played the same number $n$ of games, the condition of section 3.3.2 reads $W_i = n\sum_{j \ne i} \pi_i/(\pi_i + \pi_j)$. Suppose $`\pi_i < \pi_k`$. Compare $W_i$ and $W_k$ term by term:

- for each third player $j$, $`\frac{\pi_i}{\pi_i + \pi_j} < \frac{\pi_k}{\pi_k + \pi_j}`$, because $x/(x + \pi_j)$ increases with $x$;
- the remaining terms are $i$'s against $k$ and $k$'s against $i$: $`\frac{\pi_i}{\pi_i + \pi_k} < \frac12 < \frac{\pi_k}{\pi_k + \pi_i}`$.

So $`W_i < W_k`$: the fitted strengths are in the same order as the total wins. A 1–1 result added to every pair adds the same number, $m - 1$ for $m$ players, to every $W_i$, and keeps every pair's number of games equal, so the order of the totals, and with it the order of the ratings, does not change. With an uneven schedule this argument fails, and so can the order.

### The Bradley–Terry fit in the project's code

The core of `bot-tune elo`'s fit, the MM iteration of [section 3.3.2](../03-measuring-strength.md#332-the-mathematics-the-likelihood-and-its-maximum), as used in the case study of section 3.3.3:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:115-135`

```haskell
-- | Bradley-Terry strengths by minorization-maximization, half a win added each
-- way to every pair that played, normalised to a geometric mean of 1, until no
-- strength moves by more than a factor e^1e-10 (at most 2000 rounds).
btStrengths :: Int -> Wins -> UArray (Int, Int) Int -> [Double]
btStrengths k w0 n = go (0 :: Int) (replicate k 1)
  where
    w i j = w0 ! (i, j) + (if n ! (i, j) > 0 then 0.5 else 0)
    is = [0 .. k - 1]
    go r p
      | r == 2000 = p
      | done = p'
      | otherwise = go (r + 1) p'
      where
        new =
          [ let d = neumaierSum [(w i j + w j i) / (pi' + pj) | (j, pj) <- zip is p, j /= i]
             in if d /= 0 then neumaierSum [w i j | j <- is, j /= i] / d else pi'
          | (i, pi') <- zip is p
          ]
        g = exp (neumaierSum (map log new) / fromIntegral k)
        p' = map (/ g) new
        done = maximum (zipWith (\a b -> abs (log (a / b))) p' p) < 1e-10
```

1. Line 4: `btStrengths` takes the number of players `k`, the win table `w0` and the table of games played `n` (arrays indexed by a pair of players; `w0 ! (i, j)` reads row `i`, column `j`) and returns the strengths. Line 5 starts the loop `go` at round 0 with every strength 1.
2. Line 7: `w i j` is $w_{ij}$ plus half a win if the two played at all.
3. Lines 9–12: stop after 2000 rounds, or when `done`; otherwise go round again with the new strengths `p'` (guards: [Appendix B, section B.4](../appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
4. Lines 14–18: the MM update of section 3.3.2 for each player `i` with current strength `pi'` (just a name): `d` is $\sum_{j \ne i} n_{ij} / (\pi_i + \pi_j)$, and the new strength is $W_i / d$. `neumaierSum` is a compensated sum, chosen so the result matches the original Python script bit for bit.
5. Lines 19–21: divide by the geometric mean `g`; `done` when no $\lvert \ln(\pi^{\text{new}}_i / \pi_i) \rvert$ reaches $10^{-10}$.

Turning strengths into ratings is then the formula $R_i = 400 \log_{10}(\pi_i/\pi_a)$ of section 3.3.2, one line per player (`eloFrom`, a few lines below in the same file).

### Degrees of freedom of the χ² check

[Section 3.8.2](../03-measuring-strength.md#382-the-mathematics-residuals-and-the-χ²-statistic), step 4, counts the degrees of freedom for three players. Here is the count for $m$ players, every two of whom played.

**The constraints.** Order the $\binom{m}{2}$ pairs and collect the residuals $r_{ij} = w_{ij} - n_{ij} e_{ij}$, one per pair with $`i < j`$, into a vector $\mathbf{r}$. Player $k$'s constraint, $\sum_{j \ne k} r_{kj} = 0$, is a linear equation $\mathbf{a}_k \cdot \mathbf{r} = 0$: the vector $\mathbf{a}_k$ has $+1$ on the pairs $(k, j)$ with $`k < j`$, $-1$ on the pairs $(i, k)$ with $`i < k`$ (because $r_{ki} = -r_{ik}$), and 0 elsewhere.

**Exactly $m - 1$ of them are independent.** Suppose $\sum_k c_k \mathbf{a}_k = \mathbf{0}$ for some numbers $c_k$. Only $\mathbf{a}_i$ and $\mathbf{a}_j$ touch pair $(i, j)$, with $+1$ and $-1$, so that pair's entry of the sum is $c_i - c_j = 0$. Every pair played, so all the $c_k$ are equal. The only dependency among the constraints is therefore "add all of them", which gives $0 = 0$, and the $m$ vectors span a space of dimension $m - 1$. (The same argument works whenever every two players are linked by a chain of pairs that played.)

**What is left.** The residual vector lies in the set of vectors orthogonal to all the $\mathbf{a}_k$: a subspace of dimension $\binom{m}{2} - (m - 1)$, the dof of step 4. For three players it is spanned by one vector, the cycle $r_{AB} = r_{BC} = r_{CA}$. In general it is spanned by cycles too. Think of the players as the corners of a polygon with every diagonal drawn, a pair as an edge, and a residual as a flow along that edge. The constraints say that at every corner the flow in equals the flow out, and the flows with that property are exactly the sums of flows around closed loops. A complete graph on $m$ corners has $\binom{m}{2}$ edges and $\binom{m}{2} - m + 1$ independent loops, the same number. So every disagreement that the ratings cannot absorb is built from cycles, "$A$ over $B$ over $C$ over $A$": the non-transitivity of section 3.8.1.

**Why χ² averages dof.** The χ² sums the *standardised* residuals, which weight each pair by its noise, so the constraints hold for a weighted version of $\mathbf{r}$; the count of free directions is the same. If the model is right and the games are many, the standardised residuals behave like a vector of independent standard normal noise projected onto this dof-dimensional subspace, and the squared length of such a projection is χ² with dof degrees of freedom: each free direction adds a squared standard normal, of mean 1, and the $m - 1$ directions removed by the fit add nothing. The full proof (Pearson's χ² with estimated parameters) is beyond this book; it is the same mechanism as the divisor $n - 1$ of a sample variance, where the one direction "all equal" is removed by subtracting the mean.

### The χ² check in the project's code

The χ² computation in `bot-tune elo`, the steps of [section 3.8.2](../03-measuring-strength.md#382-the-mathematics-residuals-and-the-χ²-statistic) in code:

Excerpt: `src/PaperSoccer/TournamentElo.hs@84a9a61:259-272`

```haskell
      resid =
        [ (abs z, i, j, wi, n, e * fromIntegral n)
        | i <- order
        , j <- order
        , i < j
        , let g = pairGames i j
              n = length g
              wi = neumaierSum (map (score i) g)
              e = expect i j
              z = (wi - e * fromIntegral n) / sqrt (fromIntegral n * e * (1 - e))
        , n > 0
        ]
      chi2 = neumaierSum [z * z | (z, _, _, _, _, _) <- resid]
      dof = length resid - (length bots - 1)
```

`resid` holds, for each pair `i < j` that played (`n > 0`), the residual `z` of step 2 with the pair's games `n`, `i`'s points `wi` (a game cut off at 300 moves counts a half) and the expected score `e` from the fitted ratings; `chi2` sums the squares, and `dof` is the number of pairs minus the free ratings, as in step 4.
