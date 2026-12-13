# Search-score labels for the learned evaluation (stage 1), then the full segment set as input (stage 2, later)

- Date: 2026-12-13
- Category: feature
- Priority signal: medium — the owner's goal is a stronger level 5; nothing user-facing changes until a model passes control matches.
- Risk signal: low — offline tooling, a research note and CPU time on prodesk1 and home machines via `offload`; no pod hours, no change to the engine's play, no release.
- Routing: Next: om-backlog .ai/specs/briefs/2026-12-13-search-score-labels.md

## Problem

The owner wants **more strength** from the learned evaluation (level 5, `it08`: MLP 19 → 64 → 1 on the 15 features of `docs/learned-features.md`). The owner's idea was to give the network the full position, every playable segment (~310) as 0/1. Two recent results say the bottleneck is the **labels**, not the inputs:

- **#204** (`.ai/specs/research/2026-12-11-node-matrix-offline-comparison/README.md`): node-matrix models were slightly ahead of the 15 features after one epoch, then overfitted (validation log-loss 0.631 → 0.683). About 300 inputs on about 11k train games, with game-result labels, learn the games, not the positions.
- **#205** (same README, "Follow-up: are early positions decided?"): early positions are genuinely decided (playout spread tau 0.158, 95% 0.117–0.188). Yet every model predicts about a coin there: A128 sits 0.02 from 50% on average, with a correlation of 0.46 against the playout win rate. One 0/1 label per game, shared by about 40 positions, carries too little signal.

So stage 1 replaces game-result labels with **search-score labels**, distilling a deeper search into the evaluation. Stage 2 adds the segment set only after that, on the new labels.

## Agreed direction

**Order: labels first, then edges.** Each stage carries its own decision rule, committed before its results, so every result is attributable to one change.

**Stage 1, step 0 — is the teacher sharper early? (gate, cheap)**
- Teacher: `it08` searching each position at **200 000** and at **1 000 000** nodes.
- Positions: #205's 150 playout positions with their measured win rates (`.ai/specs/research/2026-12-11-node-matrix-offline-comparison/early/positions.txt`, `playouts.csv`). At about 75 000 nodes/s per core, this costs about 7 + 35 core-minutes.
- Measure: for each depth, the correlation of `sigmoid(score / 1000)` with the playout win rate, and the mean distance from 50%. Report them for the early and late groups. The comparison is A128 (0.46 and 0.02 early).
- **Rule, committed before the run:** a depth passes when, on the early group, its correlation is above A128's and its mean distance from 50% is larger than A128's. Bulk labelling uses the **cheapest depth that passes**. If neither passes, stage 1 stops there. The record then names playout-result labels as the alternative (its own decision).

**Stage 1, labelling (only after a step-0 pass)**
- Positions: 100 000–150 000 from the **train games** of the replayed `mlp-a` window that trained `it08` (data iterations 6–8; replay as `bot-tune matrixrows`).
  - Duplicate games removed; #204's split by game: test = the loop's held-out tenth, validation = the next tenth, train = the rest.
  - Test and validation games need no teacher labels: they are scored against game results.
- Target: logit = root score / 1000, clipped at ±8. A forced win scores 1, a forced loss 0.
- The transposition table is cleared between positions, so labels are deterministic and reproducible.
- Compute: at most about 3 days of CPU on prodesk1 plus home machines via `offload`. The size comes from step 0's node rate at the chosen depth.

**Stage 1, models and the offline gate**
- Students, with today's MLP shape (64 and 128 hidden units) and `train_mlp.py`'s settings:
  - **S1**: pure search-score target;
  - **S2**: a 50/50 mix of search score and game result.
- Baselines:
  - **A**: today's 15-feature MLP, as in #204;
  - **A′**: game-result labels on the **same subsample** as the students, so a difference cannot come from data size;
  - **A-long**: A trained longer. A was still improving at epoch 30 in #204, so a gain must not just mean more fitting.
- **Calibration:** every model, the baselines included, gets one temperature (logit scale) fitted on validation before the test is scored. Search scores are minimax values over noisy leaves and may be overconfident; without this, a scale mismatch could reject a student that ranks positions better.
- **Gate:**
  - test log-loss against **game results**;
  - paired bootstrap over games (2 000 resamples);
  - the margin from #204's calibration: 0.0028, a third of the linear→MLP gap of 0.0085 ≈ 110 Elo;
  - AUC reported alongside.
- The exact rule (which difference must clear which bound) is written into the research note before any result.

