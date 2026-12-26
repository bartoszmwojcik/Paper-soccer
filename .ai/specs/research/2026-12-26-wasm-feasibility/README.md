# Training mode, step 2: can the engine run in the browser as wasm?

Research note for step 2 of the brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`. Step 1b passed (`.ai/specs/research/2026-12-26-grading-stability-1b/`), so the training mode's grading is settled enough to ask where it runs.

Nothing in the app, the server, the API, `web/` or CI changes, and the `.wasm` built here is not served. One engine change was needed, a portability fix that leaves native results unchanged (see **What had to change**).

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
- **The MLP weights are compiled in** (`PaperSoccer.Learned.Mlp.releaseModel`; corrected after review, this line first named `PaperSoccer.Learned.Release`, which holds `search-learned`'s weights), so level 5 needs no file. This answers the brief's first wasm question.
- **Two programs:**
  - `grade-wasm`, a WASI command for the comparisons. It searches the bench corpus as `bot-tune bench` does, and grades games as `bot-tune grade --scheme 1b` does. It runs under Node's WASI on one thread, and its output is compared byte for byte with the native output.
  - `engine-wasm`, a reactor with a JS FFI export. `analyse(position, nodes, ms, callback)` runs level 5's deepening iteration by iteration. After each finished iteration it calls `callback` with the depth, the score, the win chance, the move and the line. It stops when the node budget is spent or when `ms` milliseconds have passed, checked between iterations. No threads and no `System.Timeout` are needed: the node budget bounds each iteration, as in the pure `chooseMove`.
- **The line** is the iteration's best move followed by up to 4 complete moves, each the choice of a 5 000-node search of the position reached. A full principal variation would need the search to keep one, which it does not today; that is left to the spec.

### Measurements

All on prodesk1. Native numbers come from `bot-tune` built from the same commit. (In the event, offload ran the M2 bench on hp-g6, an i7-8665U; native, wasmtime and Node ran one after another in the same job there, so the ratio is like for like. See **Results**.)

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

## Results

Measured on 2026-12-26 with `wasm32-wasi-ghc` 9.10.3.20261206 (ghc-wasm-meta, flavour 9.10), wasmtime and Node 26.15.1 from the same toolchain, and headless Chrome 160 (agent-browser 0.41.1). The native side is `bot-tune` from the same commit, GHC 9.10.1.

### What had to change

- **The library compiled to wasm unchanged:** all 25 modules, with `zlib`, `time`, `directory` and `stm`, and no cuts. The `wasm/` package only needed the native package's dependency bounds, because without them the solver picked `aeson` 0.9, which does not build.
- **Identity failed at first.** On the code as it was on `main` (`ba2faaa`), every `Search`-based level differed from its first iterations (e.g. `search-access:20000` on corpus position p003: native `N SE E NW SW NW S` at depth 4, wasm `NE S W NW S` at depth 1).
- **Cause 1, the search's keys.** On wasm32, `Int` has 32 bits. The search turned the 64-bit Zobrist hash into an `Int` for the transposition table, the generator's seen set, the killers and the generator's `IntMap`, and that map's key order *is* the move order. With cut keys the moves came out in another order, so the search went another way.
- **Fix 1** (`fix(search): 64-bit position keys on every target`): keys are `Int64`. The generator's map stays an `IntMap` where `Int` has 64 bits, and is a `Map Int64` with the same signed order elsewhere (CPP on `WORD_SIZE_IN_BITS`). On x86_64 `Int64` has the same 64-bit representation and order as `Int`, so native results do not move. Checked: the native bench at 250 000 nodes gives the references `b91caeb2cb8e9026` (`search-learned-mlp`) and `ae3b6f51132c9d18` (`search-access`), and `cabal test all` passes, including `TableSpec`'s comparison of the search with its pre-table reference.
- **Cause 2, random tie-breaks (found by the review).** `ab2`, `ab4`, `ab-retreat4`, the playout bots, self-play and tournaments break ties with splitmix's `nextInt`, which is `fromIntegral` of a `Word64`: its low 32 bits on wasm32. `i `mod` n` then picks another move for ties of most sizes that are not powers of two (5, 7, 10, … moves; 2, 3, 4 and 6 agree for the ladder's seed). This would change the grader's ladder (`foundBy`) in the browser. It did not show in M1: the grading rows matched because none of the 5 games hit such a tie, and the bench refuses non-search levels. An earlier draft of this note said `ab2` and `ab4` agreed with native; that check compared two empty outputs and proved nothing.
- **Fix 2** (`fix(bot): 64-bit random draws for tie-breaks on every target`): `Bot.nextInt64` draws from `nextWord64` as an `Int64`, and `modLen` takes it modulo a list's length: natively bit-identical to `nextInt` and `mod`. It replaces `nextInt` in `Bot`, `SelfPlay` and `Tournament`. `Server`'s new-game seed still uses `nextInt`; the server is never built for wasm. Checked by `grade-wasm choose`, each level's `chooseMove` at the ladder's seed over the 300 corpus positions, native against wasm (M1 below), and by `cabal test all`.
- **The rule was written for the code as it stands, and the code had to change.** Strictly, "fail on identity: stop" applied to `main`. The causes were found within the step. The fixes are small, change nothing natively and are proven against the references, so the verdict below is for the fixed code, and it holds only if the fixes are merged.

### M1, identity

| Check | Native | wasm | Same |
|---|---|---|---|
| Bench corpus, 300 positions, `search-learned-mlp:250000` | `b91caeb2cb8e9026` | wasmtime `b91caeb2cb8e9026`, Node `b91caeb2cb8e9026` | yes (all 300 rows) |
| Grading, first 5 games of step 1b's `held.txt`, scheme 1b at 200 000 nodes, 184 rows | sha256 `3b4c86a1…ac82acf` | sha256 `3b4c86a1…ac82acf` (wasmtime) | yes, byte for byte, twice (8-core and 1-core native runs) |
| Ladder bots' moves (`grade-wasm choose`, ladder seed, 300 corpus positions), after fix 2 | `ab2` `7a486fc1…`, `ab4` `a235ee5e…`, `ab-retreat4` `ee999ea6…` (sha256, `grade-wasm` built natively) | the same three (Node) | yes, all 300 moves each |
| Bench corpus again, after fix 2 | `b91caeb2cb8e9026` | Node `b91caeb2cb8e9026` | yes |

The games file has sha256 `74ffe922e36290cc1fed23465e7ec8db234d270ea32659756f22013fe4ab97ff` and stays on prodesk1, as in step 1b.

### M2, speed (one core)

| Workload | Host | Native | wasmtime | Node (V8) | wasm / native |
|---|---|---|---|---|---|
| Bench corpus at 250 000 nodes, nodes per second (total) | hp-g6, i7-8665U | 400 995 | 197 202 | 214 973 | **0.54** (Node), 0.49 (wasmtime) |
| Grading 5 games at 200 000 nodes, seconds | prodesk1 | 150.8 | 481.9 | — | **0.31** |

Per game (native → wasmtime): 17.2 → 58.3 s, 21.9 → 74.1 s, 28.0 → 89.6 s, 34.8 → 109.0 s, 48.8 → 150.9 s.

- The bench, the rule's measure, is at 0.54 of native: above the one-third bar.
- **The grading workload is slower relative to native, at 0.31.** It is also ladder bots, the solver and rechecks. The ladder bots are the likely cause: in the `choose` check, plain alpha-beta ran at 0.28 of native (`ab4`: 21.8 s native, 78.1 s Node) and `ab-retreat4` at 0.30 (63.0 s, 207.0 s), against 0.54 for the search. Not profiled further here. A review of a 40-move game would take about 1.5–2.5 minutes in the browser on this kind of desktop core (the games above: 58–151 s for 18–61 graded moves).

### M3, browser

`wasm/web/index.html` in headless Chrome 160, `engine-wasm` in a module Worker, 10 corpus positions at 1 000 000 nodes and a 1 000 ms limit (`browser-1000ms.json`, `browser-1000ms.png`). This is the second run, after the review: the first run read the clock before computing the line, so its time check and its `ms` left the line out (its stops: 1.38–2.49 s). The second reads it after.

| | |
|---|---|
| Load and initialise (fetch, compile, `hs_init`) | 40 ms (68 ms in the first run) |
| Positions with per-iteration results | 10 of 10, 2–5 iterations each, every one with the win chance, move and 5-move line |
| Stop | 8 by time, 2 by a forced result (budget) |
| Time to stop | 1.22–2.20 s on the 8 timed ones; always at the first check after the limit, so the limit plus one iteration and its line |
| Page responsiveness | a 50 ms timer on the page ticked throughout (261 ticks over the run) |
| Browser against Node (first run) | the same moves, scores and lines on all 37 shared iterations, in 0.98 of Node's time |

Two things the spec must change:

- **The line is expensive.** Four 5 000-node searches cost 130–580 ms per iteration, more than the iteration itself at small depths (p004: depth 1 in 2 ms, its line 580 ms). The spec should take the line from the search, a principal variation kept in the table, or compute it once at the end.
- **The time limit is checked between iterations only,** so the overshoot is one iteration and its line: up to 1.3 s here (p003's depth 5, from 914 ms to 2 200 ms). A live verdict needs either an abort inside the search (a deadline check every N nodes, which `M` can do as it does the node limit) or the page terminating the Worker.

### Reported only

- **Size** (final build): `engine-wasm.wasm` 4.06 MB raw, 0.72 MB gzipped. `wasm-opt -O3` (binaryen 134): 2.89 MB raw, 0.62 MB gzipped. `grade-wasm.wasm` 5.58 MB raw, 0.97 MB gzipped. The JSFFI glue (`ghc_wasm_jsffi.js`) is 4 KB.
- **First full result at 200 000 nodes** (Node, prodesk1, the 10 positions, line included): 0.17–6.1 s, median 2.2 s.
- **Build:** see **Reproduce**. The dependencies build once into the wasm cabal store (several minutes); after a change in `src/` a rebuild takes about a minute.

## Verdict

**Pass, with the two 64-bit fixes.** By the rule:

1. **Identity:** the bench checksum equals the reference, and the grade rows are byte-identical to native. Pass, after the two 64-bit fixes (search keys, tie-breaks); the ladder bots' moves agree too. On `main` as it was: fail.
2. **Speed:** 0.54 of native nodes per second on the bench corpus (at least one third required). Pass. The grading workload runs at 0.31, just under the same bar, and is recorded as the weak spot.
3. **Interface:** per-iteration verdicts for 10 of 10 positions in a Worker, stopped within the limit plus one iteration (and its line). Pass.

As the rule says, the training-mode spec plans the advisory engine in the browser with the ADR amendment (`docs/adr/0002-advisory-engine-in-the-browser.md`, Proposed), and mikrus does no analysis. Spec inputs from this step:

- merge the two 64-bit fixes first; add a wasm identity check to CI before the browser engine ships (the bench checksum under Node, and `grade-wasm choose` for `ab2`, `ab4`, `ab-retreat4` against the native build);
- take the line from the search instead of extra searches;
- add a deadline inside the search for live use;
- profile the grading workload in wasm (0.31 of native; the alpha-beta ladder bots run at 0.28–0.30) before promising review times;
- the owner's decisions after step 1b (in the brief): no brilliant; early moves only exact verdicts; the depth behind a grade shown as colour, white (black in the dark theme) to green.

## Review

An independent review of the branch (requested changes) found:

- **Major: random tie-breaks used `nextInt`,** whose value depends on the width of `Int`, so the ladder bots could choose differently in wasm, and the bench, which refuses those levels, could not see it. Fixed (fix 2 above), checked with `grade-wasm choose` on all three ladder bots, and named in the ADR's CI check. An earlier claim here that `ab2` and `ab4` agreed was withdrawn: that check compared empty outputs.
- **Minor: the engine read its clock before computing the line,** so the time check and `ms` left the line out. Fixed; M3 was rerun.
- **Minor:** the M2 bench ran on hp-g6, not prodesk1 as the method said (noted in **Method**); level 5's weights come from `PaperSoccer.Learned.Mlp`, not `Learned.Release` (corrected); `grade-wasm` now makes `bot-tune grade`'s input checks, and its docstring no longer claims the bench file is byte for byte (the rows and checksum are; the comment lines differ).
- **Nits fixed:** JSON escaping of control characters in `engine-wasm`; a streaming UTF-8 decoder per stream in the WASI shim; version bounds for `bytestring` and `ghc-experimental`; "same type" for `Int64` and `Int` reworded to "same representation and order".
- **Nits left:** the `"budget"` stop covers the budget, a forced result and the maximum depth (documented in `engine-wasm`); `Bench.drawKey`'s `seed * 1000003` would overflow a 32-bit `Int`, but only corpus drawing uses it, never the wasm path; there is no before/after native node rate for the `Int64` change, only identical results (`Int64` and `Int` compile to the same machine word on x86_64).

## Reproduce

```sh
# toolchain (once): https://gitlab.haskell.org/haskell-wasm/ghc-wasm-meta
FLAVOUR=9.10 ./setup.sh            # installs into ~/.ghc-wasm

