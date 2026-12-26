#!/bin/sh
# Builds both wasm modules and puts the browser files in web/:
# engine-wasm.wasm and its JSFFI glue ghc_wasm_jsffi.js (both ignored by git).
# Needs ghc-wasm-meta (FLAVOUR=9.10) installed in ~/.ghc-wasm.
set -e
cd "$(dirname "$0")"
. "${GHC_WASM_ENV:-$HOME/.ghc-wasm/env}"
wasm32-wasi-cabal build all
dir=$(dirname "$(wasm32-wasi-cabal list-bin engine-wasm)")
cp "$dir/engine-wasm.wasm" web/engine-wasm.wasm
node "$(wasm32-wasi-ghc --print-libdir)/post-link.mjs" -i web/engine-wasm.wasm -o web/ghc_wasm_jsffi.js
ls -l web/engine-wasm.wasm "$(wasm32-wasi-cabal list-bin grade-wasm)"
