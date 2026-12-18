# Solutions to chapter 9: Experimental design: where does the bot lose?

Solutions to the pen-and-paper and code exercises of [chapter 9](../09-where-does-the-bot-lose.md). The check-yourself answers are folded in the chapter.

## Exercise 9.7

**(a)** Let $Y = 1$ if level 5 wins, $p_0 = E[Y]$, and $\mu_k = P(Y = 1 \mid s_k)$, which is what the replays estimate *if* they follow the same random process as the games (the assumption of section 9.5.2).

1. Definition of a conditional expectation given an event of positive probability: $E[\mu_k \mid Y = 0] = E[\mu_k \mathbb{1}\{Y=0\}] / P(Y=0)$, and $\mathbb{1}\{Y = 0\} = 1 - Y$, $P(Y = 0) = 1 - p_0$.
2. Linearity: $E[\mu_k(1 - Y)] = E[\mu_k] - E[\mu_k Y]$.
3. Law of total probability (the tower rule): $E[\mu_k] = E[E[Y \mid s_k]] = E[Y] = p_0$.
4. Conditioning on the position: $\mu_k$ is a function of $s_k$, so $E[\mu_k Y] = E[\,E[\mu_k Y \mid s_k]\,] = E[\mu_k E[Y \mid s_k]] = E[\mu_k^2]$.
5. Variance: $E[\mu_k^2] = \mathrm{Var}(\mu_k) + (E[\mu_k])^2 = \mathrm{Var}(\mu_k) + p_0^2$.
6. Together: $E[\mu_k \mid Y = 0] = (p_0 - p_0^2 - \mathrm{Var}(\mu_k))/(1 - p_0) = p_0 - \mathrm{Var}(\mu_k)/(1 - p_0)$, since $p_0 - p_0^2 = p_0(1 - p_0)$.

**(b)** The same steps with $\mathbb{1}\{Y = 1\} = Y$: $E[\mu_k \mid Y = 1] = E[\mu_k Y]/p_0 = E[\mu_k^2]/p_0 = (\mathrm{Var}(\mu_k) + p_0^2)/p_0 = p_0 + \mathrm{Var}(\mu_k)/p_0$. The won games' profile lies *above* the baseline by $\mathrm{Var}(\mu_k)/p_0$. (Check: the weighted average of the two profiles, $p_0 \cdot (p_0 + V/p_0) + (1 - p_0)(p_0 - V/(1-p_0)) = p_0$, is the baseline, as it must be.)

**(c)** At $k = 20$ the gap is 0.133, so $\mathrm{Var}(\mu_{20}) = 0.133 \times (1 - 0.335) = 0.133 \times 0.665 = 0.0884$. The won games' profile would be $0.335 + 0.0884/0.335 = 0.335 + 0.264 = 0.599$.

**(d)** The assumption that the replays (both sides jittered within ±15%) follow the same random process as the original games (played at the nominal budgets, without jitter). If jitter makes the stronger side's play noisier relative to the weaker side's, or changes which moves are chosen in borderline positions, the replays' win chances are not the games' own. A second doubtful point: the 30 losses are the first 30 by seed, assumed to be representative of all the losses. If jitter helped the weaker side (more variation favours the underdog, as noise usually does), every replayed win chance would be pushed up, so the profile would sit too high and the gaps would be too small; the derivation's identity would then not hold exactly, but the order of the points along $k$ would likely survive.

## Exercise 9.8

**(a)** The probe's points $B$ are the retreat bot's; the network's score is $1 - B/60$. With $D = 400 \log_{10}\frac{s}{1-s}$ for the network's score $s$:

- $B = 18$: $s = 42/60 = 0.70$, $D = 400 \log_{10}(0.70/0.30) = 400 \times 0.3680 = 147.2$ Elo.
- $B = 3$: $s = 57/60 = 0.95$, $D = 400 \log_{10}(19) = 400 \times 1.2788 = 511.5$ Elo.

The lower end, "roughly 150", is accurate (147). The upper end, "roughly 470", is not: 3 of 60 corresponds to about 510 Elo. (470 would be about 3.3 of 60.) The rule is stated in points, so its decisions are unaffected; only its gloss in Elo is loose.

