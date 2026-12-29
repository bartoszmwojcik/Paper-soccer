# Solutions to chapter 11

Solutions to the pen-and-paper and code exercises of [chapter 11](../11-openings-and-limits.md). The check-yourself answers are in the chapter, under each question. The code outputs below were produced at the book pin; once `bot-tune` was built, each command ran in under a second. The numbers of the pen-and-paper solutions are checked by `python3 docs/book/tools/worked.py 11.k-sol`.

## Exercise 11.2

**(a)** For each design, $\mathrm{DEFF} = 1 + \rho(\tilde m - 1)$, $\mathrm{SE} = \sqrt{p(1-p)/n \cdot \mathrm{DEFF}}$ with $p(1-p) = 0.5625 \cdot 0.4375 = 0.24609$, and the half-width is $1.96 \cdot 705.9 \cdot \mathrm{SE}$:

| design | games $n$ | $\tilde m$ | DEFF | SE | half-width |
|---|---|---|---|---|---|
| as played | 400 | 15.62 | 1.561 | 0.03099 | ±42.9 |
| 800 games, the same 29 clusters | 800 | 31.24 | 2.161 | 0.02578 | ±35.7 |
| 800 games, 58 clusters | 800 | 15.62 | 1.561 | 0.02192 | ±30.3 |

In the second design every cluster holds twice the games, so $\tilde m$ doubles: $1 + 0.0384 \cdot 30.24 = 2.161$. The games double but the design effect grows by $2.161/1.561 = 1.38$, so the variance falls only by the factor $1.38/2 = 0.69$, and the half-width by about 7 Elo. The third design keeps the design effect and halves the variance: the half-width falls by the full factor $\sqrt 2$. This is the floor of section 11.3.2 at work. With the same 29 clusters no number of games could take the half-width below about ±25, and 800 games are already a third of the way there; new clusters have no such floor.

The project could not play the third design with two random moves, because two moves have only 29 clusters in all: 200 seeds already reached every one of them, and more seeds land in the same clusters. Fifty-eight clusters need a new kind of start. That is why the confirmation run's rule 3 named three random moves as its follow-up.

**(b)** With seeds as the clusters every cluster has the two games of one seed, so $\tilde m = 2$ and $0.97 = 1 + \rho(2 - 1)$:

$$
\rho = -0.03, \qquad n_{\text{eff}} = 400 / 0.97 = 412 .
$$

(With the unrounded design effect 0.967, as `worked.py` example 11.6 computes it, $\rho = -0.033$; the script of exercise 11.7 groups by start clusters instead and prints 1.059.)

