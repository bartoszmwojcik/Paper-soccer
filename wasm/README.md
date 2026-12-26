# wasm: the engine built for the browser (research)

Training mode, step 2 (`.ai/specs/research/2026-12-26-wasm-feasibility/`). This
directory is **not** part of the app: the root `cabal.project` does not list it,
CI does not build it, and nothing here is served.

- `paper-soccer-wasm.cabal`: the engine's 25 modules from `../src`, unchanged,
  plus two programs:
  - `grade-wasm` (WASI command): `bench CORPUS LEVEL` and `grade GAMES NODES [MODEL]`,
    the outputs of `bot-tune bench` and `bot-tune grade --scheme 1b`, for byte-for-byte
    comparison with native;
  - `engine-wasm` (reactor, JS FFI): `analyse(position, nodes, ms, callback)` runs
    level 5 one iteration at a time and calls `callback` with a JSON string per
    finished iteration, then `{"done":true,...}`. `position` is `SIZE:PASSES`, e.g.
    `10x8:NE NE SE`.
- `web/`: `wasi-shim.mjs` (the minimal WASI the reactor needs, no dependency),
  `engine.mjs` (loader), `worker.mjs` (Web Worker), `index.html` (test page over
  `positions.json`, 10 bench-corpus positions).
- `run/`: `wasi-run.mjs` runs `grade-wasm` under Node; `engine-node.mjs` runs the
  reactor under Node through the browser's shim and loader.

## Build

Needs [ghc-wasm-meta](https://gitlab.haskell.org/haskell-wasm/ghc-wasm-meta)
installed with `FLAVOUR=9.10` (into `~/.ghc-wasm`). Then:

```sh
wasm/build.sh
```

It builds both modules with `wasm32-wasi-cabal` and puts `engine-wasm.wasm` and its
JSFFI glue `ghc_wasm_jsffi.js` (from GHC's `post-link.mjs`) into `web/`, both
ignored by git. `boot-packages.project` is ghc-wasm-meta's `allow-newer` list for
the boot packages.

## Portability

On wasm32 `Int` has 32 bits. The search keys positions by their 64-bit hash as
`Int64`, and the bots draw tie-breaks with `Bot.nextInt64`, for that reason;
code that assumes a 64-bit `Int` breaks the identity with native. Check with
the bench corpus (`grade-wasm bench` must print the checksum of
`bench/ref-search-learned-mlp-250000.csv`) and with `grade-wasm choose` for
`ab2`, `ab4` and `ab-retreat4`, compared with the same program built natively:

```sh
cd wasm && cabal build --builddir=dist-native exe:grade-wasm   # native GHC
```
