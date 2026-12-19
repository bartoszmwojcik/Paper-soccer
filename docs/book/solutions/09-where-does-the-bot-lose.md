# Solutions to chapter 9: Experimental design: where does the bot lose?

Solutions to the pen-and-paper and code exercises of [chapter 9](../09-where-does-the-bot-lose.md). The check-yourself answers are folded in the chapter.

## Exercise 9.3

**(a)** Use the notation and the two assumptions of section 9.5.2: $Y = 1$ if level 5 wins, $p_0 = E[Y]$, and $\mu_k = P(Y = 1 \mid s_k)$.

1. Definition of a conditional expectation given an event: $`E[\mu_k \mid Y = 1] = E[\mu_k \mathbb{1}\{Y = 1\}]/P(Y = 1)`$, and since $Y$ is 0 or 1, $`\mathbb{1}\{Y = 1\} = Y`$ and $P(Y = 1) = p_0$. So $E[\mu_k \mid Y = 1] = E[\mu_k Y]/p_0$.
2. Condition on the position (the second fact of section 9.5.2): $`E[\mu_k Y] = E[\,\mu_k E[Y \mid s_k]\,] = E[\mu_k^2]`$.
3. Variance: $E[\mu_k^2] = \mathrm{Var}(\mu_k) + (E[\mu_k])^2 = \mathrm{Var}(\mu_k) + p_0^2$, using $E[\mu_k] = p_0$ (the tower rule).
4. Together: $E[\mu_k \mid Y = 1] = (\mathrm{Var}(\mu_k) + p_0^2)/p_0 = p_0 + \mathrm{Var}(\mu_k)/p_0$.

The won games' profile lies *above* the baseline by $\mathrm{Var}(\mu_k)/p_0$. The check: a game is won with probability $p_0$ and lost with probability $1 - p_0$, and with $V = \mathrm{Var}(\mu_k)$,

$$
p_0 \Big(p_0 + \frac{V}{p_0}\Big) + (1 - p_0)\Big(p_0 - \frac{V}{1 - p_0}\Big) = p_0^2 + V + p_0 - p_0^2 - V = p_0,
$$

which is the tower rule again: the average of $\mu_k$ over all games, split into won and lost ones, is $p_0$.

**(b)** At $k = 20$ the gap is $V/(1 - p_0) = 0.133$, so $\mathrm{Var}(\mu_{20}) = 0.133 \times (1 - 0.335) = 0.133 \times 0.665 = 0.0884$. The won games' profile would be $0.335 + 0.0884/0.335 = 0.335 + 0.264 = 0.599$, a distance of 0.264 above the baseline against 0.133 below it for the lost games. The same variance is divided by the probability of each class: by $1 - p_0 = 0.665$ for the losses and by $p_0 = 0.335$ for the wins. The rarer class must sit further from the average for the weighted average to come out at $p_0$: here wins are half as frequent as losses, so they sit about twice as far away: the ratio of the distances is $0.665/0.335 = 1.99$.

**(c)** The assumption that the replays (both sides jittered within ±15%) follow the same random process as the original games, which were played at the nominal budgets without jitter. Given its position, each original game's result was already fixed, so the $\mu$ the replays measure is the win chance of a slightly different process, and the identity holds only as far as jitter is a fair model of the variation the games would have had. Which way would a failure push the measured profile? Added randomness tends to help the weaker side, because it blurs the stronger side's advantage (a conjecture, not measured here). If so, every replayed win chance of the 250 000-node side is pushed up, the profile sits too high and the gaps come out too small. The *order* of the points along $k$ would likely survive, since the push acts at every $k$. A second, smaller doubt: the 30 losses were the first 30 by seed, assumed representative of all the losses, and they come from only 60 distinct openings (section 9.3.3).

## Exercise 9.4

**(a)** The probe's points $B$ are the retreat bot's; the network's score is $1 - B/60$. With $D = 400 \log_{10}\frac{s}{1-s}$ for the network's score $s$:

- $B = 18$: $s = 42/60 = 0.70$, $D = 400 \log_{10}(0.70/0.30) = 400 \times 0.3680 = 147.2$ Elo.
- $B = 3$: $s = 57/60 = 0.95$, $D = 400 \log_{10}(19) = 400 \times 1.2788 = 511.5$ Elo.

The lower end, "roughly 150", is accurate (147). The upper end, "roughly 470", is not: 3 of 60 corresponds to about 510 Elo. (470 Elo would be about 3.8 of 60: $60/(1 + 10^{470/400}) = 3.76$.) The rule is stated in points, so its decisions are unaffected; only its gloss in Elo is loose.

