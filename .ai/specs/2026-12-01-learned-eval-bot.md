# A self-taught bot: a learned evaluation in the search, trained by self-play

Extends: `docs/engine.md` ("The search", "The evaluation (E08)", "Measuring strength", "The bot catalogue"), `src/PaperSoccer/Eval.hs`, `src/PaperSoccer/Bot.hs` (`SearchEval`), `src/PaperSoccer/Ladder.hs` (`selfPlayPositions`, `fitWeights`), `tune/Main.hs`
Related:
- `.ai/specs/2026-11-30-tournament-and-search-access.md` (the tournament method, `bot-tune tournament`/`elo`, the catalogue groups);
- `.ai/specs/research/2026-11-30-bot-tournament/` (the reference Elo scale);
- `.ai/specs/2026-11-29-goal-access-bot.md` (`accessEval`, `goalAccess`).

Status: requirements confirmed by the owner (2026-12-01): decisions D1–D6, and Q1–Q7 resolved as proposed. Built as epics E29–E33 (#127–#131); the optional MLP stage is parked as E34 (#132). The result is in `.ai/specs/research/2026-12-learned-eval/README.md`.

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
- L2. Gate: candidate against champion, 50 fresh seeds × 2 colours, at the self-play budget, with `bot-tune tournament`. The candidate becomes champion at 55% or more. Otherwise the champion stays, and the next iteration adds data.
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
| Q3 | Python in the repo and CI | `learn/` with `requirements.txt` (numpy; torch only at the MLP stage). CI stays Haskell and web. The Haskell tests cover the model file and the features (I4), so a broken model fails there. |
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
