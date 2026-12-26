# Training mode, step 4: where wasm loses speed in grading

Research note for E59-S04 (#358), spec `.ai/specs/2026-12-26-training-mode.md`
(Analysis ladder › Cost, Implementation Plan step 4). Step 2
(`.ai/specs/research/2026-12-26-wasm-feasibility/`) measured the engine in wasm at
**0.54** of native on the bench corpus (hp-g6) and at **0.31** on the grading workload
(prodesk1), and guessed that the alpha-beta ladder bots caused the gap. This note
profiles the browser's grading (`evaluate` and `verdict`, no ladder) in wasm against
native on the fixture game, says where the time goes, tries the cheap fix, and sets
the target seconds per move.

## Method

- **What runs.** The fixture game of the wasm identity test
  (`test/fixtures/training-game.txt`: a seeded `ab4` against `ab-retreat4` game, 34
  complete moves, from the empty board to the end) at 20 000, 200 000 and 1 000 000
  nodes, scheme 1b, no ladder, the compiled-in it08.
- **Per piece:** `grade-wasm profile GAMES NODES` (`wasm/app/GradeWasm.hs`). For every
  position it times the search with the line (`Search.iterationsWithLine`), the same
  search without it (`iterations`), the solver at N/5, and `Grading.evalAt` whole. For
  every move it times `Grading.verdictOf'` whole and its alternatives search. One line
  per measure (`op,game,k,ms`). The same program is built natively
  (`cabal build --builddir=dist-native` in `wasm/`) and for wasm, run under Node's WASI
  (`wasm/run/wasi-run.mjs`).
- **Through the reactor:** `node wasm/run/identity.mjs --times`, the browser's exports
  with their JSON, at 20k and 200k. It also checks identity: every Eval and Verdict
  equals native.
- **Where.** prodesk2, an Intel i5-6500T, the same model as prodesk1 (which was busy
  with other jobs then), through `offload --where prodesk2 --cpu 1`, one stream on an
  otherwise idle machine. Native and wasm interleave per rung (`run.sh`). Node v26.15.1
  from ghc-wasm-meta.
- **Chrome.** Headless Chrome 160 (agent-browser's Chrome for Testing) on prodesk1
  itself, once it was idle: the reactor in a module Worker, as the page will run it,
  `evaluate` on every position and `verdict` on every move at 20k and 200k
  (`chrome/`: `index.html`, `worker.mjs`, and `cdp.mjs`, which drives Chrome over the
  DevTools protocol; result `chrome/result-prodesk1.json`). Right after it, the Node
  reactor on the same machine (`reactor-prodesk1-node.csv`). Chrome's 35 Evals per rung
  were byte-identical to native too.
- An earlier attempt ran three streams at once on hp-g6, a laptop i7-8665U. Turbo and
  contention made its ratios swing from 0.28 to 0.64, so it is discarded.
- **The bench** on the same host, one at a time: `bot-tune bench bench/corpus.csv --with
  search-learned-mlp:250000` (native) and `grade-wasm bench` (wasm).

| file | sha256 |
|---|---|
| `grade-wasm` (native) | `ee6c916743b372d0591cd37dc31c86cb3ebbd0513c19da979414104007b511f3` |
| `grade-wasm.wasm` | `3147673edc362bff0fd2b26eb44e4164c20b1bbfdd2d23873116c8a56881b59b` |
| `engine-wasm.wasm` (the reactor) | `7760daaf4e2d6a3a2f60801ae5523f73d626de5cfa512d0d296a3766d773f449` |
| `grade-wasm.wasm` after `wasm-opt -O2` | `4199a685cb0b42fb77cd60995e51d713ca0dc633f77aa81822ef689a7336e5b0` |
| `engine-wasm.wasm` after `wasm-opt -O2` | `6f038a21575086559dbe55d9e8e83798071d27033b0be4b78817f60af60b4bbe` |

Files: `native-N.csv`, `wasm-N.csv` and `wasmopt-200000.csv` (every measure), their
`-totals.txt`, `reactor.csv` and `reactor-opt.csv` (every reactor call), their `.log`
(the identity test's output), `host.txt`, `run.sh`.

## Results

### The ratio is the same for every piece and every rung

Wasm speed as a share of native (native time / wasm time), on the fixture:

| piece | 20 000 | 200 000 | 1 000 000 |
|---|---|---|---|
| `evaluate` (`evalAt`) | 0.286 | 0.293 | 0.287 |
| search with the line | 0.282 | 0.293 | 0.289 |
| search without the line | 0.288 | 0.296 | 0.290 |
| solver at N/5 | 0.258 | 0.271 | 0.275 |
| `verdict` (`verdictOf'`) | 0.293 | 0.298 | 0.297 |
| alternatives search | 0.293 | 0.298 | 0.297 |
| **one move (evaluate + verdict)** | **0.288** | **0.295** | **0.291** |

The bench corpus on the same host: native 474 974 nodes/s, wasm 137 620 nodes/s, so
**0.290**. Both give the reference checksum `b91caeb2cb8e9026`.

### Where the time goes (wasm, share of one move's time)

| piece | 20 000 | 200 000 | 1 000 000 |
|---|---|---|---|
| search of the position (with the line) | 60.0% | 57.0% | 56.6% |
| alternatives search (in `verdict`) | 35.7% | 37.5% | 36.6% |
| solver at N/5 (in `evaluate`) | 5.8% | 6.0% | 6.7% |
| the line (search with it minus without it) | 1.3% | 0.5% | 0.2% |

The scheme-1b missed-win recheck and the rest of `verdict` are under 0.1%:
`verdict` takes the time of its alternatives search. The reactor's JSON and replay
add about 3% (`evaluate` through the reactor at 200k: 68.9 s against 67.1 s in
`grade-wasm`).

### What this says about step 2's 0.31

- **It is not the ladder.** The browser's grading has no ladder, and it runs at 0.29.
  Every piece runs at the search's own ratio, within 0.03 (the solver is a little
  lower).
- **It is the CPU (and the runtime).** On this i5-6500T, prodesk1's model, the search
  itself runs at 0.29 of native: the bench too. Step 2's two figures came from different
  machines and runtimes: 0.54 for the bench with Node on hp-g6's i7-8665U, 0.31 for the
  grading with wasmtime on prodesk1. The ratio depends on the processor. Native is faster on the desktop core
  (475 000 against 401 000 nodes/s), and wasm slower (138 000 against 197 000–215 000).
  Why is not measured here; the larger cache of the i7 (8 MB against 6 MB) and V8's
  code for 64-bit integer arithmetic on wasm32 are candidates. A player's machine may be
  either kind, so targets are set on the slower one.

### Cheap fixes tried

- **`wasm-opt -O2`** (binaryen 134, from ghc-wasm-meta). It shrinks the module from
  4.5 MB to 3.2 MB, and gives the same results (the identity test passes on it). It
  does not make the reactor faster: 200k in 108.3 s against 110.7 s (2%, within
  noise). In
  `grade-wasm` it made the 200k profile 48% slower (99.6 s against 67.1 s for
  `evaluate`). Not adopted; it may be revisited for the download size alone, with a
  speed check.
- **`wasm-opt --all-features`** gives a module V8 cannot compile. Not usable.
- **No GHC flag to change:** the native and the wasm builds use the same flags (`-O1`,
  `-O2` in `PaperSoccer.Learned`).
- **The line costs nothing that matters** (0.2–1.3%), so it stays on in every rung.
- **No cheap fix helps.** The targets below use the measured times.

## Target seconds per move (prodesk1, Chrome)

A move costs one `evaluate` of the position after it (the position before it was the
previous move's after) and one `verdict`. Per complete move on the fixture, through the
reactor:

| rung | Chrome, prodesk1 | Node, prodesk1 | Node, prodesk2 (median, slowest) | native | **target: mean per move** | **target: slowest move** |
|---|---|---|---|---|---|---|
| 20 000 | 0.39 s | 0.36 s | 0.36 s (0.26 s, 1.3 s) | 0.11 s | **≤ 0.5 s** | **≤ 2 s** |
| 200 000 | 3.3 s | 2.9 s | 3.1 s (2.7 s, 9.2 s) | 0.93 s | **≤ 4 s** | **≤ 12 s** |
| 1 000 000 | about 15 s (estimated) | — | 14.9 s (14.4 s in `grade-wasm`, plus 3%) | 4.2 s | **≤ 18 s** | — |

- Chrome takes 1.11–1.13 times Node's time on the same machine. The 1M figure for Chrome
  is estimated from Node's on prodesk2 (prodesk2's Node is about 1.1 times slower than
  prodesk1's at 200k), not run in Chrome: a 1M pass of the fixture is about 9 minutes.
- The targets are the measured times plus about 20–25%, the margin for another game's
  longer moves. A change that misses them on prodesk1 needs a new measurement and a
  note.

Consequences for the spec's cost section:

- The spec's estimate (0.3 s, 2.7 s and 12 s per move) was about 20–30% low in Chrome
  on this machine. A 40-move review takes about 16 s at 20k and about 2.2 minutes at
  200k here.
  On hp-g6's kind of laptop core it should take about half that, by the bench ratios.
- **The device cap** (a 20k rung over 1.5 s per position makes the device slow): in
  Chrome on prodesk1 the slowest 20k `evaluate` of the fixture took 0.89 s and the mean
  0.25 s.
  So the cap does not trigger on this desktop, and leaves room for a device about 1.5
  times slower in its worst position.
- At 1M, a move takes about 15 s on this desktop. That is fine on demand (selecting one
  move), not for a whole game. The spec's plan already says so.
