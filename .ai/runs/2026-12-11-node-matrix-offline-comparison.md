# Execution plan — offline node-matrix comparison

- Date: 2026-12-11
- Brief: `.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md` (#203)
- Background: `.ai/specs/research/2026-12-11-node-degree-matrix/README.md` (#202), `docs/learned-features.md` (#201)
- Branch: `feat/node-matrix-offline-comparison`
- Engine: om-auto-create-pr (steps: 11, --loop: no)

## Goal

Find out, offline and without pod hours, whether a network on the node matrix (plus `k`, or `k` and `d`) predicts game results at least as well as today's 15 features, and whether held-out log-loss can tell such models apart at all.

## Scope

- Haskell: the node matrix of a position (`PaperSoccer.Bitboard.nodeMatrix`, oriented by a small `PaperSoccer.NodeMatrix` module); a `bot-tune matrixrows` command that replays self-play games exactly as `bot-tune selfplay` and writes, per row, today's columns plus the position hash, the 99 matrix values and the ball index; a `bot-tune matrixcost` microbenchmark of a B/C leaf.
- Python: `learn/matrix_compare.py` (fidelity check against the saved rows, deduplication, three-way split, the linear model, models A/B/C at 64 and 128 hidden units, left–right mirroring, paired bootstrap over games) and its tests.
- A research note in `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/`: the decision rule first (committed before any result), then the results.
- Runs on prodesk1 as `claude-admin`, 3 cores, no pod.

## Non-goals

- No change to `PaperSoccer.Features`, the model file format, the search or the release model; level 5 stays `it08`.
- No pod hours, no self-play loop run, no catalogue change, no 8×8 matrix model.
- No change of training labels.
- No engine support for a matrix model. This bears on the brief's fallback: control matches need the engine to evaluate B/C, which is engine work outside this PR. If the calibration fails, this run records that and stops at Stage 1; the owner decides on the fallback.

## Implementation Plan

### Phase 1: The replay tool (Haskell)

1. `nodeMatrix` in `Bitboard` (free directions per field point, row-major) and `PaperSoccer.NodeMatrix` (rotated 180° when the second player is to move; ball index), with tests: the empty board of #202, total = empty total − 2 × segments, ball parity, orientation.
2. `SelfPlay`: the positions behind the rows (`selfPlayTrace`), a writer generalised over the row format, and `bot-tune matrixrows`, resumable like `selfplay`; tests that its leading columns equal `selfplay`'s rows.
3. `bot-tune matrixcost`: time per leaf of the node matrix, the two `goalAccess` searches and a dense first layer of B/C's width at 64 and 128 units, next to `featureVector` and the current MLP leaf.

### Phase 2: The comparison script (Python)

1. `learn/matrix_compare.py`: load the matrix rows, the fidelity check against the saved rows, deduplication of identical games, the three-way split by seed hash.
2. Fits and scoring: linear (train.py's fit), A/B/C × 64/128 with mirroring, early stopping on validation, test log-loss, paired bootstrap over games; Stage 1 gate and Stage 2 decision written as a report.
3. `learn/test_matrix_compare.py`.

### Phase 3: Pre-registration

1. The research note with the decision rule, committed before any result is seen.

### Phase 4: The runs on prodesk1

1. Replay of `mlp-a` data iterations 6–8 (seeds 1060000–1084999, 10 000 nodes, 4 random moves, champions it01, it06, it06) and the fidelity check.
2. Stage 1: the calibration gate.
3. Stage 2: the comparison (if the gate passes) and the leaf-cost measurement.
4. Results and the verdict in the research note.

## Risks

- The replay may not reproduce the saved rows (a binary built later than the pod's static one). The fidelity check stops the run; the pod's binary is kept on prodesk1 as a fallback for the replay of the base columns.
- Held-out log-loss may not separate linear from MLP (the label ceiling). Then Stage 2 is not run here (see Non-goals).
- prodesk1 also serves the app: the replay uses 3 of 4 cores (Q7).

## Progress

PR: #204

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: The replay tool (Haskell)

- [x] 1.1 nodeMatrix and NodeMatrix with tests — 6df566b, 34923b1
- [x] 1.2 bot-tune matrixrows with tests — 6df566b, 34923b1
- [x] 1.3 bot-tune matrixcost — b8009bf

### Phase 2: The comparison script (Python)

- [x] 2.1 Loading, fidelity check, deduplication, split — dfcea72
- [x] 2.2 Fits, scoring and bootstrap — dfcea72
- [x] 2.3 Tests for matrix_compare — dfcea72

### Phase 3: Pre-registration

- [x] 3.1 Research note with the decision rule — 1f0b557

### Phase 4: The runs on prodesk1

- [x] 4.1 Replay and fidelity check — 877db00 (fidelity.csv)
- [x] 4.2 Stage 1 calibration — 877db00
- [x] 4.3 Stage 2 comparison and leaf cost — 877db00
- [x] 4.4 Results in the research note — 877db00

### Phase 5: Follow-up — are early positions decided? (owner's question, 2026-12-12)

- [x] 5.1 bot-tune playouts, early_positions.py, phase table and decision rule before the playouts — ec3ed4b
- [x] 5.2 Tests for playouts and early_positions — 3ca9cb7
- [x] 5.3 Playouts on prodesk1 and results in the research note — c55d513
