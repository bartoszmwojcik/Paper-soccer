# Chapter 10. Search versus knowledge: speed is strength

**Prerequisites:** [chapter 1](01-games-as-search.md) (search, nodes, node budgets and clocks, bitboards, transposition tables) and [chapter 3](03-measuring-strength.md) (Elo, confidence intervals, decision rules); [chapter 0](00-preface-and-the-game.md) for the game. From your courses: logarithms, the variance of a sum of independent random variables, and the idea of a hash function.
**Reading time:** about 1 hour 30 minutes (plus exercises).

## Learning objectives

After this chapter you can:

- convert a speed-up of a search into an expected gain in Elo with the "Elo per doubling" model, and say when that model can fail;
- design a benchmark that gives a repeatable speed ratio between two builds, and choose between a total rate and a median rate;
- read a profile, bound the gain of an optimisation with Amdahl's law, and explain why the measured gain can fall below or above that bound;
- define an optimisation that keeps behaviour, and check one with an identity checksum and a reference implementation;
- explain why floating-point code must keep its order of operations to give identical results, and when a rewrite is still exact;
- explain what a garbage collector's allocation area does to the speed of a program, and why a setting that helps one search can hurt several;
- decide whether a benchmark's gain showed up in games, by comparing two measurements with their uncertainty.

## Summary

A game-playing program can get stronger in two ways: it can know more (a better evaluation, the subject of chapters [2](02-evaluation-by-hand.md) and [4](04-supervised-learning.md) to [8](08-diagnosing-a-model.md)) or it can look further (more search in the same time). This chapter is about the second. It first asks what speed is worth: the project measured that twice the nodes per move was worth about +119 Elo to its strongest bot, and turned that into a rule of thumb, 119 Elo per doubling. It then teaches the tools of performance work: a **benchmark**, a fixed workload measured the same way every time; a **profile**, a breakdown of where the time goes, read with **Amdahl's law**; an **identity checksum**, a fingerprint of the search's results that must not change when the code gets faster; and the **runtime settings** of the garbage collector, which alone gave 17%. The case is the project's speed programme of 15–16 December 2026: five rewrites, each checked to leave every result of the search unchanged, made level 5 2.051 times faster, and a timed match then measured +60 Elo (95% interval +28 to +98), less than the +123 the rule of thumb predicted. We look at what that gap does and does not mean.

## 10.1 What speed is worth

### 10.1.1 Intuition: the same player with more time

