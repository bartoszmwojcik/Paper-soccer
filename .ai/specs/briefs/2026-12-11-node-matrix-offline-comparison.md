# An offline test of the node matrix as the learned evaluation's input: calibrate, then compare on replayed games

- Date: 2026-12-11
- Category: feature
- Priority signal: medium — a research step toward a stronger level 5; nothing user-facing changes.
- Risk signal: low — offline tooling and a research note on prodesk1; no pod hours, no change to the engine's play, no release.
- Routing: Next: om-auto-create-pr "Offline node-matrix comparison: replay mlp-a games with matrix rows, calibrate log-loss, compare k+matrix and k+d+matrix against the 15 features — brief: .ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md"

## Problem

The learned evaluation sees a position only through 15 hand-made features (`docs/learned-features.md`). The owner thinks that all but the goal-access ones are mostly noise, and wants to replace them with the **node matrix** (`.ai/specs/research/2026-12-11-node-degree-matrix/README.md`, #202). It has one entry per point (9 × 11 = 99 on 10×8): 8 minus the directions already used, 0–8. Before any engine change or pod hours, a cheap offline test should show whether a network on the matrix predicts game results at least as well as the current features. It must also show whether that test can measure anything at all.

## Agreed direction

**Stage 0: replay with matrix rows (prodesk1, no pod).**
- Add a tool that replays self-play games deterministically and writes, per existing row, the matrix inputs next to today's 15 features.
- Game: `mlp-a`. Window: the data that trained the released `it08` — data iterations 6–8, seeds 1060000–1084999 (`learn/runs/mlp-a/log.csv`). Settings from `learn/runs/mlp-a/config.json`: 10 000 nodes, 4 random moves, each iteration played by its champion of the time (`gates.csv`).
- **Fidelity check, required:** the replayed 15-feature rows must equal the saved rows on prodesk1 (`/home/claude-admin/learn-e34/learn/runs/mlp-a/data/`) byte for byte, or at least row for row. Report any mismatch and stop.
- Estimate: about 3 h on prodesk1, using 3 of its 4 cores (Q7).

**Matrix inputs, per row, oriented to the side to move** (rotate the board so the side to move attacks the same way, as the features do):
- the 99 values (0–8);
- a 99-point "bounces here" flag (value under 8);
- the ball as a 99-point one-hot. A network cannot reliably infer the ball from the matrix's parity, and the parity fails when the ball is on the kick-off point (README of #202).
- `k_own`, `k_attacked`, `d_own`, `d_attacked` and the seal state, as today.

**Stage 1: calibration, first, as a gate.**
- On the replayed window, fit today's linear model (`train.py`) and today's 15-feature MLP (`train_mlp.py`, 19 → 64 → 1).
- Score both on the same held-out games. Report the paired difference in log-loss with a 95% interval from a bootstrap **over games, not rows**.
- These two are about 110 Elo apart by control matches (E34 final tournament).
- **If the interval of that difference does not exclude zero**, held-out log-loss cannot tell models apart at that scale. Stage 2 then ranks models by short control matches on prodesk1 instead: the panel and seeds of L3, at 200 000 nodes, no pod.

**Stage 2: the comparison.** Same rows, same split, same fit settings (hidden size, epochs, decay, early stopping) for every model:

| model | input |
|---|---|
| A (baseline) | today's 15 features + seal state |
| B (the owner's) | matrix inputs + `k_own`, `k_attacked` + seal state |
| C | matrix inputs + `k_own`, `k_attacked`, `d_own`, `d_attacked` + seal state |

- B and C put the linear part only on `k`/`d` and the seal state; the matrix goes only to the network. Try hidden sizes 64 and 128 for **all three**, so a win is not just "the bigger network wins".
- Left–right mirroring is allowed as augmentation, applied to all three, including the held-out scoring rule written down beforehand.

**The decision rule, written into the research note before any result is seen:**
- B or C "holds" when its log-loss minus A's has an upper 95% bound at or below the margin set by the calibration. Example: at most a third of the linear-vs-MLP gap. With the control-match fallback, it holds when its Elo interval overlaps A's or lies above it.
- If B or C holds: next comes a separate decision (a spec and pod hours) on a self-play run with the matrix in the engine.
- Otherwise the record says so and the idea stops here.

**Also measure:** an estimate of the leaf cost in Haskell, or by a microbenchmark, for B/C's first layer. Compare it with today's 14 µs per call, minus the two flood fills that B/C drop (`reachableEnds`, `freeSpace`). The two `goalAccess` searches stay.

**Rejected:**
- **Build nothing / only prune `mobility`.** Pruning is free but adds no strength. The owner wants to test the hypothesis.
- **Straight to a self-play run.** It would use 2.5+ of the 6.4 pod hours left, before knowing the matrix is competitive.
- **A spec addendum first.** It is too heavy for an offline experiment; a spec follows only if B or C holds.
- **15 features + matrix.** Dropped by the owner, who regards the 11 non-goal-access features as noise.

## Resolved unknowns

| Question | Answer (from the conversation) |
|----------|--------------------------------|
| What is the matrix? | #202: 99 values on 10×8, 8 minus used directions per point, goal mouth values as in that README |
| Which features stay next to it? | `k_own`, `k_attacked` (model B); separately also `d_own`, `d_attacked` (model C). They cost nothing extra: `d` comes from the same `goalAccess` as `k`. |
| Ball position? | Given explicitly as a one-hot, not left to parity |
| Linear part? | Only for `k`/`d` and the seal state; none on the matrix |
| Network size? | 64 and 128 hidden units, the same sizes for the baseline |
| Calibrate first? | Yes. If linear vs MLP do not separate by held-out log-loss, use control matches on prodesk1. |
| Pod hours? | None in this work |
| Data? | Replayed `mlp-a` data iterations 6–8 (4 random moves, so few repeated games); deduplicate identical games before the train/held-out split anyway |
| Delivery? | One PR: the replay tool, the trainer option, and a research note with the decision rule and the results. No spec. |
| 8×8? | Out of scope. A matrix model fits 10×8 only; on 8×8 the current bot would stay. Note it in the record. |

## Non-goals

- No change to `PaperSoccer.Features`, the model file format, or the release model. Level 5 stays `it08`.
- No pod hours, no new self-play loop run, no catalogue change.
- No 8×8 support for a matrix model.
- No change of training labels (search scores instead of game results). That is a known alternative explanation for the plateau, but out of scope here.

## Known limits (state them in the record)

- Every game was chosen by the 15-feature champion. So the test is off-policy: it can reject the matrix but not prove it stronger in play.
- The labels are game results, which are noisy. A tie between A and B/C may reflect the label ceiling, not equal inputs.
- From the conversation (not adopted by the owner): `few_replies` had a consistently large weight in G3 and `it08`. The matrix cannot recover it, nor the other reply features, because they depend on which segments are drawn.

## Affected areas (if known)

- `src/PaperSoccer/SelfPlay.hs` / `tune/` (`bot-tune`): a replay or export mode that writes matrix rows.
- `learn/train_mlp.py` (or a sibling script): the input variants, a paired bootstrap over games.
- `learn/test_*.py`: tests for the new inputs.
- `.ai/specs/research/`: a new research note (decision rule first, then results).
- prodesk1 `claude-admin`: the replay run.
