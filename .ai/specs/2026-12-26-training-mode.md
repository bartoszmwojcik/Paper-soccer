# Training mode: move grades and the engine's line, in the browser

Extends: `.ai/specs/2026-12-25-own-game-history.md` (its replay of an own game gains a trainer switch)

## 📝 TLDR

Players who want to get better at paper soccer get no feedback today: replay shows what happened, never whether a move was good. The proposal adds a **training mode** like chess.com's game review. Each complete move gets a verdict (best, good, inaccuracy, mistake, blunder, missed win, only move), the win chance and the line the engine expects, drawn on the board. It works in two places:

- **after the fact**, through a **trainer switch** in the replay of one's own saved games (phases 1–2);
- **live**, in a **training game** against any public level, with unlimited takebacks (phase 3, gated separately).

The analysis runs in the player's browser: the server's engine compiled to wasm, in a Web Worker (ADR 0002). The server keeps judging legal moves and does no analysis. The grading is step 1b's scheme, which was measured stable enough (`.ai/specs/research/2026-12-26-grading-stability-1b/`). The wasm engine was measured identical to native (`.ai/specs/research/2026-12-26-wasm-feasibility/`).

## 📝 Problem Statement

- **The need is the owner's.** They asked for a chess.com-style review and coach (brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`). The product brief's A12 (players want to review games to improve) is still an assumption: no outside player has asked for it.
- **Today:** the result screen and the own history replay a game move by move (D14–D16, R19). Nothing says which move lost the game, or what was better.
- **Why now:** the two risks that could have killed the idea are measured.
  - **Noisy grades:** under scheme 1b, a move's class (fine / inaccuracy / mistake or worse) holds from 200 000 to 1 000 000 nodes for 87–95% of graded moves in the middle and late game. The early game is a coin, so it gets only exact verdicts.
  - **Compute:** mikrus is too small for analysis. The engine built for wasm gives native results byte for byte. On one desktop core it runs at 0.54 of native on the search and 0.31 on the full grading workload, in a Worker that keeps the page responsive.

## 📝 Proposed Solution

### What the player gets