**(b)** With $p = 8/60$ the points have mean 8 and standard deviation $\sqrt{60 \cdot (8/60)(52/60)} = \sqrt{6.933} = 2.633$. By the normal approximation, "at least 14" is $Z \ge (14-8)/2.633 = 2.28$, probability about **0.011**. (A common refinement, the *continuity correction*, treats the integer 14 as the interval from 13.5 up, because a continuous curve stands in for whole numbers: $Z \ge (13.5 - 8)/2.633 = 2.09$, about 0.018.) Here the approximation is poor. The exact binomial tail (by computer: a sum of 47 terms), $\sum_{k=14}^{60} \binom{60}{k} (8/60)^k (52/60)^{60-k}$, is **0.024**, so a model exactly as good as the released network is flagged about once in 41 control matches. The normal curve understates it because a binomial with a small $p$ is skewed to the right: its upper tail is longer than the normal curve's, and the continuity correction closes only part of the gap. Either way a false flag is rare, which is what a flag "for a human to look at" needs. (The chapter's margin used a 15% rate and a standard deviation of 2.77; the conclusion is the same.)

**(c)** Two seeds gave the one-move games; each side won one game on each, so removing them removes 4 games, 2 of the retreat bot's wins and 2 of the network's. The retreat bot then has 6 of 56, the network $50/56 = 0.893$, and $D = 400 \log_{10}(50/6) = 368.3$ Elo. $B = 6$ is still within 3 to 18 (and, scaled to 60 games, $6 \times 60/56 = 6.4$), so the verdict, rule 1, does not change. The one-move pairs carry no information about strength (each side won once: section 3.4.2), and the project kept them in B because they are the same for any model (section 9.6.3).

## Exercise 9.5

**(a)** The guard's effect is +0.10 with progress and +0.50 with retreat; the average is $(0.10 + 0.50)/2 = +0.30$. No bot has a guard effect of 0.30: with the progress evaluation the guard adds 0.10, with retreat 0.50. With an interaction, the average of the two conditional effects describes neither condition; it is a summary of a design, not a property of a bot.

**(b)** The cell would add the variance $0.5 \cdot 0.5/20 = 0.0125$: total $0.03075 + 0.0125 = 0.04325$, standard error $\sqrt{0.04325} = 0.208$. With the same interaction of +0.40 that is $0.40/0.208 = 1.92$ standard errors: playing the fourth cell costs precision, and the assumption "exactly 0.5 by symmetry" was worth something.

**(c)** With $n$ games in every cell, $\mathrm{Var}(\hat I) = (0.25 + 0.24 + 0.1875 + 0.1875)/n = 0.865/n$ (the four values of $\mu(1-\mu)$ at 0.5, 0.6, 0.25, 0.75). For a standard error of 0.10, $0.865/n = 0.01$, so $n = 86.5$: **87 games per cell**, 348 in all, against the 60 played.

## Exercise 9.6

**(a)** The cost of the dearer node is $\Delta_2 \log_2 \rho = 119 \log_2 1.35 = 119 \times 0.433 = 51.5$ Elo of lost search, so the expected net gain on the clock is $40 - 51.5 = -11.5$ Elo: not worth having. It breaks even when $\Delta_2 \log_2 \rho = D_K$, that is $\rho = 2^{D_K/\Delta_2} = 2^{40/119} = 1.26$. The evaluation must cost at most 26% more per node, a little more than a third of a doubling.

**(b)** With $\Delta_2 = 20$: the cost is $20 \times 0.433 = 8.7$ Elo, the net gain $40 - 8.7 = +31.3$ Elo, and the break-even ratio $2^{40/20} = 4$. The same evaluation that was a loss at 250 000 nodes is a clear gain where search has saturated, and could even be four times dearer per node.

**(c)** The price of knowledge is the local slope of Elo against $\log_2$ of the nodes. While a doubling of search is worth a lot, every bit of extra cost per node is expensive, and speed is the cheaper route. Where the gain per doubling falls off, search becomes cheap to give up and knowledge becomes cheap to buy. So the project's order (speed first, then the opening and the evaluation) follows from the measured slopes, and the moment to turn is when the measured gain of one more doubling falls below what an evaluation can offer at its cost. The assumption to test first is the one the formula states: the same $\Delta_2$ for both evaluations, that is, no interaction between evaluation and search. Test it with a 2 × 2 factorial design (section 9.2.2): {old, new evaluation} × {$`\mathcal{B}`$, $2\mathcal{B}$ nodes}. The interaction is the difference between the two evaluations' doubling gains. If the new evaluation gains less from a doubling than the old one (it already knows what the deeper search would find), the formula overstates its value on the clock. A second caution for (b): $\Delta_2 = 20$ is a supposition, since the 1 000 000-against-500 000 difference was never measured directly (section 9.3.3).

