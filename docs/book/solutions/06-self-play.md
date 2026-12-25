# Solutions to chapter 6

Solutions to the pen-and-paper and code exercises of [chapter 6](../06-self-play.md). The check-yourself answer is in the chapter, under its question. The code output below was produced at the book pin on the project's development machine; it needs neither the Haskell build nor numpy, and runs in under a second.

## Exercise 6.2

**(a)** At $n = 400$ and $p = 0.55$, $k$ has mean $400 \times 0.55 = 220$ and standard deviation $\sqrt{400 \times 0.55 \times 0.45} = \sqrt{99} = 9.95$. "At least 216" is "more than 215.5" with the continuity correction, so

```math
P(k \ge 216) \approx P\!\left(Z > \frac{215.5 - 220}{9.95}\right) = P(Z > -0.45) = \Phi(0.45).
```

The table of A.10 has $\Phi(0.4) = 0.6554$ and $\Phi(0.5) = 0.6915$; halfway between them, $\Phi(0.45) \approx 0.673$. The exact binomial value of example 6.4 is 0.6749, so the approximation, with its rounded $z$ and a straight line between two table rows, is off by about 0.002.

**(b)** Under $H_0$ the score $\hat p = k/n$ has mean 0.5 and standard deviation $0.5/\sqrt n$, so $P(\hat p \ge c) \approx P(Z \ge (c - 0.5)\sqrt n / 0.5)$. This is 5% when $(c - 0.5)\sqrt n / 0.5 = 1.645$ (A.10: $\Phi(1.645) = 0.95$), that is $c = 0.5 + 1.645 \times 0.5/\sqrt n$. At $p = 0.55$ the score has mean 0.55 and standard deviation $\sqrt{0.55 \times 0.45/n} = 0.4975/\sqrt n$, and $P(\hat p \ge c) \ge 0.8$ when $c$ lies at least $0.8416$ standard deviations below 0.55 ($\Phi(0.8416) = 0.80$): $c \le 0.55 - 0.8416 \times 0.4975/\sqrt n$.

Both hold when the first bar is no higher than the second:

$$
0.5 + \frac{1.645 \times 0.5}{\sqrt n} \le 0.55 - \frac{0.8416 \times 0.4975}{\sqrt n}
\iff \sqrt n \ge \frac{0.8225 + 0.4187}{0.05} = 24.82,
$$

so $n \ge 616.2$, and the smallest whole number is **$n = 617$ games**. The bar is $c = 0.5 + 0.8225/\sqrt{617} = 0.5331$, which is $0.5331 \times 617 = 328.9$ points, so **329 points** (53.3%). The exact binomial sums for this gate give 0.054 and 0.810: the whole-point bar and the approximation leave the false-promotion rate a little above the 5% asked for, Checked by machine, the smallest gate that meets both conditions exactly is 620 games with a bar of 331 points (0.050 and 0.802), so the normal approximation is off by only three games.

**(c)** The stricter gate plays 400 games; this one plays 617, about 50% more, and turns 6% false promotions and 67% power into 5% and 81%. The extra games buy a gate that lets in fewer equal candidates *and* misses fewer good ones at the same time, which a change of the bar alone cannot do: raising the bar lowers both rates, lowering it raises both. They do not buy a measurement. The gate still compares a candidate with one opponent on its own seeds, so a run can still drift backwards through a chain of passed gates (section 6.5), and the control matches on a fixed panel are still needed. And the extra 217 games are paid in every iteration.

## Exercise 6.3

**(a)** After $B$ the game is won with probability $\tfrac12$, so $v(B) = 1 \times \tfrac12 + 0 \times \tfrac12 = 0.5$. From $A$ the game always passes through $B$ with no reward on the way, so $v(A) = v(B) = 0.5$.

**(b)** The Monte Carlo target for $A$ is the game's return $`G \in \{0, 1\}`$, a Bernoulli variable with $q = \tfrac12$: mean 0.5, variance $q(1-q) = 0.25$ ([A.8](../appendix-a-mathematics.md#a8-random-variables-expectation-and-variance)). The TD(0) target is $`r + \gamma\,\hat v(B) = 0 + \hat v(B) = 0.5`$, the same number in every game: variance 0. The randomness of the result happens *after* $B$, and TD's target for $A$ does not look that far.