**(b)** With $p = 8/60$ the points have mean 8 and standard deviation $\sqrt{60 \cdot (8/60)(52/60)} = \sqrt{6.933} = 2.633$. "At least 14" with a continuity correction is $Z \ge (13.5 - 8)/2.633 = 2.09$, probability about **0.018** (without the correction, $(14-8)/2.633 = 2.28$ and about 0.011). So a model exactly as good as the released network is flagged about once in 55 to 90 control matches: rarely, which is what a flag "for a human to look at" needs. (The note's own figure used a 15% rate and a standard deviation of 2.8; the conclusion is the same.)

**(c)** Seeds 3017 and 3024 gave the one-move games; each side won one game on each, so removing them removes 4 games, 2 of the retreat bot's wins and 2 of the network's. The retreat bot then has 6 of 56, the network $50/56 = 0.893$, and $D = 400 \log_{10}(50/6) = 368.3$ Elo. $B = 6$ is still within 3 to 18 (and, scaled to 60 games, $6 \times 60/56 = 6.4$), so the verdict, rule 1, does not change. The one-move pairs carry no information about strength (each side won once: section 3.4.2), and the project kept them in B because they are the same for any model.

## Exercise 9.9

**(a)** The guard's effect is +0.10 with progress and +0.50 with retreat; the average is $(0.10 + 0.50)/2 = +0.30$. No bot has a guard effect of 0.30: with the progress evaluation the guard adds 0.10, with retreat 0.50. With an interaction, the average of the two conditional effects describes neither condition; it is a summary of a design, not a property of a bot.

**(b)** The cell would add the variance $0.5 \cdot 0.5/20 = 0.0125$: total $0.03075 + 0.0125 = 0.04325$, standard error $\sqrt{0.04325} = 0.208$. With the same interaction of +0.40 that is $0.40/0.208 = 1.92$ standard errors: playing the fourth cell costs precision, and the assumption "exactly 0.5 by symmetry" was worth something.

**(c)** With $n$ games in every cell, $\mathrm{Var}(\hat I) = (0.25 + 0.24 + 0.1875 + 0.1875)/n = 0.865/n$ (the four values of $\mu(1-\mu)$ at 0.5, 0.6, 0.25, 0.75). For a standard error of 0.10, $0.865/n = 0.01$, so $n = 86.5$: **87 games per cell**, 348 in all, against the 60 played.

## Exercise 9.10

**(a)** $p = 202/380 = 0.5316$, $n = 380$. $\mathrm{SE}(\hat p) = \sqrt{0.5316 \cdot 0.4684/380} = 0.02560$. The slope $g'(p) = 400/(\ln 10 \cdot p(1-p)) = 400/(2.302585 \cdot 0.2490) = 697.7$. $\mathrm{SE}(D) = 697.7 \times 0.02560 = 17.86$, and the half-width is $1.96 \times 17.86 = 35.0$ Elo.

**(b)** The measured interval −16 … +61 has a half-width of $(61 + 16)/2 = 38.5$, a little wider than 35.0 and narrower than the note's "±45". It is also not symmetric around +22 (−38 below, +39 above, nearly symmetric here), as a percentile bootstrap need not be.

**(c)** The bootstrap draws whole seeds (two games each). It is **narrower** when the two games of a seed are negatively correlated (an opening that favours the first mover gives each bot one win: section 3.4.2). It is **wider** when they are positively correlated, or when seeds repeat the same opening so that the effective number of independent units is smaller than the seed count (chapter 11). It also differs by Monte Carlo error (1 000 resamples) and because the percentile interval follows the skew of the distribution. The note's ±45 was a rough planning figure that allowed for such effects.

## Exercise 9.11

**(a)** $\log_2(250\,000/75\,000) = \log_2 3.333 = 1.737$ doublings, worth $119 \times 1.737 = 206.7$ Elo by the rule of thumb. Measurement 1 measured +167 for 300 000 over 75 000, two doublings, where the rule would predict $2 \times 119 = 238$. The rule of thumb thus says the wrong operating point hid about 200 Elo, but its own prediction for measurement 1 is 71 Elo too high.

**(b)** $(297 - 274)/119 = 0.19$ doublings: the first linear learned evaluation was worth about a fifth of a doubling more than the linear loop's last champion, by node count. (Their intervals, +280 to +315 and +255 to +294, overlap: the difference itself is uncertain.)

**(c)** The rule was measured at 250 000 nodes. Measurement 1 shows, in the range 75 000 to 300 000, a gain that is far from a straight line in $\log_2$ of the budget: +22 for the first doubling and a further +145 for the second. A constant 119 per doubling cannot describe both; applied to 75 000 → 250 000 it is an extrapolation outside the range where it was measured (chapter 10, section 10.1.2, "Where the model fails").

## Exercise 9.12

**(a)** The command prints, in under a second, exactly the committed `probe/analyse.out`:

```text
moves 1334, games 30, searched moves (more than one iteration) 1269
nodes of the played (last in-time) iteration p10/50/90: 21,057 / 100,808 / 269,857; mean 125,897
played depth p10/50/90: 2 / 4 / 6
node rate (nodes/s, iterations >= 100 ms) p10/50/90: 117,322 / 257,896 / 446,760

node budget N vs the clock's depth (share of searched moves where the node search is shallower / same / deeper):
N          shallower  same   deeper
   75,000     59.7%  40.2%    0.2%
  100,000     49.6%  49.6%    0.8%
  150,000     31.4%  65.6%    2.9%
  200,000     20.5%  72.0%    7.5%
  300,000      6.1%  76.7%   17.3%
  450,000      0.6%  65.6%   33.8%
  600,000      0.0%  55.7%   44.3%
1,200,000      0.0%  40.9%   59.1%
```

(`diff` against `analyse.out` prints nothing.)

**(b)** With the new list:

```text
N          shallower  same   deeper
  200,000     20.5%  72.0%    7.5%
  225,000     16.0%  74.2%    9.8%
  250,000     11.8%  76.5%   11.7%
  275,000      8.7%  77.1%   14.1%
  300,000      6.1%  76.7%   17.3%
  450,000      0.6%  65.6%   33.8%
  600,000      0.0%  55.7%   44.3%
1,200,000      0.0%  40.9%   59.1%
```

At 250 000, shallower (11.8%) and deeper (11.7%) balance: the note's "about 250000".

**(c)** The played iteration's nodes count only the last iteration the clock *completed*; the clock also spends nodes on the next iteration, which it starts and abandons when time runs out. A node budget of $\mathcal{B}$ completes an iteration only if its cumulative count fits within $\mathcal{B}$, so to reach the clock's depth the budget must be at least the cumulative count of that iteration. The played median measures neither the clock's whole spending nor the budget that reaches its depth; the balance point, 250 000, is about 2.5 times it.

## Exercise 9.13

All runs are by node count and seeded, so they print the same on any computer. The match (about 13 s on 2 cores) and its Elo:

```text
| 1 | `search:20000` | +33 | -139 … +280 | 11/20 (55%) |
| 2 | `search:5000` | 0 | — | 9/20 (45%) |
```

The replays with jitter 0:

```text
a,b,seed,k,game,result,moves
search:20000,search:5000,9,10,0,0,45
search:20000,search:5000,9,10,1,0,45
search:20000,search:5000,9,10,2,0,45
search:20000,search:5000,9,10,3,0,45
search:20000,search:5000,10,10,0,0,49
search:20000,search:5000,10,10,1,0,49
search:20000,search:5000,10,10,2,0,49
search:20000,search:5000,10,10,3,0,49
```

**(a)** Every point's four games are identical: the same result (0, a loss for `search:20000`) and the same length (45 or 49 complete moves from $k = 10$). With jitter 0 each move's budget is the nominal one, so each replay is the original game's own continuation, which was lost: the determinism of section 9.4.1. (The original games of seeds 9 and 10 lasted 55 and 59 complete moves.)

**(b)** The jittered run (about 50 s on 2 cores) reports 15 points (the game of seed 11 ended before $k = 30$). The mean result by $k$ (a few lines of Python over `fp.csv`):

```text
k  games  profile
0     32  0.156
10    32  0.156
20    32  0.031
30    24  0.0
```

The baseline of `search:20000` in `t.csv` is its score, 11 of 20 = 0.55.

**(c)** Four losses and 8 replays per point: one point's standard error is up to $\sqrt{0.25/8} = 0.18$, and the bootstrap over four games is very coarse. The profile at $k = 0$ (0.156) is far below the baseline 0.55, which with four games is mostly chance in *which* games were lost (selection by result) plus the opening passes. Measurement 2b used 30 losses and 16 replays per point, and even then one point's estimate had a standard error of about 0.11. A small run shows how the tool works, not where a bot loses.

## Exercise 9.14

A script written for this solution, not from the repository (illustration), run from the repository's root:

```python
import csv, math

rows = list(csv.DictReader(open(".ai/specs/research/2026-12-13-ab-retreat-probe/it08-probes.csv")))
probe = "ab-retreat:4"
lengths = [int(r["moves"]) for r in rows]
print("games", len(rows), "mean length", round(sum(lengths) / len(rows), 2))
won = sorted(int(r["moves"]) for r in rows if r["winner"] == probe)
print("retreat bot's wins, lengths:", won)
net = sum(1 for r in rows if r["winner"] != probe)
s = net / len(rows)
print(f"network score {net}/{len(rows)} = {s:.4f}, Elo {400 * math.log10(s / (1 - s)):+.1f}")
```

It prints:

```text
games 60 mean length 24.92
retreat bot's wins, lengths: [1, 1, 50, 53, 53, 53, 56, 58]
network score 52/60 = 0.8667, Elo +325.2
```

The mean length, 24.92 complete moves, is the note's "mean game length of 25". The retreat bot's 8 wins are the two one-move opening gifts and six real wins of 50 to 58 moves, as the note says, about twice the mean. The network's 52 of 60 is +325.2 Elo, the note's "about 325 Elo".