## Exercise 9.7

**(a) A prediction.** If the node rate does not depend on how long the clock is, a clock of $t_c$ seconds buys about $\nu t_c$ nodes, and the equivalent budget scales with the time: about 125 000 for 0.5 s and about 500 000 for 2 s. One reason to expect less than proportional: iterative deepening completes whole iterations, and each iteration costs several times the one before, so a longer clock often just finishes the same depth with time to spare.

**(b)** A script written for this solution, not from the repository (illustration), run from the repository's root:

```python
import csv, glob

moves = []
for f in sorted(glob.glob(".ai/specs/research/2026-12-14-where-it08-loses/probe/clock/*.csv")):
    for r in csv.DictReader(open(f)):
        its = [tuple(map(int, x.split(":"))) for x in r["iterations"].replace("nothreat ", "").split()]
        moves.append((int(r["played_depth"]), its))
real = [m for m in moves if len(m[1]) > 1]

def depth_by(its, ok):                  # deepest iteration passing ok, else the first
    d = its[0][0]
    for depth, nodes, ms in its:
        if ok(nodes, ms):
            d = depth
    return d

same = sum(depth_by(its, lambda n, ms: ms <= 1000) == d for d, its in real)
print(f"T = 1000 gives the played depth on {same} of {len(real)} moves")
for T in (500, 1000, 2000):
    prev = None
    for N in range(100_000, 700_001, 25_000):
        lo = hi = 0
        for _, its in real:
            dc = depth_by(its, lambda n, ms: ms <= T)
            dn = depth_by(its, lambda n, ms: n <= N)
            lo += dn < dc
            hi += dn > dc
        row = f"T = {T:>4} ms  N = {N:>7,}  shallower {lo / len(real):5.1%}  deeper {hi / len(real):5.1%}"
        if hi >= lo:
            print(prev); print(row); break
        prev = row
```

For each $t_c$ (`T` in the script, in milliseconds) it prints the last budget where the node search is still more often shallower than the clock, and the first where it is at least as often deeper:

```text
T = 1000 gives the played depth on 1269 of 1269 moves
T =  500 ms  N = 100,000  shallower 18.4%  deeper  7.3%
T =  500 ms  N = 125,000  shallower 10.6%  deeper 12.8%
T = 1000 ms  N = 250,000  shallower 11.8%  deeper 11.7%
T = 1000 ms  N = 275,000  shallower  8.7%  deeper 14.1%
T = 2000 ms  N = 500,000  shallower  8.9%  deeper  8.0%
T = 2000 ms  N = 525,000  shallower  7.9%  deeper  8.7%
```

