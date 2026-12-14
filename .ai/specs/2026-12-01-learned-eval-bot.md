# A self-taught bot: a learned evaluation in the search, trained by self-play

Extends: `docs/engine.md` ("The search", "The evaluation (E08)", "Measuring strength", "The bot catalogue"), `src/PaperSoccer/Eval.hs`, `src/PaperSoccer/Bot.hs` (`SearchEval`), `src/PaperSoccer/Ladder.hs` (`selfPlayPositions`, `fitWeights`), `tune/Main.hs`
Related:
- `.ai/specs/2026-11-30-tournament-and-search-access.md` (the tournament method, `bot-tune tournament`/`elo`, the catalogue groups);
- `.ai/specs/research/2026-11-30-bot-tournament/` (the reference Elo scale);
- `.ai/specs/2026-11-29-goal-access-bot.md` (`accessEval`, `goalAccess`).

Status: requirements confirmed by the owner (2026-12-01): decisions D1–D6, and Q1–Q7 resolved as proposed. Built as epics E29–E33 (#127–#131). The result is in `.ai/specs/research/2026-12-learned-eval/README.md`. The MLP stage is epic E34 (#132): see [the E34 addendum](#-e34-addendum-the-mlp-bot-2026-12-05) at the end, which refines M4 and R6 for it.

## 📝 TLDR

The project gets a bot that **learns its evaluation by playing itself** and then enters the tournament against the existing bots. It is *path A*: the existing search (`Search`: negamax PVS, iterative deepening, TT, LMR, root trap filter) stays as it is. Only the leaf evaluation becomes a **learned model**, `LearnedEval`, playing as the id `search-learned:N`.

- **Model.** The model reads features the engine already computes (progress, reply quality, stuck risk, goal access of both goals) plus two new ones for the endgame, where both goals are sealed.
- **Training.** The model starts from zero weights and is trained in a loop: self-play, fit, gate against the previous version. Control matches against `search-access:200000`, `strong`'s twin `search:200000` and `ab-guard:4` run on held-out seeds.
- **Model sizes.** It is linear first (one weight set per goal-seal state). A small MLP follows only if the linear model stalls below the reference bots.
- **Where it runs.** Self-play runs in Haskell, training in Python. Bulk self-play goes to a RunPod pod within a fixed budget of **30 pod-hours in December 2026**. Development, training, gates and control matches run on prodesk1.

## 📝 Problem Statement

- Every evaluation in the project was designed by hand. The one exception is E08: `bot-tune fit` fitted the trap-aware weights once, from 11 956 positions of `search-hand:20000` self-play, and the gain was modest (25 of 40 against the hand weights).
- There is no loop in which a bot improves from its own games, and no way to tell how far a learned evaluation can go against `search-access`, the measured best (+243 Elo, tournament of 2026-11-30).
- The evaluations have known blind spots that are hard to fix by hand. The clearest is the endgame where both goals are sealed: nobody can score, the game ends when a side is stuck, and `accessEval` gives every such position the same −S/2 for the side to move. A game seen by the owner was lost by `search-access` to `strong` this way.
- Self-play needs many games, and prodesk1 has 4 cores and also serves the app on port 8090.

## 📝 Decisions (owner, 2026-12-01)

| # | Decision |
|---|---|
| D1 | **Path A**: a learned evaluation inside the existing search. AlphaZero-style policy/value networks with MCTS (path B) are out of scope. |
| D2 | The bot learns by **self-play from zero weights**. The features are designed by us; the weights come only from the bot's own games. No bootstrapping from games of other bots. |
| D3 | Self-play and inference are in Haskell (one feature implementation). Training is in Python. |
| D4 | **RunPod from the start**, budget **30 pod-hours in December 2026**. Pod choice: RTX 3090, 16 vCPU, 125 GB RAM, $0.50/h. Time is optimized over cost, and the vCPU count matters most. |
| D5 | One prodesk (prodesk1) for now. The tooling is written for N machines, so more prodesks are a configuration change. |
| D6 | This spec first; the backlog and the implementation follow separately. |

## 📝 Design

### Features (F)

- F1. `PaperSoccer.Features` computes one vector per position for the side to move. It is the only feature implementation: self-play writes it, `LearnedEval` reads it, and Python never recomputes it.

  | group | features | source |
  |---|---|---|
  | E08 | progress, centre, mobility, reply best, reply average, few replies, all own half, own-goal density, their-goal density | `Eval.features` (tempo becomes the bias, F3) |
  | goal access | k own, k attacked (0–3); d own, d attacked (pass distance, capped at 20, 0 when sealed) | `B.goalAccess 3` per goal, as `accessAfter` |
  | endgame (new) | space: free edges reachable from the ball over undrawn segments, capped at 255; space parity (space mod 2) | a new bitboard flood fill in `Bitboard` |

- F2. The seal state selects one of **four weight sets**: neither goal sealed, own sealed, attacked sealed, both sealed. The model is linear inside each state and piecewise across them. This lets the both-sealed endgame learn its own weights for space and parity instead of a constant.
- F3. Each weight set has a bias. Tempo is the bias of the "neither" set.
- F4. Cost. At most one `goalAccess` per open goal, as `accessEval`, plus one flood fill. Measured in M2 against `accessEval` per 200 000 nodes; the target is at most 1.5× its cost.

### Model and leaf score (M)

- M1. Linear model: P(side to move wins) = σ(w_s · x), with s the seal state.
- M2. The leaf score for the search is `round (1000 · w_s · x)`, clamped to ±100 000. It stays far from `winScore` (10⁶), so the search's mate scores keep their meaning. The search is negamax from the side to move, as for every `SearchEval`.
- M3. The model file is JSON: format version, feature names in order, the four weight sets, a training summary (iteration, data seeds, log-loss). The Haskell side rejects a file whose feature names differ from `PaperSoccer.Features`.
- M4. MLP stage (only after gate G4): one or two hidden layers of 32–64 units, ReLU, with the same input and the same file format with a `layers` field. The forward pass is written by hand in Haskell. Training uses PyTorch on CPU, or on the pod's GPU if it helps.

### Self-play data (S)

- S1. `bot-tune selfplay OUT --model FILE --nodes N --first S --seeds K [--random R]` plays games of the model against itself:
  - the seeded opening of `playGameRecord` (four passes), then R complete moves (default 2) chosen uniformly by seed from `Bot.completeMoves`, then the search at N nodes;
  - one row per position at the start of a complete move after the last random one: seed, ply, side to move, seal state, feature vector, the game result for the side to move (1, 0, or 0.5 when cut off at 300 moves);
  - games whose every move is a goal in one (degenerate openings) are dropped;
  - output is appended per game and the run resumes like `bot-tune tournament`.
- S2. The format is gzip CSV with a header naming the features. If M3 shows writing or reading to be a bottleneck, it changes to a binary format.
- S3. Seeds never overlap with earlier series:
  - training uses `100000 + 10000·i + j` for iteration i;
  - gates use `500000 + 1000·i + j`;
  - control matches use 3001–3030, never used before and never used for training.
- S4. Zero weights: the first iteration's leaf score is 0 everywhere. The bot then sees only the game's end within its horizon, and with the random opening moves its games are varied. This is the intended start (D2).

### Training (T)

- T1. `learn/train.py`, numpy only for the linear model. Logistic regression with cross-entropy and L2 on the positions of the last W iterations (W = 3), one fit per seal state. 10% of the games, by seed, are held out for log-loss.
- T2. Output: the next model JSON and a line in `learn/runs/<run>/log.csv` (iteration, games, positions per seal state, train and held-out log-loss, weight norms).
- T3. A run is reproducible from the repo: `learn/runs/<run>/` keeps every model, the seeds and the logs. Raw self-play data stays out of git (size). It lives on prodesk1 and the pod volume, and is regenerated from the model and seeds if needed.

### The loop, the gates and the control matches (L)

- L1. One iteration: self-play with the current champion, train, then a gate.
- L2. Gate: candidate against champion, 50 fresh seeds × 2 colours, at the self-play budget, with `bot-tune tournament`. The candidate becomes champion at 55% or more. Otherwise the champion stays, and the next iteration adds data. *Amended by the #199 addendum (G1–G6): the gate is set per run, and a run without the new keys keeps this gate.*
- L3. Control match, after every second accepted champion and at the end of every pod block:
  - the champion at 200 000 nodes against `search-access:200000`, `search:200000` and `ab-guard:4`;
  - seeds 3001–3030, both colours;
  - Elo with `bot-tune elo`, together with the committed tournament files, so the champion lands on the reference scale (`ab-guard:4` = 0).
- L4. Stop: three control matches in a row without a gain beyond the bootstrap interval, or the budget used.
- L5. `learn/loop.sh` runs the iterations. Machines are listed in a config file (host, cores). Self-play is split by seed across them, and results are pulled with `rsync`. With one machine it is the same loop.

### Integration (I)

- I1. `Bot.SearchEval` gains `LearnedEval Model`. Move order stays `evaluate`, as for every search level.
- I2. Ids:
  - `search-learned:N` is the search at N nodes with the **release model**. That model is compiled in from a generated module (`PaperSoccer.Learned.Release`, written by `learn/export.py`), so the server needs no files.
  - `bot-tune` also accepts `search-learned:N@FILE` for a model from a file. This form is used only in `bot-tune`, not by the server or `parseLevel`.
- I3. Catalogue: `search-learned:200000` enters the **experiment** group with its control Elo. Any move to classic or public is the owner's decision after the final tournament (Q1).
- I4. Tests:
  - the feature vector on fixed positions;
  - a model file round trip;
  - rejection of a mismatched feature list;
  - zero weights give score 0;
  - determinism at a fixed budget;
  - a legal complete move;
  - `selfplay` resume and seed ranges.

### RunPod (R)

- R1. Pod: RTX 3090, 16 vCPU (D4), in an EU region if that offer exists there, with a network volume of about 20 GB for data and models. The linear stage does not use the GPU. At block R0 a CPU-only pod with at least 16 vCPU is measured too, and taken instead if it is as fast and cheaper (Q5).
- R2. No build on the pod. `bot-tune` is built on prodesk1 (Ubuntu 24.04), statically linked if the pod image's libraries differ, and copied with the scripts and the model by `rsync`. The pod holds no repo checkout and no GitHub credential.
- R3. `learn/pod-block.sh HOURS` runs one block:
  1. create or start the pod;
  2. wait for SSH;
  3. copy the binary, scripts and model;
  4. run self-play on all cores, pulling results after each iteration;
  5. stop the pod.

  A dead-man switch on the pod stops it after HOURS + 15 min even if the controlling host loses contact.
- R4. Ledger: `learn/runpod-hours.csv` (block, start, end, pod type, $/h, hours), committed with the run. `pod-block.sh` refuses to start a block that would take the total past 30 h. The owner also tops the account up to about the budget, as a hard limit.
- R5. Credentials:
  - the RunPod API key lives only on the controlling host, in a file with mode 600, outside the repo;
  - pods are reached with a dedicated SSH key registered in the RunPod account;
  - the owner's passkey protects the web login and is not used by the tooling.
- R6. Budget plan:

  | block | hours | stage | purpose |
  |---|---|---|---|
  | R0 | 1 | measurement | the binary runs; games per hour on the pod against prodesk1 (M1) |
  | R1 | 1 | infrastructure | data for the sanity check (G3) |
  | R2–R5 | 4 × 5 | linear loop | self-play for several iterations each |
  | R6 | 4 | MLP or more linear | only after G4 |
  | reserve | 4 | any | reruns, failures, the final tournament if prodesk1 is too slow |

  After R0 the plan is recomputed from the measured speed. Done on 2026-12-02: the pod is the CPU-only `cpu3c-16-32`, and the current plan is in `.ai/specs/research/2026-12-learned-eval/README.md` ("The block plan, recomputed").

### Measurement (stage 1)

- M1. Games per hour on prodesk1 and on the pod at 2 000, 10 000 and 50 000 nodes, with zero weights and with the fitted E08 weights mapped to the model, using all cores. It sets N for self-play and the games per iteration, aiming at one iteration per night on prodesk1 or per hour on the pod.
- M2. Leaf cost: `LearnedEval` against `accessEval` and `TrapAware` per 200 000 nodes (F4).
- M3. Rows per game, file size per 1 000 games, and the time to load an iteration window in Python.

## 📝 Gates (owner decisions)

| # | After | Passes when | Owner decides |
|---|---|---|---|
| G1 | spec | accepted and merged | — |
| G2 | measurement | M1–M3 recorded | N, games per iteration, block plan |
| G3 | infrastructure | sanity check: a model trained on R1 data (self-play of the E08 weights mapped to the model) learns the known signs: own goal sealed is good, attacked goal sealed is bad. At 200 000 nodes it beats `ab-guard:4` in a control match. | start the loop from zero |
| G4 | linear loop | L4 stop reached | stop, or MLP stage |
| G5 | final tournament | champion measured | catalogue group (Q1) |

The sanity check of G3 uses the E08 weights only to test the pipeline. The bot of the loop still starts from zero (D2).

## 📝 Resolved questions (owner, 2026-12-01)

| # | Question | Answer |
|---|---|---|
| Q1 | What counts as success? | Primary: the final champion at least equal to `search:200000` (`strong`) on the reference scale. Stretch: above `search-access:200000`, which opens a discussion about a public level. Either way the research record is published. |
| Q2 | Hand-designed features or the raw board? | **Hand-designed features (F1).** The model learns how much each feature is worth, but it cannot discover a concept that no feature carries. The raw board (about 400 edges) needs a convolutional network and much more data, which is path B. The MLP stage may add a small raw part next to the features (the edges around the ball and the goal mouths). |
| Q3 | Python in the repo and CI | `learn/` with `requirements.txt` (numpy; torch only at the MLP stage). CI stays Haskell and web. The Haskell tests cover the model file and the features (I4), so a broken model fails there. Amended 2026-12-13 (owner): CI also runs `learn/test_*.py` with numpy only (the `learn` job), and a change of only docs and `learn/` tools skips the Haskell build (`SDLC.md`, CI routes). Torch stays out of CI. |
| Q4 | Which host controls the loop and holds the API key? | prodesk1 (`claude-admin`), so that a block runs overnight without the dev laptop. The key file gets mode 600 and is excluded from the read ACL that `bartek` has on `/home/claude-admin`. |
| Q5 | Pod type | RTX 3090 / 16 vCPU as decided (D4). A CPU-only pod is compared at R0 and used if faster per dollar. EU region if available. |
| Q6 | Exploration | 2 uniformly random complete moves after the seeded opening (S1). Raise to 4 if the gate games repeat. |
| Q7 | Self-play load on prodesk1 | Use 3 of 4 cores while the app runs, so the server keeps one core and the 1 s levels stay playable. Control matches play by counts and are not affected, except their time columns. |

## 📝 Acceptance

- `bot-tune selfplay` and `bot-tune` with `search-learned:N@FILE` exist, with the tests of I4.
- `learn/train.py`, `learn/export.py`, `learn/loop.sh` and `learn/pod-block.sh` reproduce a run from a config and seeds.
- The research record `.ai/specs/research/2026-12-learned-eval/`:
  - `README.md`: method, the measurement, every iteration, the control Elo curve, the final tournament and the answer to Q1;
  - the control and tournament CSVs;
  - `runpod-hours.csv`.
- `docs/engine.md` gets a section for this study, **E29** (epics E29–E33), with the catalogue row.
- RunPod use stays within 30 h, as the ledger shows.

## 📝 Risks

- **A linear ceiling.** E08 fitted a linear model and gained modestly. The seal-state split and the new endgame features are the bet. If the control curve flattens below `search:200000`, the MLP stage is the next step, and it may still not be enough. A negative result is still a result: the record says what the model learned.
- **Counts versus clock.** Control matches play by counts. A costlier leaf (F4) means fewer nodes per second under the 1 s server clock. A clock series is part of the final tournament.
- **Self-play cycles.** A champion may beat its predecessor and lose to an older one. The control matches on a fixed panel catch this. If they show it, gates also play the champion two iterations back.
- **A noisy gate.** 100 games at 55% accept some lucky candidates. The control matches are the real measure; the gate only keeps the loop moving.
- **The budget runs out in time, not hours.** If the infrastructure (phases 1 and 3) slips, December's pod-hours may stay partly unused. The plan is recomputed at G2. Unused hours are not a failure.
- **Pod interruptions.** Results are pulled after every iteration and the dead-man switch stops the pod, so an interruption costs at most one iteration.
- **Degenerate openings** are dropped as in the tournament (S1).

## 📋 Phasing

0. This spec (G1).
1. `PaperSoccer.Features`, the model file, `LearnedEval`, `search-learned:N@FILE`, `bot-tune selfplay`, with tests.
2. Measurement M1–M3 on prodesk1 and pod block R0 (G2).
3. `learn/train.py`, `export.py`, `loop.sh`, `pod-block.sh`. Sanity check with block R1 (G3).
4. The linear loop from zero weights: blocks R2–R5 and the control matches (G4).
5. Optional MLP stage: block R6.
6. Final tournament, research record, `docs/engine.md` E29, the catalogue entry (G5).

## 📝 E34 addendum: the MLP bot (2026-12-05)

Epic E34 (#132), task E34-S01-T01 (#162). Input: the brief's "Definition of Ready addendum (existing) — E34" and the owner's decisions D23–D29 (`.ai/specs/product-brief.md`, `.ai/specs/research/decisions/`). This section settles the choices the brief left to the spec. It refines M4 and R6. Everything above still holds for the linear models, and `it24` and G3 play exactly as before.

### What the owner decided (summary, not changed here)

- D25: two variants. **(a)** learns from zero by self-play (D2 holds for it). **(b)** starts from G3/E08, then continues by self-play (D2 does not hold for it).
- D23 / R17: a variant passes when, both by node count and on the 1 s clock, (1) it is first by Elo point estimate and no bot is significantly above it, and (2) its difference to G3 has a 95% interval that excludes zero.
- D24, D27–D29: a passing variant becomes public level 6, if it also wins 14 of 20 against `search-access` in the CI ordering gate. If both pass, the higher Elo on the clock wins. A failing variant joins the experiment group.
- **Since the brief:** #171 (2026-12-05, after D24 and D27) made G3 public level 5, `search-learned-g3`, with `search-access` as level 4. A level 6 now sits above G3, not directly above `search-access`. OQ4 asks how D27's gate reads now.
- D26: up to 19.35 pod-hours (the rest of the 30 h after 10.65 h used), each block approved before it starts.

### The network (N)

- N1. **Input: the same 15 features and the seal state.** The input vector is the 15 features of F1, raw, in `featureNames` order, then the seal state one-hot: neither, own, attacked, both. That makes 19 inputs. No new features.
- N2. **A linear part plus a hidden part.** The logit for the side to move is
  `z = (b_s + w_s · x) + net(x, s)`.
  The first term is the linear model of M1, with its four weight sets. `net` is the MLP. The leaf score stays `round (1000 · z)`, clamped to ±100 000 (M2).
  - Why both parts: a model whose network outputs 0 is exactly a linear model. So variant (a) starts at score 0 everywhere (S4), and variant (b) starts as G3 exactly (V2).
  - The network only has to learn what the linear model cannot.
- N3. **Size: one hidden layer of 64 ReLU units** (19 → 64 → 1), about 1 300 weights. That is within M4's "one or two layers of 32–64 units".
  - The data supports it: a window of W = 3 iterations holds about 600 000 rows.
  - The cost is small next to the features: about 1 300 multiply-adds per leaf, against a feature call of about 14 µs (M2). The measurement of N6 checks this.
  - Two layers of 32 (19 → 32 → 32 → 1) is the fallback, if the held-out log-loss of the first iterations shows that one layer underfits. The file format and the engine take either shape.
- N4. **The file: format 2, with a `layers` field.** Format 1 stays as it is, for linear models only, and a format 1 file with `layers` is still refused.

  ```json
  {"format": 2,
   "features": ["progress", ..., "space_parity"],
   "sets": {"neither": {"bias": b, "weights": [15]}, "own": ..., "attacked": ..., "both": ...},
   "layers": [
     {"weights": [[19 numbers], ... 64 rows], "bias": [64 numbers]},
     {"weights": [[64 numbers]], "bias": [1 number]}
   ],
   "training": {"iteration": i, "seeds": "...", "log_loss": l}}
  ```

  - `layers` lists the dense layers in order. A layer's `weights` has one row per output, and each row has one number per input.
  - The first layer takes the 19 inputs of N1. Each later layer takes the outputs of the one before.
  - ReLU follows every layer but the last. The last layer has exactly one output, with no activation.
  - The engine accepts one or two hidden layers of 1–256 units each. E34 trains only the sizes of N3.
- N5. **The engine refuses a file and names the reason** when:
  - the feature names differ (M3, as today);
  - the first layer does not have 19 inputs;
  - a layer's input count does not match the previous layer's output count;
  - a row has the wrong length, or `bias` has the wrong length;
  - the last layer has more than one output;
  - there are zero or more than two hidden layers;
  - a number is not finite.
- N6. **The forward pass is written by hand in Haskell (M4).** It uses unboxed vectors, is pure, and has no new package. It is checked against Python in two ways.
  - A fixed model file and a set of feature vectors are committed under `test/data/`. They come with the logits that the numpy forward pass of `learn/mlp.py` computes.
  - `cabal test` checks that the Haskell forward pass gives the same logits, within 1e-9. `learn/test_mlp.py` checks the numpy side.
  - CI stays Haskell and web (Q3): the fixture is plain data.
- N7. **Leaf cost (A06), before any E34 pod block.** `bot-tune leafcost` measures an MLP model as M2 did the linear one: one core, 200 000 nodes, the same 29 positions. Three rows are reported: the linear `LearnedEval` (`it24`), the MLP with random hidden weights, and its time per call. The research record states the expected nodes per second on the 1 s clock.
  - **Proposed threshold:** if an MLP search costs more than 1.5× the linear one per 200 000 nodes, the owner decides whether E34 goes on before the first pod block. This is the same bar as F4.
  - Whether a slow leaf stops E34 is the owner's call (OQ1).
- N8. **No raw part (spec Q2).** The network gets no edges of the board, so the only difference between the linear and the MLP models is capacity. That is the question A05 asks.
  - A raw part would also need a second feature implementation in the self-play rows (F1), which E34 does not need.
  - If both variants fail R17, the research record says so, and a raw part is a possible next study. It is out of scope here.

### Training (T, for the MLP)

- T4. `learn/train_mlp.py`, PyTorch on CPU. The pod is the CPU-only `cpu3c-16-32` (R0), and a network this small needs no GPU. `torch` joins `learn/requirements.txt` (Q3). Torch is never needed to build or test the app.
- T5. **The fit.**
  - Loss and data: cross-entropy on the same rows and the same window as T1 (W = 3), with the same 10% of games held out by seed hash.
  - Inputs are standardised inside the trainer, and the export folds the scaling into the first layer and the linear sets. So the file always takes raw features (N1).
  - The linear part keeps T1's L2 (10, on standardised weights). The hidden part gets a weight decay of 1e-4.
  - Optimiser: Adam, learning rate 1e-3, batches of 1 024, at most 30 epochs.
  - The epoch with the lowest held-out log-loss is the one written.
- T6. **Every fit starts from the variant's start model** (V1, V2), not from the champion. Then the model depends only on its window of data and its seed. This keeps T3's rule that a run can be rebuilt from the repo.
  - The linear part starts from the start model's sets (zero, or G3's).
  - The hidden layers start random from the fit's seed, in the trainer's standardised space. The output layer starts at 0.
  - The start model's own random hidden layer matters only for play at iteration 0, where its output layer of 0 makes the network add nothing. `learn/mlp.py start` writes the start models.
- T7. **Determinism.** One torch thread, `torch.manual_seed(iteration)`, and batches shuffled by that seed. Numbers are rounded to ten digits, as in T1. Training the same window twice must give the same bytes, and the first iteration of each variant checks this.
- T8. The log line keeps T2's columns, plus the epoch chosen and the norm of the hidden part.

### The two variants (V)

- V1. **Variant (a), from zero.** Its start model has every linear weight 0 and the output layer 0. The hidden layer gets random weights from seed 0, because ReLU units that all start equal never become different.
  - Its leaf score is 0 everywhere, as S4 asks.
  - `loop.py` checks that the start model scores 0 on the fixture positions before iteration 0.
- V2. **Variant (b), from G3's weights.** Its start model is G3's four linear sets, `learn/runs/g3-sanity/`, with the same random hidden layer as V1 and the output layer 0. So it plays exactly as G3 at iteration 0.
  - **Why the weights, not the games:** they reproduce from a committed file, with no data to regenerate. G3's own games of the E08 weights, R1, are not in git (T3). The first iteration's self-play is G3 playing itself, which is a G3 game set too.
  - The record names the source file and its checksum (E34-S03).
  - T5's L2 pulls the linear part towards 0, not towards G3. So variant (b) keeps G3's knowledge only through the data it plays and its start in each fit.
- V3. **Seeds (S3) never overlap.** The linear run used training seeds 100000–349999. The S3 formulas get a variant offset:

  | | training | gates | control |
  |---|---|---|---|
  | variant (a) | 1 000 000 + 10 000·i + j | 1 500 000 + 1 000·i + j | 3001–3030 |
  | variant (b) | 2 000 000 + 10 000·i + j | 2 500 000 + 1 000·i + j | 3001–3030 |

  - i < 40 and j < 10 000. The gate's j is below 1 000.
  - `train_mlp.py` refuses rows outside its variant's training range, as `train.py` refuses rows outside 100000–499999.
  - The control seeds stay 3001–3030, so the curves are on the same footing as the linear curve (L3).
- V4. **The loop (L) as in E32, with the settings it ended with.**
  - Self-play: 10 000 nodes, 5 000 games per iteration, **4 random moves** (the owner's 2026-12-04 decision for R5: more different games, no loss of strength).
  - Gate: 55% against the champion, and at least 50% against the champion before it.
  - Stop: L4, per variant.
- V5. **The control panel gets two bots** next to L3's `search-access:200000`, `search:200000` and `ab-guard:4`:
  - `search-learned-g3:200000` — R17 is judged against G3;
  - `ab-trap:4` — the blind spot E33 found.

  It is 300 games per control match, about 5 minutes on the pod. The Elo still comes from `bot-tune elo` with the committed tournament files, so it lies on the reference scale next to `it24` and G3.

### The pod plan within D26 (replaces R6's MLP row)

| block | where | hours | what |
|---|---|---|---|
| M0 | prodesk1 | 0 | leaf cost (N7); two iterations of each variant at 500 games, to test the tooling |
| A1 | pod | 2.5 | variant (a), iterations 0–11, control matches |
| B1 | pod | 2.5 | variant (b), iterations 0–11, control matches |
| A2 | pod | 2.5 | variant (a), iterations 12–23, only if L4 has not stopped it |
| B2 | pod | 2.5 | variant (b), the same |
| FT | pod | 7 | the final tournament by node count (J2) |
| grace | — | 1.5 | 15 minutes for each of the six blocks (R4) |
| reserve | — | 0.85 | reruns, failures |

- Together that is 19.35 h. Each block is approved by the owner before it starts (D26). `pod-block.sh` still refuses to pass 30 h (R4).
- **Time per iteration:** E32 measured about 10 minutes at 10 000 nodes on `cpu3c-16-32`, so 12 iterations take about 2 hours. N7 corrects this for the MLP leaf before A1 is asked for.
- **A2 and B2 are optional.** If L4 stops a variant earlier, its hours go to the reserve.
- **Order:** A1 runs before B1, so that a fault in the tooling is found on one variant first.

### The final tournament and R17 (J)

- J1. **Openings (A07).** E33's 47 openings resolve about ±42 Elo by node count and about ±46 on the clock, for the difference of two bots. Four seeded passes give only about 60 different openings, so the extra openings come from random moves, as in self-play.
  - The set: E33's 47 counted seeds (1001–1050, without the three degenerate ones), plus **150 new openings**.
  - A new opening is seeds **600001–600150**, then 2 random complete moves chosen by the seed (S1). No series has used these seeds.
  - `bot-tune tournament` gets `--random R` for this, played as in `selfplay`. A degenerate opening is left out, as before.
  - With about 197 openings the interval of a difference narrows to about ±21 Elo by node count. A real lead over G3 smaller than that may still fail R17, which is the risk A07 names.
- J2. **By node count: the full panel.** The panel is the eight bots of E33, plus the two variants at 200 000 nodes, from their files (`search-learned:200000@FILE`).
  - All 45 pairs are played on all openings, about 17 700 games.
  - E33's games on its 47 seeds are reused where the bots are unchanged, because the bots are deterministic. A replay check of three seeds guards this, as in E33.
  - About 15 100 games are left to play: every pair on the 150 new openings, and the pairs with a variant on E33's 47. At about 26 s per game per core (E33, `final/run.log`) that is about 7 h on a 16-vCPU pod (block FT), or about 1.5 days on prodesk1 with three processes. The owner picks one when FT is due (OQ2).
- J3. **On the 1 s clock: the top bots, after #154.** The clock panel is the two variants, G3, `it24`, `search-access` and `strong`, with `strong` as the anchor as in E33.
  - 100 openings: the first 53 new ones and E33's 47. That is 15 pairs × 200 games = 3 000 games, about 13 h on prodesk1 with three processes (48 s per game per core in E33).
  - It runs on prodesk1, the server's machine, so that 1 s means what it means for a player.
  - #154 (the hard limit per move) is merged, so the clock series measures the bots as the server will play them.
  - Clock games are not replayable, so all 15 pairs are played again. None of E33's clock games are reused: they were played before #154.
- J4. **The verdict** is read with `final/diff.py` on each measurement, from one resampling over openings:
  - (1) the variant is first by point estimate, and no other bot minus the variant has an interval above zero;
  - (2) the variant minus G3 has an interval above zero.
  - The record says which condition failed, if one does. D28 and D29 then place the variants. The CI gate (D27) is checked separately, in E34-S05.

### Questions for the owner (to confirm before E34-S02 starts)

Answered by the owner on 2026-12-05 and 2026-12-06: OQ1–OQ4 as proposed. The measured leaf cost (1.13–1.43×, research README "E34: the MLP leaf cost") is below OQ1's bar of 1.5×.

| # | Question | Proposal |
|---|---|---|
| OQ1 | Does a slow MLP leaf stop E34 before the pod blocks (A06)? | Stop and ask only if an MLP search costs more than 1.5× the linear one per 200 000 nodes (N7). Otherwise go on. |
| OQ2 | Does the final tournament by node count run on the pod (block FT, about 7 h, about $3.40) or on prodesk1 (about 1.5 days)? | The pod, if the hours allow when FT is due. Otherwise prodesk1. |
| OQ3 | Is the pod plan above the plan to approve block by block? | Yes. Each block is still asked for separately (D26). |
| OQ4 | D27 asks level 6 to win 70% against `search-access`, written when `search-access` was the top level. Since #171 the level below level 6 is G3 (level 5). Which pairs does the CI gate check? | Both: level 6 must win at least 14 of 20 against `search-access` (D27 as written), and more than half against `search-learned-g3`, its neighbour. That is the bar #171 set for G3 over `search-access`. 70% against G3 would be about 150 Elo, far beyond what R17 asks. |

### Backlog mapping

| story | this addendum |
|---|---|
| E34-S01 (#161) | N1–N7: format 2, the forward pass, the fixture, the leaf cost |
| E34-S02 (#163) | T4–T8, V1, V3–V5, blocks M0, A1 and A2 |
| E34-S03 (#164) | V2, blocks B1 and B2 |
| E34-S04 (#165) | J1–J4, block FT, `tournament --random` |
| E34-S05 (#166) | level 6 only after a pass and the gate of OQ4 |

## 📝 #199 addendum: a stricter gate (2026-12-11)

Issue #199 (owner, 2026-12-11). This addendum amends **L2** and adds an experiment. Everything else above holds. No release follows from it, and level 5 stays `it08` of `mlp-a`.

### Why

L2's gate is 100 games against the champion alone, at 55%. A candidate exactly as strong as the champion still passes about 18% of the time, and the record shows lucky passes:

- `mlp-a`: `it16` passed 57/100 against `it10`, yet its control match gave +298 [257, 350], against +412 [359, 467] for `it08`.
- `it18` beat `it16` 60–40 but lost to `it10` 46–54.
- `linear`: `it11` came out below `it05`.

Gate games also had no random moves. They started from the 4 seeded opening passes alone, about 60 different openings, so more seeds would repeat games.

### The gate (G)

- G1. **The gate is set at `init` and fixed for the run.** The config keys are `gate_seeds`, `gate_percent`, `gate_older`, `gate_older_percent` and `gate_random`. The options are `--gate-seeds`, `--gate-percent`, `--gate-older`, `--gate-older-percent` and `--gate-random`.
- G2. **Against the champion:** `gate_seeds` seeds, both colours, at least `gate_percent` of the points.
- G3. **Against older champions:** from the start of the run, the gate also plays the `gate_older` champions before the current one, the latest first. `start` counts as one while it is among them. The candidate needs at least `gate_older_percent` (default 50) against **each** of them, on the same seeds.
- G4. **Random moves:** gate games play `gate_random` random complete moves after the seeded opening (`bot-tune tournament --random`, as in J1). Control matches keep none.
- G5. **Old runs keep L2 unchanged.** A config without `gate_older` keeps today's rule: the older champion plays only once a control match has seen a cycle (`cycle_seen`), and the candidate needs 50% against it. A config without `gate_random` plays no random moves. So `linear`, `mlp-a` and `mlp-b` replay and resume unchanged. `gates.csv` keeps its header. Its `older` and `older_points` columns list every older champion and its points, joined by `;`, and an old file holds one or none.
- G6. **The defaults stay L2's** (50 seeds, 55%, the older champion after a cycle, no random moves) until the decision below makes the new gate the default.
  - **Decided 2026-12-11:** X3 held (stage 2's `it03` at +364; `it05` at +355, inside `it03`'s interval), so `init` now writes the gate under test. Runs made before keep their config. Record: research README, "#199: a stricter gate".

The gate under test is `--gate-seeds 200 --gate-percent 54 --gate-older 2 --gate-older-percent 50 --gate-random 2`. That means 400 games against the champion at 54%, and 400 against each of up to two older champions at 50%.

### The experiment (X)

- X1. **Stage 1, on prodesk1, no pod hours.** `learn/loop.sh replay learn/runs/mlp-a-strict --from learn/runs/mlp-a` plus the gate above.
  - The replay applies the new gate to `mlp-a`'s candidates `it00`–`it22` in order, at 10 000 nodes on variant (a)'s gate seeds.
  - It copies the models, plays no self-play and leaves `mlp-a`'s files untouched.
  - It control-matches `it10` (it never had one), and the replay's last champion when that is neither `it08` nor `it16`.
  - The champion sequence follows the new gate faithfully only up to the first gate decision that differs from `mlp-a`. After that, the candidates were trained on another champion's data, and stage 1 only ranks the existing models.
- X2. **Stage 2, one pod run of about 2.5 h,** only after the owner approves it.
  - Variant (a) on `mlp-a`'s training seeds, with the new gate: `loop.sh init … --model mlp --variant a` plus the gate options. The hours go in `learn/runpod-hours.csv`.
  - At about 12.5 min per iteration, that is about 12 iterations.
  - It must reproduce `mlp-a`'s `it00` self-play data and model byte for byte, because the champion, `start`, and the seeds are the same. This is checked, not assumed. A difference is recorded, and the comparison then rests on control matches only.
- X3. **The decision rule, fixed in advance.** The new gate becomes the default (G6) if both of these hold:
  - stage 2's best champion scores at least **+359** Elo in its control match (the lower end of `it08`'s interval; 5-bot panel, 200 000 nodes, seeds 3001–3030);
  - no later champion in that run falls below the interval of an earlier one.

  Otherwise L2's values stay the defaults. A run that stops promoting is an acceptable outcome, because the loop control-matches its last champion at the end.

**Non-goals:** a release or a change to level 5; changes to self-play opponents, labels, features, the network or the fit; SPRT or another adaptive gate; a second pod run.
