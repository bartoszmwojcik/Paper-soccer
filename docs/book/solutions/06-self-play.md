# Solutions to chapter 6

Solutions to the pen-and-paper and code exercises of [chapter 6](../06-self-play.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin on the project's development machine; none needs the Haskell build, and each ran in under twenty seconds.

## Exercise 6.7

Under $H_0$, $k$ has mean $np = n/2$ and standard deviation $\sqrt{n \cdot 0.5 \cdot 0.5} = \sqrt{n}/2$.

**(a)** $n = 100$: mean 50, standard deviation 5. With the continuity correction, $P(k \ge 55) \approx P(Z > (54.5 - 50)/5) = P(Z > 0.9) = 1 - \Phi(0.9) = 0.1841$. The exact binomial tail of example 6.3 is 0.1841 as well: at $n = 100$ and $p = 0.5$ the corrected normal approximation is excellent.

**(b)** $n = 400$: mean 200, standard deviation 10. $P(k \ge 216) \approx P(Z > (215.5 - 200)/10) = P(Z > 1.55) = 0.0606$, against the exact 0.0605 of example 6.4.

**(c)** The standard error of the score is $0.5/\sqrt{n}$. The bar 0.54 lies 0.04 above 0.5, so we need $0.04 = 2 \times 0.5/\sqrt{n}$, that is $\sqrt{n} = 25$ and $n = 625$ games. The stricter gate's 400 games put the bar 1.6 standard errors above 0.5 (example 6.4); 625 would put it at 2.

## Exercise 6.8

Start of game 4 (after game 3): A 0.5005, B 0.5140, C 0.6355; $\eta = 0.1$; update in order A, B, C.

- $A$: target $\hat v(B) = 0.5140$, TD error $0.5140 - 0.5005 = 0.0135$, new value $0.5005 + 0.00135 = 0.50185$.
- $B$: target $\hat v(C) = 0.6355$, error $0.1215$, new value $0.5140 + 0.01215 = 0.52615$.
- $C$: target 1 (terminal), error $0.3645$, new value $0.6355 + 0.03645 = 0.67195$.

**Monte Carlo after two games:** after game 1 every value is 0.55; game 2 moves each a tenth of the way to 1 again: $0.55 + 0.1 \times 0.45 = 0.595$ for A, B and C.

**When does $\hat v(A)$ first change?** In game 3. Its TD target is $\hat v(B)$, which first differs from 0.5 after game 2, and $\hat v(B)$ in turn waited for $\hat v(C)$, which first changed in game 1. Under TD(0) the information that the game is won travels back one state per game (when the states are updated in the order they are visited).

## Exercise 6.9

**(a)** By the Elo model, $R_{20} - R_{12} = 400 \log_{10}(0.59/0.41) = +63.2$ and $R_{21} - R_{20} = 400 \log_{10}(0.58/0.42) = +56.1$. So $R_{21} - R_{12} = +119.3$, and the expected score is $E(119.3) = 1/(1 + 10^{-119.3/400}) = 0.665$.

**(b)** The standard error of a score near 0.45 over 100 games is $\sqrt{0.45 \times 0.55/100} = 0.0497$. The gap is $0.665 - 0.45 = 0.215$, that is $0.215 / 0.0497 = 4.3$ standard errors.

**(c)** Any two of:

- the two results used for the prediction (59 and 58 of 100) are themselves noisy, with standard errors of about 0.05 each, and their errors add up in the predicted difference;
- the case was picked *because* it looks strange: among the many gates of the runs, some triple will look like a cycle by chance (multiple comparisons, [section 3.7](../03-measuring-strength.md#37-decision-rules-committed-before-the-results));
- each seed is played twice with colours swapped, so the 100 games are not 100 independent games;
- gate 20 and gate 21 used different seeds (different openings), so the three results do not compare the bots on the same positions.

The chapter's conclusion stands on the control matches against a fixed panel, not on such triples.

## Exercise 6.10

**(a)** $2.149 \times 0.48 = \$1.03$; $2.149 \times 60 / 13 = 9.9$ minutes per iteration (including the gates and the control match of the block).

**(b)** A block of 2.5 hours keeps 15 minutes of grace, leaving 2.25 hours, 135 minutes. At 9.9 minutes per iteration that is $135 / 9.9 = 13.6$, so 13 iterations, fewer if the block ends with a control match. Two such blocks would fit in the 6.444 hours left; a third would not.

**(c)** By the record, the two from-scratch network runs (100-game gate and stricter gate) flattened within a few iterations (the 100-game gate's run at iterations 4–8, the stricter gate's at 3–5), and later iterations either did not improve the control matches or fell back. The stricter gate only keeps the plateau from turning into a fall; "it does not lift the plateau". More iterations of the same loop, with the same features, network and labels, would most likely land on the same plateau. (This is a reading of the record, not a measurement.)

## Exercise 6.11

```console
$ cd learn && python3 -m unittest test_loop -k gate -k stop -k cycle
...............
----------------------------------------------------------------------
Ran 15 tests in 17.785s

OK
```

Fifteen tests ran, in about 18 seconds on the development machine (`-k` selects the tests whose names contain any of the three words).

The test reads:

Excerpt: `learn/test_loop.py@84a9a61:294-298`

```python
    def test_the_gate_passes_at_55_and_not_at_54(self):
        self.assertTrue(loop.promoted(55, 100, 55))
        self.assertFalse(loop.promoted(54.5, 100, 55))
        self.assertFalse(loop.promoted(54, 100, 55))
        self.assertTrue(loop.promoted(11, 20, 55))
```

`promoted(points, games, percent)` is `100 * points >= percent * games`.

1. $100 \times 55 = 5500 \ge 55 \times 100 = 5500$: exactly 55% passes.
2. $5450 < 5500$: 54.5 points (possible when a game is cut off and counts a half) fails.
3. $5400 < 5500$: 54 fails.
4. $100 \times 11 = 1100 \ge 55 \times 20 = 1100$: 11 of 20 is exactly 55%, so it passes. The rule works for any number of games; with 20 games 55% happens to be a whole number of points.

## Exercise 6.12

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

## Exercise 6.13

A script written for this solution, not from the repository (illustration):

```python
import csv
from collections import defaultdict
rows = list(csv.DictReader(open("learn/runpod-hours.csv")))
hours = sum(float(r["hours"]) for r in rows)
cost = sum(float(r["hours"]) * float(r["usd_per_h"]) for r in rows)
groups = defaultdict(float)
for r in rows:
    groups[r["block"].split("-")[0]] += float(r["hours"])
print(f"{len(rows)} rows, {sum(float(r['hours']) == 0 for r in rows)} with 0 hours")
print(f"total {hours:.3f} h, ${cost:.2f}")
for b, h in groups.items():
    print(f"  {b}: {h:.3f} h")
ft = [r for r in rows if r["block"] == "FT"][0]
c = float(ft["hours"]) * float(ft["usd_per_h"])
print(f"FT: ${c:.2f}, {100 * c / cost:.1f}% of the total")
```

Its output, run from the repository root:

```text
39 rows, 20 with 0 hours
total 23.556 h, $11.21
  R0: 0.847 h
  R1: 0.442 h
  R2: 1.777 h
  R3: 1.828 h
  R4: 4.596 h
  R5: 1.159 h
  A1: 2.092 h
  B1: 2.186 h
  A2: 2.149 h
  FT: 4.184 h
  G1: 2.296 h
FT: $2.01, 17.9% of the total
```

Grouping by the part of the block name before a hyphen puts the R0 tests (`R0-switch-1`, `R0-gpu`, …) together. R2–R5 add up to 9.360 h and A1, B1, A2 to 6.427 h, as in example 6.9. The network's final tournament (block FT) cost \$2.01, 17.9% of the total: one tournament (15 200 games played on the rented machine; 16 740 counted, with older games reused) cost almost as much as the two blocks of the network's run, A1 and A2, together.
