# Distance in moves: a new set of six features

Research note for #206. The owner proposed, after #204 and #205, to replace today's 15 features with six:

- `k` per goal, capped at 5 instead of 3;
- the distance to each goal counted in **moves**, not in passes;
- the **relative** distance per goal: moves divided by passes.

Then: a bot that uses them directly; if that looks promising, a linear model and an MLP trained on them; and, if the idea holds, an estimate of the pod money for a self-play run. Nothing in the engine's play changed; the public levels and level 5 stay as they are.

The sections up to **Decision rule** were committed before any result was seen. **Results** was added after the runs.

## The features

All from the side to move's view, as in `PaperSoccer.Features`. Code: `PaperSoccer.MoveFeatures`, `Bitboard.goalMoves`.

| # | name | what it is | range |
|---|---|---|---|
| 1 | `k5_own` | edge-disjoint paths to the own goal, capped at 5 (0 = sealed) | 0 … 5 |
| 2 | `k5_attacked` | the same for the attacked goal | 0 … 5 |
| 3 | `m_own` | the distance in moves to the own goal | 0 … 20 |
| 4 | `m_attacked` | the same for the attacked goal | 0 … 20 |
| 5 | `r_own` | `m_own / d_own`, `d` the distance in passes (today's feature) | 0 … <1 |
| 6 | `r_attacked` | the same for the attacked goal | 0 … <1 |
| — | seal state | from `k == 0`, as today: it picks the weight set | 4 states |

**How "distance in moves" is read.** The issue says: "not counted as number of sections, but as number of still not occupied and unblocked nodes". Here:

- A path runs from the ball along undrawn segments into the goal, as for `d`.
- Each point the path passes is either occupied (a side point, or one a drawn segment touches) or free.
- On an occupied point the ball bounces and the move goes on: cost 0. On a free point the move ends: cost 1.
- `m` is the cheapest path: the fewest free points to stop on before the goal. **0 means the goal may be reachable in the move being played now.**
- It is a 0-1 breadth-first search on the bitboards (`Bitboard.goalMoves`), checked against a Dijkstra on the readable engine's graph (`test/MoveFeaturesSpec.hs`).
- Like `d`, it ignores that a path uses up its own segments and that a chain can get stuck, so it is a lower bound.
- A sealed goal has `m = 0`, as `d`; the seal state carries the information.

**How "relative distance" is read.** "number of still not occupied and unblocked nodes divided by number of moves to the goal": the stops on the path over its passes, `r = m / d`.

- Near 1: almost every pass of the shortest path would end a move. There is room, and a long distance is safe.
- Near 0: the path is mostly bounces. The room is gone, and a long distance in passes may be crossed in one move.
- Since a path of `d` passes has `d − 1` points between the ball and the goal, `m ≤ d − 1`, so `r < 1`.
- `m` and `d` are minimised separately, so `r` relates the shortest path in moves to the shortest one in passes, not one path's own counts.

**Another reading** of "unblocked nodes" is the room on the whole board: the free points the ball can still reach. That count (`free_points`) is written into the data too, but this note does not test it; the main reading is the one above.

**On the empty 10×8 board:** `k` is 7 per goal (the issue says 9), so the cap of 5 binds at the start. `d = 6`, `m = 4` (the last point before the goal is a post, a side point, so the ball bounces there), `r = 2/3`.

## Question

1. **Directly.** Does a search on a hand-made evaluation of the six features play at least as well as `search-access`, the other hand-made goal-access evaluation?
2. **Offline, as #204.** Do the six features predict game results as well as today's 15, with a linear model and with an MLP? And do they add anything to the 15?
3. **Learned, in play.** Does a search on a linear model of the six, fitted on the same games, play as well as G3, the linear model on the 15?

## Data

The same games as #204, so the split, the test games and the calibration are the same.

- **Games.** `mlp-a` data iterations 6–8 (seeds 1060000–1064999, 1070000–1074999, 1080000–1084999), 10 000 nodes, 4 random complete moves, played by it01 (iteration 6) and it06 (7 and 8).
- **Replay.** `bot-tune moverows` replays each game exactly as `bot-tune selfplay` and writes each row with seven more columns: `k5_own`, `k5_attacked`, `m_own`, `m_attacked`, the uncapped pass distances `dp_own`, `dp_attacked`, and `free_points`. It runs on prodesk1 as `claude-admin`, 3 of 4 cores (Q7), no pod.
- **Fidelity, required.** The replayed rows' leading columns must equal the saved rows line for line (`move_features.py fidelity`). Any mismatch stops the comparison.
- **Duplicates and split:** those of #204 (`matrix_compare.dedupe`, `matrix_compare.split`): about 80% to fit, a tenth for validation, the loop's held-out tenth for test.

## Models

Feature sets: **A**, today's 15; **N**, the six above; **AN**, all 21.

| model | what | fit |
|---|---|---|
| `linear-A` | `train.py`'s model on A (#204's "linear") | one logistic regression per seal state, L2 10 |
| `linear-N` | the same on N | the same |
| `linear-AN` | the same on AN (reported only) | the same |
| `A64`, `A128` | today's MLP on A (#204's) | `matrix_compare.fit_net` model A: linear part + one hidden layer (ReLU), seal one-hot, inputs standardised; Adam 1e-3, batches of 1024, weight decay 1e-4, L2 10 on the linear part, 30 epochs, the epoch with the lowest validation loss kept |
| `N64`, `N128` | the same network on N ("from zero") | the same code and settings |
| `AN64`, `AN128` | the same on AN | the same |
| `hand` | the hand-made weights of `search-moves` (below), no fit | — |

