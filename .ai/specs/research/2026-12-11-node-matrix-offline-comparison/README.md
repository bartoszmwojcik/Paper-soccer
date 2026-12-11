# The node matrix as the learned evaluation's input: an offline comparison

Research note for #204 (brief `.ai/specs/briefs/2026-12-11-node-matrix-offline-comparison.md`, #203). The matrix is that of `.ai/specs/research/2026-12-11-node-degree-matrix/README.md` (#202). Nothing in the engine's play changed; level 5 stays `it08`.

The sections up to **Decision rule** were committed before any result was seen. **Results** was added after the runs.

## Question

Does a network on the node matrix, plus `k` (model B) or `k` and `d` (model C), predict game results at least as well as today's 15 features (model A)? And can held-out log-loss tell such models apart at all?

## Data

- **Games.** `mlp-a` data iterations 6–8, the window that trained the released `it08`: seeds 1060000–1064999, 1070000–1074999 and 1080000–1084999. Settings of `learn/runs/mlp-a/config.json`: 10 000 nodes, 4 random complete moves. Each iteration is played by its champion of the time (`gates.csv`): it01 for iteration 6, it06 for 7 and 8.
- **Replay.** `bot-tune matrixrows` replays each game exactly as `bot-tune selfplay` and writes each row with the node matrix after it. It ran on prodesk1 as `claude-admin`, 3 of 4 cores (Q7), no pod.
- **Fidelity, required.** The replayed rows' leading columns must equal the saved rows (`~/learn-e34/learn/runs/mlp-a/data/it06..it08/`) line for line (`matrix_compare.py fidelity`). Any mismatch stops the comparison.
- **Duplicates.** Identical games (every column but the seed equal) are kept once, under the lowest seed, before the split.
- **Split, by a hash of the seed.** Test: the loop's held-out tenth (`train.held_out`). Validation: the next tenth of the same hash. Train: the rest, about 80%. Every model sees the same rows.

## Inputs

All from the side to move's view: when the second player is to move, the board is rotated by 180°, so the side to move always attacks the goal at `y = −1` (`PaperSoccer.NodeMatrix`).

- the 99 matrix values (0–8);
- the 99 "bounces here" flags (value under 8);
- the ball as a 99-point one-hot (not left to parity, which fails on the kick-off point);
- `k_own`, `k_attacked`, `d_own`, `d_attacked` and the seal state, as today (`PaperSoccer.Features`).

## Models

