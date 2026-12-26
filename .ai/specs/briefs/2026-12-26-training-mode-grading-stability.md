# Training mode, step 1: are move grades stable between 200k and 1M nodes?

- Date: 2026-12-26
- Category: feature
- Priority signal: medium — the owner wants a chess.com-style training mode, and this cheap experiment can rule the idea out before any spec or compute work.
- Risk signal: low — offline research on CPU through `offload`, no pod hours. Nothing changes in the engine's play, the API or the UI.
- Routing: Next: om-auto-create-pr "Training mode step 1: measure how stable move grades are between 200k and 1M nodes on stored games — brief: .ai/specs/briefs/2026-12-26-training-mode-grading-stability.md"

## Problem

The owner wants a **training mode** like chess.com's game review and coach. Each move gets a verdict (best, good, inaccuracy, mistake, blunder, only move, brilliant), backed by the line the engine expects, both live during a game against a bot and while reviewing one's own finished games.

The engine already evaluates positions:

- the level-5 search (`search-learned-mlp`, `it08` MLP) gives a root score, and `sigmoid(score / 1000)` reads as a win chance;
- the solver (`solve`, `Search.hs`) proves wins and losses exactly;
- the threat check and `stuckTrap` are exact.

The weak spot is how noisy the evaluation is. Step 0 of the search-score labels (`.ai/specs/research/2026-12-13-search-score-step0/README.md`) found that even at 1 000 000 nodes, the level-5 search is about a coin on open early positions (correlation 0.08–0.12 with playout win rates once forced positions are removed). It sees forced results and is informative late (correlation 0.67).

Grades are differences between noisy win chances, so they may flip with depth and mislead the player. That would break the feature wherever it runs, in the browser or on a server. So the first step measures grade stability before any spec, compute plan or UI work.

Evidence of need is the owner's own wish. The product brief's A12 (players want to review games to improve) is still an assumption.

## Agreed direction

**Step 1 (this work): a grading-stability experiment, native, offline.**

- **Games.** About 30 stored games: human games from the saved entries (`--data-dir` `entries/`) first, self-play games if there are too few. Record which games were used, with sha256 sums.
- **Grader.** For every move of both sides, grade it by the rules under "Resolved unknowns". Use the level-5 search (`it08`) at **200 000** and at **1 000 000** nodes, with an empty transposition table per position, plus the solver and the threat check. Fixed node budgets make the results deterministic; report a checksum.
- **Compute.** Run through `offload` on prodesk1 or the home machines, CPU only, no pod. `learn/runpod-hours.csv` gains no rows.
- **Measures**, by phase. Early, middle and late are split by complete-move number or by goal state; the note fixes the split before the run.
  - the share of moves whose grade **flips** between the two budgets, counted over moves graded at either budget;
  - the share of moves that get **any grade at all**, i.e. not left ungraded by the "already lost" guard and not without a decisive score;
  - how often **only move** and **brilliant** appear, and how often the two budgets agree on them;
  - **CPU seconds per game** for a full review at each budget, both sides, including the ladder runs that "brilliant" needs. This decides whether mikrus could do the review after the game.
- **Decision rule, committed in the research note before the run.**
  - The grades **pass** if no more than about **20%** of graded moves flip between 200k and 1M nodes. The note fixes the exact number and whether it holds overall or per phase.
  - **Fail:** the grading design is changed before any spec. Options are wider bands, verdicts only from exact facts (forced wins and losses, missed wins, traps) in the noisy phases, or a grade only when both budgets agree.
  - **Pass:** the wasm feasibility test (step 2) follows, then the training-mode spec.

**Step 2 (later, only after a pass): a wasm feasibility test.** Can the existing Haskell engine, built with GHC's wasm backend, run in a browser Web Worker at a usable speed? Its scope must cover:

- **MLP weights:** they are read from a file today (`readModel` in `Learned.hs`), and a browser has no filesystem, so they must be embedded.
- **Clock:** the 1 s move limit uses `System.Timeout`, an `IORef` and `getMonotonicTime` on a `-threaded` runtime, which the wasm runtime may not support. The test needs a search that stops on a budget or a time limit without threads.
- **Deepening:** the search must hand a verdict and the line to JS after each iteration, so the live verdict can deepen while the player waits.
- **Benchmark:** use the real workload of step 1 (both sides, the ladder runs for "brilliant"), not a single 1 s search. Compare nodes per second with native, and the results with the native checksum, at fixed node budgets only, since timed runs differ.
- **ADR:** the PR or the spec that follows must amend ADR 0001 point 6. The browser would hold an *advisory* engine compiled from the same Haskell code, so there is still no third hand-written copy of the rules, R10 still covers it, and the server stays the only judge of legal moves. The frontend keeps no build step; only the `.wasm` file is built, by cabal and CI.

**Compute fallbacks, in order, if wasm fails:**

