# Training mode, step 1: are move grades stable between 200k and 1M nodes?

Research note for step 1 of the brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`. Nothing in the engine's play, the API, the wire format or the UI changes. Level 5 stays `it08`.

The sections up to **Decision rule** were committed before the run. The only grading done before that commit was a 2 000-node smoke test of the tool, which does not touch either budget. **Results** was added after the run.

## Question

The owner wants a training mode like chess.com's game review: every move gets a verdict (best, good, inaccuracy, mistake, blunder, missed win, only move, brilliant), backed by the line the engine expects. A verdict is a difference between two noisy win chances. Step 0 of the search-score labels (`.ai/specs/research/2026-12-13-search-score-step0/`) found the level-5 search to be about a coin on open early positions, even at 1 000 000 nodes.

So step 1 asks: **does a move's grade at 200 000 nodes agree with its grade at 1 000 000 nodes often enough to show it to a player?** If it flips too often, the grading design changes before any spec, compute plan or UI work.

## Method

### Games

The games file comes from the server's records (`~/ps/data/entries` on prodesk1, 271 records on 2026-12-26), extracted by `bot-tune grade-games games.txt ~/ps/data/entries --count 30`.

- **People's games first:** every record of a person against a bot (`game-*`, 11) or between two people (`pvp-*`, 3) with at least two complete moves. That is 14 games, all there are. Every move of both sides is graded.
- **Then stored bot matches**, to reach 30: 16 matches of `ab-phase:4` against `search-learned-mlp` from the same records (`match-*`), 8 with each bot first, in order of the sha256 of their line, with at least 10 moves after the opening. A match's seeded opening passes (4 complete moves, 3 in two games) are not graded.
- **A deviation from the brief, on purpose.** The brief named self-play as the filler. Self-play of level 5 graded by level 5 would mostly grade the engine's own choices "best". `ab-phase:4` makes real mistakes, and these matches are already stored games. The brief's "games from the saved entries" covers them.
- **People's moves stay on prodesk1.** As with `humans.txt` in the opening-book note, the games file is kept on prodesk1 and the job hosts only. This note records its sha256 and each game's id: the first 12 hex digits of the sha256 of its line.

| | |
|---|---|
| games file | `games.txt`, sha256 `2934bd900d67326b788350b05c47e3ce687b050b2399e14c8b141f8a08f81422`, 30 games |
| model | `learn/runs/mlp-a/models/it08.json`, the released level-5 model |

| id | source | complete moves | graded from |
|---|---|---|---|
| 0d75af2cb703 | person against a bot | 63 | 0 |
| 1546dd1fae21 | two people | 56 | 0 |
| 17fe7c82a3d8 | person against a bot | 24 | 0 |
| 2442986e1580 | person against a bot | 8 | 0 |
| 54deff72c53e | person against a bot | 56 | 0 |
| 72f0d3356a53 | person against a bot | 26 | 0 |
| 937dc02bd3bc | person against a bot | 28 | 0 |
| 99bc3a0849e9 | person against a bot | 13 | 0 |
| b70b2ce83304 | two people | 47 | 0 |
| c8a89d8c4afa | person against a bot | 58 | 0 |
| d8286b20b3dd | person against a bot | 57 | 0 |
| ddee60550517 | person against a bot | 64 | 0 |
| e52ee77f9230 | person against a bot | 55 | 0 |
| e5d08964e6fd | two people | 15 | 0 |
| 052ee7591a43 | bot match | 28 | 4 |
| 0294289cfbb9 | bot match | 62 | 3 |
| 08dfd44e9814 | bot match | 15 | 4 |
| 02d83d7dd0d5 | bot match | 27 | 4 |
| 0a58581084d2 | bot match | 22 | 4 |
| 0416920fe944 | bot match | 57 | 4 |
| 184d4f558215 | bot match | 28 | 4 |
| 04b0c6f280e9 | bot match | 59 | 4 |
| 1c94e17a8dde | bot match | 30 | 4 |
| 0b0cce006825 | bot match | 27 | 3 |
| 1cfdf626dd2e | bot match | 63 | 4 |
| 0e8d944ea350 | bot match | 27 | 4 |
| 1e066c3a0dcc | bot match | 62 | 4 |
| 15f21918910b | bot match | 35 | 4 |
| 1fb28f144357 | bot match | 63 | 4 |
| 18d487bacfc6 | bot match | 17 | 4 |

In all, 1 192 complete moves; 1 130 are graded: 570 in people's games and 560 in the matches after their openings. People made 346 of them and bots 784.

### The grader

`bot-tune grade OUT.csv games.txt --model it08.json --nodes N --times TIMES.csv`, in `PaperSoccer.Grading`. It runs at **N = 200 000** and at **N = 1 000 000**, with everything else the same.

- **Evaluation.** Each position is searched once by the level-5 search of `it08` at N nodes, with the options of `chooseMove` for `search-learned:N` and an empty transposition table. The mover's win chance is `w = sigmoid(score / 1000)`.
- **The solver** (`Search.solve`) runs on the same position with a cap of N / 5 nodes, the share the former level `master` used (`Bot.solverShare`).
- **Proven results.** A position is a proven win or loss when the solver proves it or the search returns a mate score; then `w` is exactly 1 or 0. A move that scores at once is a proven win.
- **Win chance after a move:** one minus the opponent's `w` in the next position. A move that ends the game gives 1 or 0. So each position is searched once per budget, and the next move's "before" is this move's "after".
- **A position with one complete move** is not searched: it takes the value of the position after that move. The move made from it is `single`, with no grade.
- **Verdict**, in this order, with `drop = w before − w after`:
  1. Both positions are proven losses: `lost`, no grade ("holds out N fewer moves" in the trainer).
  2. The position before is a proven win and the one after is not: `missed-win`.
  3. The position after is a proven loss and the one before was not: `blunder` (exact).
  4. Otherwise, by the drop: `best` when the move is the search's own move or `drop ≤ 2%`; `good` below 5%; `inaccuracy` below 10%; `mistake` below 20%; `blunder` from 20%. A drop of exactly 2% is best; one of exactly 5%, 10% or 20% goes to the higher band. A rise counts as best.
- **Only move**, a refinement of best. It is checked when the move is graded best, does not end the game, and the position before is not a proven loss. The search is run at N nodes over every other complete move (`Search.iterationsAmong`; with one other move left, the position after it is searched on its own). The move is an only move when that best alternative's win chance is at least 20% below `w` before.
- **Brilliant**, a refinement of only. For every only move, five rungs are asked for their move: `ab2`, `ab4`, `ab-retreat4`, `search-access:200000` (the public levels 1–4, by node count) and `it08` at 20 000 nodes, all with seed 20261226. The move is **brilliant** when neither `search-access:200000` nor `it08` at 20 000 nodes finds it. The rows record all five answers for later tuning.
- **Determinism.** Everything depends only on the node budget, so the rows are the same on any host. `grade` prints the sha256 of its output, the run's checksum. The timings go to a separate file, so they do not change it.

### Phases

The phases are fixed by the complete move's number `k` in the game, counted from the empty board over both sides:

- **early:** `k` 0–9;
- **middle:** `k` 10–29;
- **late:** `k` 30 on.

A match's ungraded opening moves count in `k` too, so its first graded move is `k` 3 or 4.

### Measures

From `learn/grading_stability.py`, overall, per phase, and for people's and bots' moves separately:

- **Flip share:** moves whose grade differs between the two budgets, over moves graded at either budget. A grade is one of best, good, inaccuracy, mistake, blunder and missed-win. A move graded at one budget and ungraded at the other (`lost`) is a flip. Only and brilliant are reported separately, not as flips. Each share has a 95% Wilson interval.
- **Graded share:** moves that get a grade at each budget, over all moves.
- **Only and brilliant:** how many at each budget, and how many at both. Agreement is "both" over "either".
- **CPU seconds per game,** at each budget, for a full review of both sides, including the alternative searches and the ladder. Each game is one job on one core (`+RTS -N3` with three games at a time), so a job's wall time is its CPU time. Nodes per second are reported too.
- **Reported only:** flips over three coarse classes (best or good; inaccuracy; mistake, blunder or missed win), among moves graded at both budgets; and the table of transitions from one budget's grade to the other's.

### Compute

The run goes through `offload` on prodesk1 or a home machine, with 3 cores and no pod, so `learn/runpod-hours.csv` gains no rows. The budget is about 1 200 positions per run plus the alternative searches: roughly 0.5 core-hours at 1M nodes, at the 400 000 nodes per second per core the bench measured on hp-g6 on 2026-12-26.

## Decision rule

Committed before the run.

- **Pass** when the flip share is **at most 20%** in **every phase** (early, middle, late) with at least **30 moves graded at either budget**. A phase with fewer moves is reported but does not decide. The overall share is reported too, but it does not decide on its own: a training mode that misleads in one phase misleads there whatever the average.
- The rule uses the point estimates; the intervals show the margin.
- **Pass:** step 2 follows, the wasm feasibility test, then the training-mode spec.
- **Fail:** the grading design changes before any spec, starting with the failing phases. The options are those of the brief: wider bands; verdicts only from exact facts (forced wins and losses, missed wins, traps) in the noisy phases; or a grade only when both budgets agree.
- **The CPU measure** does not decide pass or fail. It answers whether mikrus could review a game after it ends.

## Known limits

- **Few people's games.** 14 games, 346 moves made by people; bots made the other 784 graded moves. Results are reported for people's and bots' moves separately.
- **Stability is not correctness.** Two budgets of the same search can agree and both be wrong. Step 0 suggests that early on they share a coin-like view, which would make them agree *because* they see little. The graded and only shares show how much the grades say.
- **Only 1M as the reference.** A grade that holds from 200k to 1M may still flip at 5M. Here 1M stands for "deeper".
- **The thresholds are the brief's starting values;** no tuning is done here.
- **Repeated positions.** The same position can occur in several games (the openings of the matches); each occurrence is graded and counted.

## Results

Run on 2026-12-26 through `offload`, which kept the job on prodesk1 (3 cores): 34 minutes of wall time, 390 s for the 200k pass and 1 616 s for the 1M pass. No pod was used, so `learn/runpod-hours.csv` gains no rows. The bench check of `Search.iterationsAmong` ran on hp-g6 first and was identical to `bench/ref-search-learned-mlp-250000.csv` (checksum `b91caeb2cb8e9026`).

Raw outputs in this folder: `grades-200k.csv`, `grades-1m.csv` (one row per move: the game id, `k`, the scores and verdicts, no moves), `times-200k.csv`, `times-1m.csv`, `run.log`, and `report.json` (`learn/grading_stability.py`).

| file | sha256 |
|---|---|
| `bot-tune` (built from 1194cf4) | `cd0a25a614d9714b9a66702d4fcb992f5fdef768818c99a8bda2cc1c5d8d33c9` |
| `it08.json` | `ea444d71d3941fce25bd5b332422ef1d58520a403c8d546c6dfe2347d6ad284a` |
| `games.txt` | `2934bd900d67326b788350b05c47e3ce687b050b2399e14c8b141f8a08f81422` |
| `grades-200k.csv` (the 200k checksum) | `796e80faa83092489153797254573f179062c53aa8e7c264c99ee760d12f45d7` |
| `grades-1m.csv` (the 1M checksum) | `2cedf6f2700942509a539e6c419f2cc5789e30ae8286fd984f7ed65fb2cbd63c` |

### The rule's measure

| phase | moves | graded at either | flips | flip share (95%) | decides |
|---|---|---|---|---|---|
| early (k 0–9) | 236 | 236 | 26 | **11.0%** (7.6–15.7) | holds |
| middle (k 10–29) | 487 | 469 | 109 | **23.2%** (19.6–27.3) | **fails** |
| late (k 30 on) | 407 | 389 | 91 | **23.4%** (19.5–27.8) | **fails** |
| overall | 1 130 | 1 094 | 226 | 20.7% (18.4–23.2) | — |
| people's moves | 346 | 343 | 81 | 23.6% (19.4–28.4) | — |
| bots' moves | 784 | 751 | 145 | 19.3% (16.6–22.3) | — |

**Verdict by the rule: fail.** The middle and late phases flip more than 20% between 200k and 1M nodes. As the rule says, the grading design changes before any spec, and step 2 (the wasm test) does not start yet.

### The other measures

- **Graded share:** 96.8% of moves at 200k and 96.1% at 1M. The rest are `lost` (36 and 44 moves); no position had a single complete move. Early, every move is graded.
- **Verdicts** at 200k / 1M: best 786 / 781, good 148 / 154, inaccuracy 60 / 46, mistake 33 / 35, blunder 59 / 63, missed win 8 / 7, lost 36 / 44. Verdicts from proofs (exact) number 35 at both budgets, almost all in the late phase.
- **Only moves:** 14 at 200k and 13 at 1M; 12 at both (agreement 12 of 15). Middle 9 and 9, all 9 shared; late 4 and 3, 2 shared; early 1 at both.
- **Brilliant:** none at either budget. Every only move was found by `search-access:200000` or by `it08` at 20 000 nodes, so the ladder as defined calls nothing brilliant on these games.
- **CPU per game** (one core, both sides, alternatives and ladder included):

| budget | mean | median | max | per move | nodes/s per core |
|---|---|---|---|---|---|
| 200 000 | 37.7 s | 34.4 s | 92.2 s | 1.00 s | 230 000 |
| 1 000 000 | 156.6 s | 152.7 s | 354.2 s | 4.16 s | 240 000 |

  prodesk1 is a desktop core; a mikrus core is slower, so these are lower bounds there. A review at 200k takes about half a core-minute per game, at 1M two to six core-minutes.

### Reported only: where the flips are

- **Most flips are between best and good:** 127 of the 226 (best→good 63, good→best 64). Merged into one band ("fine"), the flip share would be 0% early, 8.3% middle, 15.4% late, 9.0% overall. Among moves graded at both budgets, flips across the three coarse classes are 8.0% overall (early 0%, middle 7.9%, late 13.1%).
- **Early is stable because it says little.** The mean distance of the 1M win chance from 50% is 0.012 early, 0.094 middle and 0.286 late (step 0 found the same coin early). All 26 early flips are best↔good: drops around 2% on a scale that barely moves. The early "pass" means there is almost nothing to grade there, not that early grades are trustworthy.
- **Late, the proofs move.** Proven positions before a move: 47 at 200k and 63 at 1M late; 46 and 49 middle. A deeper search proves more results, so `lost`, exact blunders and missed wins appear at one budget and not the other. Late, the transitions include best→lost and lost↔blunder.

### Review notes: limits of the measured grader

Found in the PR's review, after the run. They do not change the verdict.

- **A missed win does not always give the win up.** The rule fires when the position after the move is not *proven* won, and that proof comes from the next position's solver at N / 5 nodes or a mate score. 6 of the 8 missed wins at 200k (4 of 7 at 1M) have a win chance of 0.94–0.99 after the move: most likely still winning, just not proven within the cap. Only two (0.52–0.60) look like a win given up. Leaving every move with a missed win at either budget out, the flip shares are early 11.0%, middle 23.2%, late 22.7%: the middle and late phases still fail. A redesign should call a move a missed win only when the position after is proven not won, or solve it at the same cap.
- **Only moves compare a proof with a heuristic.** The chance before the move can be a solver proof (exactly 1), but the alternatives are searched without the solver. Two of the 14 only moves (proven won before, alternatives at 0.48–0.49) may have alternatives that also win but were not proven.
- **Nodes per second are a lower bound.** A row counts the nodes up to the last finished iteration. The iteration cut off by the budget and the ladder's searches are not counted, so the 230 000–240 000 nodes/s here is not comparable with the bench's 400 000. The seconds per game are measured directly and are not affected.

### What this suggests for the redesign (not decided here)

From the brief's fail options, the numbers point at:

1. **One band for best and good.** That alone takes every phase under the 20% line here (middle 8.3%, late 15.4%), though this is measured after the fact and needs its own rule and run.
2. **Exact verdicts are worth keeping, with the deeper budget's proofs** (lost, exact blunder, and a missed win only when the position after is proven not won; see the review notes): they are the most useful late, and they are where 1M adds most.
3. **Early, show no grade from the evaluation**, only exact facts: the evaluation is a coin there, and a stable coin is no basis for a verdict.
4. **Brilliant needs a different ladder** (or no such verdict): with this ladder it never fires.

The owner decides which redesign to measure next; each needs its own decision rule, committed before its run.

## Follow-up: what would a 25% limit mean?

Added on 2026-12-26, after the owner asked whether 25% would do and how much a flip actually changes. This is reported only. The committed rule stays as it was, and a new limit would apply to the next run, committed before it.

**With 25% every phase would pass on the point estimates:** early 11.0%, middle 23.2%, late 23.4%. The margin is thin, though: the 95% intervals reach 27.3% and 27.8%. On another 30 games the middle or late phase could land above 25% just as easily.

**Most flips are small.** Each flip is one of three kinds, counted over moves graded at either budget:

| phase | flips | one band apart (best↔good, good↔inaccuracy, …) | fine ↔ mistake or blunder | other (lost or missed win at one budget, two bands apart) | serious share of graded moves |
|---|---|---|---|---|---|
| early | 26 | 26 | 0 | 0 | 0.0% |
| middle | 109 | 82 | 16 | 11 | 3.4% |
| late | 91 | 55 | 19 | 17 | 4.9% |
| all | 226 | 163 | 35 | 28 | 3.2% |

("Fine" is best or good; "serious" is a fine ↔ mistake-or-blunder flip.)

- The drop itself moves little: the median difference between the two budgets' drops is 0.7 percentage points, and 90% of moves differ by under 4.9 points (late 7.8).
- So roughly three flips in four are a neighbouring band at a band edge, a "best" that becomes "good". One graded move in 30 (late, one in 20) is called fine at one depth and a mistake or blunder at the other. That is the flip a player would notice.
- **What 25% would accept:** that about a quarter of the verdicts can move one band as the analysis deepens. That suits a live verdict marked as provisional, as the brief already plans ("shown at once, then deepened ... the change is marked"). It suits a final review label less well.
- **The alternative the data favours:** count flips across the coarse classes (fine / inaccuracy / mistake or worse) instead of across the six grades. Measured that way, the flip shares are early 0%, middle 7.9% and late 13.1%, without moving the limit. The trainer could still show the finer band, marked "may change with depth".

## Step 1b

The redesign was measured on 30 held-out matches in `.ai/specs/research/2026-12-26-grading-stability-1b/`, against its own rule committed before its run, and it **passed**: class flips were 5.0% in the middle phase and 13.1% late.

## Reproduce

```sh
# on prodesk1 as claude-admin (the people's games stay there)
./bot-tune grade-games games.txt ~/ps/data/entries --count 30
# a job directory with bot-tune, it08.json and games.txt
ssh prodesk1-claude 'cd <job dir> && ~/offload/bin/offload --cpu 3 --mem 2G --est 30m -- ./run.sh'
python3 learn/grading_stability.py grades-200k.csv grades-1m.csv \
  --times times-200k.csv times-1m.csv --json report.json
```

`run.sh` (this folder) runs `grade` at both budgets.