wasm/build.sh                      # builds both modules, puts engine-wasm.wasm and
                                   # ghc_wasm_jsffi.js into wasm/web/

# M1/M2: bench corpus, native and wasm, one core
bot-tune bench bench/corpus.csv --with search-learned-mlp:250000 --jobs 1 --out native.csv
wasmtime run --dir . grade-wasm.wasm bench bench/corpus.csv search-learned-mlp:250000 > wasmtime.csv
node --no-warnings wasm/run/wasi-run.mjs grade-wasm.wasm bench bench/corpus.csv search-learned-mlp:250000 > node.csv

# M1/M2: grading (games file on prodesk1 only)
bot-tune grade native.csv games.txt --model learn/runs/mlp-a/models/it08.json --nodes 200000 --scheme 1b +RTS -N1
wasmtime run --dir . grade-wasm.wasm grade games.txt 200000 it08.json > wasm.csv

# M1: the ladder bots, wasm against the same program built natively
(cd wasm && cabal build --builddir=dist-native exe:grade-wasm)          # native GHC
grade-native choose bench/corpus.csv ab4 > n.txt                         # the native build
node --no-warnings wasm/run/wasi-run.mjs grade-wasm.wasm choose bench/corpus.csv ab4 > w.txt
cmp n.txt w.txt

# M3: the Worker page (any static server; agent-browser or a browser)
cd wasm/web && python3 -m http.server 8765
#   http://127.0.0.1:8765/index.html?nodes=1000000&ms=1000  -> window.results
node wasm/run/engine-node.mjs 1000000 1000 "10x8:NE NE SE ..."   # the same in Node
```

`grade-wasm.wasm` is at `wasm32-wasi-cabal list-bin grade-wasm` (in `wasm/`). Headless Chrome on prodesk1 needs `--no-sandbox` and a short `TMPDIR`.
