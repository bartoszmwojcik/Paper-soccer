# Execution plan: training mode step 2, wasm feasibility

- Date: 2026-12-26
- Source doc: `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md` (section "Step 2"); grading from `.ai/specs/research/2026-12-26-grading-stability-1b/` (passed)
- Branch: `feat/wasm-feasibility`
- Engine: om-auto-create-pr (steps: 9, --loop: no)

## Goal

Can the existing Haskell engine and the step 1b grader, built with GHC's wasm backend, run in a browser Web Worker at a usable speed, give exactly the native results at fixed node budgets, and stream a verdict and line to JS after each iteration, stopping on a time limit without threads? Decide by a rule committed before the measurements.

## Scope

- `wasm/`: a separate cabal project, outside the root `cabal.project`, so the native build, tests and CI are untouched. Its package builds the engine's module closure (the 25 modules behind `PaperSoccer.Grading` and `PaperSoccer.Bench`; no server, no warp) from `../src`, and adds:
  - `grade-wasm`, a WASI command: the bench corpus search and `bot-tune grade`'s per-move rows, for the native comparison;
  - `engine-wasm`, a reactor with a JS FFI export: analyse a position iteration by iteration, calling back JS with the verdict and line after each one, and stopping on a node budget or a time limit checked between iterations.
- A small browser harness under `wasm/` (a page plus a Worker script, loaded only by the experiment), run headless.
- Research note `.ai/specs/research/2026-12-26-wasm-feasibility/`: method and rule before the measurements, then results.
- A proposed ADR amendment of ADR 0001 point 6 (status Proposed), as the brief requires of this step.

- One engine fix found by the identity check: the search's position keys are `Int64` (they were `Int`, 32 bits on wasm32). Native results unchanged (bench references).
- `docs/adr/0002-advisory-engine-in-the-browser.md`, status Proposed.

## Non-goals

- No change to the app's behaviour, the server, the API, `web/` or CI, and no training-mode UI.
- The `.wasm` is not served or shipped; its build in CI belongs to the spec.
- No pod hours.

## Decisions

- Toolchain: `ghc-wasm-meta`, flavour 9.10 (the project's GHC series), installed in `~/.ghc-wasm` on prodesk1, outside the repo. The note records its version.
- The MLP weights are already compiled in (`PaperSoccer.Learned.Release`), so no file access is needed for level 5's model.

## Risks

- Some dependency (zlib's C code, `time`, `directory`) may not build for WASI; then the module set is cut down and the cut is recorded.
- The wasm RTS is single-threaded: the server's timed search (`chooseMoveTimed`, `System.Timeout`) is out of scope, and the time limit is checked between iterations.

## Progress

> Convention: `- [ ]` pending, `- [x]` done. Append ` — <commit sha>` when a step lands. Do not rename step titles.

### Phase 1: Decision rule before the measurements

- [x] 1.1 Research note with method and decision rule — 2e3c818

### Phase 2: The wasm build

- [x] 2.1 wasm package builds the engine closure — 0fc26c8
- [x] 2.2 grade-wasm command with a native twin check — 0fc26c8 (fix 18b30c8)
- [x] 2.3 engine-wasm reactor with per-iteration callback and time limit — 0fc26c8

### Phase 3: Measurements

- [x] 3.1 Bench corpus and grading workload: wasm against native — b45ff46
- [x] 3.2 Browser Worker run, headless — b45ff46

### Phase 4: Results

- [x] 4.1 Results and verdict in the note — b45ff46
- [x] 4.2 Proposed ADR amendment of ADR 0001 point 6 — b45ff46
- [x] 4.3 Full validation gate — cabal build all, cabal test all, node web/check.mjs, learn/test_grading_stability.py: all pass
