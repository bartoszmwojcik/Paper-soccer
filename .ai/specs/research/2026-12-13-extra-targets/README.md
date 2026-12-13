# Extra targets: does predicting future goal access improve A's value output?

Step 3 of the follow-up of step 0 (`.ai/specs/research/2026-12-13-search-score-step0/README.md`, section "Follow-up: four cheap next steps", 3). Epic E45 (#228): tooling #235, this note #236.

The sections up to **Decision rule** were committed before any full run was started. **Results** is added after the runs.

## Question

A feature's *current* value is already an input; its *future* value is a target. The owner's rule of thumb ("minimise access to my own goal, keep access to the opponent's") becomes a set of training-only outputs: the same side's goal access a few moves later, the moves left, and the seal state later. They are fitted on the same hidden layer as the value, so they can only change what that layer learns. Only the value output is exported.

Does a model fitted with these extra targets predict game results better than the same model without them, on the same data and test games?

## Data

- **Games.** `mlp-a` data iterations 6–8 (`~/learn-e34/learn/runs/mlp-a/data/it06..it08`, the saved self-play rows), the window that trained the released `it08`: 13 816 games, 557 749 rows. No game is played or replayed.
- **Duplicates.** Identical games are kept once, under the lowest seed, before the split: **#204's games**. #204 compared every column but the seed *including the node matrix*, so its duplicates are identical in their moves. The saved rows hold no moves, and games that differ only in their moves can look identical in them; so the games kept are those of #204's cache, and every one of their rows must equal it (`extra.py prepare --check`). *(Corrected before any result: the first launch deduplicated on the saved columns only, kept 2 100 fewer rows, failed this check and stopped before any fit.)*
- **Split, by a hash of the seed, as #204.** Test: the loop's held-out tenth (`train.held_out`). Validation: the next tenth. Train: the rest. So the test games are #204's and #205's.
- **Order.** Within a game the rows must alternate sides (checked by `train_mlp.extra_targets` with the side column; any row that does not stops the run).

## Models

Both arms are `learn/train_mlp.py`'s fit (`train_mlp.fit`), with today's settings: the start `learn/runs/mlp-a/models/start.json` (linear part 0, one hidden layer of 64 units), its hidden layer drawn from `torch.manual_seed(8)` (it08's iteration), L2 10 on the standardised linear part, weight decay 1e-4 on the network's weights, Adam 1e-3, batches of 1024, 30 epochs, float64, one torch thread. Fitted on the train rows; **the epoch is chosen by the validation log-loss of the value output**, never by the test set or by the extra losses.

- **A (λ = 0):** today's fit. With λ = 0 the code path is exactly the one before this change (the files are byte for byte the same; `learn/test_train_mlp.py`).
- **A + extra targets (λ > 0):** a second output layer on the hidden layer predicts, per row:
  - for h = 2 and h = 6 complete moves later, the same side's `k_own`, `k_attacked` (0–3) and seal state (4 classes), each by cross-entropy. The same side's row h complete moves later is the row 2h on in the game (rows alternate sides). **Past the game's end the target is missing**: the row is left out of that loss, never filled in;
  - the moves left in the game (the rows after this one), standardised over the fitted rows, by squared error.
  - Loss = value cross-entropy + λ × the mean of these 7 losses (each a mean over the batch's rows that have the target) + the L2 term.
- **λ tried:** 0.1, 0.3, 1 and 3. Fixed now, before any run.
- The model files of every λ are format 2 files with the value output only (`model-L*.json`); `bot-tune` loads them unchanged (the ranking below scores with them).

## Measures

On the test games, for each λ:

1. **Test log-loss**, and its paired difference against A, `D(λ) = LL(λ) − LL(A)` per row, with a 95% interval from a bootstrap **over games** (2 000 resamples, every row of a drawn game; `matrix_compare.paired`). Negative is better.
2. **Log-loss by phase**: `early_positions.phases` (by the move's place counted from the start and from the end), and `D(λ)` on the early rows (k 0–19) with its interval.
3. **#205's early numbers**: on #205's 100 early and 50 late positions (`early/positions.txt` and `playouts.csv` of the #204 note), the correlation of the model's win probability with the playouts' win rate (the bot's-move arm) and the mean distance of the probability from 50%, with bootstrap intervals over positions; and, as step 0 reported them, the same on the early positions its search at 200 000 nodes did not prove forced (`score-200k.csv` of step 0). A128 had 0.46 and 0.020 on all 100 early positions, 0.026 and 0.014 on the 93 open ones.
4. **E43's ranking tau**: on the move-ranking note's 50 positions × 6 children (`positions.txt`, `playouts.csv` of `.ai/specs/research/2026-12-13-move-ranking/`), each model's static score of every child (`bot-tune score --static --arms 6`), and the mean Kendall tau-b against one half of the playouts, with the split-half ceiling, as #232 (`early_positions.ranking`). `it08`'s static and 200k scores of that note are included as the reference (0.043 and 0.095).
5. **The extra losses** on the validation rows at the chosen epoch, against what the targets' train frequencies give without the position (reported only, to show the heads learnt something).

## Decision rule

Committed before any full run.

- **λ\*** is the λ > 0 with the lowest **validation** log-loss of the value.
- **D = LL(λ\*) − LL(A)** on the test games, with its 95% bootstrap interval over games.
- **δ = 0.00283**: #204's margin, a third of the linear-to-MLP log-loss gap (about 35 Elo, an order of magnitude).

1. **Extra targets help** if the upper end of D's interval is below 0 and D ≤ −δ. Next step (a separate decision, not part of this PR): fit with extra targets on E44's data too, then control matches before anything could replace `it08`.
2. **Extra targets help, below the control-match margin** if the upper end is below 0 but D > −δ. The gain is real but too small to show in control matches alone; extra targets are worth keeping only as an addition to E44's data, not as a step of their own.
3. **Extra targets hurt** if the lower end of D's interval is above 0.
4. **No measurable effect** otherwise (the interval contains 0). Extra targets are not pursued on this data.

Everything else (the other λ, the phases, the early difference, #205's numbers, the ranking tau, the extra losses) is reported only and does not change the verdict. Four λ are tried and the best by validation is tested once; there is no correction for that.

## Known limits

- **Game-result labels.** The value is still fitted to results; the extra targets only shape the hidden layer. If the limit early is the signal in the results (step 0, #205), the extra targets can help only as far as the shared layer helps.
- **One window.** 13 816 games. More data is E44's question (A-more), run in parallel by a sibling task; the two can combine later.
- **Off-policy.** The targets come from it01's and it06's play, as the results do.
- **Small early sets.** #205's 100 positions and E43's 50 positions give wide intervals; they are reported only.

## Reproducing

On prodesk1 as `claude-admin`, in a job directory holding this folder's `extra.py` and `run.sh`, a copy of the repository's `learn/*.py` in `learn/`, `bot-tune` built from this commit, `start.json` and `it06.json` (`learn/runs/mlp-a/models/`), and the playouts and positions named above; torch from the venv of #204 (`~/node-matrix/venv`, built from the cached wheels of `learn/torch-wheels.sha256`). Run through `offload` on prodesk1 (`--where local`: the torch venv is only there), 3 cores:

```
./run.sh
```

No pod: `learn/runpod-hours.csv` gains no rows.

## Results

Run on 2026-12-13 through `offload` on prodesk1 (`--where local`, 3 cores; the torch venv is only there), 11 minutes in all: the five fits about 1–2 minutes each, three at a time, then the static scoring and the report. No pod: `learn/runpod-hours.csv` gains no rows. Raw outputs in this folder: `prepare.json`, `fit-L*.json` (with the validation curves), `score-L*.csv`, `report.json` (`extra.py report`), `run.log`. The first launch stopped at the data check before any fit (see Data); this is the second.

```
87084a553deacbcd3981ad74a26fc58d2fb58eac40a087d2fb4dab3fb0d375db  bot-tune (built from 2abef3f; no Haskell change on this branch)
6f2e21aa22f18bc8f0985bffa66783246319d51f55b765a79879f09854df0d15  start.json
b24b4d76b1473e11c1ea4f9486d74e6ca5a1cc76df16a9235c81151c5fa7053b  it06.json
284561fd1da07167ac8aacf02d27ac639d8b3d7de59dfa57d843cf9b4272a619  data.npz
f9068886135e58d483b913d1097bdaeb5c791429a42fb451925bb33392318402  model-L0.json
125fc0d8f7cecacdc2623e62e31154f8a970ae71e3d62f73915bea7cc9ed75d2  model-L0.1.json
f01eb20eb80684c46f012ffa35b76ce45e678c03f7a124ff84b0ac035bc9b054  model-L0.3.json
a50d2431ff81d1c7c04573103449307f46a5c0976f9d8e94acf9b149e55ed8e4  model-L1.json
0df27618d9b7093362d0f3954e15bdce79384166f1071245c8075cc8ccf32d8f  model-L3.json
4d95280d5bbd83d6648ba1d121204d2ad625930cb6132e9cba0d09b75b807bc8  report.json
```

The model files stay on prodesk1 (`~claude-admin/e45/out/`); `bot-tune` loaded all five unchanged to score the ranking children.

**Data.** 13 816 games, 85 duplicates dropped, 554 665 rows equal to #204's cache: 10 964 games to fit, 1 367 for validation, 1 400 for test. Every game's rows alternate sides. The targets 2 moves on exist for 91% of the rows, 6 moves on for 72%. (Deduplicated on the saved columns alone, 723 games would look identical.)

### The rule's measure

| model | epoch | validation | test | D = test − A (95%) |
|---|---|---|---|---|
| A (λ = 0) | 28 | 0.62770 | 0.63263 | — |
| **λ = 0.1** (λ\*) | 28 | **0.62846** | 0.63342 | **+0.00079 (+0.00047 to +0.00109)** |
| λ = 0.3 | 28 | 0.62874 | 0.63378 | +0.00115 (+0.00077 to +0.00151) |
| λ = 1 | 28 | 0.62983 | 0.63468 | +0.00204 (+0.00158 to +0.00253) |
| λ = 3 | 28 | 0.63054 | 0.63536 | +0.00273 (+0.00207 to +0.00339) |

- λ\* = 0.1 has the lowest validation log-loss among λ > 0, but it is still above A's.
- D = +0.00079, interval +0.00047 to +0.00109: the lower end is above 0.

**Verdict by the rule: extra targets hurt (rule 3).** On the `it08` window, fitting future goal access, the seal state later and the moves left on the shared hidden layer makes the value output slightly but reliably worse, and the more weight they get, the worse it is. Extra targets are not pursued; they are not combined with E44's data on this evidence.

A's test log-loss, 0.63263, is close to #204's A64 (0.63230, float32 with mirroring): the λ = 0 fit is today's model.

### Reported only

**By phase** (test log-loss; a coin is 0.6931):

| moves from the start | rows | A | λ 0.1 | λ 0.3 | λ 1 | λ 3 |
|---|---|---|---|---|---|---|
| 0–4 | 6 621 | 0.6916 | 0.6914 | 0.6918 | 0.6924 | 0.6924 |
| 5–9 | 6 523 | 0.6932 | 0.6934 | 0.6934 | 0.6932 | 0.6931 |
| 10–19 | 12 949 | 0.6921 | 0.6922 | 0.6926 | 0.6928 | 0.6930 |
| 20–29 | 12 302 | 0.6745 | 0.6748 | 0.6748 | 0.6757 | 0.6761 |
| 30–44 | 14 495 | 0.5808 | 0.5825 | 0.5832 | 0.5847 | 0.5858 |
| 45+ | 3 721 | 0.2779 | 0.2819 | 0.2829 | 0.2860 | 0.2902 |

- On the early rows (k 0–19), D is +0.00007 (−0.00024 to +0.00038) at λ 0.1 and +0.00030 to +0.00063 at larger λ: no gain early, a small loss at larger weights. Every model is within 0.002 of a coin there, as in #205.
- Most of the loss is late (k 30+) and near the end (the last move: 0.134 for A, 0.136 to 0.179 with extra targets). The shared layer spends capacity on the extra targets that the value used for the end of the game.

**#205's early numbers** (correlation with the playouts' win rate; mean distance from 50%):

| model | early, all 100 | early, 93 open | late, 50 |
|---|---|---|---|
| A128 (#205, step 0) | 0.46 / 0.020 | 0.026 / 0.014 | 0.58 / 0.186 |
| A (λ 0) | 0.43 / 0.017 | 0.051 / 0.013 | 0.58 / 0.178 |
| λ 0.1 | 0.41 / 0.020 | −0.032 / 0.015 | 0.56 / 0.175 |
| λ 0.3 | 0.37 / 0.018 | −0.069 / 0.014 | 0.55 / 0.175 |
| λ 1 | 0.37 / 0.015 | 0.020 / 0.013 | 0.56 / 0.170 |
| λ 3 | 0.36 / 0.013 | 0.094 / 0.012 | 0.57 / 0.174 |

The early correlation on all 100 comes from the 7 forced positions; on the 93 open ones every model is about a coin (intervals in `report.json` span roughly ±0.2). Extra targets do not move this.

**E43's ranking tau** (static scores of the 6 children of 50 early positions; mean tau-b against one half of the playouts; ceiling 0.238, 0.152 to 0.323):

| scorer | tau (95%) | ratio to the ceiling | bot's move ranked first |
|---|---|---|---|
| `it08` static (#232) | 0.043 (−0.043 to 0.128) | 0.18 | 13 |
| `it08` at 200 000 nodes (#232) | 0.095 (−0.002 to 0.181) | 0.40 | 15 |
| A (λ 0) | −0.029 (−0.104 to 0.050) | −0.12 | 16 |
| λ 0.1 | −0.010 (−0.087 to 0.066) | −0.04 | 17 |
| λ 0.3 | −0.022 (−0.109 to 0.060) | −0.09 | 17 |
| λ 1 | 0.000 (−0.073 to 0.078) | 0.00 | 17 |
| λ 3 | −0.016 (−0.092 to 0.058) | −0.07 | 17 |

- `it08`'s two rows reproduce #232's point estimates; the 200k interval differs slightly from #232's (0.008 to 0.180) because the bootstrap seeds follow the scorers' order.
- Every model fitted here ranks early children at about zero, `it08` included within its interval. Extra targets change nothing measurable.

**The heads learnt their targets** (validation losses at the chosen epoch; what the train frequencies give without the position):

| target | without the position | λ 0.1 | λ 3 |
|---|---|---|---|
| `k_own` 2 moves on | 0.434 | 0.217 | 0.195 |
| `k_attacked` 2 moves on | 0.481 | 0.264 | 0.242 |
| seal state 2 moves on | 0.345 | 0.138 | 0.127 |
| `k_own` 6 moves on | 0.513 | 0.358 | 0.345 |
| `k_attacked` 6 moves on | 0.567 | 0.417 | 0.403 |
| seal state 6 moves on | 0.409 | 0.258 | 0.250 |
| moves left (squared error, standard units) | 1.005 | 0.364 | 0.355 |

So the failure is not a head that learnt nothing: the hidden layer does learn to predict future goal access, about halving the uncertainty 2 moves on. That knowledge simply does not improve the value's predictions of the result, and the capacity it takes costs a little.

### Reading the result

- A likely reading (inference, not tested here): the future-access targets are largely predictable from today's features (the current `k` and `d` already say most of what `k` will be 2 moves later). Learning them adds little that the value could not already read, and the 64 shared units are then split between two jobs.
- This does not test the owner's strategy as play: the targets shape a representation, they do not change what the search optimises. A bot that used future access in its *search* would be a different experiment.
- E44 (A-more, run in parallel by a sibling task) tests the other cheap lever, more games; this note gives no reason to add extra targets to it.
