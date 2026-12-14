# A-more: model A on more of the games already on disk, then on other bots' positions

Step 2 of the follow-up of step 0 (`.ai/specs/research/2026-12-13-search-score-step0/README.md`, section "Follow-up: four cheap next steps", 2, and "Games of other bots, and `ab-retreat` as a control bot"). Epic E44 (#227): S01 (#233) refits A on many `mlp-a` iterations ("A-more"); S02 (#234) adds relabelled positions from other bots' games. Each part's decision rule is below, committed before its results.

## Question

`it08` (level 5) was trained on one window of self-play: data iterations 6–8, 13 816 games. Model A did not overfit in #204 (its validation loss was still falling at epoch 30), so the limit is the signal in the labels, not memorising. An early row's 0/1 result carries little signal (step 0's note: about a tenth of a clean label), and that noise falls with the square root of the number of games. The `mlp-a` run has 23 data iterations on disk, every row with its 15 features. So:

1. **S01.** Does A fitted on many more of those games ("A-more") predict the held-out games of `it08`'s window better than A fitted on that window alone, overall and early?
2. **S02.** Do positions from games of other bots, with labels that do not depend on who played them, add to A-more?

No self-play game is played and no pod is used: `learn/runpod-hours.csv` gains no rows.

## S01: A-more on self-play

### Data

- **Games.** `mlp-a`'s data iterations (`~/learn-e34/learn/runs/mlp-a/data/itNN/`, claude-admin on prodesk1; seeds 1 000 000 + 10 000 i + j). Each iteration was played by the champion of its time (`gates.csv`): iteration 0 by the start model, 1 by it00, 2–6 by it01, 7–8 by it06, 9–10 by it08, 11–16 by it10, 17–22 by it16.
- **The frame of #204.** The games of iterations 6–8 are exactly those of #204's cache (`~/node-matrix/out/cache.npz`: 13 816 games less 85 duplicates, 554 665 rows), with #204's split: 10 964 games to fit, 1 367 for validation, 1 400 for test. Every saved row of those games must equal the cache's row, else the run stops. (#204 removed duplicates by the replayed rows, node matrix included; removing them by the saved columns alone would drop 723 games, since games can agree in every saved column and differ in their moves. Keeping #204's games keeps the test set identical.)
- **The other iterations.** All their games are train rows. A game identical to an earlier one in every saved column but the seed is dropped: identical to a game of iterations 6–8 (any part), or to one of a lower seed. So no test or validation game enters training under another seed.
- **Three train sets**, the same validation and test rows for all:
  - `base`: the train rows of iterations 6–8 (#204's A: `it08`'s window);
  - `more6-22`: those plus every kept game of iterations 9–22 (champions it01 to it16, from `it08`'s window on);
  - `more3-22`: as `more6-22` plus iterations 3–5 (champion it01).
  Iterations 0–2 (the start model and it00, much weaker) are left out, as the follow-up section says.

### Fits

- Model A of #204, every setting the same (`matrix_compare.py fit … A`): the logit is a linear part per seal state plus one hidden layer (ReLU) over the standardised 15 features and the seal state one hot; Adam 1e-3, batches of 1024, weight decay 1e-4 on the network, L2 10 on the linear part, 30 epochs, the epoch with the lowest validation log-loss kept, mirroring on (for A every train row enters twice), float32, one torch thread, fixed seeds.
- Two sizes per train set: **64 units** (`it08`'s size: the rule is decided here) and 128 (reported only; #205's numbers are A128's).
- Code: `learn/a_more.py` (`cache`, `fit`, `report`; tests `learn/test_a_more.py`). Its fit is `matrix_compare.fit_net`'s model A on a chosen set of train rows; a test checks that both give the same logits. `fit --json` also writes the model in format 2 (`learn/mlp.py`), so `bot-tune score --static` can score children with it.
- `base` at 64 and 128 units is #204's A64 and A128 refitted: its test log-loss must match #204's report (0.63230 and 0.63209) within 0.0001, else the run stops.

### Measures

- **Test log-loss** per model, and the paired difference `LL(A-more) − LL(base)` at the same size, with a 95% interval from a bootstrap over test games (2 000 resamples, every row of a drawn game; `matrix_compare.paired`).
- **Early test log-loss**: the same on the test rows k 0–19 (the first 20 searched moves, #205's `early` group), with its own bootstrap.
- **Log-loss by phase** (`early_positions.py phases`): by k and by moves left, as #205's tables.
- **#205's early measures** (`early_positions.py report` on #205's 100 early and 50 late positions and their playouts, committed in `.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/`): the correlation of the model's probability with the BotFirst win rate, and its mean distance from 50%. A128 had 0.46 and 0.020 early.
- **E43's ranking tau** (`early_positions.py ranking` on E43's 50 positions × 6 children and their playouts, `.ai/specs/research/2026-12-13-move-ranking/`): each model's static score of the children (`bot-tune score --static --arms 6`, the games replayed with it06 at 10 000 nodes as in E43), its mean tau-b against one half of the playouts, and the ceiling. `it08`'s static tau was 0.043, the ceiling 0.238.

### Decision rule (S01)

Committed before the fits. At **64 units**:

- **The A-more fit** is whichever of `more3-22/64` and `more6-22/64` has the lower **validation** log-loss (the validation tenth of iterations 6–8). The test set never chooses.
- Let Δ = `LL(A-more) − LL(base/64)` on the test rows, with its 95% interval, and δ = 0.00283, #204's margin (a third of the linear-to-MLP gap, very roughly 35 Elo).
  1. **Better, worth control matches** if the interval lies below 0 and Δ ≤ −δ. The next step (a separate decision, not part of E44) is to export A-more and play the control matches.
  2. **Better, small** if the interval lies below 0 and Δ > −δ. Real but below the bar that justified #204's comparisons; control matches are not proposed on this alone.
  3. **No gain** if the interval contains 0.
  4. **Worse** if the interval lies above 0.
- **Early** (a second verdict, the same Δ on the early test rows k 0–19): **improves** if its interval lies below 0, **worse** if above, **no change** otherwise.
- Everything else is reported only: the 128-unit fits, the phases, #205's correlation and mean distance (100 positions), and the ranking tau (50 positions; its intervals are wide).
- Whatever the verdict, S02 runs, with the chosen A-more as its base: its question is separate.

## S02: other bots' positions

### Games

- **Which games.** The tournament files store each game's levels, seed, winner and length, not its moves. A game replays exactly from its levels and seed (`check.csv`'s replay test; the bots are deterministic at a fixed budget).
- **Sized down to round 1 of the 2026-11-30 tournament** (`.ai/specs/research/2026-11-30-bot-tournament/round1.csv`): 1 000 games among `strong`, `ab-phase:4`, `ab-access:4`, `ab-trap:4` and `ab-guard:4`, seeds 1001–1050, both colours. These are hand-made evaluations only (no learned bot), so their positions are the ones self-play does not reach. The tournament's think times put a replay at about 5.6 core-hours.
- **Not replayed** (the order asked for "a few hours of CPU"; the times are the files' own sums):
  - the rest of the 2026-11-30 files (round 2 4.4 h, control 3.4 h, gate 0.5 h): `search-access:200000` and more of the same bots;
  - E33's files (`.ai/specs/research/2026-12-learned-eval/final/`, about 15 h) and E34's (`e34/final/`, about 65 h by count, more by clock). Besides the cost, their `search-learned:200000` was the release model of its time (it24), not this build's, so those games would not replay under that id, and the `--timed` clock files are not reproducible at all. Their learned bots' games are also nearer self-play.
  - `ab-retreat:4` games (E47): not present when this note was written.
- **Replay check.** `bot-tune botrows` (#234, `PaperSoccer.SelfPlay.replayTournament`) replays each game as `bot-tune tournament` played it and compares the winner and the length with the stored row. **A mismatch stops the run.** A game decided in its first move (a degenerate opening: seeds 1001, 1008, 1015) gives no rows, as in self-play.
- **Positions.** One row per position where a bot made a complete move: the side to move, its seal state and 15 features, as a self-play row.

### Labels

- **The label is the search score**, never the game's result: `it08` (`learn/runs/mlp-a/models/it08.json`, level 5's model) searching at 10 000 nodes (the self-play budget) from the side to move, `p = sigmoid(score / 1000)`, exactly 1 or 0 when the search proves the result (`SelfPlay.scorePosition`, as `bot-tune score`).
- **Why not the results.** These bots range from 0 (`ab-guard:4`) to +181 Elo (`ab-phase:4`), so most results say who played. A few pairs are about equal (`strong` +107 against `ab-trap:4` +102), but using results for those alone would mix two kinds of label in one small set; the results are not used at all. `botrows` writes each row's result for reference only; `a_more.py` reads `p` and never the result (a test checks it).
- **Why the score, not playouts.** One learned-bot playout per position at 10 000 nodes costs about 100 times a score at the same budget; the replay already takes most of the hours.

### Fit and measures

- **Held out:** the games of seeds ending in 0 (1010, 1020, 1030, 1040, 1050: a tenth, both games of a seed together). Their rows are a second test, of the bot positions themselves (reported only).
- **The fit** `A-more+bots/64`: A at 64 units on the chosen A-more's train rows plus the bot rows of the other seeds, each row counting once; everything else as S01. The validation and test rows are S01's.
- **Measures:** those of S01 for `A-more+bots/64` against the chosen A-more, on the same test games; plus each model's cross-entropy against the labels on the held-out bot rows.

### Decision rule (S02)

Committed before the replay. Let Δ₂ = `LL(A-more+bots/64) − LL(A-more/64)` on S01's test rows, with its 95% interval (bootstrap over test games, 2 000 resamples), and δ as above.

1. **Adds, worth control matches** if the interval lies below 0 and Δ₂ ≤ −δ.
2. **Adds, small** if the interval lies below 0 and Δ₂ > −δ.
3. **No effect** if the interval contains 0: at this scale, relabelled positions of other bots do not change how A predicts self-play games.
4. **Hurts** if the interval lies above 0.
- **Early:** as S01, Δ₂ on the early test rows.
- Reported only: the held-out bot positions' cross-entropy (whether the fit learned those positions at all), the phases, #205's measures and the ranking tau.
- The test games are self-play, so this rule sees only what the bot positions transfer to self-play. A gain on the bot positions alone is reported, not a pass.

## Known limits

- **Off-policy, as #204 and #205.** The test games were played by it01 and it06; every model is judged on that play.
- **Older champions.** A-more's extra games come from champions both weaker (it01, iterations 3–5) and stronger (it08, it10, it16) than `it08`'s window. A gain or loss mixes "more data" with "other play"; the two A-more variants separate the weaker part only.
- **A small second source.** Round 1 gives about 40 000 positions against about 3.5 million self-play rows: about 1% of the train rows, each counting once. A null S02 says "not at this scale", not "never".
- **The teacher's labels.** `it08` at 10 000 nodes is itself the evaluation being improved, with a short search on top. Step 0 found the deeper teacher about a coin on open early positions. The bot rows teach the fit what that search thinks, which helps only where it knows more than the leaves.
- **Fixed settings.** Every fit uses #204's settings for A (30 epochs). With 7 times the rows, an epoch is 7 times as many steps; the right number of epochs may differ (E41's A-long asks that).

## Reproducing

On prodesk1 as `claude-admin`, through `offload`, in a job directory holding `learn/*.py` of this commit, `data/` (a copy of `mlp-a/data`), #204's `cache.npz`, the torch wheels of `~/.cache/ps-learn/torch` and `uv`; the scripts are in this folder:

```
python3 learn/a_more.py cache cache.npz base-cache.npz data                 # S01
python3 learn/a_more.py fit cache.npz 64 pred-base-64.npz --iterations 6-8 --json base-64.json
python3 learn/a_more.py fit cache.npz 64 pred-more3-22-64.npz --iterations 3-22 --json more3-22-64.json
python3 learn/a_more.py fit cache.npz 64 pred-more6-22-64.npz --iterations 6-22 --json more6-22-64.json   # and 128 units
bot-tune score score-<model>.csv --static --model <model>.json --positions positions.txt \
  --replay-model it06.json --replay-nodes 10000 --random 4 --arms 6                    # E43's positions
bot-tune botrows bots.csv round1.csv --model it08.json --nodes 10000 +RTS -N3          # S02
python3 learn/a_more.py cache cache-bots.npz base-cache.npz data --bots bots.csv
python3 learn/a_more.py extend cache-bots.npz pred-<model>.npz <model>.json pred-<model>-bots.npz   # S01's fits on the bot rows too
python3 learn/a_more.py fit cache-bots.npz 64 pred-<chosen>+bots-64.npz --iterations <chosen> --bots --json <chosen>+bots-64.json
python3 learn/a_more.py report cache-bots.npz pred-*.npz --early <#205 early/> --ranking <E43 folder> NAME=score-NAME.csv ... --json report.json
```

## Results: S01

Run on 2026-12-13/14 through `offload` on hp-g6 (a home machine; prodesk1 was busy), 3 cores, 1.9 hours for the cache, the six fits and the 300 × 6 static child scores (`s01.sh`). The report ran on prodesk1, one core, 20 seconds. No pod: `learn/runpod-hours.csv` gains no rows. Raw outputs in `s01/`: `report.json` (`a_more.py report`), `validation-curves.csv`, `cache.log`, the six models (`*.json`, format 2) and their static scores of E43's children (`score-*.csv`).

```
b5579b37d1ef6094d84ef7b1e8deedf1cb4089515a1e2d28adcf52abe74ee081  bot-tune (built from 3d60e86)
feead31bb460245cfd3032b3deb3f1d74a12c8eddf5e4e809f645623cee97116  base-cache.npz (#204's out/cache.npz)
b24b4d76b1473e11c1ea4f9486d74e6ca5a1cc76df16a9235c81151c5fa7053b  it06.json
980c9364f2d282774203f14a4349328998b3657e2c80ce2a5d85a7db163d484d  positions.txt (E43's)
bb4904215770c2e550f74f6e2993c394d8753612fb04beafd8a119fd7d913b60  base-64.json
d230e76de0bf0f6168653feaaa47b7378135df2d49c4835e145822b1d8d06c26  more3-22-64.json
0893664ce1e1d78ed8376488a3a35ff335c74376bf10443a7570905bfa36a65c  more6-22-64.json
0133bb9c52ba5e53e69aa5cda77224c7a9b4c70aa9586095c8ae71fcc276719d  base-128.json
b1bf5bee2d2289a5220239f364fcf009d0155aaa383d7dbf2d72d7e197036d67  more3-22-128.json
2f9281fe9e40aec61f785ea9ad44c7f83d8dfe7ab26f5ae803bd3c98cf387e54  more6-22-128.json
```

### The data

- Every saved row of the 13 816 − 85 games of iterations 6–8 equals #204's cache: 554 665 rows (186 391, 183 878, 184 396).
- The other iterations: 8 165 games dropped as identical to an earlier one (a BASE game or a lower seed), about 9% of each iteration. Train rows: `base` 442 150, `more6-22` 2 948 274 (6.7 times), `more3-22` 3 493 400 (7.9 times). Validation 55 904 rows (1 367 games), test 56 611 rows (1 400 games), the same for every fit.
- **The base check passes.** `base/64` and `base/128` give test log-loss 0.63230 and 0.63209, #204's A64 and A128 to five decimals, and #205's early correlation and mean distance for A128 again (0.462 and 0.020).

### The rule's measures (64 units)

| model | train rows | epoch kept | validation | test | early test (k 0–19) |
|---|---|---|---|---|---|
| `base/64` | 442 150 | 30 | 0.62746 | 0.63230 | 0.69226 |
| **`more3-22/64`** | 3 493 400 | 17 | **0.62610** | 0.63129 | 0.69213 |
| `more6-22/64` | 2 948 274 | 28 | 0.62621 | 0.63134 | 0.69219 |

| difference against `base/64` (test, per row) | estimate | 95% interval |
|---|---|---|
| **`more3-22/64`, all test rows** | **−0.00101** | **−0.00182 to −0.00022** |
| `more3-22/64`, early rows | −0.00013 | −0.00062 to +0.00038 |
| `more6-22/64`, all test rows | −0.00096 | −0.00197 to −0.00002 |
| `more6-22/64`, early rows | −0.00007 | −0.00078 to +0.00063 |

- The A-more fit is `more3-22/64`, the lower validation loss of the two (0.62610 against 0.62621).
- Its test difference has an interval wholly below 0, and its point estimate (−0.00101) is above −δ = −0.00283, about a third of the bar.
- Its early difference has an interval that contains 0.

**Verdict by the rule: better, small (rule 2); early: no change.** Seven to eight times the games make A predict the held-out games of `it08`'s window reliably better, but by about a third of #204's margin: very roughly 10–15 Elo by #204's exchange rate, too little to propose control matches on this alone. The whole gain is in the middle and late game; on the first 20 searched moves A-more is as close to a coin as before.

### Reported only

**128 units.** The same picture: `more3-22/128` −0.00097 (−0.00192 to −0.00005), `more6-22/128` −0.00101 (−0.00196 to −0.00014) against `base/128`; early −0.00012 and +0.00003, intervals across 0.

**Where the gain is** (test log-loss by searched move k, `report.json` → `phases`):

| k | rows | `base/64` | `more3-22/64` | `more6-22/64` |
|---|---|---|---|---|
| 0–4 | 6 621 | 0.6915 | 0.6926 | 0.6918 |
| 5–9 | 6 523 | 0.6933 | 0.6929 | 0.6933 |
| 10–19 | 12 949 | 0.6921 | 0.6915 | 0.6918 |
| 20–29 | 12 302 | 0.6735 | 0.6729 | 0.6733 |
| 30–44 | 14 495 | 0.5808 | 0.5785 | 0.5786 |
| 45 or later | 3 721 | 0.2762 | 0.2725 | 0.2714 |

**#205's playout positions** (the model's probability against the BotFirst win rate; 100 early, 50 late positions):

| model | early correlation | early mean distance from 50% | late correlation | late mean distance |
|---|---|---|---|---|
| `base/64` | 0.51 (0.24 to 0.67) | 0.018 | 0.58 | 0.185 |
| `more3-22/64` | **0.12** (−0.11 to 0.32) | 0.011 | 0.58 | 0.179 |
| `more6-22/64` | 0.34 (0.11 to 0.54) | 0.015 | 0.59 | 0.182 |
| `base/128` (#205's A128) | 0.46 (0.18 to 0.63) | 0.020 | 0.58 | 0.186 |
| `more3-22/128` | 0.30 (0.12 to 0.46) | 0.014 | 0.59 | 0.180 |
| `more6-22/128` | 0.36 (0.13 to 0.53) | 0.015 | 0.60 | 0.183 |

- Early, every A-more fit tracks the playouts' win rates **less** than its base, and moves **less** far from 50%. `more3-22/64`, the rule's A-more, drops from 0.51 to 0.12. The late positions do not change.
- A likely reading (not tested): the extra games come from other champions, whose early positions are worth other amounts under their play. Averaged over them, the early signal of `it08`'s window (which #205's playouts measure, with it06) is diluted. Older, weaker champions (iterations 3–5) dilute it most. This fits the early log-loss table: no gain at k 0–9, a little at 10–19.

**E43's ranking tau** (static scores of the 6 children of 50 early positions, mean tau-b against one half of the playouts; ceiling 0.238, 0.152 to 0.323):

| model | tau | 95% interval | ratio to the ceiling |
|---|---|---|---|
| `it08` (E43) | 0.043 | −0.043 to 0.128 | 0.18 |
| `base/64` | 0.021 | −0.059 to 0.095 | 0.09 |
| `more3-22/64` | −0.022 | −0.098 to 0.056 | −0.09 |
| `more6-22/64` | 0.014 | −0.082 to 0.109 | 0.06 |
| `base/128` | 0.019 | −0.064 to 0.104 | 0.08 |
| `more3-22/128` | 0.019 | −0.064 to 0.112 | 0.08 |
| `more6-22/128` | 0.047 | −0.042 to 0.133 | 0.20 |

- No model orders early children better than chance; all intervals contain 0, and none comes near the ceiling. More data does not close E43's ranking gap.

**The epochs.** `more3-22/64` kept epoch 17 and `more6-22/64` epoch 28 (`validation-curves.csv`): with 8 times the rows per epoch, the validation loss bottoms out earlier. After one epoch `more3-22/64` is at 0.6286; `base/64` needs 14 epochs to get there and ends at 0.6275 after 30.

### What S01 means

- More of the same self-play is a real but small lever: about a third of #204's bar, so a gain worth perhaps 10–15 Elo, all of it after the opening.
- It does not help where step 0 and E43 found the weakness, the early game: early log-loss, the playouts' early win rates and the early move ranking stay at chance, and the early correlation even gets worse.
- So the early weakness is not a lack of games of the same kind. Results of 0/1 self-play games carry too little early signal, however many games there are; other targets (E45) or other labels (E40–E42) are the levers there.

## Results: S02

Run on 2026-12-13/14. The replay (`replay.sh`) went through `offload` on hp-g6, 4 cores, 1.9 hours. The cache, the fit and the static scores (`s02.sh`) went through `offload`, which kept them on prodesk1 (it had room by then), 1 core, 30 minutes. The report ran on prodesk1, one core. No pod: `learn/runpod-hours.csv` gains no rows. Raw outputs in `s02/`: `bots.csv.gz` (the labelled positions), `replay.log` (one line per game), `report.json` (both parts' measures on the cache with the bot rows), `cache-bots.log`, `validation-curve.csv`, the model (`more3-22+bots-64.json`) and its static child scores.

```
b5579b37d1ef6094d84ef7b1e8deedf1cb4089515a1e2d28adcf52abe74ee081  bot-tune (built from 3d60e86)
ea444d71d3941fce25bd5b332422ef1d58520a403c8d546c6dfe2347d6ad284a  it08.json (the labels)
19e68a5757f91f0c3498a26fe70fbe8acaae891cbb47be5c794da1777a276063  round1.csv
9d55abcf18b7af33f22373487b64e2b914e9b30b77f8c3af3a44e246ba7566e2  bots.csv (s02/bots.csv.gz unpacked)
9ecc6cbc8918c998c080a1589342ed9162eb9525655b77504d9c0f83507d5ac8  more3-22+bots-64.json
7457706d46ca4aa8fc227675b76eac1eb81f7ee02eafa226309a6456e9777d0b  score-more3-22+bots-64.csv
```

### The replay

- **All 1 000 games replayed as stored**: the same winner and the same length, no mismatch (`done: 1000 games replayed, every one as stored`).
- 60 games of the three degenerate seeds gave no rows. The other 940 gave **43 816 positions**: 39 152 for training, 4 664 held out (seeds 1010–1050 in steps of 10). With them the A-more train set grows by 1.1%.
- The labels: `it08` at 10 000 nodes proves the result in 2 527 positions (6%). Its mean distance from 50% is 0.171, and its side (above or below 50%) agrees with the game's result in 66% of the decided positions. The results themselves were not used.

### The rule's measures (64 units)

| model | train rows | epoch kept | validation | test | early test | held-out bot rows (cross-entropy against the labels) |
|---|---|---|---|---|---|---|
| `base/64` | 442 150 | 30 | 0.62746 | 0.63230 | 0.69226 | 0.55918 |
| `more3-22/64` (A-more) | 3 493 400 | 17 | 0.62610 | 0.63129 | 0.69213 | 0.55855 |
| `more3-22+bots/64` | 3 532 552 | 28 | 0.62607 | 0.63133 | 0.69205 | 0.55697 |

| difference `more3-22+bots/64 − more3-22/64` | estimate | 95% interval |
|---|---|---|
| **all test rows** | **+0.00004** | **−0.00036 to +0.00045** |
| early test rows (k 0–19) | −0.00008 | −0.00037 to +0.00019 |
| held-out bot rows (reported only) | −0.00158 | −0.00220 to −0.00100 |

**Verdict by the rule: no effect (rule 3); early: no change.** At this scale, positions of the hand-made bots' games, relabelled by `it08`'s search, do not change how A predicts self-play games: the test difference is +0.00004, within ±0.0005.

### Reported only

- **The fit did learn the bot positions.** On the held-out bot games its cross-entropy against the labels falls by 0.0016 (interval −0.0022 to −0.0010), more than the self-play gain of A-more over `base` (0.0010). What is learned there does not transfer to the self-play test.
- **#205's playout positions:** early correlation 0.33 (0.06 to 0.55) and mean distance 0.012, against A-more's 0.12 and 0.011 and `base/64`'s 0.51 and 0.018. Late 0.59 and 0.180, unchanged.
- **E43's ranking tau:** 0.065 (−0.006 to 0.135), 0.27 of the ceiling, against A-more's −0.022 and `it08`'s 0.043. That is the highest of every model here, but its interval still contains 0, and from 50 positions a rise of 0.09 is within the noise.
- **By phase** (test log-loss, k 0–4 / 5–9 / 10–19 / 20–29 / 30–44 / 45+): 0.6919 / 0.6930 / 0.6917 / 0.6732 / 0.5788 / 0.2716, within ±0.0007 of A-more everywhere.

### What S02 means

- Other bots' positions, labelled independently of who played, are learnable: the fit improves on held-out positions of that kind. But at 1% of the rows they leave the self-play test unchanged.
- The early hints (#205's correlation back from 0.12 to 0.33; the best ranking tau so far) point the right way, but none is outside its noise, and the rule does not count them.
- A larger dose (more tournament games, or weighting the bot rows) is a separate experiment with its own rule. The replay cost is the limit: about 7.6 core-hours for these 43 816 positions (0.6 core-seconds each) at these bots' speed.

## Verdicts

- **S01 (#233): better, small; early no change.** A on iterations 3–22 predicts `it08`'s held-out games better than A on 6–8, by −0.00101 (−0.00182 to −0.00022): about a third of #204's margin, all of it after the opening. Control matches are not proposed on this alone. Early, more self-play does not help, and the playouts' early correlation drops.
- **S02 (#234): no effect; early no change.** Adding 43 816 positions from round 1 of the 2026-11-30 tournament, labelled by `it08` at 10 000 nodes, changes the test log-loss by +0.00004 (−0.00036 to +0.00045).
- For the early game, neither more games nor other bots' positions help. The levers left are other targets (E45) and other labels (E40–E42), not more data.
