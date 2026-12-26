# wasm: the engine built for the browser

The training mode's browser engine (spec `.ai/specs/2026-12-26-training-mode.md`,
ADR 0002; step 2's feasibility test is `.ai/specs/research/2026-12-26-wasm-feasibility/`).
The root `cabal.project` does not list this directory: it is built with
ghc-wasm-meta's `wasm32-wasi-cabal`. CI builds it in the `wasm` job.

- `paper-soccer-wasm.cabal`: the engine's modules from `../src`, unchanged, plus two
  programs:
  - `engine-wasm` (reactor, JS FFI): the browser engine. Its exports, `evaluate` and
    `verdict`, are the contract in `docs/engine-protocol.md`: positions as the board
    size plus the Game's passes, answers as JSON. They are `Grading.evalAt` and
    `Grading.verdictOf'` (scheme 1b, default thresholds, no ladder, the compiled-in
    release model it08), so they equal native `bot-tune grade --scheme 1b --no-ladder`.
  - `grade-wasm` (WASI command): `bench CORPUS LEVEL`, `grade GAMES NODES [MODEL]`, `profile GAMES NODES` (the time of each piece of the browser's grading, `.ai/specs/research/2026-12-26-wasm-profiling/`) and
    `choose CORPUS LEVEL`, the outputs of `bot-tune bench` and `bot-tune grade --scheme 1b`,
    for byte-for-byte comparison with native.
- `run/`: the Node side, no dependency.
  - `engine.mjs` loads the reactor through `wasi-shim.mjs` (the minimal WASI it needs;
    the browser's copy is `web/engine/shim.mjs`).
  - `identity.mjs` is the identity test (below).
  - `native-fixture.sh` writes the native side of the identity test.
  - `wasi-run.mjs` runs `grade-wasm` under Node.

Nothing is served from this directory. `build.sh` puts the reactor into `web/engine/`,
where the server serves it.

## Build

Needs [ghc-wasm-meta](https://gitlab.haskell.org/haskell-wasm/ghc-wasm-meta)
installed with `FLAVOUR=9.10` (into `~/.ghc-wasm`, or `GHC_WASM_ENV` pointing at its
`env` file), at the commit pinned in `ghc-wasm-meta.ref`. `wasm/install-toolchain.sh`
installs exactly that pin; CI's `wasm` job, `release.yml` and `deploy/prodesk1.sh` all
use it, so the engine that ships comes from the toolchain CI checked. Then:

```sh
wasm/build.sh
```

It builds both modules with `wasm32-wasi-cabal` and writes `web/engine/engine-wasm.wasm`
and its JSFFI glue `web/engine/ghc_wasm_jsffi.js` (from GHC's `post-link.mjs`). Both are
build outputs, not committed. `boot-packages.project` is ghc-wasm-meta's `allow-newer`
list for the boot packages.

## Identity with native

```sh
node wasm/run/identity.mjs            # after wasm/build.sh; 20k and 200k, a few minutes
node wasm/run/identity.mjs --budgets 20000
```

It evaluates every position of the fixture game (`test/fixtures/training-game.json`,
the passes as on the wire; the same game as a games-file line in `training-game.txt`)
and grades every move with `verdict`, from the Evals it got, as the page does. Each Eval
must equal native's JSON byte for byte (score, chance, fact, top, nodes, depth and the
line), and each Verdict the native row, at 20 000 and 200 000 nodes. Then the negative
cases: passes that do not replay, a move that is not complete, a bad budget give an
Error. The native side is `test/fixtures/training-game-N.csv` and `.jsonl`, written by
`wasm/run/native-fixture.sh` (`bot-tune grade --scheme 1b --no-ladder --evals`).
`GradingSpec` checks the 20 000-node files natively, so a change that moves native
results fails `cabal test` until they are written again; one that moves only the wasm
results fails the `wasm` CI job.

The bench corpus checks the search alone: `grade-wasm bench` must print the checksum of
`bench/ref-search-learned-mlp-250000.csv` (`b91caeb2cb8e9026`):

```sh
node wasm/run/wasi-run.mjs "$(cd wasm && wasm32-wasi-cabal list-bin grade-wasm)" bench bench/corpus.csv search-learned-mlp:250000
```

## Portability

On wasm32 `Int` has 32 bits. The search keys positions by their 64-bit hash as
`Int64`, and the bots draw tie-breaks with `Bot.nextInt64`, for that reason;
code that assumes a 64-bit `Int` breaks the identity with native. Besides the checks
above, `grade-wasm choose` covers `ab2`, `ab4` and `ab-retreat4`, compared with the same
program built natively:

```sh
cd wasm && cabal build --builddir=dist-native exe:grade-wasm   # native GHC
```