**Stage 1, control matches (only after an offline pass)**
- The student loads in the engine unchanged: same model format.
- Short control matches on prodesk1: the L3 panel at 200 000 nodes, **fresh seeds**.
- Success: **+35 Elo or more** over `it08` (a third of the linear→MLP gap, by #204's rough exchange rate).
- A success leads to a separate decision on a release or a self-play run.

**Stage 2 (later, not in this work): the full segment set**
- The input would be:
  - the playable segments as a 0/1 bitmask (the engine already stores them as 4 bit planes in `Bitboard.hs`);
  - the ball as a one-hot;
  - `k`/`d` (goal access);
  - the 15 features kept, since the goal is strength and the features may stay.
- Candidate networks: a small CNN on the 9 × 11 grid (8 direction channels per point, plus ball and bounce planes), or an NNUE-style first layer updated incrementally, which keeps the leaf cheap.
- Trained on stage 1's search-score labels. It needs its own brief and decision rule.

**Rejected:**
- **Edges first, on game-result labels.** It would very likely repeat #204's overfitting, and a tie would be uninterpretable.
- **Labels and edges in one experiment.** A win or a loss could not be attributed.
- **A variable-length list of edge vectors** that shrinks as segments are drawn. It holds the same information as the bitmask, needs a set or sequence model, and costs far more per leaf. Today's whole leaf is about 18 µs.
- **Build nothing.** `it08` stays at zero cost. The owner wants strength, and #205 shows learnable signal left unused. A stop at step 0 or at the gate remains a valid outcome.

## Resolved unknowns

| Question | Answer (from the conversation) |
|----------|--------------------------------|
| Owner's goal | More strength. The 15 features may stay; edges are judged only by Elo they add. |
| Order | Labels first (stage 1), edges second (stage 2, later). |
| Teacher | `it08` at 200k and 1M nodes, tested in step 0; bulk uses the cheapest depth that passes. Note: level 5 plays at about 75k nodes (1 s, `Bot.hs`), so 200k is about 2.7× real play, not 20× (self-play uses 10k). |
| Step 0 | Yes, on #205's 150 playout positions, with the rule above committed before the run. |
| Calibration | Yes: a validation-fitted temperature for every model; AUC reported too. |
| Compute | At most about 3 days of CPU (prodesk1 plus `offload`), 100–150k labelled positions. No pod hours. |
| Label details | Logit = score / 1000, clipped at ±8; forced win or loss = 1/0; transposition table cleared per position. |
| Baselines | A, A′ (same subsample, game results), A-long (more epochs). |
| Success in play | +35 Elo or more over `it08` in control matches (L3 panel, 200k nodes, fresh seeds). |
| Tracker | No existing issue covers this (searched 2026-12-13). |

## Non-goals

- No segment-set input in stage 1. Stage 2 needs its own brief and decision.
- No change to the model file format, to `PaperSoccer.Features`, or to the engine's play. No release: level 5 stays `it08`.
- No pod hours, no new self-play loop run.
- No 8×8 work.

## Known limits (state them in the record)

- **Off-policy:** every game was chosen by the 15-feature bot.
- **The student inherits the teacher's strategic blind spots:** a deeper search fixes tactics, not `it08`'s evaluation.
- **Small leakage:** `it08` chose its epoch on the same held-out tenth used as test here.
- **Rough Elo:** the Elo exchange rate comes from one pair of models; it is an order of magnitude only.

## 📋 Phasing

1. **Phase 1 — step 0: teacher sharpness on #205's playout positions.** A `bot-tune` mode that scores given positions at a given node count. The rule is committed into a research note before the run, followed by results for 200k and 1M. Ends in pass (the chosen depth) or stop. Gates every later phase.
2. **Phase 2 — the labelling run.** A deterministic labelling mode over the replayed train games. The node rate is measured at the chosen depth and the subsample sized to at most about 3 days. The run goes through `offload`, with labels stored next to the replayed rows.
3. **Phase 3 — students and the offline gate.**
   - A `train_mlp.py` / `matrix_compare.py` option for soft targets and mixed targets, with tests in `learn/test_*.py`.
   - Temperature calibration and AUC.
   - Fits of S1, S2, A, A′ and A-long.
   - The gate rule committed before results, then the results.
4. **Phase 4 — control matches** (only after a Phase 3 pass). L3 panel at 200k nodes, fresh seeds, with +35 Elo as the bar. Results go in the research note.
5. **Later — stage 2: the segment set as input**, on the search-score labels. Its own brief and decision rule; not filed as work now.

## Affected areas (if known)

- `tune/Main.hs`, `src/PaperSoccer/SelfPlay.hs`: a scoring/labelling mode next to `matrixrows`.
- `learn/train_mlp.py`, `learn/matrix_compare.py`, `learn/test_*.py`: soft targets, temperature, AUC, the paired bootstrap.
- `.ai/specs/research/`: a new research note (rules first, then results).
- prodesk1 `claude-admin` and `offload`: the runs.
