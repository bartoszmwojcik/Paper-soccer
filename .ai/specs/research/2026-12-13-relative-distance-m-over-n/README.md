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

On prodesk1 as `claude-admin`, in `~/move-q`, with `bot-tune` built at the commit that adds this note's code. The scripts are in this folder: `replay.sh` (through `offload`, then fetched), `chain.sh` (fidelity, cache, fits, report, weights), `matches.sh` (through `offload`).