The first line checks the change: with $t_c = 1000$ the rule "deepest iteration within $T$" reproduces the depth the clock played on every searched move. The balance points: between 100 000 and 125 000 for 0.5 s (about 120 000 by linear interpolation of the difference of the two shares, $`100\,000 + 25\,000 \times 11.1/13.3`$), at 250 000 for 1 s (11.8% against 11.7%, the note's figure), and between 500 000 and 525 000 for 2 s.

**(c)** The prediction holds: the equivalent budget is nearly proportional to the time, about 120 000, 250 000 and 510 000 for 0.5, 1 and 2 s. The same engine on a 2 s clock sits where, by the "Correction" of section 9.3.3, a twice faster engine sits on a 1 s clock: about 500 000. An operating point is a node rate times a time, so it has to be measured again whenever either changes: a faster engine, another machine, another clock, or another load on the server.

The 2 s figure is less trustworthy for two reasons (either is an answer). First, the probe stopped logging at 3 s (`clock-nodes … LIMIT_MS EXTRA_MS`, 1 000 + 2 000 ms), so an iteration that fits within the budget but would have finished after 3 s is missing from the log, and the node search's depth is then undercounted. Near 2 s the margin is thin: at the probe's 10th-percentile node rate, 117 322 per second, 500 000 nodes take about 4.3 s. Fewer moves count as "deeper" than should, so the true balance is somewhat below 510 000. Second, every logged position comes from games played on the 1 s clock; a player on a 2 s clock would reach other positions, perhaps simpler ones after better play.

## Exercise 9.8

All runs are by node count and seeded, so they print the same on any computer. The match took 11 s and the jittered replays 41 s, on 2 cores of the development machine. The match has 20 games, of which `search:20000` won 11; the tool replays the first 4 of its 9 losses and reports 15 points (the game of seed 11 that `search:20000` lost ended before $k = 30$).

**(a) and (b)** A script written for this solution, not from the repository (illustration), run in the directory of the two files:

```python
import csv, math, random
from collections import defaultdict

t = list(csv.DictReader(open("t.csv")))
wins = sum(r["winner"] == "search:20000" for r in t)
print(f"baseline {wins}/{len(t)} = {wins / len(t):.2f}")

games = defaultdict(lambda: defaultdict(list))   # lost game -> k -> results of search:20000
for r in csv.DictReader(open("fp.csv")):
    games[(r["a"], r["seed"])][int(r["k"])].append(float(r["result"]))
ids = sorted(games)
ks = sorted({k for g in ids for k in games[g]})

def profile(sample):
    out = {}
    for k in ks:
        v = [x for g in sample for x in games[g].get(k, [])]
        out[k] = sum(v) / len(v) if v else None   # None: no drawn game reached k
    return out

for g in ids:
    print(g, " ".join(f"{sum(v) / len(v):.3f}" for k, v in sorted(games[g].items())))
p = profile(ids)
random.seed(1)
boot = [profile([random.choice(ids) for _ in ids]) for _ in range(2000)]
for k in ks:
    v = sorted(b[k] for b in boot if b[k] is not None)
    print(f"k = {k:2}  profile {p[k]:.3f}  95% interval {v[int(0.025 * len(v))]:.3f} … {v[int(0.975 * len(v)) - 1]:.3f}")
r10 = [sum(games[g][10]) / len(games[g][10]) for g in ids]
m = sum(r10) / len(r10)
s = math.sqrt(sum((x - m) ** 2 for x in r10) / (len(r10) - 1))
print(f"k = 10: sd between games {s:.3f}, games for a half-width of 0.05: {(1.96 * s / 0.05) ** 2:.0f}")
```

It prints:

```text
baseline 11/20 = 0.55
('search:20000', '10') 0.625 0.625 0.125 0.000
('search:20000', '9') 0.000 0.000 0.000 0.000
('search:5000', '10') 0.000 0.000 0.000 0.000
('search:5000', '11') 0.000 0.000 0.000
k =  0  profile 0.156  95% interval 0.000 … 0.469
k = 10  profile 0.156  95% interval 0.000 … 0.469
k = 20  profile 0.031  95% interval 0.000 … 0.094
k = 30  profile 0.000  95% interval 0.000 … 0.000
k = 10: sd between games 0.312, games for a half-width of 0.05: 150
```

The baseline is 0.55 and the profile 0.156, 0.156, 0.031 and 0 at $k$ = 0, 10, 20, 30. The cause-point rule asks for the first $k$ with a gap above 0.05 and an interval wholly below the baseline. At $k = 0$ the gap is $0.55 - 0.156 = 0.394$ and the interval's upper end, 0.469, is below 0.55, so the rule reports $C = 0$: the "cause" lies before either bot has moved.

**(c)** The 32 replays at a point are not 32 independent observations. The 8 replays of one game start from the same position, so they share whatever that position is worth: the unit is the game, and there are 4 of them. Three of the four lost games are lost from every position (0 of 8 at every $k$), and one is won 5 times in 8 from its first positions. A resample therefore contains that game 0 to 4 times, and the profile at $k = 0$ can take only the values 0, 0.156, 0.313, 0.469 and 0.625. The upper end 0.469 is three copies of it: at least three copies in four draws has probability $13/256 = 0.051$, all four $1/256 = 0.004$, so the 97.5th percentile falls on three. The interval 0 … 0 at $k = 30$ is not precision either: the bootstrap cannot show a variation that none of the three games had.

So the rule's "$`C = 0`$" means nothing about play. It is the selection effect of section 9.1.2, that games selected by their result started worse, plus the luck of which four games were drawn, read through an interval too coarse to resist it. With four lost games, any rule of this kind can report almost anything.

How many games are needed? The half-width of a mean over $n_L$ independent games is about $`1.96\,s/\sqrt{n_L}`$ (A.11), where $s$ is the standard deviation of one game's win rate. Here $s = 0.312$ at $k = 10$, so a half-width of 0.05 needs $n_L \approx (1.96 \times 0.312/0.05)^2 = 150$ lost games. The estimate of $s$ from four games, one of them alone carrying the spread, is itself very rough. With the same spread, measurement 2b's 30 losses would give a half-width of about $1.96 \times 0.312/\sqrt{30} = 0.11$: enough to place a cause point when the gap grows to 0.09 and more, as it did, but not to resolve differences of a few points. Thirty losses was a minimum, not a luxury.
