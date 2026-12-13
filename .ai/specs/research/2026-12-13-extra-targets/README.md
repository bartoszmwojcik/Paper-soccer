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