**(c)** With $\hat v(B) = 0.6$ the TD target of $A$ is 0.6 in every game, so each update moves $\hat v(A)$ a fraction $\eta$ of the way to 0.6, and repeated updating drives it to **0.6**. Monte Carlo ignores $\hat v(B)$; its target $G$ averages 0.5, so $\hat v(A)$ settles around **0.5**, but every game moves it by $`\eta\,(G - \hat v(A)) \approx \eta \times (\pm 0.5)`$, so it never stays still. TD's **bias** is $0.6 - 0.5 = 0.1$, inherited from the wrong estimate of the next state; Monte Carlo's **variance** is the 0.25 of its target, which shows as the scatter of $\hat v(A)$ from game to game. This is the trade-off stated in section 6.8.2.

**(d)** In game 3. Under TD(0) the target of $A$ is $\hat v(B)$, which first moves away from 0.5 in game 2 (to 0.5050); and $\hat v(B)$ waited in turn for $\hat v(C)$, which first moved in game 1. With the states updated in the order they are visited, the news of the win travels back one state per game, so the first state of a three-state chain learns it in game 3 (0.5005 after game 3).

## Exercise 6.4

**(a)** $R_{20} - R_{12} = 400 \log_{10}(0.59/0.41) = +63.2$ and $R_{21} - R_{20} = 400 \log_{10}(0.58/0.42) = +56.1$, so the Elo model predicts $R_{21} - R_{12} = +119.3$. The observed 45 of 100 is $400 \log_{10}(0.45/0.55) = -34.9$.

**(b)** By section 3.6.2, $`\mathrm{SE}(D) \approx \dfrac{400}{\ln 10 \; p(1-p)} \sqrt{\dfrac{p(1-p)}{n}} = \dfrac{400}{\ln 10 \sqrt{n\,p(1-p)}}`$. With $n = 100$:

- $p = 0.59$: $p(1-p) = 0.2419$, SE $= 400/(2.3026 \times 10 \times 0.4918) = 35.3$ Elo;
- $p = 0.58$: $p(1-p) = 0.2436$, SE $= 35.2$ Elo;
- $p = 0.45$: $p(1-p) = 0.2475$, SE $= 34.9$ Elo.

"Predicted minus observed" is $D_1 + D_2 - D_3 = 119.3 - (-34.9) = 154.2$ Elo. For independent variables the variances of a sum or difference add ([A.8](../appendix-a-mathematics.md#a8-random-variables-expectation-and-variance)), so its standard error is $\sqrt{35.3^2 + 35.2^2 + 34.9^2} = 60.9$ Elo, and the gap is $154.2/60.9 = 2.5$ standard errors.

Treating only the 45 as noisy, as example 6.5 does, gives $154.2/34.9 = 4.4$ standard errors in Elo (4.3 on the score scale: $0.665 - 0.45 = 0.215$ against $\sqrt{0.45 \times 0.55/100} = 0.0497$). Counting the noise of the two results the prediction is built from cuts the evidence nearly in half: 2.5 standard errors is a one-sided p-value of about 0.006 for a triple chosen in advance, suggestive but far from the "4 standard errors" that the naive reading suggests.

**(c)** Any one of:

- the triple was picked *because* it looks strange: among the many gates of the runs, some triple will look like a cycle by chance, so its p-value must be read as the most extreme of many (multiple comparisons, [section 3.7.2](../03-measuring-strength.md#37-decision-rules-committed-before-the-results));
- each seed is played twice with colours swapped ([section 3.4](../03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)), so the 100 games of a match are not 100 independent games, and the binomial standard errors are only approximate;
- gate 20 and gate 21 used different seeds (different openings), so the three results do not compare the bots on the same positions.

The chapter's conclusion stands on the control matches against a fixed panel, not on such triples.

## Exercise 6.5

The points against it04 (of 400), from `gates.csv`: it05 205, it06 214, it07 214, it08 199, it09 189, it10 212, it11 199, it12 188, it13 194, it14 186, it15 198, it16 192, it17 192, it18 179, it19 195, it20 188, it21 207, it22 188. The best is 214 (it06 and it07), two points short of the 216 needed.

One possible script written for this solution, not from the repository (illustration):

```python
import csv, math
g = [r for r in csv.DictReader(open("learn/runs/mlp-a-strict/gates.csv")) if int(r["iteration"]) >= 5]
best = max(float(r["points"]) for r in g)
p = sum(math.comb(400, j) for j in range(int(best), 401)) / 2 ** 400
print(best, round(p, 4), round(1 - (1 - p) ** 18, 4))
```

It prints `214.0 0.0885 0.8113`. For one equal candidate, $P(k \ge 214) = 0.0885$; the probability that the best of 18 independent equal candidates reaches 214 is $1 - (1 - 0.0885)^{18} = 0.811$. So a best score of 214 is what we would expect if all 18 candidates were exactly as strong as it04: the replay gives no sign that any later model was better. (The 18 matches share it04 and the seeds, so the independence is approximate.)
