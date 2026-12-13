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

## Results

Not yet run.