A chess player is far stronger in an hour-long game than in a one-minute one: same knowledge, more lines checked. A search given more time likewise examines more positions, finishes a deeper iteration ([chapter 1](01-games-as-search.md#14-iterative-deepening-principal-variation-search-and-late-move-reductions)) and avoids traps it could not see before. And a program can buy that time without waiting: code that examines positions twice as fast looks, in one second per move, as far as the old code would in two. Making the code faster *is* making the bot stronger, provided it chooses exactly as the old code at the same amount of work.

How much stronger? Not twice: a useful picture, which held in this project over a limited range, is that **each doubling of the work adds about the same number of Elo points**, so one second to two buys as much as two to four. That is a statement about logarithms.

> [!TIP]
> **Key idea.** On a clock, a faster search is a stronger search, because it does more work in the same time. Speed gained without changing a single choice the search makes at a fixed amount of work turns into more nodes per move with no change to any choice made at a given amount of work. More nodes are not guaranteed to be stronger, but over the range the project measured they were.

### 10.1.2 The mathematics: Elo per doubling

Recall from [chapter 1](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate) that a search limited by a node budget $\mathcal{B}$ (the number of positions it may expand) is deterministic, and that at a node rate $\nu$ (nodes per second) a budget of $\mathcal{B}$ nodes takes about $\mathcal{B}/\nu$ seconds. Recall from [chapter 3](03-measuring-strength.md#32-elo-and-the-expected-score) that an Elo difference $D$ between two players predicts the expected score $E(D) = 1/(1 + 10^{-D/400})$.

**The model.** Let $R(\mathcal{B})$ be the Elo rating of a bot that searches $\mathcal{B}$ nodes per move, against some fixed anchor. The *Elo per doubling* model says that, over the range of budgets we care about,

$$
R(\mathcal{B}) = R_0 + \Delta_2 \log_2 \mathcal{B},
$$

where $R_0$ is a constant (it depends on the anchor) and $\Delta_2$ is the number of Elo points one doubling of the budget is worth. The logarithm to base 2 counts doublings: $\log_2 (2\mathcal{B}) = 1 + \log_2 \mathcal{B}$, so doubling the budget adds exactly $\Delta_2$.

**From a speed-up to Elo.** Suppose a new build is $q$ times as fast as the old one: at the same node budget it takes $1/q$ of the time, so on the same clock it searches $q\mathcal{B}$ nodes where the old one searched $\mathcal{B}$. If the new build makes exactly the same choices as the old one at every node budget, the only difference between them on the clock is the budget. Then

$$
R(q\mathcal{B}) - R(\mathcal{B}) = \Delta_2 \log_2 (q\mathcal{B}) - \Delta_2 \log_2 \mathcal{B} = \Delta_2 \left(\log_2 q + \log_2 \mathcal{B} - \log_2 \mathcal{B}\right) = \Delta_2 \log_2 q.
$$

Two features of this result matter. First, $\mathcal{B}$ has cancelled: under the model, the gain from a speed-up does not depend on the budget you start from. Second, because $\log_2(q_1 q_2) = \log_2 q_1 + \log_2 q_2$, speed-ups multiply and their Elo gains add: two improvements of 1.25× each make 1.5625×, worth $2 \cdot \Delta_2 \log_2 1.25$.

**Inverting it.** The speed-up that buys a gain of $D$ Elo solves $D = \Delta_2 \log_2 q$, so $q = 2^{D/\Delta_2}$.

**Worked example: the expected Elo of a speed-up (`worked.py` example 10.1).** The project measured $\Delta_2 \approx 119$ (section 10.1.3). Then, step by step:

| speed-up $q$ | $\log_2 q$ | $119 \log_2 q$ |
|---|---|---|
| 1.1 | 0.1375 | **+16.4** |
| 1.25 | 0.3219 | **+38.3** |
| 1.5 | 0.5850 | **+69.6** |
| 2 | 1 | +119 |
| 2.051 (the speed programme, section 10.6) | 1.0363 | **+123.3** |

For example, $\log_2 1.25 = \ln 1.25 / \ln 2 = 0.22314 / 0.69315 = 0.3219$, and $119 \cdot 0.3219 = 38.3$. Going back, a gain of +35 Elo, the smallest gain the project's research programmes counted as worth having, needs a speed-up of $2^{35/119} =$ **1.226**, and +60 needs $2^{60/119} =$ **1.418**.

**Where the model fails.** The model is a straight line in $\log_2 \mathcal{B}$, a first-order approximation of whatever curve $R$ really follows, good over a limited range. Chess programmers have long observed a roughly constant gain per doubling over a range of budgets, and also that it shrinks as programs search deeper (*diminishing returns*). And a search improves in jumps, when one more iteration of the deepening finishes in time ([chapter 1](01-games-as-search.md#143-case-study-the-engines-search)), so the gain need not be smooth in $\mathcal{B}$. The case study shows both effects.

> [!WARNING]
> **Pitfall: an extrapolated rule of thumb treated as a fact.** "119 Elo per doubling" was measured at one budget, for one bot, with one evaluation, in 376 counted games. Used as a prediction for a different budget or a different speed-up it is an assumption. The project wrote it down as one: "The assumption is stated, not proven." Section 10.6 shows that the release match came in well below it.

### 10.1.3 Case study: what twice the nodes is worth

**The question.** By mid-December several studies had tried to improve level 5's evaluation with better data, labels and targets; none gained more than +35 Elo (chapters [7](07-representations.md#78-what-helped-what-did-not-and-why-offline-is-not-enough) and [8](08-diagnosing-a-model.md)). A study of where level 5 loses its games ([chapter 9](09-where-does-the-bot-lose.md#933-case-study-the-clock-probe-and-measurement-1b)) first asked the opposite question: how much would *more search* be worth? If a lot, a faster engine would be a cheaper route to a stronger level 5 than more training.

**The method.** Level 5 is the learned search (`search-learned-mlp`): the engine's search of [chapter 1](01-games-as-search.md#143-case-study-the-engines-search) with the released network as its evaluation. Played by node budget, it is deterministic, so a match between two node budgets of the *same* bot measures what the extra nodes are worth, and nothing else. The project played two such experiments, each with a decision rule written down before the games:

1. **The first doubling measurement** (the project's "measurement 1"): level 5 at 75 000 nodes per move, then believed to be its budget on the server's one-second clock, against itself at 150 000 and 300 000; 400 games per pair on fresh seeds, each played twice with colours swapped ([section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)).
2. **The second** ("measurement 1b"): the same from 250 000, against 500 000 and 1 000 000, both pairs on the same 200 seeds, after a probe found that level 5's one-second clock on the project's 4-core development machine reached the depth of a 250 000-node search.

**The result.**

| experiment | anchor | 2× the nodes | 4× the nodes |
|---|---|---|---|
| first (from 75 000) | 0 | **+22** (−16 … +61) | **+167** (+132 … +208) |
| second (from 250 000) | 0 | **+119** (+83 … +162) | **+121** (+81 … +162) |

The intervals are 95% bootstrap intervals over seeds ([chapter 3](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap)). They treat the seeds as independent, and they are not: the second measurement's 188 counted seeds give only 60 distinct openings, the same 60 as the first's ([section 9.3.3](09-where-does-the-bot-lose.md#933-case-study-the-clock-probe-and-measurement-1b)). The intervals are therefore probably too narrow ([chapter 11](11-openings-and-limits.md#113-random-starts-and-clusters-of-games) shows how to widen them); with +83 so far above +35 the verdict stands, but the precision is overstated. Figure 10.1 draws both series against the logarithm of the budget.

![Elo against the node budget, on a logarithmic axis, for the two doubling measurements](figures/10-elo-per-doubling.svg)

*Figure 10.1.* Elo against the node budget for the two doubling measurements. Each series has its own anchor (the open circle, at 0): 75 000 nodes for the first, 250 000 for the second, so the two series are not on one scale. The dashed line is the rule of thumb, 119 Elo per doubling from 250 000. Made with `python3 docs/book/tools/examples/ch10.py figures`.

**What it means.**

- **From 250 000 nodes, one doubling was worth about +119 Elo.** The rule committed before the games said "search pays at 2×" if the gain was at least +35 Elo with the interval's lower end above 0, which it was; and the brief for the speed programme took 119 Elo per doubling as its rule of thumb, with the warning quoted in the pitfall above.
- **The gain is not a straight line in $\log_2 \mathcal{B}$.** From 75 000, the first doubling gave +22 and the second a further +145 ($167 - 22$); from 250 000, the first gave +119 and the second about +2 ($121 - 119$; the 1M and 500k bots were not played against each other, so +2 is the difference of two ratings against the same anchor, with wide intervals). The project's reading: the gain comes in steps, probably when one more iteration of the deepening finishes, and above about 500 000 nodes it "looks spent" for this evaluation. A straight line in Figure 10.1 is a local description, not a law.
- **Knowing the real budget matters.** The first measurement assumed a budget about three times too small; after this chapter's speed programme, level 5 on the server spends about 500 000 nodes per one-second move ([chapter 1](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate) gives the correction). A node budget "stands for" a clock only for one machine, build and runtime setting.

**Search against knowledge.** So the two routes had prices: no training lever above +35 Elo, against about +120 for a doubling of speed. [Chapter 9](09-where-does-the-bot-lose.md#96-knowledge-versus-search) discusses the trade-off between knowledge and search; this chapter follows the route the project took next.

> [!NOTE]
> **How this was produced.** Both experiments ran on 2026-12-14 with `bot-tune tournament` (the project's offline tool for matches) on two home computers, 3 cores each, for hours. The game files are not in the repository; the results and the files' checksums are in `.ai/specs/research/2026-12-14-where-it08-loses/README.md`.

## 10.2 Benchmarks: a fixed yardstick

### 10.2.1 Intuition: the same track, the same weather

To know whether a runner got faster, a coach times the same distance on the same track, several times, not a jog one day and a race the next. A **benchmark** is that track for a program: a fixed workload, run the same way, so that two versions of the program can be compared by their times. It defends against three things:

1. **A different workload.** Timing level 5 in real games measures the games as well as the code. The benchmark fixes the positions and the work in each.
2. **Noise.** The same run twice takes slightly different times. The benchmark is repeated on an idle machine, and its spread is reported.
3. **Drift.** If all "before" runs come in the morning and all "after" runs in the afternoon, anything that changed in between looks like an effect of the code. The project **interleaves** the runs: before, after, before, after.

### 10.2.2 The mathematics: rates, medians and ratios

**The workload.** The project's benchmark searches each of $n_{\text{pos}} = 300$ fixed positions with level 5 at a node budget of 250 000. For position $i$ let $u_i$ be the nodes spent and $\mathcal{T}_i$ the time it took. "Nodes spent" is the budget when the search used it up, and the search's own count when it stopped early (a forced win or loss, the maximum depth, or a single legal move); [chapter 1](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate) explains why the nodes of the iteration finally played are fewer than the nodes spent.

**Two ways to summarise a rate.** The benchmark reports two numbers:

$$
\nu_{\text{total}} = \frac{\sum_i u_i}{\sum_i \mathcal{T}_i}, \qquad \nu_{\text{median}} = \operatorname{median}_i \frac{u_i}{\mathcal{T}_i}.
$$

The first is the rate of the whole workload: total work over total time. The second is the rate of a typical position. They differ when the positions differ. Write $\nu_i = u_i / \mathcal{T}_i$, so $\mathcal{T}_i = u_i / \nu_i$; then

$$
\nu_{\text{total}} = \frac{\sum_i u_i}{\sum_i u_i / \nu_i},
$$

a **weighted harmonic mean** of the per-position rates, weighted by the work $u_i$. When almost every $u_i$ is the budget, as here, the weights are nearly equal and $\nu_{\text{total}}$ is close to the plain harmonic mean of the $\nu_i$. A harmonic mean is pulled towards the *small* values: a position with a tenth of the typical rate takes ten times as long and counts ten times in the denominator. It is never above the arithmetic mean *with the same weights*, $\sum_i u_i \nu_i / \sum_i u_i$ (the harmonic–arithmetic mean inequality), though with unequal weights it can exceed the plain mean. Here the weights are nearly equal, so it is close to the plain harmonic mean, never above the plain arithmetic mean. Whether it is below the *median* depends on the data, and on this corpus, with its long tail of slow positions, it is well below.

Which to use? The total rate answers "how long does this workload take?", the median "how fast is a typical position?". Neither is wrong; choose one *before* measuring. (On a clock, where every move gets the same time, the nodes per move follow the *arithmetic* mean of the rates, which neither summary is.) The project's rule fixed the total rate, the bench's "headline figure", and reported the median beside it. The two can disagree: for the release they gave 2.051 by total and 1.81 by median.

**Worked example: total rate and the slow tail (`worked.py` example 10.2).** In the baseline run of section 10.2.3 (one core, run 1), the 300 positions spent 74 995 134 nodes in 306.5 s.

1. Total rate: $74\,995\,134 / 306.5 =$ **244 682** nodes per second. The note prints 244 671, computed from the unrounded time; the 0.1 s rounding of 306.5 explains the difference.
2. Nodes per position: $74\,995\,134 / 300 =$ **249 984**, almost exactly the budget: only 21 of the 300 searches stopped early.
3. Mean time per position: $306.5 / 300 =$ **1.022** s, against a median of 0.76 s; the mean is $1.022 / 0.76 =$ **1.34** times the median. The slowest search took 7.1 s.

So the times have a long right tail. Since nearly every search spends the same budget, a slow position is one with a low rate, so the tail of slow positions drags the total rate down: the note's median rate per position (333 400 over the three runs) is well above the total rate. Why some positions run at a low rate is not measured in the repository.

**A speed-up and its uncertainty.** Run the benchmark $r$ times for each build, interleaved. Let $\nu^{\text{old}}_1, \dots, \nu^{\text{old}}_r$ and $\nu^{\text{new}}_1, \dots, \nu^{\text{new}}_r$ be the total rates. The project defines the speed-up as the **ratio of the medians**,

$$
q = \frac{\operatorname{median}_j \nu^{\text{new}}_j}{\operatorname{median}_j \nu^{\text{old}}_j},
$$

and describes the noise by the **spread** of each build, $(\max_j \nu_j - \min_j \nu_j)/\operatorname{median}_j \nu_j$, and by the **range of the ratio**: the worst pairing, $\min_j \nu^{\text{new}}_j / \max_j \nu^{\text{old}}_j$, and the best, $\max_j \nu^{\text{new}}_j / \min_j \nu^{\text{old}}_j$. With $r = 3$ a median ignores one unlucky run. Three runs support no confidence interval in the sense of [chapter 3](03-measuring-strength.md#35-confidence-intervals-and-the-bootstrap); the spread is simply compared with the effect: 10% against a spread of 0.5% is not in doubt, 1% would be.

**Worked example: the release benchmark (`worked.py` example 10.3).** The final benchmark of the speed programme (section 10.6) measured the old build at 252 010, 253 097 and 253 114 nodes per second and the new build at 518 479, 519 085 and 519 544, in the server's runtime setting.

1. The medians are the middle values, 253 097 and 519 085, so $q = 519\,085 / 253\,097 =$ **2.051**.
2. The range of the ratio: worst $518\,479 / 253\,114 =$ **2.048**, best $519\,544 / 252\,010 =$ **2.062**.
3. The spreads: before $(253\,114 - 252\,010)/253\,097 =$ **0.44%**, after $(519\,544 - 518\,479)/519\,085 =$ **0.21%**.

The whole range of the ratio, 2.048 to 2.062, is less than 0.7% wide, so "the new build is about 2.05 times as fast on this benchmark" is as certain as a measurement gets. In the plain setting of the runtime (section 10.5) the same builds gave $436\,050 / 218\,650 =$ **1.994**: the speed-up depends a little on the runtime setting, which is why the rule fixed the setting in advance.

### 10.2.3 Case study: the bench corpus and the baseline

**The question.** Before optimising, the project needed a yardstick (fixed positions, a timer, a fingerprint of the results for section 10.4) and today's speed, the **baseline**.

**The method: drawing the positions.** They should look like the positions level 5 really searches, so they were drawn, with a seed, from the games of the second doubling measurement (250 000 against 500 000 nodes):

1. Take the 376 decided games, leaving out the 12 seeds whose games ended after at most one move (degenerate seeds, [section 3.4](03-measuring-strength.md#34-designing-a-match-round-robins-seeds-and-paired-openings)). Draw 100 with the seed 20261215; replay each and check its recorded winner and length (all 100 matched).
2. The *pool* is every position of those games, up to 55 complete moves after the opening, where the search really searches (more than one complete move, none that scores at once): 4 894 positions.
3. Draw 300 of the pool uniformly with the same seed. Each is stored as its passes from the empty board plus its Zobrist hash ([chapter 1](01-games-as-search.md#16-transposition-tables-and-zobrist-hashing)), checked on reading, in `bench/corpus.csv`.

Drawn uniformly, the phases keep their shares: about a fifth of the positions in each band (0–9, 10–19, …, 40–55 moves), within ±0.023, one standard error of a share near 0.2 in 300 draws ($\sqrt{0.2 \cdot 0.8/300}$). Eight positions appear twice (292 distinct hashes), because the doubling measurement contains a few games repeated under different seeds ([chapter 3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) explains why seeds can repeat openings). The project kept the corpus as drawn and said so; a repeat weighs double in the rate.

**The method: timing.** `bot-tune bench CORPUS --with LEVEL` searches every position at the level's node budget, one at a time, with a fresh table, by exactly the bot's own call, and prints each position's depth, nodes, nodes spent, time and rate, then the total and median rates and the results' checksum. The nodes spent:

Excerpt: `src/PaperSoccer/Bench.hs@84a9a61:252-266`

```haskell
-- | The nodes the search spent, for the node rate. A search that ran out of
-- its budget spent the budget (the unfinished iteration's nodes are not in
-- 'S.itNodes'); one that ended early (a forced win or loss, the maximum
-- depth, a single move) spent the iteration's own count.
spentNodes :: Level -> B.Position -> S.Iteration -> Int
spentNodes l p it = case levelAlgorithm l of
  Search c
    | early c -> S.itNodes it
    | otherwise -> max (scNodes c) (S.itNodes it)
  _ -> S.itNodes it
  where
    early c =
      abs (S.itScore it) > S.winScore - 10000
        || S.itDepth it >= S.soMaxDepth (searchOptions c (scNodes c))
        || not (searched p)
```

1. Lines 1–4: the rule of section 10.2.2. `S.itNodes` is the cumulative node count, over all iterations, at the end of the last *finished* iteration; the abandoned iteration's nodes are not in it.
2. Lines 5–7: given the level, the position and the last finished iteration, look at the level's algorithm (`case … of`, [Appendix B.4](appendix-b-reading-haskell.md#b4-pattern-matching-case-and-guards)).
3. Lines 8–9: a search that ended early spent its own count; otherwise the budget `scNodes c`, or the count if larger (the first iteration may overrun the budget, [chapter 1](01-games-as-search.md#173-case-study-the-clock-and-its-hard-cap)). Line 10: any other level, its own count.
4. Lines 11–15: "early" means a proven result (a score within 10 000 of the win score, [chapter 1's mate scores](01-games-as-search.md#12-minimax-and-negamax)), the maximum depth, or a position the corpus excludes (`searched p` false).

**The method: the machine.** The project's 4-core development machine, idle apart from the idle public server and the usual services, its load checked at each start; three interleaved runs in each of two runtime settings: one core (`+RTS -N1`) and the server's setting at the time (`-N`, all 4 cores). Options between `+RTS` and `-RTS` go to the program's runtime system, not to the program; section 10.5 explains them.

**The result.**

| setting | run 1 | run 2 | run 3 | median of the per-position rates (run 1) |
|---|---|---|---|---|
| one core, `-N1` | 244 671 | 245 706 | 245 711 | 333 264 |
| server, `-N` | 225 751 | 225 910 | 226 355 | 305 382 |

(total nodes per second; every run spent 74 995 134 nodes.) The note's summary figures are 245 400 on one core (spread 0.4%) and 226 000 in the server's setting (spread 0.3%). All six runs gave the same results, byte for byte.

**What it means.**

- **The yardstick is precise.** With a spread under 0.5%, the release bar of 10% (section 10.6) is twenty times the noise.
- **The server's setting was 8% slower than one core** for a one-core search: the first clue to section 10.5.
- **Only ratios carry.** An earlier probe measured 258 000 nodes per second in real clock games, one game per core; the note says plainly that this measures something else and is not comparable. Only ratios between builds on this benchmark are; your laptop's rates will differ, its ratios should not, much.

> [!NOTE]
> **Run it yourself.** Build `bot-tune` ([Appendix E](appendix-e-running-the-code.md#e6-building-the-engine): `cabal build exe:bot-tune` in the repository root). Then time the first 20 positions of the corpus (the file has 7 comment lines and a header before them) and compare the results with the committed reference, about ten seconds:
>
> ```bash
> head -n 28 bench/corpus.csv > /tmp/corpus20.csv
> B=$(cabal list-bin bot-tune)
> $B bench /tmp/corpus20.csv --with search-learned-mlp:250000 \
>     --out /tmp/bench20.csv +RTS -N -A64m -RTS
> diff <(grep -E '^p0([01][0-9]|20),' /tmp/bench20.csv) \
>      <(grep -E '^p0([01][0-9]|20),' bench/ref-search-learned-mlp-250000.csv) && echo identical
> ```
>
> On the project's development machine it printed, among the per-position lines, `positions 20, nodes spent 4451107, total time 8.5 s` and `nodes/s: median per position 678087, total 523133`, then `identical`, in about 9 seconds (`k` in the per-position lines is the number of complete moves after the opening). Your rates will differ (and vary a little from run to run); the 20 result lines must not. The binary is run directly so that the `+RTS` options surely reach `bot-tune`. (`--check` compares a whole run with the whole reference, so with 20 positions it would report the other 280 as missing; `diff` compares only the 20.)

## 10.3 Profiling: where does the time go?

### 10.3.1 Intuition: the receipts of a month

If you want to spend less, you first look at where the money goes: rent, food, travel. Cutting a small item by half saves little; cutting a large one by a little saves more. And no cut to the small items can ever save more than they cost in total.

A **profile** is the receipts of a program: for each function, the share of the running time spent in it. It tells you where an optimisation *could* pay. The arithmetic of "no cut can save more than the item costs" is **Amdahl's law**, named after the computer architect Gene Amdahl, who stated it about parallel computers.

### 10.3.2 The mathematics: Amdahl's law and the cost-centre tree

**Amdahl's law.** Let a program take time $\mathcal{T}$, of which a share $\omega$ ($0 \le \omega \le 1$) is spent in some part. Make that part $\mu$ times faster and leave the rest alone. The new time is

$$
\mathcal{T}' = (1 - \omega)\mathcal{T} + \frac{\omega \mathcal{T}}{\mu},
$$

so the overall speed-up is

$$
q = \frac{\mathcal{T}}{\mathcal{T}'} = \frac{1}{(1 - \omega) + \omega/\mu}.
$$

As $\mu \to \infty$ (the part costs nothing at all), $\omega/\mu \to 0$ and $q \to 1/(1 - \omega)$. That is the **bound**: removing a part entirely cannot speed the program up by more than $1/(1 - \omega)$.

**Worked example: bounds from the profile (`worked.py` example 10.4).** In the profile of section 10.3.3, the network's *forward pass* (computing the network's output from its inputs, layer by layer; [chapter 5](05-neural-networks.md#532-the-mathematics-the-forward-pass-step-by-step) teaches networks, and here it is enough that level 5's network, written 19 → 64 → 1, has 19 inputs, one hidden layer of 64 units and 1 output) took $\omega = 0.193$ of the time and the transposition-table store $\omega = 0.075$.

1. Removing the forward pass entirely would give at most $1/(1 - 0.193) = 1/0.807 =$ **1.239**.
2. Making it twice as fast gives $1/((1 - 0.193) + 0.193/2) = 1/(0.807 + 0.0965) = 1/0.9035 =$ **1.107**.
3. Removing the table store entirely would give at most $1/(1 - 0.075) =$ **1.081**.

Section 10.4.3 will compare these with what the project measured, and find that the profile was wrong in both directions.

**Composition.** Two independent speed-ups $q_1$ and $q_2$ applied one after the other give $q_1 q_2$: the first divides the time by $q_1$, the second divides the new time by $q_2$. (Amdahl's shares, though, change after each step: once the forward pass is faster, everything else is a larger share of the smaller total.) Taking logarithms turns the product into a sum, $\log_2(q_1 q_2) = \log_2 q_1 + \log_2 q_2$, which is why section 10.1.2's Elo gains add.

**How a profiler measures.** GHC, the Haskell compiler, can build a *profiling* version of a program. It divides the code into **cost centres** (here: one per top-level function), and a timer interrupts the program every millisecond and charges the tick to the cost centre that is running. A tick is a sample, so a share in a profile is a count of samples: 464 980 ticks in the project's run. The profile reports each cost centre twice:

- **individual** time: the ticks spent in the function's own code;
- **inherited** time: its own ticks plus those of every function it called, down the call tree. The inherited time of `main` is 100%.

To find which *part of the work* is dear, read inherited times near the top of the tree; to find which *function's code* is dear, read individual times.

**Two warnings, both from the project.** First, the profiling build is not the real build: cost centres stop small functions from being *inlined* (copied into their callers, [Appendix B.1](appendix-b-reading-haskell.md#b1-files-modules-and-comments)), so they look dearer than they are. Second, a lazy language ([Appendix B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)) evaluates an expression when its value is first needed, possibly in another function, so work can be charged far from the code that caused it. The project's rule: **shares rank the work; only the unprofiled benchmark counts.**

**Worked example: reading the profile (`worked.py` example 10.5).** The profiled run took 464.98 s of samples.

1. The tree line of the forward pass below the leaf evaluation shows 19.0% of the time and 2 203 254 calls (one per evaluated leaf): $0.190 \cdot 464.98 =$ **88.3** s, **40.1** microseconds per call. The forward pass of a 19 → 64 → 1 network is about a thousand multiply-adds, which a modern processor does in well under a microsecond, so most of these 40.1 µs are overhead: building lists, copying arrays, and the profiler itself.
2. The run searched 148 moves at a budget of 250 000 nodes, so about $148 \cdot 250\,000 =$ **37 000 000** nodes (fewer if some searches ended early, a little more if a first iteration overran), about $37\,000\,000 / 464.98 =$ **79 573** nodes per second.
3. The unprofiled benchmark on one core ran at 245 400, about $245\,400 / 79\,573 =$ **3.1** times as fast. The workloads differ (games against fixed positions), so this is only a rough factor, but the message is clear: the profiled program is a different, slower program, and its *absolute* times say little about the real one.

### 10.3.3 Case study: the profile of level 5

**The question.** Where does level 5's search spend its time, and so which rewrite should come first?

**The method.** A profiling build of `bot-tune` played 4 games of level 5 against itself at 250 000 nodes per move, on one core: 148 searched moves. The output file, `level5-250k.prof`, is committed. Its top lines read:

```text
	total time  =      464.98 secs   (464980 ticks @ 1000 us, 1 processor)
	total alloc = 279,161,892,064 bytes  (excludes profiling overheads)

COST CENTRE        MODULE               SRC                                            %time %alloc

netOutput          PaperSoccer.Learned  src/PaperSoccer/Learned.hs:(193,1)-(199,15)     19.3    1.7
movesUntilCap      PaperSoccer.Search   src/PaperSoccer/Search.hs:(90,1)-(117,31)       13.0   30.2
modifyS            PaperSoccer.Search   src/PaperSoccer/Search.hs:208:1-36               7.5    0.2
usedMaskAt         PaperSoccer.Bitboard src/PaperSoccer/Bitboard.hs:(279,1)-(284,32)     7.1    1.1
passUnchecked      PaperSoccer.Bitboard src/PaperSoccer/Bitboard.hs:(390,1)-(414,101)    6.7    6.1
segmentUsed        PaperSoccer.Bitboard src/PaperSoccer/Bitboard.hs:(269,1)-(274,84)     5.9    0.0
```

This flat list gives individual times: `netOutput` (the network's forward pass), `movesUntilCap` (the move generator, [chapter 1](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate)), `modifyS` (which here stores a position in the transposition table), `usedMaskAt` and `segmentUsed` (which read which segments at a point are drawn), `passUnchecked` (play one pass). The line numbers are those of the profiled build, older than the book pin. The project's note then read the inherited times off the tree and grouped them by the work they do.

**The result.** Figure 10.2 shows the groups.

![Bar chart of the profile's shares of time by part of the search](figures/10-profile-shares.svg)

*Figure 10.2.* Where level 5's search spent its time in the profiled run, as shares of the total (inherited time, grouped by the project's note): the leaf evaluation 41%, move generation 37%, the table store 7.5%, move ordering 5.5% and the pre-check at the leaves 5%. Made with `python3 docs/book/tools/examples/ch10.py figures`.

In words:

- **The leaf evaluation, 41%** (2.2 million leaves): computing the 15 features of each leaf position, 20% ([chapter 7](07-representations.md#713-case-study-the-15-features-as-a-representation) describes them), and the network's forward pass, 19%.
- **Move generation, 37%** (0.9 million generations), in four parts: `passUnchecked` 16%, of which 9% in its check for being stuck, which rebuilt the mask of legal passes direction by direction, with 1.16 billion calls to `segmentUsed`; the generator's own lists, sets and dictionaries, 13%; listing the legal passes, 5%; and about 3% other.
- **The transposition-table store, 7.5%**: a *persistent* dictionary (one whose every insert keeps the old version too, section 10.4.3) of up to $2^{20}$ entries, updated at every stored node.
- **A quick pre-check at the leaves, 5%**, which tests cheaply whether the goal could be reached before the threat check of [chapter 1](01-games-as-search.md#18-threats-beyond-the-horizon-the-threat-check-and-the-root-trap-filter) runs (with the evaluation it makes the 47% of the leaf, `leafValue`), **and move ordering, 5.5%** (37.8 million ordering scores).

Garbage collection (section 10.5) was small in this run: the note reports that 95.8% of the time was spent in the program itself.

**What it means.** The profile gave the project a ranked list of candidates, in the order "profile share times ease": the legal mask (the brief's estimate: about 9–14% of the time, and simple), the forward pass (19%), the features (20%), the generator's own work (13%), the table (7.5%). Each became one change, measured on the benchmark, with its identity checked. Section 10.4.3 shows that the shares were a fair guide to *where* to look and a poor prediction of *how much* each change would give.

> [!WARNING]
> **Pitfall: optimising by the profile's numbers.** A profile ranks; it does not predict. Profiling changes the program it measures (it was about 3.1 times slower here), and in a lazy language it can charge work to the wrong function. Measure every change on the real build, on the benchmark, before and after.

## 10.4 Optimisation that keeps behaviour

### 10.4.1 Intuition: the same cake, baked faster

A baker finds a faster way to make a cake: a better order of steps, a bigger bowl. The customers must not notice anything except that the cake is ready sooner. To be sure, the baker bakes both ways and compares the cakes, slice for slice.

In a search, "the same cake" can be checked exactly. At a fixed node budget the search is deterministic: the same position, budget and settings give the same move, score, depth and node count on any computer. So the old and the new version can be run on the same positions and their results compared **for equality**. The project calls a change that passes this test **behaviour-preserving** (class 1 in its brief), any other **behaviour-changing** (class 2). A behaviour-preserving change plays *the same games* at any node budget, as far as the checks cover (the benchmark positions and the property tests below), so it needs no match; on the clock its only effect is more nodes per second.

This is why counting nodes rather than seconds makes speed-ups **testable**. On a clock, a faster build searches more and plays different moves; you could only compare the two by playing hundreds of games. At a fixed node count, the comparison is a single yes or no.

### 10.4.2 The mathematics: identity, checksums and floating point

**The identity.** For a corpus of positions $s_1, \dots, s_{n_{\text{pos}}}$ and a level, let the search at budget $\mathcal{B}$ return, for each position, the tuple $(a_i, v_i, d_i, u'_i)$: the move, the score, the depth of the last finished iteration and the node count at its end (cumulative over the iterations). A change is behaviour-preserving on the corpus if every tuple is unchanged. Why not only the move? Because a change could choose the same move after different work: if the node count changes, then on the clock, where the depth reached depends on the nodes, it could play differently in a position outside the corpus. Equality of all four is a much stronger check.

**The checksum.** Comparing two files of 300 lines is easy for a program, but a research note wants a short fingerprint that a reader can compare at a glance. The bench writes each result as a line `id,move,score,depth,nodes` and hashes the lines with **FNV-1a**, a simple 64-bit hash: start from a fixed *offset basis*, and for each byte $c$ of the text,

$$
h \leftarrow (h \oplus c) \cdot P \bmod 2^{64},
$$

with $\oplus$ the bitwise exclusive or of [chapter 1](01-games-as-search.md#162-the-mathematics-zobrist-hashing-and-what-the-table-stores) and $P$ the *FNV prime*, `0x100000001b3` in hexadecimal, 1 099 511 628 211 in decimal. The offset basis is `cbf29ce484222325`; both constants are fixed by the definition of FNV-1a. If a change alters any byte, the checksum becomes a practically unrelated 64-bit value; if hash values behaved like uniform random numbers, a changed file would keep the old checksum with probability $2^{-64}$. (FNV-1a is not a cryptographic hash, so a deliberate forgery is possible; against accidents it is plenty, and `bot-tune bench --check` compares the lines themselves anyway.)

**Worked example: FNV-1a, step by step (`worked.py` example 10.6).** Hash the two bytes `N` (code 0x4e) and the newline (0x0a). In hexadecimal:

1. Start: `cbf29ce484222325`.
2. XOR `N`: the last byte 0x25 becomes $0x25 \oplus 0x4e = 0x6b$, giving `cbf29ce48422236b`. Multiply by $P$ modulo $2^{64}$: `af64034c86022ed1`.
3. XOR the newline: $0xd1 \oplus 0x0a = 0xdb$, giving `af64034c86022edb`. Multiply: `09207607b5b59e21`.

Over the whole reference file of level 5 (**300 lines**, **7 880 bytes**), the same loop gives **b91caeb2cb8e9026**, the checksum the project's notes quote.

**Floating point keeps its order.** Some of the search's arithmetic is in floating point: the network's forward pass computes weighted sums of real numbers. Floating-point addition is *not associative*: each addition rounds its result to the nearest representable number, so the order of additions can change the last bits (`worked.py` example 10.7):

$$
(0.1 + 0.2) + 0.3 = 0.6000000000000001, \qquad 0.1 + (0.2 + 0.3) = 0.6.
$$

A score that differs in its last bit can, very rarely, change which of two moves is preferred, and then the checksum fails. So a behaviour-preserving rewrite of numerical code must perform the **same operations in the same order**. [Chapter 5](05-neural-networks.md#59-floating-point-determinism) treats floating-point determinism in general; here we need one more fact, about zero.

**Signed zeros.** The IEEE 754 standard that every modern processor follows has two zeros, $+0$ and $-0$. They compare equal, but they are different bit patterns, and arithmetic keeps track of the sign: in the default rounding, $x + (-0) = x$ for every $x$, including $x = +0$; $(-0) + (-0) = -0$; $(-0) + (+0) = +0$; and a product has the sign of the product of the signs, so $-2.0 \cdot 0.0 = -0.0$. In Python (`worked.py` example 10.7): `1.5 + (-0.0)` gives 1.5, `(-0.0) + 0.0` gives 0.0, `(-0.0) + (-0.0)` gives -0.0. The next section needs exactly these rules.

**A second line of defence: the reference implementation.** The corpus has 300 positions, all before move 56; a rewrite could be wrong in a position it never reaches. So each rewrite kept the *old* code as a **reference**, and a **property test** compared the new code with it for equality on thousands of random positions and along bot games: the habit of [section 0.2.3](00-preface-and-the-game.md#023-two-engines-for-one-set-of-rules), keep the slow, obviously correct version and test the fast one against it.

### 10.4.3 Case study: five rewrites, each checked for identity

**The question.** Following the profile's ranking, can each candidate be made faster while every result of the search stays the same?

**The method.** One change at a time, each on its own branch, each with three pieces of evidence: a property test against the kept reference; `bot-tune bench … --check` at three levels (level 5, level 4's goal-access search `search-access`, and the search with the first linear learned evaluation `search-learned-g3`), because the changed code is shared by all search levels; and the benchmark before and after, three runs each, interleaved, in two runtime settings. We look at three of them in the code.

**1. The legal mask in one step.** To list the legal passes from a point, the engine needs the directions already drawn there. The old code asked direction by direction (`segmentUsed`), and every pass asked again in its check for being stuck: 1.16 billion calls. Recall from [chapter 1](01-games-as-search.md#152-the-mathematics-points-as-bits) that the fast engine stores the drawn segments in four boards, one per *forward* direction (E, SE, S, SW), each segment once, at the point it starts from. The new code reads all 8 answers at once:

Excerpt: `src/PaperSoccer/Bitboard.hs@84a9a61:296-307`

```haskell
usedMaskAt :: Position -> Int -> Word8 -> Word8
usedMaskAt p !i !geomAt = geomAt .&. (fwd .|. bwd)
  where
    c = tCols (pTables p)
    bitOf :: BB -> Int -> Int -> Word8
    bitOf bb k d
      | k >= 0 && testBB bb k = setBit 0 d
      | otherwise = 0
    {-# INLINE bitOf #-}
    fwd = bitOf (pE p) i 2 .|. bitOf (pSE p) i 3 .|. bitOf (pS p) i 4 .|. bitOf (pSW p) i 5
    bwd = bitOf (pS p) (i - c) 0 .|. bitOf (pSW p) (i - c + 1) 1 .|. bitOf (pE p) (i - 1) 6 .|. bitOf (pSE p) (i - c - 1) 7
{-# INLINE usedMaskAt #-}
```

1. Lines 1–2: given a position, a point's index `i` and its *geometry mask* (the directions the board's shape allows, [chapter 1](01-games-as-search.md#152-the-mathematics-points-as-bits)), return an 8-bit mask (`Word8`) of the directions drawn, bit $d$ for direction $d$ in the order N, NE, E, SE, S, SW, W, NW. It is the forward directions `fwd` or the backward ones `bwd`, kept where the geometry allows (`.&.`, `.|.`: bitwise and, or, [Appendix B.10](appendix-b-reading-haskell.md#b10-bits-and-bitboards)); `!` evaluates the arguments at once ([B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)).
2. Lines 4–9: `c` is the index grid's 9 columns, so `i - c` is the point one row up; `bitOf bb k d` sets bit `d` if board `bb` has bit `k` (`testBB`), and an index below 0 counts as not drawn.
3. Line 10: the forward directions are the point's own bits on the E, SE, S and SW boards (bits 2–5).
4. Line 11: a backward direction is the neighbour's forward segment: N is S from the point above (`i - c`), NE is SW from `i - c + 1`, W is E from `i - 1`, NW is SE from `i - c - 1`.
5. Line 12: a pragma: inline into the callers ([B.1](appendix-b-reading-haskell.md#b1-files-modules-and-comments)).

Eight bit tests replace a loop of up to eight calls. The old loop is kept as `usedMaskByDirectionAt`, the reference of the property test. Benchmark: **+15.8%** in the server's setting.

**2. The network's forward pass without lists.** The network ([chapter 5](05-neural-networks.md#523-case-study-the-shape-of-the-projects-network)) takes 19 inputs: the 15 features and a *one-hot* code of the position's seal state (which goals are sealed, [chapter 2](02-evaluation-by-hand.md#25-goal-access-sealed-goals-and-maximum-flow)): four inputs, of which exactly one is 1 and the others 0. The old pass built the inputs as a list, copied it to set the one, and allocated a vector per layer, at every leaf. The new pass does not multiply the one-hot part at all:

Excerpt: `src/PaperSoccer/Learned.hs@84a9a61:251-261`

```haskell
firstUnit :: Layer -> VU.Vector Double -> Int -> (Int -> Double) -> Int -> Double
firstUnit (Layer n w b) x seal old i
  | ws /= 0 = loop 0 (VU.unsafeIndex b i) + ws
  | otherwise = old i
  where
    base = i * n
    ws = VU.unsafeIndex w (base + featureCount + seal)
    loop !j !acc
      | j >= featureCount = acc
      | otherwise = loop (j + 1) (acc + VU.unsafeIndex w (base + j) * VU.unsafeIndex x j)
{-# INLINE firstUnit #-}
```

1. Lines 1–2: hidden unit `i` of the first layer, before its activation: `n` inputs (19), weights `w` row after row, biases `b`, the 15 features in the vector `x`, the seal state's index `seal` (0 to 3), and `old`, the old computation (an argument that is itself a function, from an input index to a number). `VU.Vector Double` is an *unboxed* vector (`VU` is the module `Data.Vector.Unboxed`): an array of plain machine numbers stored side by side, without pointers. `VU.unsafeIndex v k` reads element `k` of `v` without a bounds check.
2. Lines 6–10: `base` is where row `i` starts; `ws` is the weight of the one-hot input that is 1; `loop` adds to the bias the 15 weight-times-feature products, in input order: exactly the first 15 steps of the old sum, which starts from the bias and adds the products of all 19 inputs in order (`dot` in the same file).
3. Lines 3–4: if `ws` is not zero, the unit is that sum **plus `ws`** (the one-hot input gives $w_s \cdot 1$, the zeros nothing); otherwise the old way.

Is "plus `ws`" really the same number, bit for bit? The old sum adds, after the 15 products, the four one-hot products in order: three $w_k \cdot 0$ and one $w_s \cdot 1$. Each $w_k \cdot 0$ is a zero, signed: $+0$ or $-0$. By the rules of section 10.4.2, adding a signed zero to a non-zero sum leaves it unchanged; so if the running sum is not zero, the three zeros change nothing and the result is the sum plus $w_s$, exactly. If the running sum is itself a zero, adding $w_s \neq 0$ gives $w_s$ either way. And if the sum plus $w_s$ cancels to zero, it is $+0$, which the later zeros keep. Only when $w_s$ is itself a zero can the sign of a zero result differ, and in that case the code takes the old path. The argument is in the code's comment, and the property test checks it bit for bit on random networks with zero and negative-zero weights. Benchmark: only **+2.0%**, far below the 19% share: the thousand multiply-adds per leaf remain; only the lists, the copy and the vectors went.

**3. The features on the bitboards.** The 15 features ([chapter 7](07-representations.md#713-case-study-the-15-features-as-a-representation)) were computed from lists of points, such as the list of points where the next move could end, and the crowding near each goal point by point (45 calls per goal). The new code computes the same integers with whole-board operations: one *flood fill* ("which points can a chain reach?", [chapter 1](01-games-as-search.md#153-case-study-the-bitboard-position)) on 128-bit sets, and population counts (`popCount`, the number of 1 bits). Integers make "identical" plain equality. Benchmark: **+17.5%**.

**4. The move generator.** The generator lists the complete moves by a depth-first search over passes, merging pass orders that reach the same position ([chapter 0](00-preface-and-the-game.md#032-positions-and-moves-as-mathematics)). The old code built several lists per expansion and kept the hashes already queued in a persistent set (`IntSet`); the new one walks the legal mask's bits, keeps a strict stack and an unboxed (plain machine integers) *open-addressing* table of hashes (described below). The hard part was order: when two pass sequences reach the same position, the move reported is the sequence kept, so the new code keeps exactly the one the old code kept, and the test compares the passes. Of three variants tried on 60 positions, the project kept the fastest; one that also replaced the result dictionary was *slower*. Benchmark: **+15.6%**.

**5. The transposition table in `ST`.** [Chapter 1](01-games-as-search.md#16-transposition-tables-and-zobrist-hashing) described the table: a memo of positions already searched, keyed by their 64-bit hash, keeping the deeper entry when a position is stored twice, and taking no new positions once it holds $2^{20}$. The old table was a *persistent* dictionary (`IntMap`, a tree keyed by integers): inserting a key returns a *new* dictionary and leaves the old one intact, sharing most nodes but building a new path from the root to the key. The old store, kept verbatim in the test suite:

Excerpt: `test/SearchReference.hs@84a9a61:96-105`

```haskell
store :: SearchOptions -> Int -> Int -> Int -> Bound -> Int -> Int -> M ()
store o key ply depth bound v best
  | not (soTable o) = pure ()
  | otherwise = modifyS $ \s ->
      let t = stTable s
          e = Entry depth bound (toTable ply v) best
          keep = case IM.lookup key t of
            Just old -> eDepth old > depth
            Nothing -> IM.size t >= tableCap
       in if keep then s else s {stTable = IM.insert key e t}
```

1. Lines 1–4: store a node's result (its bound and its `Entry` of depth, bound, value and best child are those of [chapter 1, section 1.6.2](01-games-as-search.md#162-the-mathematics-zobrist-hashing-and-what-the-table-stores); `toTable` stores a win relative to the node) unless the table is off (`pure ()` does nothing; `()` is the type with one value, "no result"); `modifyS` replaces the search's state `s` by a new one (a lambda after `$`, [Appendix B.5](appendix-b-reading-haskell.md#b5-applying-functions-operators-and-precedence)), the 7.5% cost centre of the profile.
2. Lines 5–9: keep the old state if the key holds a deeper entry, or is new and the table is full.
3. Line 10: otherwise a new state, its table the old one with the entry inserted.

The search never looks at an old version of the table, so the persistence was paid for and never used. The new table is a **mutable** array with **open addressing**: the low bits of the hash give a key's slot; if another key holds it, try the next (*linear probing*), until the key or a free slot is found. It starts with 1 024 slots and doubles whenever a new key would make it more than half full, so probes stay short. Its store:

Excerpt: `src/PaperSoccer/Search/Table.hs@84a9a61:89-111`

```haskell
-- | The replacement rule: an entry already under the key stays when it is
-- deeper than the new one, otherwise the new one takes its place; a new key
-- is added only while the table has fewer keys than its capacity.
store :: Table s -> Int -> Entry -> ST s (Table s)
store tab@(Table t c cap) k e = do
  (j, found) <- probe t k
  if found
    then do
      m <- VUM.unsafeRead t (j + 1)
      if m `shiftR` 2 > eDepth e then pure tab else tab <$ write t j k e
    else
      if c >= cap
        then pure tab
        else
          if 2 * (c + 1) > VUM.length t `shiftR` 2
            then do
              t' <- grow t
              (j', _) <- probe t' k
              write t' j' k e
              pure (Table t' (c + 1) cap)
            else do
              write t j k e
              pure (Table t (c + 1) cap)
```

1. Lines 1–3 state the rule, word for word the old one (lines 7–13 implement it). Lines 4–5: `store` works in `ST s` (below) on `Table t c cap`: the slot array `t`, the key count `c`, the capacity `cap` ($2^{20}$); `tab@` names the whole argument too. `VUM` is the mutable version of `VU`, used inside `ST`.
2. Line 6: `probe` finds the key's slot, or the free slot where the search stopped (`found` says which).
3. Lines 7–10: the key is there. A slot is four integers: key, depth shifted left two bits with the bound in the low bits, score, best child; `VUM.unsafeRead t (j + 1)` reads the second, so `` m `shiftR` 2 `` is the stored depth. Deeper: unchanged; otherwise overwrite (`tab <$ action` runs the action, then returns `tab`).
4. Lines 11–23: a new key: nothing if full. `VUM.length t` is the array's length in integers, so `` VUM.length t `shiftR` 2 `` (divided by 4; function application binds tighter than `` `shiftR` ``, which binds tighter than `*` and `>`) is the number of slots: if one more key would fill more than half of them, double the array first (`grow`); then write the entry and count the key.

**Why `ST`?** A pure function must give the same result for the same arguments, and an array that can change under it breaks that. Haskell's `ST s` type ([Appendix B.9](appendix-b-reading-haskell.md#b9-effects-io-do-and-st)) allows mutation *inside* a computation while no mutable value can escape it: `runST` returns only the result, and the type variable `s` stops the array from leaking out. So the search mutates a table inside and stays pure outside: the same position and budget give the same move, the determinism the identity checksum relies on. The deepening still yields one iteration at a time through the *lazy* `ST` ([B.8](appendix-b-reading-haskell.md#b8-laziness-strictness-and-the-bang)), so the clock can stop between iterations as before.

A quick check on 60 positions gave +36.6%, "far above the profile's 7.5% share": the program allocated the same 62.5 GB as before, yet its own running time fell from 43.3 s to 31.2 s. The repository does not establish why. Two untested readings fit section 10.3.2: the lazily built map may have been charged partly to other cost centres, and walking a tree scattered in memory costs cache misses that one array slot does not. Benchmark: **+28.2%**.

**The result.** Figure 10.3 shows the node rate after each step.

![Bar chart of the benchmark's node rate after each of the five speed-ups](figures/10-speedup-steps.svg)

*Figure 10.3.* The total node rate on the benchmark after each of the five speed-ups, in the server's runtime setting (`-N -A64m`, section 10.5), median of 3 runs. Each step was measured in its own session against its own "before", so neighbouring bars come from different sessions and their ratios differ slightly from the step ratios of the table below; the first and last bars are the release benchmark's two builds, measured in one session. Made with `python3 docs/book/tools/examples/ch10.py figures`.

**Worked example: composing the speed-ups (`worked.py` example 10.8).** The five steps' own ratios, after over before:

| step | profile share | step ratio | Amdahl bound from the share |
|---|---|---|---|
| 1 legal mask | about 9–14% | **1.158** | at most 1.16 |
| 2 forward pass | 19% | **1.020** | 1.239 |
| 3 features | 20% | **1.175** | 1.25 |
| 4 generator | 13% | **1.156** | 1.15 |
| 5 table | 7.5% | **1.282** | 1.081 |

The bounds in the last column are $1/(1 - \omega)$ for the profile's shares: 1.16 for 14%, 1.25 for 20%, 1.15 for 13%, and the two of example 10.4. The generator's step, 1.156, already exceeds its bound of 1.15. That is less strange than it looks: the shares were measured *before* any step, and each step shrinks the total, so the parts it leaves alone become larger shares. If the first three steps left the generator's own work untouched, that work still took $0.13\,\mathcal{T}$ of the original time $\mathcal{T}$ while the total fell to $\mathcal{T}/(1.158 \cdot 1.020 \cdot 1.175)$, so its share before step 4 was $0.13 \cdot 1.158 \cdot 1.020 \cdot 1.175 =$ **0.180**, with a bound of **1.22**. The same correction for the table gives a share of **0.120** before step 5 and a bound of **1.137**, still far below the 1.282 measured.

Their product is $1.158 \cdot 1.020 \cdot 1.175 \cdot 1.156 \cdot 1.282 =$ **2.056** (from the unrounded ratios; the rounded factors give 2.057), within a quarter of a percent of the 2.051 that the release benchmark measured for all five together in one session. That the product of the steps is the whole is arithmetic, not a discovery; the check is that five measurements made in different sessions, each against its own "before", add up to the one made in a single session. In logarithms the five steps add up to **1.040** doublings, and the table alone contributes $\log_2 1.282 / 1.040 =$ **0.34** of them, a third of the whole programme from one of the profile's smallest items.

**What it means.**

- **Every one of the five changes left every result unchanged**: the checksums of all three levels were byte-identical after each step and after all five. The faster level 5 plays exactly the games the old one would play at the same node count.
- **The profile was a good map and a bad forecast.** The forward pass (19%) gave 2%; the table (7.5%) gave 28%. To get 1.282 by removing work, the table's work must have been at least $1 - 1/1.282 =$ **0.220** of the time (`worked.py` example 10.4), three times the profile's 7.5% and still almost twice the corrected 0.120: either the profile charged its cost elsewhere, or the change made other code faster too. Only the unprofiled benchmark could say what was gained.
- **The reference implementations stay.** Each old function is still in the repository, used only by tests, so a future change to the fast code is tested against the obviously correct one.

> [!WARNING]
> **Pitfall: "same moves" is not "same behaviour".** A rewrite that keeps the move but changes the node count, or keeps the score but changes it in the last bit of a floating-point sum, can still change play on the clock or in a position outside the test set. The project's identity was the full tuple (move, score, depth, nodes) on 300 positions at three levels, plus bit-for-bit property tests against the old code. Anything less would have needed a match to show it plays as well.

## 10.5 Runtime and garbage-collector settings

### 10.5.1 Intuition: emptying the bin

A Haskell program does not free memory by hand: a **garbage collector** periodically finds the memory nothing refers to and reclaims it. GHC's collector is *generational*: new values go into a small area, the **nursery** or **allocation area**, and most are dead by the time it fills (a search makes many short-lived values). When it fills, the program stops, the few live values are moved out to the *old generation* (a larger area collected rarely), and the nursery starts empty. GHC's statistics call the nursery generation 0 (`Gen  0`), the program's own work the *mutator*, and the share of time not spent collecting the *productivity*.

Think of a kitchen bin. A small bin must be emptied often, each time the same walk to the dustbin; a large one rarely. Now imagine that whenever the bin is emptied, all four cooks must stop and help, even if only one is cooking. That is the *parallel* collector on four cores with one busy search.

### 10.5.2 The mathematics: collections, the allocation area and the share of time

**Runtime settings.** A GHC program takes options for its runtime system on the command line, between `+RTS` and `-RTS`:

- `-N` gives it one *capability* (a processor it may run Haskell code on) per core, here 4; `-N1` gives one.
- `-A` sets the size of the allocation area per capability: `-A64m` is 64 MiB. GHC 9.10's default is 4 MiB.
- `-qg` turns the parallel collector off: collections run on one thread.
- `-s` prints statistics of the collector when the program ends; `-s/tmp/gc.txt` writes them to that file.

**How often the collector runs.** If a program allocates $\mathcal{A}$ bytes and the nursery holds $\mathcal{N}$, the nursery fills about $\mathcal{A}/\mathcal{N}$ times: a nursery $k$ times larger gives about $k$ times fewer collections. Each collection costs roughly in proportion to what survives (little, for a nursery) plus a fixed cost, which with the parallel collector includes waking all capabilities. Fewer collections mean less time collecting; the price is memory held from the start.

The share of the time spent collecting, the **GC share**, is a part of the time like any other, and Amdahl's law of section 10.3.2 bounds what removing it can give: $1/(1 - \omega_{\text{GC}})$.

**Worked example: the collector's share (`worked.py` example 10.9).** In the server's setting the benchmark's collector ran about 112 800 times per pass of the corpus and took 11.1% of the time.

1. If collecting cost nothing, the program would be at most $1/(1 - 0.111) =$ **1.125** times faster, by Amdahl.
2. With a 64 MiB area, 16 times the default, the collections fell to 1 832, $112\,800 / 1\,832 =$ **61.6** times fewer, more than the 16 the area grew by; the repository does not explain the excess.
3. The measured gain was $254\,576 / 216\,957 =$ **1.173**, *more* than the bound of 1.125. So the larger area did more than remove collection time: the program's own work ran faster too (its mutator time fell from about 307 s to 293 s), plausibly because fewer collections leave the processor's caches warmer. The note marks that reading as untested.

### 10.5.3 Case study: the runtime sweep

**The question.** The baseline (section 10.2.3) had found the server's setting 8% *slower* than one core, for a search that uses one core. Which runtime setting makes level 5 fastest on the server, with no change to the code?

**The method.** Eleven settings, three interleaved runs each, with the identity check on every run. Because the server is one process that may run several games' searches at once, the project added `bot-tune bench --jobs P` ($P$ searches of the corpus at once in one process, each from a different start) and measured 1, 2 and 4 games.

**The result: one search.** A selection of the eleven settings:

| setting | `+RTS` | total nodes/s (median of 3) | against the server | GC share of time | memory in use |
|---|---|---|---|---|---|
| the server's | `-N` | 216 957 | — | 11.1% | 147–163 MiB |
| larger area | `-N -A16m` | 249 247 | +14.9% | 2.1% | 218 MiB |
| larger area | `-N -A64m` | 254 576 | **+17.3%** | 0.5% | 330 MiB |
| parallel GC off | `-N -qg` | 244 026 | +12.5% | 8.9% | 128 MiB |
| nonmoving GC | `-N --nonmoving-gc` | 221 334 | +2.0% | 9.3% | 160–179 MiB |
| one capability | `-N1` | 244 427 | +12.7% | 8.7% | 115 MiB |

(The server's setting gives 216 957 here against 226 000 in the baseline of section 10.2.3: the two used different builds and hours, so the note compares settings only within one sweep.) Every run gave the reference checksum: the settings change the speed and nothing else. "Garbage collection is the whole story," the note concludes: each of the 112 800 collections woke all 4 capabilities to collect a heap one thread had filled. Fewer collections (a larger area) or no parallel collection (`-qg`, or one capability) cured it; the *nonmoving* collector, which changes only the old generation, helped 2%.

**The result: several games at once.** Per game, total nodes per second:

| games at once | server `-N` | `-N -A64m` | `-N1` |
|---|---|---|---|
| 1 | 215 663 | 252 425 (+17.0%) | — |
| 2 | 197 242 / 197 556 | 237 687 / 237 793 (+20.4%) | 120 774 / 120 760 (−38.8%) |
| 4 | 169 228 / 169 132 | 214 279 / 214 204 (+26.6%) | — |

(Two runs each, except the one-game rows: the median of 4 runs and the mean of 2; all from the build used for the concurrent runs.)

**What it means.**

- **One capability is ruled out**, though 12.7% faster for a lone game: two games share one core, a loss of **38.8%** per game ($1 - 120\,774 / 197\,242$, `worked.py` example 10.9), so level 5 would be weaker whenever two people play. A one-search benchmark could not show this.
- **The larger area helps more as games are added** (+17%, +20%, +27% for 1, 2, 4 games): simultaneous searches fill the nursery faster, and every collection stops every game.
- **Every game still slows as games are added** (254 600, 237 700, 214 200 per game for 1, 2, 4 games with `-A64m`; the first from the sweep's build): the games share the machine's memory bandwidth and caches, which no runtime setting changes.
- **The proposal: `-N -A64m`.** The cost is more memory, held from the start (the note measured 180–260 MiB more in use across its runs), on a machine with 14 GiB free. By the rule of thumb of section 10.1, 1.173× is worth about $119 \log_2 (254\,576 / 216\,957) =$ **+27.5** Elo (`worked.py` example 10.9); the note calls this "an extrapolation, not a measurement". Changing the live server is a deployment, so the note gave the exact command and left it to the owner, who applied it on 2026-12-15.
- **Code and settings multiply.** The release benchmark of section 10.6 measured both builds in both settings in one session. `-A64m` alone gave **1.158** on the old code and **1.190** on the new, and the new code with `-A64m` against the old code with plain `-N`, the server of the morning of 2026-12-15, is $519\,085 / 218\,650 =$ **2.374**. By the rule of thumb that would be worth **+148.4** Elo. Only the code's part, 2.051, was tested in games: the release match compared the two builds both with `-A64m`.

> [!WARNING]
> **Pitfall: a benchmark that does not look like the real load.** The one-search benchmark ranked `-N1` among the best settings; the server, which plays several games in one process, would have been hurt by it. Before acting on a benchmark, ask what the production workload looks like, and measure that case too.

## 10.6 From the benchmark to the games: the release

### 10.6.1 Intuition: the laboratory and the road

An engine is tested on a bench, at fixed load; then the car is driven on a road, where every trip differs. The bench is precise; the road is what the customer cares about. The project's release had the same two parts: the benchmark measured the speed-up and checked identity, and a timed match, the road, was there to catch a surprise. The road gave a different number from the one the bench suggested.

### 10.6.2 The mathematics: comparing two measurements

The rule of thumb predicted $119 \log_2 2.051 \approx +123$ Elo for the faster level 5; the match measured +60. Is the difference real, or noise?

Each number is an estimate with its own uncertainty. Let $X$ be the estimate of the doubling measurement and $Y$ that of the release match, from different games, so independent. The variance of a difference of independent random variables is the *sum* of their variances:

$$
\operatorname{Var}(X - Y) = \operatorname{Var}(X) + \operatorname{Var}(Y), \qquad \mathrm{SE}(X - Y) = \sqrt{\mathrm{SE}(X)^2 + \mathrm{SE}(Y)^2}.
$$

(Subtracting does not cancel the noise of independent measurements; it adds it. Only measurements that share their noise, such as two bots on the same resampled openings, partly cancel, as [section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) showed.) If an estimate is roughly normal, its 95% interval is about $\pm 1.96\,\mathrm{SE}$, so a standard error can be recovered from an interval as half its width divided by 1.96. The difference is then compared with its standard error, $\zeta = (X - Y)/\mathrm{SE}(X - Y)$ (a *z-score*; we write $\zeta$ because $z$ is the logit of [chapter 4](04-supervised-learning.md#42-logistic-regression-and-the-log-loss)); under "no real difference", $|\zeta| > 1.96$ happens about 5% of the time.

**Worked example: is +60 consistent with +119? (`worked.py` example 10.10).**

1. The doubling measurement, +119 (+83 … +162): $\mathrm{SE} \approx (162 - 83)/2/1.96 =$ **20.2**.
2. The release match, +60 (+28 … +98): $\mathrm{SE} \approx (98 - 28)/2/1.96 =$ **17.9**.
3. The difference: $\mathrm{SE} = \sqrt{20.2^2 + 17.9^2} =$ **26.9**, and $\zeta = (119 - 60)/26.9 =$ **2.19**. Against the rule's own expectation for 2.051×, +123.3, which is $1.0363 \cdot 119$ and so has the standard error $1.0363 \cdot 20.2 =$ **20.9**: the difference's $\mathrm{SE} = \sqrt{20.9^2 + 17.9^2} =$ **27.5** and $\zeta = (123.3 - 60)/27.5 =$ **2.30**.
4. But [section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) found that the release match's seeds repeat their openings, and that its interval over groups of seeds with the same opening is wider, +13 … +109: $\mathrm{SE} \approx$ **24.5**, the difference's $\mathrm{SE} =$ **31.7**, and $\zeta = 59/31.7 =$ **1.86**.

So the gap is about two standard errors: suggestive, not decisive. Three cautions make it weaker still. The doubling measurement's games also contain repeated openings (section 10.2.3 found identical games under different seeds), so its interval is probably too narrow as well, which lowers $\zeta$ further. The normal approximation and the half-width rule are rough. And we chose to make this comparison *after* seeing the result, which is the peeking of [section 3.7](03-measuring-strength.md#37-decision-rules-committed-before-the-results).

### 10.6.3 Case study: the release of the faster level 5

**The question.** Should the faster level 5, with all five behaviour-preserving changes, replace the one on the server?

**The rule, the method and the verdict** are taught in [section 3.7.3](03-measuring-strength.md#373-case-study-the-release-rule-of-the-faster-level-5); in one paragraph: a **bar** that decides (release only if the benchmark speed-up $q$, a ratio of medians of three interleaved runs per build in the server's setting `-N -A64m`, is at least 1.1 and every run gives the reference checksums), a **guard** that can only stop it (a 400-game match on the one-second clock; stop only if the new build's whole 95% interval lies below 0), and a validity condition, all committed before the first game, with "about 119 per doubling" written beside them as "not a decision criterion". The bar carries the decision because identity plus speed means more nodes per move with the same choices, which section 10.1 showed to be worth Elo; the guard is for what the bench cannot see. The old build was the server's, already running `-N -A64m`, so the comparison is of code only. A small referee program linked both builds into one process, gave each the server's clock and played 4 games at once, one per core.

**The result.** The bar was met: $q = 519\,085 / 253\,097 = 2.051$ (section 10.2.2), all 12 runs with the checksum `b91caeb2cb8e9026`. The guard passed: +60 Elo, 95% interval +28 … +98, the new build winning 220 of the 376 games counted (24 games of degenerate seeds dropped, [section 3.2.3](03-measuring-strength.md#323-case-study-the-faster-level-5s-score)). All 400 games were valid. The faster level 5 went to the server.

The note also reported, without making them part of the rule, what happened inside the games:

| side | searched moves | nodes per move, median | mean | depth, median | mean | depth 6 or more |
|---|---|---|---|---|---|---|
| old | 8 971 | 83 220 | 114 615 | 4 | 3.88 | 1 025 (11.4%) |
| new | 8 997 | 180 139 | 234 308 | 4 | 4.29 | 2 050 (22.8%) |

The nodes here are those of the iteration *played*, not the nodes spent ([chapter 1](01-games-as-search.md#172-the-mathematics-what-a-node-is-and-the-exchange-rate)).

**Worked example: did the speed reach the board? (`worked.py` example 10.11).** New over old: the median nodes per move $180\,139 / 83\,220 =$ **2.165**, the mean $234\,308 / 114\,615 =$ **2.044**, in line with the benchmark's 2.051. The share of moves searched to depth 6 or more doubled, from **11.4%** to **22.8%**. The old side fell back four times to its emergency path when a first iteration ran out of time (the hard cap of [chapter 1, section 1.7.3](01-games-as-search.md#173-case-study-the-clock-and-its-hard-cap)); the new side never did. On the board, the speed-up did what it was meant to: more nodes, deeper searches.

**Why +60, not +123?** The repository holds no study of the gap; the release note records it ("+123 lies outside the interval. That expectation was not a criterion.") and moves on. What we can say from the committed numbers:

1. **Noise accounts for part of it, perhaps all.** Section 10.6.2 found the gap at about two standard errors, fewer once repeated openings are allowed for. The two 95% intervals have half-widths of about 35 to 48 Elo.
2. **The rule of thumb was a local straight line**, and the gain is not smooth in nodes (section 10.1.3). The old build ran at about 214 000 nodes per second per game with 4 games at once (section 10.5.3), so a one-second move spent roughly 214 000 nodes and the new side roughly twice that, near the doubling measurement's 250 000 → 500 000; but on the clock the budget varies from move to move, and a line through two points says little about the shape between them.
3. **The conditions differ.** The doubling measurement was played by node budget; the release match on the clock, 4 games at once in one runtime whose collector paused both sides, where the depth reached depends on where the last iteration ends.
4. **Where the gain went.** Scores by game length differ: in the doubling measurement the larger budget scored 69% in games of 30–44 complete moves and 65% in games of 45 or more; in the release match the new build scored 70% (63 of 90) and 52% (139 of 265). Most games are long, and in the long ones the faster build gained little. Why is not measured; it points where a follow-up should look.

**What it means.** The release did not depend on any of this: the bar was met by a wide margin, the guard found no regression, and the faster level 5 plays every game as the old one would at the same node count, with about twice the nodes. The gap teaches modesty about rules of thumb: "119 per doubling" was a good reason to start the programme and a poor forecast of its result, and the project had written it down as an assumption.

**What was not done.** The brief planned a later phase of *behaviour-changing* speed-ups (a cheaper table policy, a lower-precision network) and a *parallel* search on several cores, each with its own match and rule. At the book pin it is parked; such changes need an Elo test at a fixed node count, since the identity check no longer applies. And with the gain "spent" around 500 000 nodes, where level 5 now plays, more speed alone may buy little with this evaluation.

> [!NOTE]
> **How this was produced.** The release benchmark and match ran on the project's 4-core development machine on 2026-12-16 (benchmark 07:17–08:10 UTC, match 08:09:48–09:19:05 UTC, 69 minutes). The committed files, in `.ai/specs/research/2026-12-16-faster-l5-release/`, include the per-run rates (`bench/rates.txt`), the match (`match/match.csv`), one line per move (`match/nodes.csv`) and the referee's source. One pass of the benchmark takes the new build about 144 s on that machine ($74\,995\,134 / 519\,085$ nodes per second, `worked.py` example 10.2); the match cannot be replayed exactly, because it was played on the clock.

## Key takeaways

- On a clock, a search $q$ times faster searches $q$ times the nodes. Under the Elo-per-doubling model that is worth $\Delta_2 \log_2 q$; the project measured $\Delta_2 \approx 119$ at 250 000 nodes, and also that the gain is not smooth and fades above about 500 000.
- A benchmark is a fixed workload run several times, interleaved, on an idle machine; report its spread and compare builds by ratios. Its total rate is a harmonic mean of the per-position rates, pulled down by slow positions.
- A profile ranks candidates; Amdahl's law, $q = 1/((1 - \omega) + \omega/\mu)$, bounds what one part can give. Shares can mislead both ways: the 19% item gave 2%, the 7.5% item 28%.
- At a fixed node count the search is deterministic, so a behaviour-preserving optimisation can be checked exactly: the same move, score, depth and nodes on every benchmark position, fingerprinted by a 64-bit checksum, plus property tests against the old code.
- Floating-point code stays identical only if it keeps its order of operations, unless an argument about rounding and signed zeros shows a rewrite exact.
- Runtime settings can matter as much as code: a 64 MiB allocation area gave 17%. Measure the real workload too: one capability won for one game and lost 38.8% per game for two.
- The faster level 5 was 2.051 times as fast with the same results and won by +60 Elo (+28 … +98): a clear gain, about two standard errors below the +123 the rule of thumb predicted.

## Exercises

### Check yourself

**Exercise 10.1.** Why does a behaviour-preserving speed-up need no match to show that it plays at least as well at a fixed node count?

<details><summary>Answer</summary>

Because at a fixed node count the search is deterministic and the change, by definition, gives the same move, score, depth and node count in every position checked. It therefore plays the same games as the old code at any node budget (as far as the identity check and the property tests cover the positions). Its only effect is that each node takes less time, which on a clock means more nodes per move.

</details>

**Exercise 10.2.** The benchmark reports a total rate and a median rate per position. Which did the release rule use, and why is it the lower of the two on this corpus?

<details><summary>Answer</summary>

The total rate: all nodes spent over the summed search time. It is a (nearly equally weighted) harmonic mean of the per-position rates, so the positions with low rates, which take most of the time, pull it down; on this corpus, with its long tail of slow positions, it lies well below the median of the per-position rates (for example 245 400 against 333 400 on one core).

</details>

**Exercise 10.3.** The profile gave the network's forward pass 19% of the time, but rewriting it gained only 2%. Give two reasons from the chapter.

<details><summary>Answer</summary>

First, the rewrite removed only part of the forward pass's cost (the lists, the copy and the vectors); the thousand multiply-adds per leaf remained, so $\mu$ was small. Second, the profiling build distorts small functions: cost centres stop inlining, so cheap, frequently called code looks dearer than in the real build, and the profile's share overstated what was there to win.

</details>

**Exercise 10.4.** One capability (`-N1`) was 12.7% faster than the server's setting on the one-search benchmark. Why did the project rule it out?

<details><summary>Answer</summary>

Because the server is one process that may run several games' searches at once. With one capability they all share one core: with two games at once each got about half the rate, 38.8% below the server's setting, which on the one-second clock means a weaker level 5 whenever two people play.

</details>

**Exercise 10.5.** Why does the project run the "before" and "after" benchmarks interleaved rather than all "before" runs first?

<details><summary>Answer</summary>

To protect the comparison from drift: anything that changes with time on the machine (load, temperature, other services) would otherwise affect one build's runs more than the other's and look like an effect of the code. Interleaving spreads such changes over both builds alike.

</details>

### Pen and paper

**Exercise 10.6.** (a) Derive Amdahl's law from $\mathcal{T}' = (1 - \omega)\mathcal{T} + \omega\mathcal{T}/\mu$. (b) Using the profile's shares, give the most that rewriting the whole leaf evaluation (41%) or the whole move generation (37%) could have given. (c) The generator step gave 1.156. Treating the generator's own work as 13% of the time (the profile's figure, before the earlier steps), how many times faster would that part have to have become? Is the answer possible? What does that tell you?

**Exercise 10.7.** (a) Show that under the model $R(\mathcal{B}) = R_0 + \Delta_2 \log_2 \mathcal{B}$ the Elo gain of the five steps of the speed programme, computed step by step and added, equals the gain of their product. (b) Using $\Delta_2 = 119$ and the step ratios of the table in section 10.4.3, compute the expected gain of each step and their sum. (c) The first doubling measurement gave +22 for 2× and +167 for 4×. What $\Delta_2$ would each imply if the model held? What does the disagreement say about the model?

**Exercise 10.8.** (a) Using the rule of section 10.6.2, compute the standard error of each of the two Elo estimates of the second doubling measurement (+119, +83 … +162; +121, +81 … +162). (b) The note says the 1M bot's +121 and the 500k bot's +119 suggest the gain is "spent" above 500k. Why can you *not* compute the uncertainty of their difference, +2, with the formula for independent estimates? Would the true standard error of the difference be larger or smaller than that formula gives, and why?

**Exercise 10.9.** (a) Using the rules for signed zeros in section 10.4.2, compute the first-layer unit of the network in this case twice, by the old computation and by the shortcut "sum plus $w_s$": the bias and the feature products sum to $-0$; the seal state is the last of the four, so the one-hot products are, in order, $w_0 \cdot 0$, $w_1 \cdot 0$, $w_2 \cdot 0$ and $w_3 \cdot 1$, with $w_0 = 0.5$, $w_1 = w_2 = 0.25$ and $w_3 = -0$. Do the two agree? (b) Which line of `firstUnit` keeps this case from causing a difference?

**Exercise 10.10.** The release benchmark in the plain `-N` setting gave 218 561, 218 869, 218 650 nodes per second before and 435 973, 436 050, 436 355 after. Compute the ratio of the medians, the worst and best pairings, and each build's spread. Then compute the median of the three ratios of runs paired in the order they ran (run 1 with run 1, and so on). Why might one prefer the ratio of medians?

### With the code

**Exercise 10.11.** (Needs the build of [Appendix E](appendix-e-running-the-code.md#e6-building-the-engine): `cabal build exe:bot-tune`.) Run the benchmark on the first 20 positions of the corpus, as in the "Run it yourself" box of section 10.2.3, and check the results against the reference. Which of the 20 positions ended early (spent fewer nodes than the budget), and why? (Hint: the score is in each position's result line, in `/tmp/bench20.csv` or the reference; recall [chapter 1's mate scores](01-games-as-search.md#12-minimax-and-negamax).) Then run it again on the same positions with `--with search-access:250000 --out /tmp/bench20a.csv` and compare with `bench/ref-search-access-250000.csv` in the same way.

**Exercise 10.12.** Write a Python script (standard library only) that recomputes the FNV-1a checksum of each of the three committed references, `bench/ref-*-250000.csv`, and compares it with the file's last line. Each file has comment lines starting with `#`, a header line `id,move,score,depth,nodes`, 300 result lines, and a last line `checksum,<16 hex digits>`; hash the result lines only, each followed by a newline, in order. Then change one node count by 1 in a copy of the level-5 reference and recompute. What does the checksum do?

**Exercise 10.13.** (Needs the build.) Run the 20-position benchmark of exercise 10.11 three times (with the binary `$B`, as in the box of section 10.2.3), with `+RTS -N -s/tmp/gc.txt -RTS`, `+RTS -N -A64m -s/tmp/gc.txt -RTS` and `+RTS -N1 -s/tmp/gc.txt -RTS`, and read the collector's statistics (`Gen  0 … colls`, `GC time`, `Productivity`, `total memory in use`) after each. How do the number of collections, the GC time and the total rate change with the setting? Does the checksum change?

**Exercise 10.14.** Write a Python script (standard library only) that reads the committed profile `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof`, finds the cost-centre tree (the second table, whose header contains `no.` and `entries`; each of its lines ends with five numbers: the entries, that is the number of calls, then individual %time and %alloc, then inherited %time and %alloc), and (a) sums the *individual* time by module, (b) prints the inherited time and the entries of `leafValue` (a leaf: pre-check and evaluation), `soEval` (the evaluation), `genS` (a move generation), `store` (the table store) and `orderMoves` (move ordering) (where a name appears several times, take the line with the most entries). Compare with the shares of section 10.3.3.

## Sources

| Claim | Source |
|---|---|
| The brief: +119 per doubling, training levers below +35, the profile, the two classes of change, the phases, "stated, not proven", bar and guard, the parked later phase, profile distortion, ratios carry | `.ai/specs/briefs/2026-12-15-faster-search.md:5`, `.ai/specs/briefs/2026-12-15-faster-search.md:14`, `.ai/specs/briefs/2026-12-15-faster-search.md:19-28`, `.ai/specs/briefs/2026-12-15-faster-search.md:32`, `.ai/specs/briefs/2026-12-15-faster-search.md:44-56`, `.ai/specs/briefs/2026-12-15-faster-search.md:83-86` |
| First doubling measurement: method, +22 and +167 with intervals, not smooth, the 75k premise 3.3× too low, about 250k on the clock | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:24-27`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:80-97`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:107` |
| Second doubling measurement: method, +119 and +121 with intervals, 752 games, machines and hours, scores by game length, "search pays at 2×", spent by about 500k | `.ai/specs/research/2026-12-14-where-it08-loses/README.md:111`, `.ai/specs/research/2026-12-14-where-it08-loses/README.md:117-133` |
| After the speed programme a 1 s move spends about 500k; played versus spent nodes | `.ai/specs/research/2026-12-16-opening-clock4/README.md:14`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:34-45`, `.ai/specs/research/2026-12-16-opening-clock4/README.md:191` |
| `bot-tune bench` and `corpus`; nodes spent; 21 early ends | `.ai/specs/research/2026-12-15-search-bench-baseline/README.md:7-13`, `tune/Main.hs:27-28`, `docs/engine.md:23` |
| The corpus: draw, 376 / 100 games, pool 4 894, 300 positions, phase shares, ±0.023, 8 repeats | `.ai/specs/research/2026-12-15-search-bench-baseline/README.md:15-38`, `bench/corpus.csv:1-7` |
| The baseline: machine, runs, rates, 74 995 134 nodes, 245 400 / 333 400, 226 000, 8% slower, spreads, times per position, the probe's 258 000 | `.ai/specs/research/2026-12-15-search-bench-baseline/README.md:40-65` |
| The three reference checksums; byte-identical runs | `.ai/specs/research/2026-12-15-search-bench-baseline/README.md:67-78` |
| `spentNodes`; the FNV-1a checksum and its constants | `src/PaperSoccer/Bench.hs:252-266`, `src/PaperSoccer/Bench.hs:287-294` |
| The profile: run, GC 95.8%, grouped shares, hot spots, caveat; the file's totals, flat list and tree lines | `.ai/specs/research/2026-12-15-search-profile/README.md:5-21`, `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof:1-15`, `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof:275-276`, `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof:317`, `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof:436`, `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof:456`, `.ai/specs/research/2026-12-15-search-profile/level5-250k.prof:531-539` |
| The legal mask: goal, reference, identity, +15.8%; the code and the direction order | `.ai/runs/2026-12-15-legal-mask.md:10-26`, `.ai/runs/2026-12-15-legal-mask.md:59-60`, `src/PaperSoccer/Bitboard.hs:288-329`, `src/PaperSoccer/Board.hs:105` |
| The forward pass: what it allocated, why the seal column is exact, identity, +2.0%; the code | `.ai/runs/2026-12-15-mlp-forward-pass.md:10-33`, `.ai/runs/2026-12-15-mlp-forward-pass.md:75-76`, `src/PaperSoccer/Learned.hs:195-261` |
| The features on bitboards: lists, 45 calls per goal, flood fill and counts, identity, +17.5% | `.ai/runs/2026-12-15-feature-bitboards.md:10-22`, `.ai/runs/2026-12-15-feature-bitboards.md:96-97` |
| The generator: lists and `IntSet`, stack and table, order kept, three variants, identity, +15.6% | `.ai/runs/2026-12-15-move-generator.md:10-39`, `.ai/runs/2026-12-15-move-generator.md:60-71`, `.ai/runs/2026-12-15-move-generator.md:107-108`, `src/PaperSoccer/Search.hs:98-111` |
| The table: persistent `IntMap`, same rule, linear use, lazy `ST`, 1 024 slots, +36.6% on 60 positions, 62.5 GB, 43.3 s → 31.2 s, identity, +28.2%; the old and new store | `.ai/runs/2026-12-16-mutable-table.md:10-38`, `.ai/runs/2026-12-16-mutable-table.md:66-68`, `.ai/runs/2026-12-16-mutable-table.md:73-86`, `.ai/runs/2026-12-16-mutable-table.md:113-114`, `src/PaperSoccer/Search/Table.hs:1-14`, `src/PaperSoccer/Search/Table.hs:89-111`, `test/SearchReference.hs:96-105` |
| The runtime sweep: machine, method, default area, the table, checksums, interpretation, 307 s → 293 s | `.ai/specs/research/2026-12-15-runtime-settings/README.md:3-53` |
| Several games at once: `--jobs`, the table, −38.8%, slower per game, about 214 000 for the old build at 4 games | `.ai/specs/research/2026-12-15-runtime-settings/README.md:58-85` |
| The `-A64m` proposal, memory, "roughly +27 … an extrapolation", waiting for the owner's approval; applied on the server since 2026-12-15 | `.ai/specs/research/2026-12-15-runtime-settings/README.md:86-115`, `.ai/specs/research/2026-12-16-faster-l5-release/README.md:10` |
| The release: what was released, the server already on `-A64m`, the rule committed first, the expectation, the method | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:5-60` |
| The release benchmark: runs, medians, ranges, 1.994× at `-N`, 1.81× by the median per position, checksums | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:62-78`, `.ai/specs/research/2026-12-16-faster-l5-release/bench/rates.txt` |
| The match: 69 minutes, valid, +60 (+28 … +98), 220/376, nodes and depth per move, fallbacks, scores by length, one runtime, verdict | `.ai/specs/research/2026-12-16-faster-l5-release/README.md:80-123` |
| The clustered interval +13 … +109 | derived: chapter 3, [section 3.5.3](03-measuring-strength.md#353-case-study-the-interval-of-the-faster-level-5) (`bot-tune elo --clusters` on the release match's `match/match.csv`) |
| The later phase is parked | `.ai/specs/backlog.md:129` |
| Every computed number of the chapter (expected Elo, rates, ratios and spreads, Amdahl bounds, profile arithmetic, FNV-1a, floating point, composition, GC ratios, nodes per move, standard errors and z) | derived: `worked.py` examples 10.1–10.11 |
| The 20-position run of the "Run it yourself" box and the code exercises' outputs | derived: `bot-tune bench` at the pin on the project's development machine (solutions file) |
