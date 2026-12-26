# Training mode, step 2: can the engine run in the browser as wasm?

Research note for step 2 of the brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`. Step 1b passed (`.ai/specs/research/2026-12-26-grading-stability-1b/`), so the training mode's grading is settled enough to ask where it runs.

Nothing in the app, the server, the API, `web/` or CI changes. The `.wasm` built here is not served.

The sections up to **Decision rule** were committed before any measurement. **Results** was added after them.

## Question

Can the existing Haskell engine, built with GHC's wasm backend, run the training mode's work in the player's browser? Concretely:

1. **Same results.** At fixed node budgets, does it give exactly the native results?
2. **Speed.** Is it fast enough for a live verdict and for a review after the game?
3. **Interface.** Can it run in a Web Worker with no threads, hand a verdict and the engine's line to JS after each iteration, and stop on a time limit?

If yes, the browser holds an advisory engine compiled from the same code, and mikrus does no analysis. If not, the brief's fallbacks follow: prodesk1 as an outbound worker for mikrus, then a bigger mikrus plan.

## Method

### Build

- **Toolchain:** `ghc-wasm-meta` (`wasm32-wasi-ghc`, flavour 9.10, the project's GHC series), installed in `~/.ghc-wasm` on prodesk1, outside the repository. The results record its exact version.
- **`wasm/`, its own cabal project.** It is not in the root `cabal.project`, so the native build, tests and CI do not see it. Its package compiles, from `../src`, the module closure of `PaperSoccer.Grading` and `PaperSoccer.Bench`: 25 modules, the rules, the search, the learned evaluation, the bots of the ladder and the grader, with no server and no `warp`.
- **The MLP weights are compiled in** (`PaperSoccer.Learned.Release`), so level 5 needs no file. This answers the brief's first wasm question.
- **Two programs:**
  - `grade-wasm`, a WASI command for the comparisons. It searches the bench corpus as `bot-tune bench` does, and grades games as `bot-tune grade --scheme 1b` does. It runs under Node's WASI on one thread, and its output is compared byte for byte with the native output.
  - `engine-wasm`, a reactor with a JS FFI export. `analyse(position, nodes, ms, callback)` runs level 5's deepening iteration by iteration. After each finished iteration it calls `callback` with the depth, the score, the win chance, the move and the line. It stops when the node budget is spent or when `ms` milliseconds have passed, checked between iterations. No threads and no `System.Timeout` are needed: the node budget bounds each iteration, as in the pure `chooseMove`.
- **The line** is the iteration's best move followed by up to 4 complete moves, each the choice of a 5 000-node search of the position reached. A full principal variation would need the search to keep one, which it does not today; that is left to the spec.

### Measurements

All on prodesk1. Native numbers come from `bot-tune` built from the same commit.

- **M1, identity.**
  - The bench corpus (`bench/corpus.csv`, 300 positions) at 250 000 nodes with `search-learned-mlp`: the checksum must equal `bench/ref-search-learned-mlp-250000.csv` (`b91caeb2cb8e9026`).
  - The step 1b grading of 5 held-out matches (`held.txt` of step 1b, its first 5 lines; bot moves only) at 200 000 nodes: the rows must be byte-identical to `bot-tune grade --scheme 1b` on the same games.
- **M2, speed.** The bench corpus, one position at a time on one thread. Compared:
  - nodes per second, wasm under Node against native `bot-tune bench --jobs 1`;
  - seconds per game for the 5-match grading (both sides, alternatives, rechecks, ladder), wasm against native on one core.
- **M3, browser.**
  - `engine-wasm` loaded in a Web Worker of headless Chromium, through a page under `wasm/` that only the experiment loads.
  - The worker must post at least one verdict per finished iteration for 10 corpus positions, at a 1 000 ms limit and a 1 000 000-node budget, and stop within the limit plus one iteration.
  - Nodes per second in the browser are reported against Node's.
- **Reported only:**
  - the `.wasm` size, raw and gzipped;
  - the build steps;
  - what had to change in the source;
  - the first verdict's time at 200 000 nodes.

## Decision rule

Committed before the measurements.

- **Pass** when all three hold:
  1. **Identity:** the M1 bench checksum equals the reference, and the M1 grade rows are byte-identical to native.
  2. **Speed:** wasm's nodes per second on the bench corpus (M2) are **at least one third of native's** on one core. At that rate a 200 000-node verdict takes about 2.5 s at prodesk1's native 230 000–400 000 nodes per second, and a review after the game takes about 2 minutes at 200k. Both fit "shown at once, then deepened while the player waits" and a review the player waits for once.
  3. **Interface:** the M3 browser worker delivers per-iteration verdicts for all 10 positions and keeps to the time limit (limit plus one iteration).
- **Pass:** the training-mode spec plans the advisory engine in the browser, with the ADR amendment below, and mikrus does no analysis.
- **Fail on identity:** stop. A browser engine that disagrees with the server's engine breaks R10's single source of rules. The cause is recorded, and the fallbacks follow.
- **Fail on speed or interface:** the fallbacks of the brief follow (prodesk1 as an outbound worker for mikrus, then a bigger mikrus). The note records by how much it failed, so a later GHC or engine change can be re-measured against the same rule.

## Known limits

- **prodesk1 is not a phone.** Speeds are for one desktop core; a phone may be several times slower. The rule's margin of one third is about the backend, not the device. The spec must still decide the budgets per device.
- **One browser.** Chromium (V8) only; Firefox and Safari run wasm with other engines.
- **Not the server's clock.** The timed search of the server (`chooseMoveTimed`: the first iteration without the threat check, the quick-move fallback) is not rebuilt here. The browser's time limit is checked between iterations only.

## Reproduce

To be filled with the exact commands once the build works.