1. **prodesk1 as an analysis worker for mikrus.** The connection is **outbound** from prodesk1: it pulls jobs from mikrus and posts results back, so no home port is opened. Its limit is 4 cores, shared with `offload` and builds.
2. **A bigger mikrus plan.**
3. **Paid cloud analysis** (RunPod or similar): only if players ever ask for more depth.

**Rejected:**

- **A native helper app on the player's machine.** It needs three operating systems, code signing (about $99 a year for Apple plus a Windows certificate) and a localhost connection from the browser that runs into CORS and private-network rules. Its results can't be trusted. It also asks for a lot of trust ("is this a worm?"). wasm in the browser gives the same use of the player's hardware with none of this.
- **Players buying RunPod minutes**, with their own API key or minutes resold through easytools. A GPU does nothing for a CPU search, and pod start-up time doesn't fit live verdicts. A player's full-rights API key would be a credential liability. Reselling means invoices or VAT, refunds and terms of service, and the payment fees exceed the compute cost. There is also the risk of a pod left running against the owner's $15 hard limit.
- **Worded explanations from feature differences.** The MLP isn't linear, so such reasons can be wrong. The explanation is the line instead.
- **Build nothing.** Replay and own history already let a player look back at a game. But the owner wants the training mode, and step 1 is cheap. A failing result is a valid outcome that stops the work.

## Resolved unknowns

| Question | Answer (from the conversation) |
|----------|--------------------------------|
| Which evaluation | The level-5 search (`search-learned-mlp`, `it08`). Win chance = `sigmoid(score / 1000)`. Forced results come from the solver. A calibration of the scale against game results is allowed later. |
| Opening shows about 50% for many moves | Accepted by the owner. |
| Grade thresholds (drop in the mover's win chance, position before the move vs after it) | **best** ≤ 2% (or the top move), **good** < 5%, **inaccuracy** 5–10%, **mistake** 10–20%, **blunder** ≥ 20%, or a move that turns a position that isn't lost into a proven loss. Starting values, to be tuned. |
| Exact verdicts | **Missed win:** a proven win was available and the move gives it up. Always flagged, even early. **Already lost:** both positions are proven losses; no grade, the trainer says "holds out N fewer moves". |
| Only move / great | The best move, and every alternative drops ≥ 20%. |
| Brilliant | An only move that is hard to find, measured with the bot ladder: a weaker level or a smaller budget would not find it, e.g. "level 2 misses it; level 5 needs 200k nodes". Accepted by the owner. |
| A move cannot raise its own evaluation | Recorded: a jump after a move comes from the opponent's earlier mistake or from a shallower misjudgement. So "brilliant" is defined by being the only move and hard to find, not by a rise in the evaluation. |
| Live verdict | Shown at once, then deepened while the player waits. A deeper result may change it, and the change is marked. A solver proof makes it final. |
| Explanation | The line, the engine's expected continuation, drawn on the board as on chess.com. No worded explanations. |
| Where it appears | (a) A separate **training mode** game on the start screen, against any public level, with unlimited takebacks; a training game doesn't count anywhere. (b) A **trainer switch** in the replay of one's own games (own history, logged-in players). |
| Whose moves are graded | Both sides, live and in review. |
| Compute | Mikrus is too small for live analysis; whether it can do review after the game is measured in step 1. Order: wasm in the browser → prodesk1 as an outbound worker → a bigger mikrus → paid cloud later. |
| Order of work | Step 1 (this grading experiment) → step 2 (the wasm test, only after a pass) → the training-mode spec. |
| After step 1b (owner, 2026-12-26) | **Brilliant is dropped** from the first version (too rare and unstable in step 1b). **Early moves (the first 10 complete moves, k 0–9) get only exact verdicts**, as step 1b proposed: accepted. **The finer grade is shown with its depth as a colour:** the line that shows the evaluation and the icon of the move's verdict are coloured by the depth of the analysis behind them, from white (black in the dark theme) for a shallow result to green for a deep one, so a provisional grade is visibly provisional and firms up as the search deepens. |

## Non-goals

- No spec of the training mode yet, and no UI, API or engine change. Play, `docs/api.md` and the wire format stay as they are.
- No wasm build in this step.
- No pod hours. No calibration fit, and no tuning of the thresholds beyond reporting the measures.
- No worded explanations, and no feature-based explanation work.

## Affected areas (if known)

- **New research note:** `.ai/specs/research/2026-12-26-grading-stability/` (method, the decision rule committed before the run, results, how to reproduce).
- **Possibly a `bot-tune` subcommand**, next to `bot-tune score` (#217), that replays stored games and writes per-move grades at a given node budget. Offline tooling only.
- **Inputs:** the saved game entries (`--data-dir` `entries/`), `learn/runs/mlp-a/models/it08.json`, `Search.hs` (`solve`, the threat check), `Bot.hs` (the ladder levels).
