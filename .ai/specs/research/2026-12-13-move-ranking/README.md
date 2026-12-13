# Move ranking: does `it08` order early moves the way the playouts do?

Step 1 of the follow-up of step 0 (`.ai/specs/research/2026-12-13-search-score-step0/README.md`, section "Follow-up: four cheap next steps", 1). Epic E43 (#226): tooling #231, this note #232.

## Question

Step 0 found that on open early positions (no forced result) both A128 and `it08` searching at 200 000 nodes predict about a coin against the playout win rates: correlation 0.03 and 0.08. But alpha-beta uses only the **order** of its leaf scores, not their size. A coin-like value does not by itself make the bot play badly early; a wrong order of the moves does.

So this step asks: from one early position, does `it08` order the children (the positions after each complete move) the way their playouts do? And how close is that to the best any scorer can reach with this many playouts?

## Method

- **Positions.** 50 early positions of #205's sample: the first 50 lines of `early/positions.txt` of the #205 note (`.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/positions.txt`) whose group is `early` and which step 0's search at 200 000 nodes did **not** prove forced (`score-200k.csv` of step 0, `forced` = 0). Forced positions are left out because the question is about open positions: step 0 already showed the search sees forced wins. The list is `positions.txt` in this folder (k from 0 to 19). Each names the position before the k-th searched move of a self-play game, replayed with `it06` at 10 000 nodes and 4 random complete moves, as in #205 and step 0.
- **Children** (`bot-tune playouts --arms 6`, #231). Per position 6 children: the position after the bot's complete move (`it06` at 10 000 nodes, `BotFirst`), and after 5 random complete moves that do not lose at once (`RandomFirst`, `Random2` … `Random5`), each drawn from its own fixed seed among the moves whose position is not already a child.
- **Truth.** Per child, 48 playouts (it06 at 10 000 nodes against itself, each complete move random with probability 0.1, the setting of #205) and its win rate for the position's mover. 50 × 6 × 48 = 14 400 games.
- **Scorers** (`bot-tune score --arms 6`, #231). Each child scored by `it08` (`learn/runs/mlp-a/models/it08.json`, the released level-5 model), from the mover's view:
  - `static`: the model's leaf evaluation of the child, no search (`--static`);
  - `10k`: the search of `it08` at 10 000 nodes;
  - `200k`: the search at 200 000 nodes, level 5's budget.
  A finished child (a goal) is forced: plus or minus the win score.
- **Measure.** Per position, Kendall's tau-b between the 6 children's scores and their win rates; then the mean over positions. Tau-b counts ties (equal scores or equal win rates) as neither agreement nor disagreement; a constant side gives 0.
- **Noise ceiling.** Per position, each child's 48 playouts are split at random into two halves of 24; the ceiling is the tau-b between the two halves' win rates, averaged over 200 splits and then over positions. It is what the playouts can tell apart at this count.
- **Like with like.** The ceiling compares two halves of 24 playouts. So the rule's measure for a scorer is its tau-b against **one half** (each half of the same 200 splits, averaged), not against all 48. Its tau-b against all 48 playouts is reported too.
- **Positions dropped.** A position whose 6 children have exactly the same 48-playout win rate gives no order; it is dropped from every measure, and the count is reported.
- **Intervals.** 95% intervals by a bootstrap over positions (2 000 resamples), reported only.
- **Code.** `learn/early_positions.py ranking` (tests in `learn/test_early_positions.py`).
- **Compute.** Through `offload`, 3 cores: about 14 400 playout games (about 2.5 hours at #205's rate of 100 games per core-minute; a local check of one position ran faster), plus 900 child scores. No pod: `learn/runpod-hours.csv` gains no rows.

## Decision rule

Committed before the runs. Let **C** be the ceiling and **T(x)** the mean tau-b of scorer x against one half (point estimates; the intervals are reported only).

1. **Inconclusive** if C < 0.10 or the lower end of C's 95% interval is at or below 0: the playouts cannot order these children, so the set says nothing about a ranking gap. E46 is not started on this evidence.
2. **No ranking gap** if T(static) ≥ 0.75 C: `it08`'s evaluation already orders early children close to what the playouts can resolve. The coin-like value is not the early bottleneck; early strength must come from search depth or the late game. E46 is not started.
3. **Ranking gap, the search closes it** if T(static) < 0.75 C and either T(200k) ≥ 0.75 C or T(200k) − T(static) ≥ 0.25 C: the evaluation is the early bottleneck and the deep search knows better, so the search's chosen move is a useful training target. **E46 may start.**
4. **Ranking gap in both** otherwise: neither the evaluation nor the deep search orders early children well. The search's choice is not a better target, so E46 is not started; more data or other targets (E44, E45) are the levers.

`10k` is reported only. Its place between `static` and `200k` shows how fast the search closes the gap.

## Known limits

- **Off-policy, and a shared lineage.** As in step 0: the truth is the play of it06 at 10 000 nodes with 0.1 noise, not perfect play, and `it08` was trained on games of it06's era.
- **The bot's own child.** The playouts' first move is it06's choice, and `it08` at 10 000 nodes is a close relative. The bot's child is often the best by both, which helps every scorer. How often the scorers and the playouts put the bot's move first is reported.
- **Random children.** Five random safe moves are not the moves a search weighs against each other at its root; many may be clearly worse than the bot's move. A scorer can then rank by "bot's move first" alone. The best-known alternative, the search's own top moves, would need a different arm; it is not part of this step.
- **A ceiling from halves.** A scorer that knew the true order would score **above** the half-to-half ceiling against one half, since only one side then carries playout noise. So a ratio near or above 1 means "as good as the playouts can tell", not a fault. The ceiling against all 48 playouts, estimated from the split-half tau (Spearman-Brown through r = sin(π tau / 2), a normal approximation), is reported only.
- **Small sample.** 50 positions of 6 children; the intervals will be wide.

## Results

Run on 2026-12-13 through `offload` on hp-g6 (a home machine; prodesk1 was busy), 3 cores: the playouts 18:38–20:41 (about 2 hours 3 minutes for 14 400 games, about 39 games per core-minute), the three scoring passes 20:41–20:45. No pod: `learn/runpod-hours.csv` gains no rows. Raw outputs in this folder: `playouts.csv`, `score-static.csv`, `score-10k.csv`, `score-200k.csv`, and `report.json` (`early_positions.py ranking`). The run's console log was cut off when the local session's ssh wrapper hit its time limit (the job itself ran to the end); the checksums below were taken from the returned job directory, and the static scores were rerun locally and match byte for byte.

```
617ca7736be8bf7f1e764888ff40c44fb88dfd1d0f3e08556da65d310f5ed3cd  bot-tune (built from e7d34f6)
b24b4d76b1473e11c1ea4f9486d74e6ca5a1cc76df16a9235c81151c5fa7053b  it06.json
ea444d71d3941fce25bd5b332422ef1d58520a403c8d546c6dfe2347d6ad284a  it08.json
980c9364f2d282774203f14a4349328998b3657e2c80ce2a5d85a7db163d484d  positions.txt
c80368c4c9e4e7c5aaa0394668df97d66cd48044fe22bbd505032afd4d7be169  playouts.csv
232e905b297443dc69efd9a492525678754e7cd317b2cb33e575a6e33ba3091d  score-static.csv
c54607641903153e508488b1764447821e69479571b30d74d1127d2ea05cb2cb  score-10k.csv
0d4ad4ecf563b854081ccdb5b7b9cd6f2f7d154e639bef2ab8bea9577e85b72e  score-200k.csv
```

All 50 positions count: none had 6 children with the same win rate.

### The rule's measures

| | mean tau-b against one half | ratio to the ceiling | against all 48 playouts |
|---|---|---|---|
| ceiling (half against half) | **0.238** (0.152 to 0.323) | 1 | — |
| `it08` static | **0.043** (−0.043 to 0.128) | **0.18** (−0.19 to 0.52) | 0.043 (−0.058 to 0.142) |
| `it08` at 10 000 nodes | 0.012 (−0.087 to 0.107) | 0.05 (−0.40 to 0.45) | 0.016 (−0.110 to 0.142) |
| `it08` at 200 000 nodes | **0.095** (0.008 to 0.180) | **0.40** (0.03 to 0.80) | 0.140 (0.028 to 0.252) |

95% bootstrap intervals over positions in brackets. For every scorer, the interval of its tau minus the ceiling lies wholly below 0 (static −0.30 to −0.09, 200k −0.25 to −0.04).

- The ceiling is 0.238 with an interval above 0, so the set is not inconclusive (rule 1).
- T(static) = 0.043 is 0.18 of the ceiling, below 0.75: a ranking gap (not rule 2).
- T(200k) = 0.095 is 0.40 of the ceiling, below 0.75, and gains 0.40 − 0.18 = 0.22 of the ceiling over the static evaluation, below 0.25 (not rule 3).

**Verdict by the rule: ranking gap in both (rule 4). E46 is not started.** Neither `it08`'s evaluation nor its search at 200 000 nodes orders early children the way the playouts do; the search's chosen move is not a better training target here. More data or other targets (E44, E45) are the levers.

### Reported only

- **The ceiling against all 48 playouts** is about 0.52 by the normal approximation (0.41 against one half for an evaluator that knew the true order). On that scale `it08` at 200k reaches about a quarter of what the playouts can resolve, the static evaluation under a tenth.
- **10k is not between static and 200k**: it ranks worse than the static evaluation (0.012 against 0.043). Both are near zero and their intervals overlap widely; a shallow search adds noise on these children rather than order.
- **The bot's own move is no better than a random safe one early.** Mean win rate after the bot's move 0.509, after the random ones 0.511: a value of −0.002 (−0.042 to 0.036). By the playouts the bot's move is the best of the six in 11 of 50 positions, about what one in six would give. So the "bot's move first" shortcut the Known limits warned about does not carry the scorers here; `it08` puts the bot's move first in 13 (static, 10k) and 15 (200k) positions.
- **Forced children.** The search proves 12 children lost at 10k and 16 at 200k (none won). At 10k the playouts agree: win rates 0.02 to 0.06 except one at 0.33. At 200k four of the extra proofs have playout win rates of 0.38 to 0.62: the playouts' opponent (it06 at 10 000 nodes, 0.1 noise) does not find the win the deeper search proves. Part of the 200k gain over the static evaluation comes from these proofs, where the playouts are the weaker judge.
- **How much a better choice is worth.** Added after the results, at the owner's question; reported only, it does not touch the rule. Per position and split, the child with the best win rate in one half of its playouts is measured on the other half (and the halves swapped), against the bot's child on the same half, so picking and measuring never use the same games. Mean over positions: **+0.081 (0.039 to 0.130)**. Among only 6 candidates, a scorer that could see the playouts' order would win about 8 points more often than the bot's own move early (0.59 against 0.51). The ceiling says the children differ; this says by how much.
- **Reading tau.** With 6 children there are 15 pairs; tau-b is (agreeing − disagreeing) / 15 up to ties, so about (1 + tau) / 2 of the pairs are ordered right: about 62% for half against half (0.238), 52% for the static evaluation (0.043), 55% at 200 000 nodes (0.095), and about 70% for a scorer that knew the true order (0.41 against one half, estimated). A ceiling above 0 is what shows that better moves exist: if the children were equal, two independent halves of their playouts would agree only by chance, at tau near 0.
- **What this means for the early game.** On open early positions the children's true values differ (the ceiling is clearly above 0), but `it08` hardly sees those differences, statically or after 200 000 nodes of search. This agrees with step 0: early, the 15-feature evaluation is about a coin, now also for the order of moves, not only for the value. The search at level 5's budget recovers a little (mostly from proofs), not enough to be a teacher for E46.
