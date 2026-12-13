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

Not run yet.