A design effect below 1 means a negative correlation, and here there is a reason for one. The two games of a seed start from the same position with the colours swapped. If that start favours whoever moves first, the deep side tends to win one game of the pair and lose the other, so the two results go opposite ways ([chapter 3, section 3.4.2](../03-measuring-strength.md#342-the-mathematics-pairing-and-its-variance)), and the pair's total varies less than two independent games would. The value is small, and with 200 seeds it is within noise of 0, but it has the sign the pairing predicts.

## Exercise 11.3

**(a)** The floor's standard error in Elo is $0.0181 \cdot 705.9 = 12.78$. No two-move design can have a smaller standard error, and a larger one only lowers the power. The power for a true +20 is therefore at most

$$
\Phi\Big(\frac{20}{12.78} - 1.96\Big) = \Phi(1.565 - 1.96) = \Phi(-0.39) = 0.35,
$$

since $\Phi(0.39) = 0.6517$ (by interpolation in the table of [Appendix A](../appendix-a-mathematics.md), or with `NormalDist().cdf`). Even with endlessly many games, a two-move design would find a true +20 only about one time in three. For 80% power it would need $\mathrm{SE} \le 20 / 2.8016 = 7.14$ Elo, far below the floor. (The same $\rho$ estimated from 29 clusters is noisy, so 0.35 is an order of magnitude, as worked example 11.5 warns.)

**(b)** Worked example 11.7 found $n_{80}(20) = 2369$ independent games. With a design effect of 1.06 the variance of every game count grows by 1.06, so the games needed grow by the same factor:

$$
n = 2369 \cdot 1.06 = 2511 \text{ games}, \qquad 2511 / 400 \cdot 3.5 = 22.0 \text{ hours}
$$

on the household laptop, more than six times the last run's 3.5-hour match.

**(c)** If the estimate lands exactly on 0, the interval is $0 \pm 1.96 \cdot 347.4\sqrt{1.06/n}$, and it fits inside ±20 when

$$
1.96 \cdot 347.4 \sqrt{1.06/n} < 20 \iff n > \Big(\frac{1.96 \cdot 347.4}{20}\Big)^2 \cdot 1.06 = 1228.6,
$$

so at least 1 229 games. That is the *least* the run needs because the estimate does not land on 0. It scatters around 0 with the standard error, and any scatter pushes one end of the interval further out. To show equivalence with probability 0.80 when the truth is 0, the estimate must also stay within $`20 - 1.96\,\mathrm{SE}`$ of zero, and $`P(\lvert Z \rvert < x) = 0.80`$ at $x = 1.2816$ (where $\Phi = 0.90$). That needs $`(1.96 + 1.2816)\,\mathrm{SE} < 20`$, so $`n > \big(3.2416 \cdot 347.4 / 20\big)^2 \cdot 1.06 = 3361`$ games, about 29 hours. Showing "no important gain" is dearer than finding a gain of the same size, as section 11.5.2 says.

**(d)** One defensible answer: do not run it. The best case of a perfect opening is about a third of the gap (worked example 11.1), and settling ±20 Elo would take 2 500 to 3 400 three-move games, a day or more of the laptop, for a gain the server's users could hardly notice. Another defensible answer: if the owner wants the answer anyway, play about 2 500 games with three random moves, as one pre-registered run with its rule, its margin and its power written down first, and never two-move starts, which cannot reach the power at any size.

## Exercise 11.4

**(a)** Modulo 7, $28 \equiv 0$ and $7 \equiv 0$, so $`28\,\mathit{sd} + 7 \equiv 0 \pmod 7`$ for every seed, and likewise for the third and fourth seeds. Every pass with 7 choices would take index 0, the first legal pass in the list. Only the first pass, chosen by $\mathit{sd} \bmod 8$, would vary: at most **8** openings for all seeds. The general lesson: a step $`\mathit{sd} \mapsto a\,\mathit{sd} + c`$ followed by a remainder modulo $q$ forgets everything about $\mathit{sd}$ that the common factor of $a$ and $q$ hides. If $a$ and $q$ share a factor $g$, at most $q/g$ remainders can follow; here $g = q = 7$, and the remainder is a constant.

**(b)** With $N = 8 \cdot 7 \cdot 7 \cdot 7 = 2744$ equally likely openings and $n = 200$ seeds, an opening is missed by all seeds with probability $(2743/2744)^{200} = 0.9297$, so

$$
\mathbb{E}[\text{distinct openings}] = 2744 \cdot (1 - 0.9297) = 192.9 .
$$

A good generator would have given about 193 distinct openings to the 200 seeds, a few seeds sharing one by chance, against the 60 the release match had. (The count of four-pass openings is a little smaller than $8 \cdot 7^3$, since some fourth passes have 6 choices; that changes the answer by a fraction of an opening.)

**(c)** If all seeds of an opening play identical games, each opening is one group of copies, and Kish's number is $n^2/\sum_j m_j^2$ with the seeds per opening as the $m_j$. Sixty equal groups of $200/60$ seeds would give exactly 60. The groups are not equal. Section 11.2.2 showed that the opening is fixed by $\mathit{sd} \bmod 56$ (apart from two residue classes split three ways), and 200 consecutive seeds cover 32 residues four times and 24 residues three times. Ignoring the two split classes, $\sum m_j^2 = 32 \cdot 16 + 24 \cdot 9 = 728$, so

$$
n_{\text{eff}} = 200^2 / 728 = 54.9
$$

seeds' worth (splitting the two classes raises this slightly, by less than 2). Each seed carries two games with the colours swapped, so this is about 110 games' worth out of 400.

The truth is above that bound because the games of one opening were not identical. The release match was played on the clock, and the node count a clock allows varies from move to move, so two games from the same opening drift apart once a move changes. Kish's number is the worst case, in which the opening decides everything; how far above it the truth lies is what the bootstrap over groups of seeds of [chapter 3, section 3.5.3](../03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) measured.

## Exercise 11.5

**(a)** The naive share is the part of the final gap that builds up after move 40:

$$
\frac{0.335 - 0.301}{0.335} = 0.101,
$$

about a tenth. Read naively, a perfect endgame could recover at most a tenth of what level 5 loses in these games, a third as much as a perfect opening.

**(b)** Property 1 holds (a perfect endgame player is the ideal implementation) and property 2 is the question. Property 3 fails. The decomposition assumes that the idea leaves *later* play as it was; for an opening, later play is the middle game and the endgame, which the opening does not touch. The endgame idea changes exactly the play after move 40, and the measured 0.034 was the win rate of level 5 *playing those positions itself*. A perfect player in the same positions could win far more often than level 5 does (some of those positions may still be won), so the endgame can recover more than the tenth: 0.10 is not an upper bound at all. The bound for the opening has the same weakness, more mildly. It assumes that a perfect opening leads to positions that are no better than those of an average game after move 10, while a perfect opening could reach better ones.

**(c)** Do what the ceiling match of section 11.1.3 did for the book: replace the table by a deep search played live. Take the positions at move 40 of the lost games (as in measurement 2b, [chapter 9](../09-where-does-the-bot-lose.md#953-case-study-measurement-2b-where-level-5s-losses-begin)), and play each one out with level 5 at a much larger node budget for the rest of the game, against the same plain opponent, in both seats where possible. Hold fixed the positions, the opponent and its budget, and use the seeded jitter of the budgets so that each position gives several different games. Compare the win rate with the 0.034 of level 5 at its own budget, with the game (its position) as the cluster for the interval. The deep search stands in for the perfect table, as the deep opening stood in for the book, and the cost is a few hundred replays, not a table.

## Exercise 11.6

**Predictions.** From $\mathbb{E}[\text{distinct}] = N_s\big(1 - (1 - 1/N_s)^{200}\big)$:

- one move: $`8\,(1 - (7/8)^{200}) = 8.00`$;
- two moves: $`56\,(1 - (55/56)^{200}) = 54.48`$.

The six commands print:

```text
200 seeds (9201 to 9400), 1 random complete moves from the empty board: 8 distinct starts, 5 clusters (a start and its mirror image), largest cluster 56 seeds
200 seeds (9201 to 9400), 2 random complete moves from the empty board: 54 distinct starts, 29 clusters (a start and its mirror image), largest cluster 13 seeds
200 seeds (9201 to 9400), 3 random complete moves from the empty board: 175 distinct starts, 144 clusters (a start and its mirror image), largest cluster 5 seeds
200 seeds (9201 to 9400), 4 random complete moves from the empty board: 197 distinct starts, 191 clusters (a start and its mirror image), largest cluster 2 seeds
10000 seeds (1 to 10000), 2 random complete moves from the empty board: 56 distinct starts, 29 clusters (a start and its mirror image), largest cluster 389 seeds
10000 seeds (1 to 10000), 3 random complete moves from the empty board: 512 distinct starts, 257 clusters (a start and its mirror image), largest cluster 67 seeds
```

**(a)** One move: 8 starts, as predicted (and 5 clusters: `N`, `S` and three mirror pairs). Two moves: 54 on 200 seeds against the predicted 54.48, and all 56 on 10 000 seeds.

**(b)** Ten thousand seeds reach $N_s = 512$ three-move starts. If they were equally likely, 200 seeds would reach on average

```math
512\,(1 - (511/512)^{200}) = 165.7
```

starts. The tool prints 175 for seeds 9201–9400, and the last run had 154 on seeds 10001–10200. Unequal probabilities cannot explain the 175: for a fixed $N_s$, equally likely starts give the largest expected count, so with unequal ones the expectation is *below* 165.7, and 175 lies above even that. The 154 could be either. The mean of the two, $(175 + 154)/2 = 164.5$, sits close to the prediction, so the two ranges look like scatter around it: noise, as far as two counts can say.

**(c)** A possible script (illustration):

```python
import csv, statistics
rows = list(csv.DictReader(open("/tmp/s.csv")))
counts = [len({r["moves"] for r in rows[i:i + 200]}) for i in range(0, 10000, 200)]
print(f"{statistics.mean(counts):.1f} {statistics.stdev(counts):.2f} {min(counts)} {max(counts)}")
```

prints `164.8 5.05 154 176`. The 50 blocks of 200 seeds scatter with a standard deviation of about 5, from 154 to 176, so both 175 and 154 are ordinary values: the difference between seed ranges is noise. The mean, 164.8, is slightly below the uniform 165.7, which is what unequal probabilities do. They are unequal: in the 10 000 seeds the most frequent start occurs 40 times and the least frequent 5, where equal probabilities would give about 20 each, because a random complete move is drawn uniformly from the distinct moves of *its* position, and positions after a bounce have different numbers of moves. With the observed frequencies $f_k$ in place of $1/N_s$, linearity of expectation gives $\sum_k \big(1 - (1 - f_k)^{200}\big) = 162.7$, close to the blocks' mean. So (b)'s answer stands, and now on evidence: the starts are not quite equally likely, but that moves the count by about 3, while the scatter between seed ranges is about 5.

**(d)** With three moves, 200 seeds reach 175 starts in 144 clusters (at most 5 seeds in a cluster); with four, 197 starts in 191 clusters, almost one per seed. The number of clusters stops growing with the seeds only when the seeds outnumber the starts many times over: for two moves at about 200 seeds, for three moves far beyond 200 (10 000 seeds reach all 512 starts, 200 seeds about a third of them), and for four moves far beyond any match the project could play. With three or more random moves, every new seed is almost always a new cluster, so the design effect stays close to 1 (worked example 11.6), and the floor of section 11.3.2 moves out of reach.

## Exercise 11.7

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

(Kish's numbers come from the class sizes: for the ceiling match, $`400^2 / 20\,462`$; the others the same way, from `collections.Counter` over (first, winner, moves).)

Kish's number estimates the distinct games only if a class's games are copies of one game. That is nearly true in the ceiling match, where 40 distinct positions in 1 200 show that the games followed a few lines. In the later runs it is false: their starts differ, their opening positions are mostly distinct (811 of 1 199 in the confirmation run), and two games that share (first mover, winner, length) are usually different games that happen to agree on three numbers. There, about 100 classes is simply what 400 games of lengths 18–63 by two winners and two seats produce, and Kish's 58–62 badly understates the evidence. That is the note's own warning: counting classes once "undercounts when games differ".