1. **A verdict per complete move**, from scheme 2 (`PaperSoccer.Grading.Scheme2`, #400; scheme 1b until 2026-12-28; default thresholds, the compiled-in it08 model `Learned.Mlp.releaseModel`):

   | Verdict | Rule (drop in the mover's win chance, after the engine's move vs after the played move, never below 0; #400) | Icon |
   |---|---|---|
   | best | ≤ 2% (the search's own move: 0) | ✓ |
   | only move | best, and every alternative drops ≥ 20% | ! |
   | good | < 5% | ○ |
   | inaccuracy | 5–10% | ?! |
   | mistake | 10–20% | ? |
   | blunder | ≥ 20%, or a position that is not lost becomes a proven loss | ?? |
   | missed win | a proven win was available and the move gives it up (rechecked at the full budget) | ✗ |
   | already lost | both positions are proven losses, or both moves (the played one and the engine's) lead to proven losses: no grade | — |
   | no choice | the mover had one complete move: no grade | — |

   - **Like with like (#400, 2026-12-28).** Under scheme 1b the drop was the chance before the move minus the chance after it: two separate searches, which in a position with very many moves could reach very different depths (depth 1 before, 5 after), so the drop measured the deeper search's correction rather than the move, and the search's own move was best without its result ever being looked at. Scheme 2 evaluates the position after the engine's move at the same rung and compares the two results. A proven win before the move or after the engine's move that the move gives up is a missed win (with 1b's recheck). The only-move test is unchanged: the search's own chance before the move against its best alternative, both root searches of the same position; it runs for the engine's own move only. The grading stability run is `.ai/specs/research/2026-12-28-grading-stability-2/`.
   - **Brilliant is not in v1** (owner, 2026-12-26). It was too rare and too unstable in step 1b. The grader is called with no ladder rungs, so it never runs the weaker bots.
   - **The first 10 complete moves (k 0–9) get only exact verdicts:** a proven missed win, or a move into a proven loss. Any other early move shows "—" (owner, 2026-12-26, as step 1b proposed).
2. **The win chance of the player** (the seat of the account in a review, the human in a training game), as `sigmoid(score / 1000)` for the position on the board. It is shown as a bar beside the board and as a number, and reads 100% or 0% when the position is proven. It comes from the same per-position evaluation as the grades. The last-move box's "a → b" are the player's chance after the better of the two moves (the played one and the engine's) and after the played move, at the verdict's rung (#400), so the numbers match the grade: a best move never stands beside a visible drop. The bar before a move can still be too optimistic and fall after a good move; correcting the live position is out of scope.
3. **The line:** the move the engine prefers in the position on the board and up to 4 replies, drawn as dashed passes. It is the search's principal variation (see Architecture). A position with one complete move, or with a move that wins at once, has no search and shows only that move.
4. **The depth behind each verdict, as colour** (owner, 2026-12-26). The evaluation bar and the verdict icon are tinted from the paper colour (white in the light theme, black in the dark one) to green as the analysis deepens, so a shallow verdict is visibly provisional and firms up while the player waits. Colour is never the only signal: a label (`20k` / `200k` / `1M` / `✓ dowód`) carries the same information, also for screen readers.

### Analysis ladder

Every position is evaluated at a fixed ladder of node budgets: **20 000 → 200 000 → 1 000 000**. Each rung is an independent, deterministic evaluation with an empty table, exactly as in step 1b, so every result equals the native grader's. A move's verdict at a rung combines the evaluations of the position before and after it at that rung and, for a move that is not the engine's, of the position after the engine's move at that rung (#400: the engine's move can change between rungs, so it is cached by its position), plus the alternatives search and the missed-win recheck at the same budget. A suggested move that ends the game needs no search (100% / 0%). The page also evaluates, last in the queue and at most at the move's own target rung, the position after the green move it draws (the first move of the deepest line of the position before) when the verdicts used another line, so the bar under a better move always gets a result. The display shows the deepest rung finished.

- **Work is queued per position, breadth first.** All queued positions get 20k, then 200k, then 1M. In a training game the human's move comes first.
- **Early moves at 20k only** (owner, 2026-12-28, issue #389). A move among the first 10 (k 0–9) shows only an exact verdict, so on its own it is analysed at 20k only: the bar and the proposal work on every position. It goes on to 200k and 1M only on demand: in a review, when it is the move on the board or is clicked (the device cap as for any move); in a training game, the position on the board (the live position, an evaluation only) climbs the whole ladder up to the device cap, so the bar and the proposal keep deepening while the player thinks. Once the game moves on, a position no longer live starts no further rung; the one in flight finishes. Position 10 (before move k = 10) still climbs the whole ladder, because that move's verdict needs it. The progress counts at each rung only the moves due at it (an early move at 20k alone, also when it is opened), and a rung no move is due at is skipped. Trade-off: an early proof that only appears at 200k or 1M is missed unless that move is opened, or its position was analysed that deep while live. Finished rungs are cached in the page by (position, budget), so nothing is computed twice and a Worker restart loses only the rung in flight.
- **Cancelling** (terminating and restarting the Worker, about 40 ms) happens only on a takeback, on leaving the screen, or on the device cap below. A pass that bounces does not cancel anything: positions are enqueued only at complete-move boundaries.
- **A proof is final for the verdict.** When the solver proves the position before or after a move, the verdict is exact and its deeper rungs are skipped. A proof found at any rung holds at every rung: the position takes it on all rungs, and the moves next to it that were graded without it are graded again (a move from a position proven lost is "already lost", never a blunder, even when the proof came from a deeper rung run for the neighbouring move). In a position proven lost the trainer proposes no move and shows no "Lepszy był". The only-move mark stays as computed at the deepest rung that ran (it uses the search's chances, not the proof).
- **Device cap.** If a position's 20k rung takes longer than 2 s, the device is treated as slow and the ladder stops at 200k there. This is the per-device budget that ADR 0002 asks the spec for. Its numbers are tunable.
- **Review** grades the whole game at 20k first, which is fast, then at 200k, then at 1M, in game order each time (owner, 2026-12-27; it stopped at 200k before). After the 20k pass, the move on the board goes first. On a slow device the review stops at 200k, and clicking a move still takes that move to 1M.
- **Cost, at the measured 0.31 of native** for the grading workload (step 1b's native times; ladder bots excluded, though they ran only for the 34 only moves among 1 206): about 0.3 s per graded move at 20k, about 2.7 s at 200k and about 12 s at 1M, on one desktop core. A whole people's game at 200k takes about 2.5–5 minutes on a desktop (native mean 45 s, max 93 s), and longer on a phone. The 20k pass is meant to give a first full picture in well under a minute. **Phase 1 profiles the grading in wasm** and sets acceptance numbers before the UI is built on these times.

### Alternatives considered

- **Analysis on the server (mikrus):** too small. **prodesk1 as an outbound worker** and **a bigger mikrus** remain the fallbacks if phones prove too slow (ADR 0002).
- **One budget, no ladder:** simpler, but a phone player would wait with nothing on screen at 1M, and a 20k verdict alone flips too often.
- **A deadline inside the search** (an input from step 2): not needed with the ladder. Each rung is node-bounded, and cancelling is terminating the Worker. It is a later improvement if restarts prove costly.
- **The live `analyse` export of step 2** for the bar: dropped. It runs without the solver, and its early iterations differ from a rung's, so its numbers would disagree with the grades.
- **Storing grades on the server:** not in v1. Reviews are recomputed in the browser.

## 📝 Delta

### Capability: training-review

#### ADDED Requirement: Trainer switch in the replay of an own game
The system SHALL offer a trainer switch in the replay of a game opened from the player's own history, when the server serves the engine and the browser supports WebAssembly. When it is on, each complete move in the move list shows its verdict icon, and the board shows the player's win chance and the engine's line for the current position, all computed in the browser.

##### Scenario: Turning the trainer on
- WHEN a logged-in player opens a finished game from "Moje gry" and turns the trainer on
- THEN every move gets a 20k verdict in game order, then a 200k verdict, then a 1M verdict (the move on the board first after the 20k pass), and the current position shows the win chance and the line

##### Scenario: Deepening one move
- WHEN the player selects a move whose verdict comes from 200 000 nodes
- THEN that move's positions are evaluated to 1 000 000 nodes ahead of the other moves, on a slow device too, and its icon and the bar turn fully green, or change, when the rung finishes

##### Scenario: Early moves
- WHEN a move is among the first 10 complete moves of the game and has no exact verdict
- THEN it shows "—", never inaccuracy, mistake or blunder

#### ADDED Requirement: Depth shown as colour
The system SHALL tint the evaluation bar and each verdict icon by the deepest rung finished, from the paper colour (white in the light theme, black in the dark theme) to green, and SHALL show the rung as text beside it.

##### Scenario: A verdict firming up
- WHEN a move's verdict comes from the 20 000-node rung only
- THEN its icon is barely tinted and labelled `20k`; when the 1 000 000-node rung finishes, it is fully green and labelled `1M`

##### Scenario: A proof
- WHEN the solver proves the position before or after a move
- THEN the move's icon is fully green and labelled `✓ dowód`, and no deeper rung runs for its verdict

#### ADDED Requirement: Engine availability
The system SHALL show the trainer only when `Config.engine` is true and the browser has WebAssembly. If the engine then fails to start, it SHALL say "Analiza niedostępna" in place of the grades, and the replay keeps working.

##### Scenario: Engine not served
- WHEN the server has no engine file (`Config.engine` false)
- THEN the replay has no trainer switch, and nothing is fetched

##### Scenario: Engine fails at start
- WHEN the player turns the trainer on and the engine cannot start
- THEN the move list shows "Analiza niedostępna" and replay works as before

### Capability: training-game

#### ADDED Requirement: Training game against a public level
The system SHALL let any player, logged in or not, start a training game against any public level and board size. A training game is graded live, and it does not count anywhere: it is not saved to the data directory, not added to an own history, and not in the admin view or its statistics.

##### Scenario: Starting a training game
- WHEN a player opens "Zagraj z botem", ticks "Trening (ocena ruchów)", and picks a level and a board size
- THEN a game starts with the trainer on, and each complete move, the player's and the bot's, gets a verdict that deepens while the player thinks

##### Scenario: Not kept
- WHEN a logged-in player with "store my games" ticked finishes a training game
- THEN the game is not in "Moje gry" and not in the admin view

#### ADDED Requirement: Unlimited takebacks in a training game
The system SHALL let the player take back their last complete move together with the bot's reply to it, any number of times, in a training game only. On a finished training game, a takeback reopens it.

##### Scenario: Taking back a blunder
- WHEN the player's move is graded a blunder and the player presses "Cofnij"
- THEN the board returns to the position before that move, with the player to move, and the grades of the removed moves disappear

##### Scenario: Not in an ordinary game
- WHEN a client asks to take back a move in a game that is not a training game
- THEN the server answers `409 not-training` and the game is unchanged

##### Scenario: Mid-move
- WHEN the player has made some passes of an unfinished move and presses "Cofnij"
- THEN those passes are removed first, back to the start of the player's move

## 📝 Architecture

```mermaid
flowchart LR
  subgraph Browser
    UI["web/app.js, replay.js, board.js<br/>(existing, + trainer views)"] --> T["web/trainer.js<br/>(new: queue, cache, ladder)"]
    T -- "postMessage" --> W["web/engine/worker.mjs<br/>(new)"]
    W --> E["web/engine/engine-wasm.wasm<br/>(built by CI, not committed)"]
  end
  UI -- "/api/v1 (existing; + Config.engine, training, takeback)" --> S["Server.hs<br/>(existing)"]
  S -- "static files" --> W
```

The browser asks the server for legal moves and plays them, as today. It hands positions to the Worker for analysis only. Nothing the Worker says changes a game.

- **Grading, split into two exported pieces (engine change, `Grading.hs`).**
  - `evalAt :: Model -> Int -> B.Position -> PositionEval`: today's `evalPosition` (search plus solver at N/5), plus the line.
  - `verdictOf' :: Scheme -> Thresholds -> Model -> Int -> (B.Position, PositionEval) -> (B.Position, PositionEval) -> Move -> MoveVerdict`: the pure combination of two evaluations, the alternatives search and the missed-win recheck, with no game context.
  - `gradeGame` is rebuilt on these two, so `bot-tune grade` and the browser agree by construction. Its CSV rows must stay byte-identical (`GradingSpec`, and the step 1b fixture).
  - `bot-tune grade` gains `--no-ladder`, the rungs the browser uses.
  - The browser evaluates each position once per rung and reuses it as the "after" of one move and the "before" of the next, as `gradeGame` does.
- **The line, without touching `Iteration` (engine change, `Search.hs`).**
  - A new `iterationsWithLine` returns `(Iteration, [Move])` and leaves `Iteration`, `iterations`, `SearchReference` and `TableSpec` unchanged.
  - The line is read strictly in `ST`, after an iteration finishes and before the next one starts. It starts from `itMove`'s child and follows the table's best child only through `Exact` entries, stopping at the first missing or non-exact entry, a repeated position or 4 replies.
  - Each hash is matched against that position's generated moves. That move generation is not charged to `stNodes`, so node counts and results stay bit-identical. A test checks `itMove`, `itScore` and `itNodes` on the bench corpus against the references.
  - The line is a best effort: fail-low and overwritten entries end it early, never make it wrong.
- **Reactor (`wasm/app/EngineWasm.hs`).**
  - One export: `evaluate(size, passes, budget, callback)`, which returns the evaluation and the line for a position.
  - A second export: `verdict(size, passesBefore, move, budget, callback)` for the per-move combination (it re-evaluates nothing the page already has, because the page passes cached evaluations back as JSON).
  - Positions travel as the board size plus the Game's `passes` (points, as on the wire). The reactor maps them to directions, so the browser holds no rules or geometry.
  - `analyse` from step 2 is removed.
- **Worker and queue (new, plain JS).**
  - `web/engine/worker.mjs` (one Worker) and `web/engine/shim.mjs` (step 2's WASI shim) run the reactor.
  - `web/trainer.js` owns the queue (breadth-first rungs, human first), the cache by (position key, budget), the device cap and cancelling by terminate. It is loaded only when the trainer is used.
- **Serving and delivery.**
  - `engine-wasm.wasm` and its JSFFI glue `ghc_wasm_jsffi.js` are served from `web/engine/`. Only these two build outputs are git-ignored.
  - `Server.mimeType` serves `.wasm` as `application/wasm`.
  - `Config` gains `engine`: true when the server finds `web/engine/engine-wasm.wasm` at start.
  - CI and `release.yml` build the two files with ghc-wasm-meta and put them into the release archive. Deployment must come from the release archive, or from a build that runs the same step, or production has no trainer. Phase 1 checks the deploy script.
- **CI.**
  - A `wasm` job builds the engine and checks identity on what ships: the grade rows and lines of the browser export on a committed fixture game at 20k and 200k, against `bot-tune grade --scheme 1b --no-ladder` (plus the bench checksum).
  - It runs when `src/**`, `wasm/**` or `bench/**` change (a path filter in `classify-changes.sh`, mirrored in `SDLC.md`).
- **Server, training games (phase 3).**
  - `NewGame.training`; the Game answers `training`.
  - A training game lives in memory only: it is never written to the data directory, so the saved-entry format (a protected surface) does not change. R19's consent check never marks it.
  - `POST /api/v1/games/{id}/takeback` rebuilds the game by replaying its passes minus the removed ones with the engine the server already uses (`replay` from a pass list). No new rule code; a property test checks that a takeback equals replaying the prefix in both engines (R10).

Consumers and dependencies: the own-history replay (E54) and the bot card of the start screen (E58) gain entries. Nothing depends on the training mode.

## 📝 Data Model

No persistent data. A training game lives in server memory only, is never saved and is lost on a restart (as series were under D21). Grades and lines are never stored: the browser recomputes them. No personal data is added.

## 📝 API Contracts

The project has released (v0.3.0), so the "after the first release" path of `BACKWARD_COMPATIBILITY.md` applies: fields are only added. `docs/api.md`, `test/ApiSpec.hs`, `test/web/mock-server.mjs` and `web/` change together, and each new surface gets a row in `BACKWARD_COMPATIBILITY.md`.

- **Config** gains `engine` (boolean, always present).
- **`POST /api/v1/games`**: `NewGame` gains `training` (boolean, optional, default `false`). Series and pvp starts do not take it.
- **Game** gains `training` (boolean, always present).
- **`POST /api/v1/games/{id}/takeback`**: empty body; `200` Game.
  - It removes, in this order: the human's passes of an unfinished move if there are any; otherwise the human's last complete move and every bot pass after it. When the human is seated second and only the bot has moved, it answers `409 nothing-to-take-back`.
  - A finished training game reopens: `result` is cleared. A game that ended on the human's own move has no bot reply to remove. A resignation is removed together with the move before it.
  - Errors: `404` for an unknown game; `409` with the codes `not-training` (an ordinary game, unchanged), `nothing-to-take-back`, and `busy` (a pass of the same game is being processed).

## 📝 UI/UX

The strings are Polish and English, as in the rest of the app (`web/strings.js`). The board and the controls follow the design system.

- **Start screen:** ~~the "Zagraj z botem" card gains a checkbox, "Trening (ocena ruchów)" / "Training (move grades)"~~ — superseded by issue #383: the front page has a third door, "Trening" / "Training", shown when `Config.engine` is true (and WebAssembly is there). It opens `#new/training`, the bot setup's level, who-starts and pitch pickers without "Rozgrywka", and "Zacznij trening" starts a single training game (no series). `#new/bot` always starts an ordinary game or series.
- **Training game screen:** the game screen with:
  - the **evaluation bar** at the board's long side (the human's win chance), tinted by depth, with the rung label;
  - the **line**: dashed passes from the current position, with a "Pokaż linię" toggle;
  - a **move list with verdicts**: each complete move with its icon, tinted by depth;
  - **"Cofnij"**, disabled while a pass request is in flight;
  - for the latest move of each side (amended 2026-12-27, #400): the verdict and the player's win chance after the better of the two moves → after the played move, one line per side in game order; "Lepszy był: …" under the player's move and "Bot powinien był: …" under the bot's (only for a mistake or worse) when the engine's move leads to a position more than 2 points better for the mover than the played move, at the deepest rung where both are known; a win proven by the engine's move and not by the played one is always named.
- **Replay of an own game:** a "Trener" switch in the replay bar.
  - Turning it on loads the engine ("Wczytuję analizę…"), grades all moves at 20k, then 200k, then 1M, with a progress text ("Analiza 200k: 12 / 37").
  - It shows the same bar, line and verdict icons for the position on the board. Selecting a move takes it to 1M first, past the device cap too. The first 10 moves stay at 20k until opened (#389).
- **Colours:** new design tokens `--depth-0` … `--depth-3` (paper → green), with a dark-theme ramp from black. The label is always there.
- **Accessibility:** the verdict is a word in the icon's `aria-label` and tooltip ("błąd, analiza 200k"), and the evaluation is a number as well as a bar.

Mockups (proposals, not accepted designs): `assets/training-mode/mockup-01-training-game.png` and `assets/training-mode/mockup-02-review.png`. In the mockup, "Trening" is the screen title; the entry point is the checkbox described above.

## 📝 Edge Cases & Failure Scenarios

- **No WebAssembly, or `Config.engine` false:** no trainer switch and no "Trening" door (`#new/training` falls back to `#new/bot`); everything else works.
- **The engine fails to start, crashes or runs out of memory:** "Analiza niedostępna" on the affected moves. The Worker is restarted for the next job, and the cache keeps finished rungs. The game is unaffected.
- **A slow device:** the device cap stops the ladder at 200k, the colours stay pale and the labels say so. Nothing blocks play.
- **The player moves on while rungs run:** new positions join the queue; nothing is cancelled. Takebacks and leaving the screen cancel.
- **Takeback cases:** see API Contracts (mid-move, second seat, game over, resignation, a request in flight).
- **A grade that changes with depth:** the icon changes and the list does not reorder. The colour and label explain why.
- **A position the reactor cannot replay** (it should not happen with the identity check): the move shows "—".
- **A server restart during a training game:** the game is gone, as an unsaved game is; the page shows the usual "game not found".
- **A long game in review:** grading continues in order while the player browses. Leaving the replay cancels it.

## 📝 Risks & Impact Review

- **Wire format (post-release, additive):** `Config.engine`, `NewGame.training`, `Game.training`, `takeback` and its error codes. Each gets a `BACKWARD_COMPATIBILITY.md` row. Saved entries are not touched.
- **Engine changes:** `iterationsWithLine` and the `Grading` split. Both are guarded by unchanged native results: `TableSpec`, the bench references and the step 1b grade rows byte for byte.
- **Review time:** at 0.31 of native, a 200k review of a long game takes minutes. The 20k pass, the device cap and phase 1's profiling address it; if profiling does not help, the trainer ships with 20k/200k and 1M on demand only.
- **Download:** about 0.7 MB gzipped (0.6 MB with `wasm-opt`), fetched only when the trainer is used.
- **CI and release:** a second GHC toolchain (ghc-wasm-meta, cached) in CI, the release workflow and the deployment path.
- **Misleading grades:** about 5–13% of graded middle and late moves change class between 200k and 1M. The colour and label show it instead of hiding it.
- **Product direction:** the mode rests on the owner's wish, with A12 untested.

## 📝 Decisions in play

- **ADR 0002:** accepted by the owner on 2026-12-26 (#350); the document says Proposed until #350 merges. This spec provides the per-device budget its Consequences ask for (the device cap).
- **N04** ("Replay or take-back during an unfinished game or match"): phase 3 supersedes it **for training games only**. The owner chose unlimited takebacks in the brief (Resolved unknowns, "Where it appears"), but the product brief's row needs the owner's superseding entry before phase 3 starts. Ordinary games, series, pvp and matches keep N04.
- **N05:** it scopes replay, which stays unchanged. Nothing is saved or exported.
- **R10, ADR 0001 point 6:** the browser engine is advisory and built from the server's code; the server stays the only judge of legal moves.
- **R19 and D35:** a training game is never saved, so it never enters an own history or the admin view.
- **Owner decisions after step 1b (2026-12-26):** no brilliant; exact verdicts only for early moves; depth shown as colour.

## 📋 Phasing

1. **Phase 1, engine and delivery (nothing visible):** the grading split, the line, the reactor exports, profiling with acceptance numbers, the CI wasm job, serving, release and deployment.
2. **Phase 2, review trainer:** the trainer switch in the own-history replay. Shippable alone.
3. **Phase 3, training game:** **gated** on the owner's superseding N04 row in the product brief. It reuses phase 2's views.

## 📋 Implementation Plan

### Phase 1: Engine and delivery

1. **Grading split.** Add `evalAt` and `verdictOf'`, rebuild `gradeGame` on them, and add `bot-tune grade --no-ladder`. `GradingSpec` checks the rows; a fixture run checks step 1b's held-out rows byte for byte (native).
2. **The line.** Add `iterationsWithLine` (strict, `Exact`-only, not charged to `stNodes`). `SearchSpec` checks that the line starts from `itMove`'s child and that every move in it is legal. The bench references stay unchanged.
3. **Reactor exports.** `evaluate` and `verdict` on size plus points; `analyse` removed. A Node test in `wasm/run/` checks the rows equal `bot-tune grade --scheme 1b --no-ladder` on the fixture game at 20k and 200k.
4. **Profiling.** Profile `verdict` and `evaluate` in wasm against native on the fixture. Record where the 0.31 comes from and fix what is cheap. Write the acceptance numbers (seconds per move per rung on prodesk1 in Chrome) into this spec's follow-up note.
5. **CI wasm job.** Cached ghc-wasm-meta; the identity checks of steps 3 and 2. Add the path filter to `classify-changes.sh` and `SDLC.md`.
6. **Serving and release.** `.wasm` MIME type, `Config.engine` (`ApiSpec`, `docs/api.md`, mock server), `release.yml` packing `web/engine/`, the deploy path checked, and `.gitignore` for the two outputs.

### Phase 2: Review trainer

7. **Worker and queue.** `web/engine/worker.mjs`, `web/engine/shim.mjs` and `web/trainer.js` (queue, cache, ladder, device cap, cancel). `node web/check.mjs` gains tests with a fake Worker: breadth-first order, cache hits, cancel on leave.
8. **Depth tokens and icons.** `--depth-0…3` in `tokens.json`/`tokens.css` (light and dark), plus the icons and strings in both languages.
9. **Trainer in the replay.** The switch, the verdict column, the evaluation bar, the dashed line layer in `board.js`, and deepening on select. A UI test in `test/web/` with the mock server and a stub engine.

### Phase 3: Training game (after the owner's N04 row)

10. **Server: training games.** `NewGame.training` and `Game.training`; the game kept in memory only; never saved or marked. `ApiSpec` and `HistorySpec` (nothing written) tests.
11. **Server: takeback.** The endpoint with every case in API Contracts; a property test that a takeback equals replaying the prefix in both engines; `ApiSpec` cases for every error code.
12. **Start screen and training screen.** The checkbox on the bot card; live grading of both sides; "Cofnij"; "Lepszy był". Mock server and UI test.
13. **Docs.** `docs/api.md`, `docs/engine.md` (the grading split, the line), the `BACKWARD_COMPATIBILITY.md` rows, and the product brief's N04 row (owner).
14. **Archive the Delta** into `.ai/specs/capabilities/training-review.md` (end of phase 2) and `.ai/specs/capabilities/training-game.md` (end of phase 3).

## Resolved assumptions (autonomous defaults)

| # | Question | Default chosen | Rationale |
|---|---|---|---|
| Q1 | One spec or two (the review trainer and the training game can each ship alone)? | One spec. Phase 3 gated separately (N04 row) | The owner asked for one training-mode spec; the two share the engine, the Worker and the views. The independent review recommended splitting phase 3; the gate keeps that option cheap. |
| Q2 | Budgets? | Ladder 20k → 200k → 1M, each deterministic; review at 20k, 200k, then 1M (1M was on demand until 2026-12-27) | Step 1b measured 200k against 1M. The ladder gives a fast provisional verdict, and every rung is identical to native. |
| Q3 | How is depth mapped to colour? | Four steps (paper, 20k, 200k, 1M or proof), plus a text label | Discrete rungs match what was measured. The label keeps it accessible. |
| Q4 | A deadline inside the search? | No; cancel by terminating the Worker | Each rung is node-bounded, so no search change is needed. |
| Q5 | Does a training game count anywhere? | No: kept in memory only, never saved, not in own history, the admin view or its statistics | The brief says it does not count. It also leaves the saved-entry format untouched. |
| Q6 | What does a takeback undo? | An unfinished move's passes first, otherwise the human's last complete move and the bot's reply; unlimited; it reopens a finished training game | It returns the player to their own turn. |
| Q7 | Store grades? | No; recompute in the browser | Least new surface, and no personal data. |
| Q8 | Grade the bot's moves live? | Yes, both sides, with the human's move first in the queue | The brief: both sides, live and in review. |
| Q9 | Who can use it? | Training game: anyone. Review trainer: logged-in players, on their own history | The brief places review in the own history. The result screen's replay is not extended in v1. **Superseded by #414 (2026-12-30):** the result screen has "Analiza gry" for anyone who played the game, guests included (capability `training-review`). |
| Q10 | Per-device budgets? | A device cap: stop at 200k when a 20k rung takes over 2 s | ADR 0002 asks the spec for per-device budgets. One measured signal is the simplest. |
| Q11 | Where is the training game started? | ~~A checkbox on the "Zagraj z botem" card~~ Revised by the owner (issue #383, 2026-12-27): its own door "Trening" on the start screen, opening `#new/training` | The checkbox hid the mode on a form about something else. The training setup reuses the bot setup's level, who-starts and pitch pickers. |

No default weakens a protected surface, so the PR is not gated on confirmation. Phase 3 alone waits for the owner's superseding N04 row.

## Follow-up: phase 1 profiling and acceptance times (E59-S04, 2026-12-26)

Measured on the fixture game of the wasm identity test (`test/fixtures/training-game.txt`, 34 moves) with the reactor as shipped. Note: `.ai/specs/research/2026-12-26-wasm-profiling/`.

- **Where the 0.31 comes from:** the CPU, not the ladder. On prodesk1's processor (i5-6500T) every piece of the grading runs at 0.28–0.30 of native: the search, the alternatives search, the solver, `evaluate` and `verdict`. The bench corpus does too (0.29). Step 2's 0.54 was a bench on hp-g6's i7-8665U. Per move, 57% of the time is the position's search, 37% the alternatives search, 6% the solver; the line costs 0.2–1.3% and the reactor's JSON about 3%.
- **Cheap fixes:** none helps. `wasm-opt -O2` gives identical results and a 3.2 MB module instead of 4.5 MB, but no speed (2% in the reactor, slower in the command build). Not adopted.
- **Acceptance times per complete move, prodesk1, Chrome** (one `evaluate` and one `verdict`; measured in headless Chrome 160 at 20k and 200k, estimated from Node at 1M):

  | rung | measured | target: mean per move | target: slowest move |
  |---|---|---|---|
  | 20 000 | 0.39 s | ≤ 0.5 s | ≤ 2 s |
  | 200 000 | 3.3 s | ≤ 4 s | ≤ 12 s |
  | 1 000 000 | about 15 s | ≤ 18 s | — |

- **What changes in the plan:** nothing structural. A 40-move review takes about 16 s at 20k and about 2.2 minutes at 200k on prodesk1 in Chrome, so 1M stays on demand only (changed by the owner on 2026-12-27: the review goes on to 1M by itself). The device cap's 2 s at 20k (raised from 1.5 s in #447) holds: prodesk1's slowest 20k evaluation took 0.89 s. The cost section's estimates (0.3 s, 2.7 s, 12 s) were 20–30% low on this machine; read these numbers instead.

## Addendum: the trainer's proposal (E62, E63; 2026-12-27)

- **Brief:** `.ai/specs/briefs/2026-12-27-trainer-proposal.md` (#370). **Backlog:** E62 #371 (E62-S01 #373), E63 #372 (E63-S01 #374).
- **Decisions:** D53 (owner). The owner's answers of 2026-12-27: Q30, the proposal is drawn in the trainer's green pen; Q32, help is for the next move only, and for a move already played the player uses "Cofnij" and asks again.
- **Proposed rules, for the owner to confirm:** R22, showing the proposal never draws, plays or sends a pass; N16, no "play it" button, and nothing limits or counts its use. The build follows both.

### What the player gets

- **The button.** "Propozycja trenera" / "Trainer's move" is a chip in the trainer bar, beside "Pokaż linię". It shows in the review of an own game with "Trener" on, and on the screen of a training game. It is not on the result screen, in replays without a trainer (Q33) or with "Trener" off. Pressing it again removes the proposal (`aria-pressed`).
- **What it draws.** The trainer's best complete move: the first move of the line of the position the trainer already evaluates (`Eval.line[0]`), with all its passes and none of the replies. It never adds an engine job.
  - **Look:** the trainer's green pen, `--pen-trainer`, drawn hollow. A wide green stroke (`--stroke-pen-trainer`, wider than the blue pen) has a paper-coloured core (`--stroke-pen-trainer-core`). The hollow line is the non-colour cue. It differs from both players' solid pens, from the dashes of the line and of a random opening, and from the depth greens: darker than them in the light theme, brighter in the dark theme.
  - **End:** a green ring where the ball stops, with the rung label beside it (`20k`, `200k`, `1M`, `✓ dowód`).
  - **Redraw:** it redraws in place when a deeper rung finishes for that position.
  - **Text equivalent:** a line under the board, "Propozycja trenera: ↑↗ · 200k". The arrows' `aria-label` gives the direction words, as for "Lepszy był".
- **No evaluation yet.** The button reads "Propozycja trenera: analiza w toku…". The proposal appears when the evaluation arrives, without a further press. In a review, the move it stands in for goes first in the queue (`tr.t.look(k)`).
- **The line steps aside.** While the proposal is shown, the line is not drawn: its first move is the proposal (D-P3 below). Removing the proposal brings the line back. "Pokaż linię", "Lepszy był" and the verdicts are otherwise unchanged.

#### Review of an own game (E62)

- **Where it works:** on any complete move, the player's own or the opponent's, a bot's or the other person's in a PvP game (amended by #420, 2026-12-31: Q31 answered by the owner, see D-P1). The move is the one the replay cursor is in, so it can also be reached by stepping by pass. On the opponent's move the same button and green pen draw the trainer's best move for that opponent; only the texts differ ("Najlepszy ruch trenera w miejscu ruchu rywala", "Ruch rywala był ruchem trenera."), and the bar stays the player's chance. It is disabled on the empty board, on an unfinished last move, and where the side to move is proven lost.
- **Checked against its own result (#421, 2026-12-31):** the proposal is compared with the played move by the mover's chance after each, at one rung both have (the deepest; never two rungs mixed). More than 2 points worse for the mover: it is withdrawn, the board shows the position before the move with nothing green, the bar that position, and the text "Trener nie znalazł lepszego ruchu niż Twój." (or "… niż ruch rywala.") with the rung. Until the comparison can be made the text line marks it "(wstępna: wynik po niej jeszcze nieznany)". A deeper rung re-runs the check. Grades are unchanged. Not done: a new search without a move proven to lose (#421 part 2, an engine and protocol change; a follow-up).
- **What the board shows:** the position before that move. The played move's passes are hidden and the proposal is drawn from the ball there. The evaluation bar shows the player's win chance in the position **after** the proposal, with that evaluation's own depth label (#400); until it is ready the bar is in progress, as #391 states, and never presents the position before as the result. The move list keeps the move selected.
- **The trainer's own move:** when the played move equals the proposal, the text line adds "Twój ruch był ruchem trenera."
- **Removing it:** any step to another position removes it: a replay button, a key, ⏯, or another move in the list. Pressing the button again also removes it. Either way the board shows the position exactly as without the proposal.

#### Training game (E63)

- **When it works:** at the player's turn, before their first pass, with the board on a move boundary. It is disabled while a pass request is out, during the bot's turn and after a bounce (the move has started).
- **Removing it:** the player's first pass removes it, as does pressing the button again or "Cofnij". After "Cofnij", pressing the button draws the proposal for the position before the move taken back. This is the only way to get help with a move already played (Q32).
- **After a move (amended by #385, 2026-12-27):** the button proposes only the next move. The last-move box's better moves can be shown on the board instead. The arrows of "Lepszy był: …" (under the player's move) and of "Bot powinien był: …" (under the bot's) are a toggle button (`aria-pressed`, title "Pokaż na planszy zielonym pisakiem trenera").
  - **Pressing the player's arrows:** the board shows the position before the player's last move, with that move and the bot's reply after it hidden. The better move is drawn there in the trainer's green pen, the same look as the proposal.
  - **Pressing the bot's arrows:** only the bot's last move is hidden.
  - **While a better move is shown:** the evaluation bar shows the player's win chance in the position **after** the green move, with that evaluation's own depth label (#400); until it is ready the bar is in progress, as #391 states, and never presents the position before as the result. Leaving the view brings back the bar of the position on the board. No target is offered. The text line under the board reads "Lepszy był: ↑↗ · 1M — Kliknij planszę lub Esc, by wrócić."
  - **Back to the live board:** pressing the arrows again, Escape, a tap on the board, "Cofnij", or the game moving on. Pressing "Propozycja trenera" also takes the board back, then proposes on the live position. One green move shows at a time.
  - **When it lapses:** if a deeper rung agrees with the played move (the line leaves the box), the board goes back by itself.
  - It never draws, plays or sends a pass (R22).

### Delta

#### Capability: training-review

##### ADDED Requirement: The trainer's proposal in place of an own move
The system SHALL let a player reviewing their own game with the trainer on ask for the trainer's best complete move in place of one of their own moves. The board then shows the position before that move, without the move, with the proposal drawn in the trainer's green pen, until the player steps to another position or presses the button again. The proposal SHALL never draw, play or send a pass.

###### Scenario: Asking on an own move
- WHEN the player selects one of their own moves and presses "Propozycja trenera"
- THEN the board shows the position before that move, the played move is hidden, the trainer's best move is drawn hollow in green with its rung label, and the move list keeps the move selected

###### Scenario: A bot's move
- WHEN the selected move is the bot's
- THEN the button is disabled and nothing is drawn

#### Capability: training-game

##### ADDED Requirement: The trainer's proposal for the next move
The system SHALL let a player in a training game, at their turn and before their first pass, ask for the trainer's best complete move from the current position. It is drawn in the trainer's green pen until the player's first pass, a takeback or a second press. The system SHALL also let the player show the better move named in the last-move box ("Lepszy był", "Bot powinien był") on the board in the trainer's green pen. It is drawn from the position before that move, with that move and any later one hidden, until the player goes back to the live position (#385).

###### Scenario: Help with the next move
- WHEN the player presses "Propozycja trenera" at their turn
- THEN the trainer's best move is drawn in green, and their first pass removes it

###### Scenario: The better move than the one just played (#385)
- WHEN the player presses the arrows of "Lepszy był: …" in the last-move box
- THEN the board shows the position before their move, without it and without the bot's reply, with the better move drawn in green and no target; pressing the arrows again brings the live board back

###### Scenario: The bot's better move (#385)
- WHEN the player presses the arrows of "Bot powinien był: …"
- THEN only the bot's last move is hidden and its better move is drawn in green

###### Scenario: Help with the move just played
- WHEN the player presses "Cofnij" and then the button
- THEN the proposal is drawn for the position before the move taken back

### Decisions and defaults

| # | Question | Default chosen | Rationale |
|---|---|---|---|
| D-P1 | Q31: a review proposal on the bot's moves too? | **Answered by the owner (#420, 2026-12-31): yes**, on the opponent's moves too, a bot's or a person's, in every analysis of a finished game (the own review, the result screen, the admin view). The same button and green pen; only the texts say whose move it is. | Was "No: own moves only" ("instead of my move", D53). The owner wants to see what the opponent should have played; no format change was needed. |
| D-P2 | The non-colour cue of the green pen | A hollow line: a green stroke with a paper core | Both players' pens are solid and are told apart by width; the line and a random opening are dashed. A hollow line is the one stroke left that reads differently without colour. |
| D-P3 | E63's open question: does the line stay while the proposal is shown? | It steps aside until the proposal is removed | The line's first move is the proposal. Drawing both would put a dashed pen under the green one and hide the replies' start. Removing the proposal brings the line back, so no player loses the replies. |
| D-P4 | What removes a review's proposal | Any change of the replay position, or a second press | "Until I go on" (D53); a step is the review's way of going on. |

### Code and tests

- **Code:** `web/app.js` (The trainer's proposal: `proposalSpot`, `proposalActive`, `syncProposal`, `renderProposal`, `toggleProposal`; the better move on the board, #385: `betterOf`, `betterActive`, `toggleBetter`, `renderBetter`, `cutWanted`), `web/board.js` (`proposal()` and its layer above the line), `web/tokens.json` (`pen-trainer`, `stroke-pen-trainer`, `stroke-pen-trainer-core`), `web/strings.js` › `trainer.proposal*`, `web/index.html` (`#btn-proposal`, `#proposal-note`), `web/app.css`.
- **Tests:** `test/web/ui.test.mjs` › `proposalReview` and `proposalGame2`, against the stub engine. They cover pending then shown, the hidden played move, the green hollow pen, a deeper rung redrawn, removal by press and by step, the bot's move, the trainer's own move, English, no API request, and no other button. In a training game they cover removal by the first pass, the disabled state while a pass is out, and "Cofnij" then ask. `betterGame` (#385) covers the better move on the board: the player's move and the bot's reply hidden, the green hollow pen, no targets, the text line, and the way back by a second press, Escape or a board tap. It also checks that no request is sent, that "Propozycja trenera" takes over, and English.
