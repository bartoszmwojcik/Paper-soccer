#!/bin/sh
# Builds both wasm modules and puts the browser engine into web/engine/:
# engine-wasm.wasm and its JSFFI glue ghc_wasm_jsffi.js (build outputs, not
# committed). Needs ghc-wasm-meta (FLAVOUR=9.10) installed in ~/.ghc-wasm, or
# GHC_WASM_ENV pointing at its env file.
set -e
cd "$(dirname "$0")"
. "${GHC_WASM_ENV:-$HOME/.ghc-wasm/env}"
wasm32-wasi-cabal build all
dir=$(dirname "$(wasm32-wasi-cabal list-bin engine-wasm)")
mkdir -p ../web/engine
cp "$dir/engine-wasm.wasm" ../web/engine/engine-wasm.wasm
node "$(wasm32-wasi-ghc --print-libdir)/post-link.mjs" -i ../web/engine/engine-wasm.wasm -o ../web/engine/ghc_wasm_jsffi.js
ls -l ../web/engine/engine-wasm.wasm ../web/engine/ghc_wasm_jsffi.js "$(wasm32-wasi-cabal list-bin grade-wasm)"