- Same code, same seeds, same rows for every model (`learn/move_features.py`). `A64` and `linear-A` should reproduce #204's numbers; a difference is reported.
- **The hand-made weights** (`MoveFeatures.handMovesWeights`), on the logit scale, with both goals open: `k5_own` −0.3, `k5_attacked` +0.3, `m_own` +0.25, `m_attacked` −0.25, `r_own` +1.0, `r_attacked` −1.0. State biases: neither 0, own goal sealed +4, attacked sealed −4, both −2. Chosen by reasoning (every path into my goal costs, every move of distance from my goal helps, a path that is mostly bounces is a threat), not fitted, before any data was seen.

## The bots and the matches

- **`search-moves:200000`**: the search of `search-access` and the learned levels (same move order, node budget), with the hand-made weights at the leaves.
- **`search-moves:200000@FILE`**: the same with `linear-N`'s weights (`move_features.py weights`), written once after the fit.
- **Opponents:** `search-access:200000`, `strong`, `search-learned-g3:200000` (G3, linear on the 15) and `search-learned:200000@learn/runs/mlp-a/models/it08.json` (the MLP of level 5, under the id of the E34 files).
- **Openings:** seeds 1001–1050 of the 2026-11-30 tournament, both colours (`bot-tune tournament --with`), on prodesk1, 3 single-threaded processes. Seeds 1001, 1008 and 1015 are degenerate and dropped, as before.
- **Elo:** `bot-tune elo` over these games and the earlier games on the same openings (`2026-11-30-bot-tournament/round1.csv`, `round2.csv`; `2026-12-learned-eval/final/counts-learned.csv`, `counts-g3.csv`; `e34/final/counts-old-a.csv`, `counts-old-b.csv`), anchor `ab-guard:4`.
- **Differences:** `final/diff.py`, a bootstrap over seeds (1 000 resamples).

## Decision rule

Written before any result was seen.

**Calibration (offline), as #204.** The gate passes when the 95% interval of `LL(linear-A) − LL(A64)` lies above zero. The margin is `δ` = a third of that difference.

**Offline verdicts.** For each set, the hidden size with the lower validation loss is its entry. On the test games, with 95% intervals by a bootstrap over games (2 000 resamples):

1. **N holds (MLP)** when the upper end of `LL(N) − LL(A)` is at most `δ`.
2. **N holds (linear)** when the upper end of `LL(linear-N) − LL(linear-A)` is at most `δ`.
3. **N adds** when the whole interval of `LL(AN) − LL(A)` lies below zero.

**Matches.** For a difference of two bots' Elo, with its 95% interval: **better** when it lies above zero, **worse** when below, **level** otherwise.

4. The **direct bot** (question 1): `search-moves:200000` against `search-access:200000`.
5. The **fitted bot** (question 3): `search-moves:200000@linear-N` against `search-learned-g3:200000`.