| model | linear part (per seal state) | network input |
|---|---|---|
| A (baseline) | the 15 features | the 15 features + seal one-hot (today's MLP) |
| B (the owner's) | `k_own`, `k_attacked` | matrix inputs + `k_own`, `k_attacked` + seal one-hot |
| C | `k_own`, `k_attacked`, `d_own`, `d_attacked` | matrix inputs + `k`, `d` + seal one-hot |

- Each model at 64 and 128 hidden units (one hidden layer, ReLU), so a win is not just "the bigger network wins".
- **The same fit for all six** (`matrix_compare.py fit`), with `train_mlp.py`'s settings: logit = linear part + network; inputs standardised on the train rows; L2 10 on the standardised linear weights; weight decay 1e-4 on the network's weights; Adam, learning rate 1e-3, batches of 1024; 30 epochs; the output layer starts at 0. float32, one torch thread, fixed seeds.
- **Early stopping on validation**, not on test: the epoch with the lowest validation log-loss is kept. (`train_mlp.py` stops on its held-out set. Here that set is the test set, so it must not choose the epoch.)
- **The linear model** of Stage 1 is `train.py`'s fit (one logistic regression per seal state on the 15 features, L2 10) on the train rows.

### Mirroring

- Every train row also enters mirrored left to right (`x → 8 − x`) for all three models.
- **Scoring rule, fixed now:** a row's prediction is the mean of the logits of the row and of its mirror. The 15 features are mirror-symmetric (`centre` is `−|x − 4|`, the rest do not depend on the side), so for A the mirror only doubles the rows and the rule changes nothing.

## Stage 1: calibration, a gate

- On the test games, the paired difference `LL(linear) − LL(A64)` per row, with a 95% interval from a bootstrap **over games** (2 000 resamples, every row of a drawn game). `A64` is today's 15-feature MLP (19 → 64 → 1).
- A linear model (G3) and the MLPs are about 110 Elo apart by control matches (E34 final tournament, #190).
- **The gate passes** when the interval lies wholly above zero (the MLP better).
- Then the **margin** is `δ = (LL(linear) − LL(A64)) / 3`, the point estimate: a third of the gap that is worth about 110 Elo.
- **If the gate fails** (the interval reaches zero, or lies below it), held-out log-loss cannot rank models at this scale. The brief's fallback is short control matches on prodesk1 (the panel and seeds of L3, 200 000 nodes). Those need the engine to evaluate a matrix model, which this work does not add (the brief's non-goals keep `Features`, the model format and the engine unchanged). So a failed gate ends this run at Stage 1; the fallback is the owner's decision.

## Decision rule

Written before any result was seen.

1. For each of A, B and C, the hidden size (64 or 128) with the lower **validation** log-loss is that model's entry.
2. On the test games, `D_X = LL(X) − LL(A)` per row for X = B and C, each with its 95% bootstrap interval over games (2 000 resamples).
3. **X holds** when the upper end of `D_X`'s interval is at most `δ`. That is, X is at most a third of the linear-to-MLP gap worse than A, at 95%.
4. If B or C holds, the next step is a separate decision: a spec and pod hours for a self-play run with the matrix in the engine.
5. If neither holds, the record says so and the idea stops here.
6. The four per-size differences (`B64 − A64`, `B128 − A128`, `C64 − A64`, `C128 − A128`) are reported too. They do not change the verdict.
7. Two models are tested against one margin, with no correction for that. A model that holds only narrowly should be read with that in mind.

## Also measured: the leaf cost

`bot-tune matrixcost` times, per call on one core over the positions of `bot-tune leafcost`:

- today's leaf: `featureVector`, and the it08 MLP;
- the two flood fills B and C drop (`reachableEnds`, `freeSpace`);
- B and C's leaf: the node matrix, the two `goalAccess` searches, and a dense first layer of 303 or 305 inputs at 64 or 128 units.

The dense layer is a plain product, as today's forward pass computes it. One-hot and flag inputs, and the fact that a pass changes only two matrix entries, leave room for a faster one; this note does not build it.

## Known limits

- **Off-policy.** Every game was chosen by the 15-feature champion. The test can reject the matrix but cannot prove it stronger in play.
- **Noisy labels.** The labels are game results. A tie between A and B or C may be the label ceiling, not equal inputs.
- **Reply features.** `few_replies` had a large weight in G3 and `it08`. The matrix cannot recover it, nor the other reply features: they depend on which segments are drawn, and one matrix fits many drawings (#202).
- **10×8 only.** A matrix model fits one board size. On 8×8 the current bot would stay.

## Reproducing

On prodesk1 as `claude-admin`, in `~/node-matrix` (a torch venv from the cached wheels in `~/.cache/ps-learn`):

```
./replay.sh                                   # bot-tune matrixrows, it06..it08, 3 cores
python3 learn/matrix_compare.py fidelity data/itNN.csv.gz ~/learn-e34/learn/runs/mlp-a/data/itNN
python3 learn/matrix_compare.py cache cache.npz data/it06.csv.gz data/it07.csv.gz data/it08.csv.gz
python3 learn/matrix_compare.py linear cache.npz pred-linear.npz
python3 learn/matrix_compare.py fit cache.npz A 64 pred-A64.npz     # and A128, B64, B128, C64, C128
python3 learn/matrix_compare.py report cache.npz pred-*.npz --json report.json
bot-tune matrixcost --seeds 40 +RTS -N1
```

## Results

Pending: added after the runs.
