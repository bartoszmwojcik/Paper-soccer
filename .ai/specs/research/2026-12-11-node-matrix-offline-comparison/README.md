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
./replay.sh                                   # bot-tune matrixrows, it06..it08, 3 cores (copy in this folder)
./compare.sh                                  # everything below, after the replay (copy in this folder)
python3 learn/matrix_compare.py fidelity data/itNN.csv.gz ~/learn-e34/learn/runs/mlp-a/data/itNN
python3 learn/matrix_compare.py cache cache.npz data/it06.csv.gz data/it07.csv.gz data/it08.csv.gz
python3 learn/matrix_compare.py linear cache.npz pred-linear.npz
python3 learn/matrix_compare.py fit cache.npz A 64 pred-A64.npz     # and A128, B64, B128, C64, C128
python3 learn/matrix_compare.py report cache.npz pred-*.npz --json report.json
bot-tune matrixcost --seeds 40 +RTS -N1
```

## Results

Run on 2026-12-11/12 on prodesk1 (`claude-admin`, no pod). Raw outputs in this folder: `fidelity.csv`, `report.json`, `validation-curves.csv`, `matrixcost.txt`.

**In short: neither B nor C holds. Under the decision rule, the node matrix as an input of this network stops here.**

### Replay and fidelity

- 15 000 games in 3 h 17 min on 3 cores (`bot-tune` at 6df566b).
- Every replayed row equals the saved row: 186 855, 184 591 and 186 303 rows for iterations 6, 7 and 8, no mismatch (`fidelity.csv`). That is the 557 749 rows `it08` was trained on (`learn/runs/mlp-a/log.csv`).
- 85 of 13 816 games were exact duplicates and were dropped. That leaves 554 665 rows: 10 964 games to fit, 1 367 for validation, 1 400 for test.

### Stage 1: the gate passes

| model | validation | test |
|---|---|---|
| linear (train.py) | 0.63700 | 0.64079 |
| A64 (today's MLP) | 0.62746 | 0.63230 |

- `LL(linear) − LL(A64)` on the test games: **+0.00849**, 95% interval **+0.00582 to +0.01112**. The interval lies above zero, so held-out log-loss does separate a linear model from the MLP at this scale. The control-match fallback is not needed.
- Margin `δ` = 0.00849 / 3 = **0.00283**.

### Stage 2: B and C do not hold

| model | hidden | epoch kept | validation | test |
|---|---|---|---|---|
| A | 64 | 30 | 0.62746 | 0.63230 |
| A | **128** | 30 | 0.62671 | 0.63209 |
| B | 64 | 1 | 0.63212 | 0.64059 |
| B | **128** | 1 | 0.63178 | 0.64072 |
| C | 64 | 2 | 0.63136 | 0.63854 |
| C | **128** | 1 | 0.63105 | 0.63921 |

Each model's entry (bold) is the size with the lower validation loss.

| difference (test, per row) | estimate | 95% interval | holds (upper ≤ 0.00283)? |
|---|---|---|---|
| **B128 − A128** | +0.00864 | +0.00504 to +0.01228 | **no** |
| **C128 − A128** | +0.00713 | +0.00347 to +0.01073 | **no** |
| B64 − A64 | +0.00829 | +0.00495 to +0.01168 | (reported only) |
| B128 − A128 | +0.00864 | +0.00499 to +0.01221 | (reported only) |
| C64 − A64 | +0.00624 | +0.00192 to +0.01079 | (reported only) |
| C128 − A128 | +0.00713 | +0.00331 to +0.01066 | (reported only) |

- B is about as good as the linear model on the 15 features: the whole linear-to-MLP gap is lost.
- C does a little better than B: `d` adds something the matrix does not give.
- The intervals lie wholly above zero: B and C are reliably worse than A, not merely not proven equal.

### What the curves show (not part of the verdict)

`validation-curves.csv`, validation log-loss by epoch:

- After one epoch, B and C are slightly **ahead** of A (0.6318 and 0.6311 against 0.6325 at 128 units).
- From the second epoch their validation loss rises, and by epoch 30 it is 0.683. A keeps improving to epoch 30.
- The likely reading (inference, not tested here): with about 300 inputs and 11 000 games, the network learns the games themselves, not the positions, and the shared settings (no dropout, weight decay 1e-4) do not stop it. The early lead is too small to beat the margin anyway. Its upper bound would be about A's level, not better.
- A test with more regularisation, or far more games, is a different experiment. It would need its own decision rule written before its results.

### Leaf cost

`bot-tune matrixcost --seeds 40`, one core, idle machine, 279 positions (`matrixcost.txt`):

| per call | µs |
|---|---|
| today: `featureVector` | 13.9 |
| today: the it08 MLP leaf (19-64-1) | 17.6 |
| dropped by B/C: `reachableEnds` + `freeSpace` | 4.9 |
| node matrix + ball | 12.6 |
| two `goalAccess` searches | 5.1 |
| C's 305 inputs, all built | 19.4 |
| B / C leaf, 64 units | 59.6 / 60.3 |
| B / C leaf, 128 units | 101.0 / 101.4 |

- A rerun after the review made the goal-access row force `d` as well as `k` (the table's run may have left `d` unevaluated) gave 5.18 µs, the same within noise. The other rows did not change materially.
- With today's plain dense product, a matrix leaf costs 3.4 times today's at 64 units and 5.8 times at 128. The inputs alone (19 µs) cost more than today's whole leaf.
- Faster versions are possible: a bitboard node matrix; a first layer from lookup tables per point and value; updates of only the two entries a pass changes. None was built, because the accuracy test already fails.

### Verdict

- By the rule written above, **neither B nor C holds**. Under the shared fit settings, the matrix inputs predict results worse than the 15 features, by more than the linear-to-MLP gap.
- The idea of replacing the 15 features with the node matrix stops here. No spec and no pod hours follow from this run.
- Within this test (off-policy, game-result labels), the 11 non-goal-access features are not just noise. Dropping them for the matrix loses as much as dropping the network.

### Reading the numbers

Added after the results, to connect them to the hypothesis. It changes nothing in the verdict.

**What log-loss measures.**

- Each model gives, for every test position, the probability that the side to move wins. Log-loss is the average penalty for being confidently wrong; lower is better.
- A model that always says 50% scores 0.693. A perfect one would score 0.
- All the models here score 0.63–0.64. A mid-game position leaves the result very uncertain, so every difference is small in absolute terms. The question is only whether it is real.

**Why calibrate.** The linear model and today's MLP are known to be about 110 Elo apart in real play. If log-loss could not see that gap, it could not judge the matrix either.

| | log-loss | gain over "knows nothing" (0.693) |
|---|---|---|
| linear | 0.6408 | 0.052 |
| MLP (A64) | 0.6323 | 0.061 |
| difference | 0.0085 (95%: 0.0058 to 0.0111) | the MLP extracts about 16% more |

- The interval stays well away from zero: log-loss does see the 110-Elo gap, so the ruler works.
- It gives a rough exchange rate: about 0.0085 log-loss for about 110 Elo. It comes from one pair of models, so it is an order of magnitude, not a formula.
- The margin, a third of the gap (0.0028), is then very roughly 35 Elo.

**Against the hypothesis.** If the 11 non-goal-access features were noise, model B (matrix + `k`) would score about as well as A: a difference near 0, under 0.0028.

| | worse than A by | in linear-to-MLP gaps | rough Elo equivalent |
|---|---|---|---|
| margin allowed | 0.0028 | ⅓ | about 35 |
| C (matrix + k + d) | 0.0071 (0.0035 to 0.0107) | about 0.85 | about 90 |
| B (matrix + k) | 0.0086 (0.0050 to 0.0123) | about 1.0 | about 110 |

- Replacing the 11 features with the matrix costs about as much as dropping the network and going back to the linear model.
- Even the optimistic end of each interval is above the bar.
- So, within this test, those features carry information the matrix does not give. The likely source is the reply features (`few_replies` and the others): they depend on which segments are drawn, and one matrix fits many drawings (#202). This last point is an inference; the run does not test it.

**Caveats.**

- The Elo column is a rough conversion, not a measurement.
- B and C overfit after the first epoch, so a better-regularised matrix model might do somewhat better. But even at their best epoch, their validation loss (about 0.6318) trails A's (0.6267) by about 0.005, more than the margin.
- The test is off-policy: every game was chosen by the 15-feature bot.

## Follow-up: are early positions decided?

Added on 2026-12-12 after a question from the owner. If every model is as uncertain as a coin early in the game, does that mean early moves change almost nothing, as long as they do not lose at once? This section was committed **before** the playouts were run (ec3ed4b); **Results of the playouts** was added after them.

### What the replayed data already shows

Test log-loss by the move's place in the game (`early_positions.py phases`; k = 0 is the first searched move, after the 4 random ones; a coin scores 0.6931):

| searched move k | rows | linear | A128 | B128 |
|---|---|---|---|---|
| 0–4 | 6 621 | 0.6945 | 0.6913 | 0.6935 |
| 5–9 | 6 523 | 0.6946 | 0.6934 | 0.6970 |
| 10–19 | 12 949 | 0.6972 | 0.6920 | 0.6942 |
| 20–29 | 12 302 | 0.6789 | 0.6739 | 0.6795 |
| 30–44 | 14 495 | 0.5932 | 0.5803 | 0.5922 |
| 45 or later | 3 721 | 0.3137 | 0.2744 | 0.3227 |

| moves left before the end | rows | linear | A128 | B128 |
|---|---|---|---|---|
| 0 (the last) | 1 400 | 0.2489 | 0.1203 | 0.1746 |
| 1–2 | 2 611 | 0.3713 | 0.3007 | 0.4002 |
| 3–5 | 3 915 | 0.5145 | 0.4886 | 0.5277 |
| 6–9 | 5 218 | 0.6064 | 0.6014 | 0.6054 |
| 10–19 | 12 949 | 0.6543 | 0.6641 | 0.6548 |
| 20–29 | 12 302 | 0.6926 | 0.6920 | 0.6912 |
| 30 or more | 18 216 | 0.7020 | 0.6953 | 0.7014 |

- For the first 20 searched moves, roughly half of a game (median 44 rows), **no model predicts better than a coin**.
- Everything the models know about the result sits in the last ~20 moves.

A coin-like score has two possible causes, and this table cannot tell them apart:

1. The early position really does not decide the game: two equal bots keep it balanced, and the result comes from later errors.
2. It does decide it, and none of these models can see how.

### The playout test

Measure what an early position is worth without any model: play it out many times.

- **Positions.** 100 `early` positions (k 0–19) and 50 `late` ones (k 30–44, the control: the models do predict there, so the method must show a spread there). One per test game, from data iterations 7 and 8 (played by it06), drawn with a fixed seed (`early_positions.py sample`).
- **Playouts** (`bot-tune playouts`, `SelfPlay.playout`): it06 at 10 000 nodes against itself, 24 playouts per arm.
  - The search ignores its seed, so each complete move is, with probability 0.1, a uniformly random complete move that does not lose at once. This noise, by both sides, is part of the definition: "worth" means "worth under this slightly noisy self-play".
  - Two arms, which differ only in the first move: the bot's own move (`BotFirst`), or one random move that does not lose at once, the same for all playouts of a position (`RandomFirst`).
- **Measures, per group** (`early_positions.py report`, 95% intervals by a bootstrap over positions, 2 000 resamples):
  - **tau**: the spread of the positions' true win rates (BotFirst arm). It is the standard deviation across positions after removing the playouts' own binomial noise: `var(w) − mean(w(1−w))/(n−1)`. With 24 playouts, a truly 50/50 position still scatters by about ±0.10, and tau removes that.
  - **First-move value**: the mean of `w(BotFirst) − w(RandomFirst)`, how much the bot's first move gains over a random safe one.
  - The correlation of A128's prediction with the BotFirst win rate (reported only).

### Decision rule (committed before the playouts)

- **Control.** The method counts only if the late group's tau has a lower 95% bound above 0.10. Otherwise every early verdict is "inconclusive".
- **Early positions**
  - **balanced** when the upper 95% bound of the early group's tau is at most 0.10. Then a typical early position is worth within about ±10 points of 50%.
  - **decided** when the lower bound is at least 0.10.
  - **inconclusive** otherwise.
- **Early first move**
  - **changes nothing** when the 95% interval of the early group's first-move value lies within ±0.05.
  - **matters** when its lower bound is above 0.05.
  - **inconclusive** otherwise.
- All of this holds for it06 at 10 000 nodes against itself, under the 0.1 noise. A stronger player, or a different noise, might give a different answer.

### Results of the playouts

Run on 2026-12-12 on prodesk1 (`claude-admin`, 3 cores, about 70 minutes, no pod): 150 positions × 2 arms × 24 playouts, 7 200 games. Raw outputs in `early/`: `positions.txt`, `playouts.csv`, `report.json`, `phases.json`, and the run script.

| | early (k 0–19) | late (k 30–44, control) |
|---|---|---|
| positions | 100 | 50 |
| mean win rate of the side to move (BotFirst) | 0.541 | 0.575 |
| **tau**: spread of the true win rates | **0.158** (0.117 to 0.188) | 0.357 (0.310 to 0.390) |
| playout noise for a 50/50 position (24 games) | ±0.102 | ±0.102 |
| positions at ≤ 30% or ≥ 70% (observed) | 27% | 82% |
| **first-move value**: BotFirst − RandomFirst | **+0.062** (+0.014 to +0.105) | +0.272 (+0.169 to +0.374) |
| A128's prediction against the win rate: correlation | 0.46 (0.18 to 0.63) | 0.58 (0.33 to 0.76) |
| A128's mean distance from 50% | 0.020 | 0.186 |

**Verdict by the rule:**

- **Control: passes.** Late positions spread widely, so the method can see a spread.
- **Early positions: decided.** Tau's lower bound, 0.117, is above 0.10.
- **Early first move: inconclusive.** Its interval lies above zero but reaches below +0.05.

**What it means for the question:**

- **The answer is no: early positions are not all alike.** Under the same bot with a little noise, a typical early position is worth 50% ± 16 points, and about a quarter of them are already at 30/70 or beyond. That is a real spread, half the size of the late one, not coin noise.
- **Early moves do change something.** The bot's own first move is worth about 6 points of win probability over a random safe move, and the interval excludes zero. Whether that is "a lot" is open: the rule's bar of 5 points sits inside the interval. Late in the game the same comparison gives 27 points, so an early move matters roughly a fifth as much as a late one.
- **So the coin-like log-loss early is a model limit, not a property of the game.**
  - A128 points in the right direction (correlation 0.46), but its predictions are far too timid: it moves 2 points from 50% where the real spread is 16.
  - An evaluation that knew each early position's true worth would score about 0.635 on these playouts, against about 0.692 for today's models. That figure is an estimate: the spread was shrunk to tau before computing it.
  - The early half of the game therefore holds learnable signal that today's features, the matrix and the training leave almost unused.
- **Caveats.**
  - "Worth" here is under noisy self-play (one random safe move in ten). The original games have no noise: after the 4 random moves they are a fixed function of the position. Their outcomes are therefore exactly as decided as the deterministic bot makes them, and the noisy version measures how robust a position's edge is.
  - A stronger player might widen or narrow the spread.
  - The random first move is one fixed safe move per position, not an average over all of them.
- **A possible next step** (not decided here): the early signal exists but is weak and drowned in noisy result labels. That points again at the brief's out-of-scope alternative: training on search scores or on playout values instead of game results. It would be its own experiment, with its own rule.