**Promising, and the pod question.** The idea "makes a promise" when at least one of these holds: N holds (1 or 2), N adds (3), or the fitted bot is level or better (5). Then the note estimates the pod hours for a self-play run from zero on the new features. Otherwise it says no pod money is needed for this idea. The direct bot (4) is reported but does not decide this: hand-made weights can fail where the features are good.

## Known limits

- **Off-policy,** as #204: every game was chosen by the 15-feature champion.
- **Noisy labels:** game results. #205 showed that early positions carry signal no model here sees.
- **One reading of the issue.** If the owner meant `m` or `r` differently, the result holds for this reading only.
- **Hand weights** are one guess; a weak direct bot says little about the features.
- **The fitted bot** gets weights fitted once, on games of another bot (as G3 did on E08's games), not a self-play loop.

## Reproducing

On prodesk1 as `claude-admin`, in `~/move-features`, with `bot-tune` built at 494c666 and the torch venv of `~/node-matrix`:

```
./replay.sh     # bot-tune moverows, it06..it08, 3 cores (copy in this folder)
./chain.sh      # fidelity, cache (--keep-seeds seeds204.txt.gz), fits, report, weights, matches (copy in this folder)
bot-tune elo ref/round1.csv ref/round2.csv ref/counts-learned.csv ref/counts-g3.csv ref/counts-old-a.csv ref/counts-old-b.csv games/hand.csv games/fitted.csv --anchor ab-guard:4
python3 .ai/specs/research/2026-12-learned-eval/final/diff.py BOT OTHER ... -- FILES ...
```

## Results

Run on 2026-12-12 on prodesk1 (`claude-admin`, 3 of 4 cores, no pod). Raw outputs: `out/` (fidelity, cache, report, validation curves, phases, the fitted weights), `games/` (the match files), `elo.md`, `differences.txt`.

**In short:** **the idea makes a promise, through one door of the three.** On their own the six features come close to today's 15 but miss the bar narrowly, offline and in play. **Added to the 15, they reliably improve prediction**, by about half the gap between the linear model and today's MLP, and most clearly in the first moves of a game, where no model so far did better than a coin. The next step is a self-play run of an MLP on the 21 features; the estimate is at the end.

### Replay and fidelity

- 15 000 games in 3 h 31 min on 3 cores.
- Every replayed row equals the saved row: 186 855, 184 591 and 186 303 rows (`out/fidelity.csv`).
- **One deviation from the plan, found before any fit finished.** The plan said "the duplicates and split of #204". A dedupe on this file's columns dropped 644 games, not #204's 85: the six features cannot tell apart games that #204's matrix columns could (mirror images, for one). The comparison would then not use #204's rows. The cache therefore keeps exactly #204's 13 731 games (`seeds204.txt.gz`, the seeds of #204's `cache.npz`; `move_features.py cache --keep-seeds`). The first, killed run had reached epoch 8 of the 64-unit fits; no report was written.
- Rows: 554 665, the same as #204: 10 964 games to fit, 1 367 for validation, 1 400 for test.

### Offline: calibration

| model | validation | test |
|---|---|---|
| `linear-A` | 0.63700 | 0.64079 |
| `A64` | 0.62746 | 0.63230 |
| `A128` | 0.62671 | 0.63209 |

These are exactly #204's numbers. `LL(linear-A) − LL(A64)` = **+0.00849** (+0.00582 to +0.01112): the gate passes, `δ` = **0.00283**.

### Offline: the six features

| model | epoch kept | validation | test |
|---|---|---|---|
| `linear-N` | — | 0.63792 | 0.64156 |
| `N64` | 30 | 0.63021 | 0.63289 |
| **`N128`** | 30 | 0.63005 | 0.63280 |
| `linear-AN` | — | 0.63200 | 0.63651 |
| `AN64` | 30 | 0.62309 | 0.62821 |
| **`AN128`** | 27 | 0.62279 | 0.62790 |
| `hand` | — | 0.68202 | 0.68653 |

| verdict | difference (test, per row) | 95% interval | by the rule |
|---|---|---|---|
| 1. N holds (MLP): `N128 − A128` | +0.00071 | −0.00173 to +0.00304 | **no**, upper end 0.00304 > 0.00283 |
| 2. N holds (linear): `linear-N − linear-A` | +0.00077 | −0.00169 to +0.00317 | **no**, upper end 0.00317 > 0.00283 |
| 3. N adds: `AN128 − A128` | **−0.00419** | −0.00538 to −0.00304 | **yes**, the whole interval below zero |

Reported only:

| difference | estimate | 95% interval |
|---|---|---|
| `N64 − A64` | +0.00059 | −0.00195 to +0.00301 |
| `AN64 − A64` | −0.00410 | −0.00513 to −0.00309 |
| `linear-AN − linear-A` | −0.00428 | −0.00607 to −0.00247 |
| `hand − linear-N` | +0.04497 | +0.03901 to +0.05116 |

- **Six features alone come close to the 15 but miss the bar narrowly.** The point estimate is a twelfth of the linear-to-MLP gap. The upper end of the interval exceeds the margin by 0.0002 (MLP) and 0.0003 (linear). By the rule they do not hold; read with care, they are not shown worse either.
- **Added to the 15, the six reliably help.** `AN` beats `A` by 0.0042, about half the linear-to-MLP gap (#204's rough rate: about 50 Elo). The linear models gain the same amount, so it is not the network: the six carry information the 15 do not.
- On validation (which chose the epochs, not the verdict) `N` trails `A` by more: 0.0033 at 128 units. Test and validation are different games; the gap between them is within the noise of a 1 400-game set, but it is one more reason not to call N equal.
- **The hand weights are badly calibrated** (0.687, near a coin). That says their scale is off, not that their order is: a search only needs the order of positions. See the matches.

### Where the gain is: by game phase

Test log-loss by the searched move's place in the game (`out/phases.csv`; reported only, not decided before). The `linear-A` and `A128` columns equal #205's table.

| searched move k | rows | linear-A | linear-N | A128 | N128 | AN128 |
|---|---|---|---|---|---|---|
| 0–4 | 6 621 | 0.6945 | 0.6946 | 0.6913 | **0.6842** | **0.6832** |
| 5–9 | 6 523 | 0.6946 | 0.6958 | 0.6934 | 0.6939 | 0.6938 |
| 10–19 | 12 949 | 0.6972 | 0.6959 | 0.6920 | 0.6926 | 0.6912 |
| 20–29 | 12 302 | 0.6789 | 0.6784 | 0.6739 | 0.6729 | 0.6697 |
| 30–44 | 14 495 | 0.5932 | 0.5948 | 0.5803 | 0.5806 | 0.5732 |
| 45 or later | 3 721 | 0.3137 | 0.3235 | 0.2744 | 0.2968 | 0.2687 |

- **At the first five searched moves the networks with the six features score lower**: 0.684 (`N128`) and 0.683 (`AN128`) against 0.691 (`A128`), where #205 found every model near a coin. This is a hint, not a finding: the table was not planned, has no intervals, and the linear models show nothing (`linear-N` 0.6946, `linear-A` 0.6945). Whether the early gain is real needs its own test (a bootstrap over games of the phase difference, or the playouts of #205).
- In the middle game N and A are level.
- At the very end (45 moves or later) N is worse: the 15 have the reply features (`few_replies` …), which matter when the ball is near a goal.
- AN takes the better of the two almost everywhere.

### The direct bot

`search-moves:200000`, the hand-made weights, 376 counted games (`games/hand.csv`, `elo.md`, `differences.txt`):

| against | won, of 94 | expected by the fit | Elo difference | 95% interval |
|---|---|---|---|---|
| `search-access:200000` | 44 | 41 | −44 | −92 to +9 |
| `strong` | 41 | 52 | +35 | −4 to +79 |
| `search-learned-g3:200000` (G3) | 37 | 31 | −126 | −176 to −80 |
| it08 (level 5's MLP) | 19 | 18 | −250 | −295 to −209 |

- Elo **+166** (+117 to +220), between `strong` (+131) and `search-access` (+210).
- **Verdict 4: level with `search-access`.** The interval reaches +9; it lies 44 points lower, and in 95% of the resamples it is below.
- So six features with weights guessed in advance play about as well as the hand-made goal-access evaluation that took the 2026-11-30 tournament, and level with `strong`, a nine-feature evaluation fitted by hand (+35, −4 to +79: ahead in 96% of the resamples, but the interval reaches zero).
- The scale of its weights is far off (log-loss 0.687), but a search needs only the order of positions.
- Time per move: 641 ms against 696 for `search-access` and 668 for G3 (same machine, same series). The six features are not more expensive at the leaf (measured on the six alone; the 21 of `AN` would add the six to today's leaf, see below).

### The fitted bot

`search-moves:200000@games/linear-N.txt`, the weights of `linear-N` fitted on the train rows (`games/linear-N.txt`), 376 counted games (`games/fitted.csv`):

| against | won, of 94 | expected by the fit | Elo difference | 95% interval |
|---|---|---|---|---|
| `search-access:200000` | 52 | 45 | −13 | −55 to +33 |
| `strong` | 51 | 56 | +66 | +30 to +107 |
| `search-learned-g3:200000` (G3) | 32 | 34 | −95 | −140 to −51 |
| it08 (level 5's MLP) | 21 | 21 | −219 | −253 to −185 |

- Elo **+197** (+143 to +254); 31 above the hand weights (−21 to +87, not separable).
- **Verdict 5: worse than G3**, by 95 (−140 to −51).
- So in play the six features, linear, trail the 15, linear, by about 95 Elo, although offline the two linear models are within 0.0008 of each other. Two readings, not tested here:
  - G3's weights came from games of another evaluation (E08), these from games of the 15-feature MLP; a fit on another bot's games is off-policy either way, and a single fit says little about a loop.
  - Log-loss of results averages over all positions; a search leans on the order of close alternatives. A feature set can predict results nearly as well and still order moves worse. This is the limit #204 already noted for log-loss as a ruler.
- The fitted weights differ from the hand-made ones in one sign: `r_own` is −0.23 (hand +1.0). In the data a path to the own goal that is mostly bounces goes with *better* results, the opposite of the hand-made reasoning. The other signs agree (`k5`, `m_attacked`, `r_attacked`).

### Verdict

By the rule written before the results:

| | verdict |
|---|---|
| calibration | passes, `δ` = 0.00283 (as #204) |
| 1. N holds (MLP) | no, narrowly (upper end 0.00304) |
| 2. N holds (linear) | no, narrowly (upper end 0.00317) |
| 3. N adds | **yes**: −0.0042 (−0.0054 to −0.0030) |
| 4. direct bot vs `search-access` | level (−44, −92 to +9) |
| 5. fitted bot vs G3 | worse (−95, −140 to −51) |
| **promising** | **yes, through 3** |

**What it means for the owner's proposal.**

- **"Use following features only": not supported.** The six alone do not replace the 15, neither offline (narrowly) nor in play (the fitted linear bot is 95 Elo below G3). The 15 keep something the six lack, most visibly at the end of a game (the reply features).
- **The six features are real information.** Added to the 15 they gain about half the linear-to-MLP gap, the same in the linear and the MLP models. A hint, not tested: in the networks they may lift the first moves above a coin (0.683 against 0.691, no interval, none in the linear models).
- **The direct bot is a fair hand-made evaluation**: level with `search-access` and with `strong` (ahead of `strong` by 35, but the interval reaches zero).

**The next step, and the money.** The step the rule points to is an MLP on all 21 features (`AN`) trained from zero by self-play, as `mlp-a` was, and measured against `it08` in a control match.

- **Code first, no pod:** a model format that names its feature list (today the engine refuses any list but the 15, M3), `featureVector` with the six added (one `goalAccess 5` per goal gives both today's `k` as `min 3 k5` and `d`, plus one `goalMoves` per goal), the loop's config. A spec, as before.
- **Pod hours,** by the record of `mlp-a`: block A1 (2.09 h) took it from zero to `it05`, A2 (2.15 h) on to `it08`; a gate run took 2.30 h. Allow **about 5–6 h** for the 21-feature loop and its gate, at $0.48 per hour on `cpu3c-16-32`: **about $2.50–3.00**. The six alone cost about what today's leaf costs (the match times above); the 21 add one `goalMoves` per goal and a cap of 5 instead of 3 to today's leaf, so allow some more time per game. Not measured; `bot-tune leafcost` would tell before any pod.
- **The account today:** balance **$3.78** (read-only check, 2026-12-12; no pod running). The December ledger stands at 23.56 of 30 hours, so 6.4 hours are left this month.
- **What to add.** Strictly, nothing: the $3.78 on the account covers the 6.4 h left under the December cap (about $3.07), and the run fits in them, with about $0.70 to spare. **Recommendation: add $5** anyway, so that a block that runs long, a rerun, or the leaf being slower than assumed does not stop the run at the hard limit, and January starts with money on the account. A second run on the six features alone is not recommended by these results.
- **For later** (the owner's "mixed approach"): labels from position values during training instead of game results alone; #205 pointed the same way. Not tested here.

## Follow-up: the ball's position

Added on 2026-12-13 after a question from the owner: is the ball's position available to the rules or the network? This section up to **Results of the follow-up** was committed before the fits were run.

**The answer, from the code.**

- **The rules and the search** always know the ball: it is part of every position (`Bitboard.ball`). Legal passes, bounces, goals and getting stuck all start from it.
- **The models** never see the board, only the features. In the 15, the ball's place is `progress` (its row, from the side to move's own goal) and `centre` (minus its distance from the middle column; left and right are not told apart, on purpose: the board is symmetric).
- **The six of #206 have no coordinate.** Only `m` and `r`, distances along undrawn segments, depend on it, and as much on the drawn lines.
- `AN` (21) contains `progress` and `centre`, so "the six add to the 15" was measured with the ball's place known. #204's matrix models had the ball as a one-hot over the 99 points.

**The question.** Does the six-feature set fall short of the 15 because it lacks the ball's place? Test: **NB**, the six plus `progress` and `centre` (8 features), against A, on the same rows, split and code as above.

**Models:** `linear-NB` (train.py's fit) and `NB64`, `NB128` (the same network and settings as A and N; the size with the lower validation loss is NB's entry).

**Decision rule** (the margin `δ` = 0.00283 of the calibration above):

1. **NB holds (MLP)** when the upper end of the 95% interval of `LL(NB) − LL(A)` (test games, bootstrap over games, 2 000 resamples) is at most `δ`.
2. **NB holds (linear)** the same for `LL(linear-NB) − LL(linear-A)`.
3. Reported only: `LL(NB) − LL(N)`, what the ball's place adds to the six.

If NB holds, an 8-feature set (the six, `progress`, `centre`) is a candidate next to the 21 for the self-play run: fewer inputs, and two flood fills fewer at the leaf (no `reachableEnds`, no `freeSpace`). If it does not, the 21 stay the recommendation. Either way no pod is needed for this test, and the pod estimate above does not change.

### Results of the follow-up

Run on 2026-12-13 on prodesk1 (`followup.sh` through `offload`, local, 2 cores, 6 minutes, no pod). Raw output: `out/report-followup.json`.

| model | epoch kept | validation | test |
|---|---|---|---|
| `linear-NB` | — | 0.63764 | 0.64125 |
| `NB64` | 30 | 0.62932 | 0.63247 |
| **`NB128`** | 30 | 0.62924 | 0.63246 |

| | difference (test, per row) | 95% interval | by the rule |
|---|---|---|---|
| 1. `NB128 − A128` | +0.00037 | −0.00193 to +0.00274 | **holds** (upper end ≤ 0.00283) |
| 2. `linear-NB − linear-A` | +0.00046 | −0.00187 to +0.00263 | **holds** |
| 3. `NB128 − N128` (reported) | −0.00034 | −0.00075 to +0.00006 | — |

- **With the ball's place, eight features hold against the 15**, by a narrow margin (0.0001–0.0002 inside the bar), for the network and the linear model.
- The ball's place itself adds little (−0.0003, the interval just reaching zero). The six missed the bar narrowly, and this small step is enough to cross it. Read it as "about as good as the 15", not "better".
- **Consequence for the next step:** an 8-feature set is a candidate next to the 21. It drops the reply features and both flood fills (`reachableEnds`, `freeSpace`) from the leaf. The 21 still predict better (they add, the 8 only hold). Which to train by self-play is the owner's choice; the pod estimate above holds for either.
- **The owner's correction (2026-12-13):** the relative distance was meant as `m / n`, `n` the free points left on the field (63 on the empty 10×8 board, one fewer per move), not `m / d`. Every `r` above is `m / d`. The test of `m / n` with the ball's place is proposed as its own issue.
