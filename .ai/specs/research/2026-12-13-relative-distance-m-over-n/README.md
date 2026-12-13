# Relative distance as m / n, with the ball's place

Research note for #209, a follow-up of #206 (`.ai/specs/research/2026-12-12-move-distance-features/`). The owner's correction of 2026-12-13: the relative distance was meant as **`m / n`**, `n` the free points left on the field, not `m / d` as #206 tested. This note tests `m / n`, with the ball's place, which #206's follow-up showed is needed to reach the 15 features.

The sections up to **Decision rule** were committed before any fit or match. **Results** was added after the runs.

## The features

Per goal, from the side to move's view, as in #206. Code: `PaperSoccer.MoveFeatures.moveQFeatures`, `Bitboard.freeFieldPoints`.

| # | name | what it is | range |
|---|---|---|---|
| 1–2 | `k5_own`, `k5_attacked` | as #206: edge-disjoint paths, capped at 5 (0 = sealed) | 0 … 5 |
| 3–4 | `m_own`, `m_attacked` | as #206: the distance in moves (`Bitboard.goalMoves`), capped at 20 | 0 … 20 |
| 5–6 | `q_own`, `q_attacked` | **`m / n`**, `m` uncapped; 0 when the goal is sealed or `n = 0` | 0 … 1 |
| 7 | `progress` | the ball's place, feature 1 of the 15 | −10 … 10 |
| 8 | `centre` | the ball's place, feature 2 of the 15 | −4 … 0 |
| — | seal state | from `k == 0`, as today | 4 states |

This set is **NQ**. `q ≤ 1`: the stops of a path are distinct free points, so `m ≤ n`.

**`n`, the free points of the field** (`Bitboard.freeFieldPoints`): the field points no drawn segment touches and that are not on a side line, reachable or not.

- On the empty 10×8 board: the 7 × 9 inner points (the owner's 63) and the middle point of each goal line. The ball stops on those two as on any free point, so the count is **65**: exactly the points a move can end on.
- A complete move ends on one free point and occupies it; bounces land on occupied points only. The kick-off point is free until the ball leaves it. So `n` falls by one per move (by two on the first). `test/MoveFeaturesSpec.hs` checks the pass-by-pass rule and the count against a reference on the readable engine.

**What `n` is in this data, found before any fit.** The self-play games open with four single passes, then count complete moves in `ply`. Each opening pass that ends on a free point occupies it, and so does the kick-off point. So within a game `n + ply` is one constant, 60 to 63 (tested along self-play games). **`n` is the move count, shifted per game by at most 3.** Two consequences, stated before the fits:

- `q = m / n` is `m` scaled by the time left in the game. In NQ it brings a clock that neither the 15 nor the six of #206 have; none of them has `ply`.
- So "NQ predicts as well as the 15" may come from the clock as much as from the reading of the owner's idea. The note reports the comparison with NB (the same features with `m / d`), which isolates the reading.

**The variant NQR:** the same, with `n` = the free points the ball can still *reach* (`Bitboard.freePoints`, #206's `free_points`). That count is not a clock: a closed-off region drops out.

**AQ:** the 15 plus `k5`, `m`, `q` (21 features), the counterpart of #206's AN (15 + `k5`, `m`, `r`).

## Question

1. **Offline.** Does NQ predict game results as well as the 15? Does AQ add to the 15? Which reading of the relative distance predicts better, `m / n` or #206's `m / d`?
2. **In play, if NQ holds or AQ adds.** Does a search on NQ, with hand weights or with a linear model fitted on the same games, play as well as the bots #206 measured?

## Data

The games, the split and the test games of #204 and #206.

- **Replay.** `bot-tune moverows` (this build) replays `mlp-a` data iterations 6–8, as in #206. It writes the same seven move columns plus one more at the end: `free_field`. It runs through `offload`: one job of the three iterations in parallel, 2 cores each, no pod.
- **Fidelity, required.** The replayed rows' leading columns must equal the saved rows line for line (`move_features.py fidelity`). Any mismatch stops the comparison. Also required: the seven #206 columns equal #206's replay, row for row.
- **The cache** keeps exactly #204's 13 731 games (`--keep-seeds seeds204.txt.gz` of #206). Its rows, seeds, 15 features, results and split must equal #206's cache. Then the predictions of `linear-A`, `A64`, `A128`, `AN64`, `AN128`, `linear-AN`, `NB64`, `NB128` and `linear-NB` saved by #206 are used as they are, not refitted.

## Models

Same code, settings and seeds as #206 (`learn/move_features.py`): `train.py`'s linear model (one logistic regression per seal state, L2 10), and `matrix_compare.fit_net`'s model A (linear part + one hidden layer, 64 or 128 units, 30 epochs, the epoch with the lowest validation loss kept).

| model | set |
|---|---|
| `linear-NQ`, `NQ64`, `NQ128` | NQ |
| `linear-NQR`, `NQR64`, `NQR128` | NQR |
| `linear-AQ`, `AQ64`, `AQ128` | AQ |
| `hand-NQ` | the hand weights below, no fit (reported only) |

For each set the hidden size with the lower validation loss is its entry.

**The hand weights** (`MoveFeatures.handMoveQWeights`), chosen by reasoning before any data was seen, on the logit scale, with both goals open:

- `k5` and `m` as #206: `k5_own` −0.3, `k5_attacked` +0.3, `m_own` +0.25, `m_attacked` −0.25.
- `q_own` +3, `q_attacked` −3. A goal many moves away for the room left is far in the game that remains: safe for the own goal, out of reach for the attacked one. On the empty board `q` is about 0.06, so a step of 0.05 weighs a little more than half a move of `m`.
- `progress` +0.05 per row, so the whole way from the own goal line to the attacked one is +1.0; `centre` +0.05 per column.
- State biases as #206: neither 0, own sealed +4, attacked sealed −4, both −2.

## The bots and the matches (only if NQ holds or AQ adds)

- **The direct bot** `search-moveq:200000`: the search of `search-moves` and the learned levels, the hand weights at the leaves.
- **The fitted bot** `search-moveq:200000@linear-NQ.txt`: `linear-NQ`'s weights (`move_features.py weights --set NQ`), written once after the fit.
- **Panel, openings and Elo as #206:** `search-access:200000`, `strong`, `search-learned-g3:200000` (G3) and level 5's MLP (`it08`); seeds 1001–1050, both colours, seeds 1001, 1008, 1015 dropped; `bot-tune elo` over these games, #206's `hand.csv` and `fitted.csv`, and the earlier games on the same openings, anchor `ab-guard:4`; differences by `final/diff.py` (bootstrap over seeds, 1 000 resamples).
- The matches run through `offload`, no pod.

## Decision rule

Written before any fit or match. `δ` = 0.00283, the margin of #206's calibration, which this cache reproduces (it is #206's rows).

**Offline,** on the test games, 95% intervals by a bootstrap over games (2 000 resamples), as #206:

1. **NQ holds (MLP)** when the upper end of `LL(NQ) − LL(A)` is at most `δ`.
2. **NQ holds (linear)** the same for `LL(linear-NQ) − LL(linear-A)`.
3. **AQ adds** when the whole interval of `LL(AQ) − LL(A)` lies below zero.
4. **The reading, `m / n` against `m / d`:** `LL(NQ) − LL(NB)` and `LL(linear-NQ) − LL(linear-NB)`. **`m / n` better** when the interval lies below zero, **worse** when above, **level** otherwise. The MLP decides; the linear one is reported next to it.
5. Reported with the same rules, not deciding: NQR holds (MLP, linear); `LL(NQR) − LL(NQ)`; `LL(AQ) − LL(AN)`; `LL(linear-AQ) − LL(linear-A)`; `LL(hand-NQ) − LL(linear-NQ)`.

**Matches,** if 1, 2 or 3 holds. For a difference of two bots' Elo with its 95% interval: **better** above zero, **worse** below, **level** otherwise.

6. The direct bot against `search-access:200000` (as #206's verdict 4).
7. The fitted bot against G3 (as #206's verdict 5).
8. Reported: each bot against its #206 counterpart (`search-moves:200000`, `search-moves:200000@linear-N`).

**The next step (the self-play run, the owner's money decision).**

- **The 8 features:** NQ when it holds and the reading (4) is not worse; otherwise NB stays the 8-feature candidate (it held in #206's follow-up).
- **The 21 features:** AQ when `LL(AQ) − LL(AN)` lies wholly below zero; AN when it lies wholly above; otherwise either, and AN stays the recommendation (it is measured in play).
- Which of the 8 and the 21 to train is the owner's choice. The pod estimate of #206 (about 5–6 h, about $3) stays as it is.

## Known limits

- **`n` is a clock here** (see above): in these games it is the move count, shifted by at most 3. A self-play run would play the same opening, so this holds there too; it would not hold for positions from another opening.
- As #206: off-policy games, noisy labels (game results), hand weights as one guess, one linear fit not a loop.
- The MLP on NQ is not played: the engine runs learned models on the 15 features only (spec M3).

## Reproducing

On prodesk1 as `claude-admin`, in `~/move-q`, with `bot-tune` built at 192ec73 (the engine commit of this branch; the binary is named `bot-tune-192ec73`), `learn/` of this branch and the torch venv of `~/move-features`. The scripts are in this folder:

```
offload --cpu 6 --mem 3G --est 2h -- ./replay.sh      # bot-tune moverows, it06..it08
./chain.sh                                             # fidelity, #206 columns, cache, fits, report, weights (local: torch)
cp out/linear-NQ.txt games/
offload --cpu 6 --mem 3G --est 2h -- ./matches.sh     # both bots against the panel
bot-tune elo ref/round1.csv ref/round2.csv ref/counts-learned.csv ref/counts-g3.csv ref/counts-old-a.csv ref/counts-old-b.csv ref/hand206.csv ref/fitted206.csv games/hand-q.csv games/fitted-q.csv --anchor ab-guard:4
python3 ref/diff.py BOT OTHER ... -- FILES ...         # .ai/specs/research/2026-12-learned-eval/final/diff.py
```

`ref/hand206.csv` and `ref/fitted206.csv` are #206's `games/hand.csv` and `games/fitted.csv`.

## Results

Run on 2026-12-13 through `offload`, no pod: the replay on hp-g6 (6 cores, 2 h 45 min), the fits on prodesk1 (3 cores, 15 min), the matches on hp-g6. Raw outputs: `out/` (fidelity, cache, chain log, report, the fitted weights), `games/`, `elo.md`, `differences.txt`.

### Replay, fidelity and the cache

- Every replayed row's leading columns equal the saved rows: 186 855, 184 591 and 186 303 rows, 0 mismatches (`out/fidelity.csv`).
- The seven columns of #206 equal #206's replay, byte for byte.
- The cache equals #206's (rows, seeds, features, results, split): 554 665 rows of 13 731 games. #206's predictions for A, AN, N and NB are therefore used unchanged; the calibration is #206's (`δ` = 0.00283).
- **`n + ply` per game: 60 in 10 677 games, 61 in 3 054**, nothing else. In this data `n` is the move count, shifted by one in a fifth of the games.

### Offline

| model | epoch kept | validation | test |
|---|---|---|---|
| `linear-A` | — | 0.63700 | 0.64079 |
| **`A128`** | 30 | 0.62671 | 0.63209 |
| `linear-NB` | — | 0.63764 | 0.64125 |
| **`NB128`** | 30 | 0.62924 | 0.63246 |
| `linear-NQ` | — | 0.63666 | 0.63892 |
| `NQ64` | 27 | 0.63022 | 0.63289 |
| **`NQ128`** | 27 | 0.63005 | 0.63278 |
| `linear-NQR` | — | 0.63666 | 0.63898 |
| **`NQR128`** | 27 | 0.63005 | 0.63282 |
| **`AN128`** | 27 | 0.62279 | 0.62790 |
| `linear-AQ` | — | 0.63344 | 0.63668 |
| `AQ64` | 27 | 0.62299 | 0.62794 |
| **`AQ128`** | 27 | 0.62289 | 0.62787 |
| `hand-NQ` | — | 0.72794 | 0.73182 |

| verdict | difference (test, per row) | 95% interval | by the rule |
|---|---|---|---|
| 1. NQ holds (MLP): `NQ128 − A128` | +0.00069 | −0.00141 to +0.00290 | **no**, narrowly (0.00290 > 0.00283) |
| 2. NQ holds (linear): `linear-NQ − linear-A` | −0.00187 | −0.00412 to +0.00050 | **holds** |
| 3. AQ adds: `AQ128 − A128` | **−0.00422** | −0.00532 to −0.00308 | **yes** |
| 4. the reading (MLP): `NQ128 − NB128` | +0.00032 | −0.00063 to +0.00129 | **level** |
| 4. the reading (linear): `linear-NQ − linear-NB` | −0.00234 | −0.00362 to −0.00100 | `m / n` better |

Reported only:

| difference | estimate | 95% interval |
|---|---|---|
| NQR holds (MLP): `NQR128 − A128` | +0.00073 | −0.00147 to +0.00291 (no, narrowly) |
| NQR holds (linear): `linear-NQR − linear-A` | −0.00181 | −0.00407 to +0.00056 (holds) |
| `NQR128 − NQ128` | +0.00004 | −0.00012 to +0.00021 |
| `AQ128 − AN128` | −0.00004 | −0.00049 to +0.00043 |
| `linear-AQ − linear-A` | −0.00411 | −0.00620 to −0.00194 |
| `hand-NQ − linear-NQ` | +0.0929 | +0.0857 to +0.0998 |

- **In the network the two readings are level.** `NQ128` and `NB128` are 0.00032 apart, and both sit next to `N128` (#206's six without the ball). NQ misses the bar by 0.00007; NB met it by 0.00009. Neither reading is shown better than the other.
- **In the linear model `m / n` helps**: `linear-NQ` is the first linear model on 8 features to beat `linear-A` on the point estimate (−0.0019), and it beats `linear-NB` by 0.0023 with the whole interval below zero. The likely reason is the clock: `n` is the move count, so `q = m / n` gives the linear model a product of distance and game phase it cannot form itself. In the network the gain is gone: NB has no clock input at all and is level with NQ, so for the network the clock adds nothing measurable (not tested further).
- **The reachable count (NQR) is the same as the whole-field count** (+0.00004): when the ball still has room, almost every free point is reachable.
- **AQ adds to the 15** as much as AN did (−0.0042), but **not more than AN** (−0.00004): with the 15 present, `q` and `r` carry the same information.
- **The hand weights on NQ are badly calibrated** (0.732, worse than a coin): the `q` weights of ±3 are on the right side (the fit gives +4.1 and −4.2) but `progress` and the state biases are off in scale. A search needs only the order; see the matches.
- **The fitted signs** (`out/linear-NQ.txt`, both goals open): `k5_own` −0.27, `k5_attacked` +0.19, `m_own` −0.12, `m_attacked` −0.01, `q_own` **+4.09**, `q_attacked` **−4.16**, `progress` −0.006, `centre` +0.04. The hand-made guesses for `q` had the right sign. `m_own` turns negative once `q_own` carries the distance (in #206's `linear-N` `m_own` was positive), and `progress` is near zero: `q` and `m` already say where the ball is.

### The direct bot

`search-moveq:200000`, the hand weights on NQ, 376 counted games (`games/hand-q.csv`, `elo.md`, `differences.txt`):

| against | won, of 94 | expected by the fit | Elo difference | 95% interval |
|---|---|---|---|---|
| `search-access:200000` | 28 | 38 | −66 | −115 to −17 |
| `strong` | 42 | 49 | +12 | −29 to +53 |
| `search-learned-g3:200000` (G3) | 41 | 30 | −135 | −183 to −94 |
| it08 (level 5's MLP) | 22 | 17 | −259 | −306 to −217 |

- Elo **+149** (+101 to +202), level with `strong` (+137) and with #206's `search-moves:200000` (−17, −70 to +36).
- **Verdict 6: worse than `search-access`**, by 66 (−115 to −17). #206's hand bot on N was level with it (−44, −92 to +9); the two hand bots are not separable from each other.
- It won more often than the fit expects against the learned bots (41 against 30 with G3, 22 against 17 with it08) and less often against `search-access` (28 against 38). The fit spreads this over one number; the bot is not simply weaker everywhere.

### The fitted bot

`search-moveq:200000@games/linear-NQ.txt`, the weights of `linear-NQ` fitted on the train rows, 376 counted games (`games/fitted-q.csv`):

| against | won, of 94 | expected by the fit | Elo difference | 95% interval |
|---|---|---|---|---|
| `search-access:200000` | 48 | 46 | −8 | −41 to +25 |
| `strong` | 53 | 56 | +69 | +36 to +101 |
| `search-learned-g3:200000` (G3) | 35 | 37 | −78 | −118 to −41 |
| it08 (level 5's MLP) | 25 | 22 | −201 | −237 to −170 |

- Elo **+207** (+169 to +244), level with `search-access` and #206's fitted bot on N (+10, −36 to +54); 58 above the hand weights on NQ (+10 to +106).
- **Verdict 7: worse than G3**, by 78 (−118 to −41). #206's fitted bot on N was worse by 95 (−140 to −51).
- So the better linear fit offline does not show in play: `linear-NQ` is 0.0026 below `linear-N` (the weights of #206's fitted bot) and 0.0019 below `linear-A` on the point estimate, yet the fitted bot on NQ stands where the one on N stood (+10) and below G3 as that one did. The reading of #206 holds again: log-loss over all positions is not the order of close moves that a search needs.

The times per move are not reported: the six series ran side by side on one machine, so they say nothing about the leaf.

### Verdict

By the rule written before the results:

| | verdict |
|---|---|
| 1. NQ holds (MLP) | no, narrowly (upper end 0.00290 against 0.00283) |
| 2. NQ holds (linear) | **yes** (−0.0019, −0.0041 to +0.0005) |
| 3. AQ adds | **yes** (−0.0042, −0.0053 to −0.0031) |
| 4. the reading, `m / n` against `m / d` (MLP) | **level** (+0.0003, −0.0006 to +0.0013); better in the linear model |
| 6. direct bot vs `search-access` | worse (−66, −115 to −17) |
| 7. fitted bot vs G3 | worse (−78, −118 to −41) |
| 8. against #206's bots (reported) | level: hand −17 (−70 to +36), fitted +10 (−36 to +54) |

**Which reading of the relative distance is better.** Neither, where it matters. The network predicts as well with `m / n` as with `m / d`. In play the NQ bots stand where #206's bots on N (`m / d`, no ball) stood; no bot on NB was played. `m / n` helps the linear model offline, but through the clock in `n` rather than through the room on the board: in these games `n` is the move count (`n + ply` is 60 or 61 per game). The variant with the reachable points (NQR) is the same as the whole-field count. Read the owner's idea as sound but not new information: once the ball's place and `m` are known, dividing `m` by the room or by the passes changes little.

**The next step, by the rule.**

- **The 8 features:** NQ, by the letter of the rule (it holds for the linear model and the reading is not worse). In substance NQ and NB are interchangeable: NB held for both models in #206's follow-up, NQ missed the network's bar by 0.00007. (Bots on NB were not played; the NQ bots are level with #206's on N.) This departs from the rule's letter and is a recommendation only: if one is chosen, NB is the safer of the two, its `r = m / d` does not depend on the opening being the same, while NQ's `q` leans on `n` being a clock.
- **The 21 features:** AN stays. `AQ − AN` is level (−0.00004, −0.00049 to +0.00043), and AN is the one measured in play.
- **The self-play run** is unchanged: an MLP on the 21 (AN), or on 8 (NB or NQ) if the owner prefers fewer inputs, from zero, about 5–6 pod-hours, about $3 (#206's estimate). No pod was used here, and this note does not need one. The choice and the money are the owner's.
