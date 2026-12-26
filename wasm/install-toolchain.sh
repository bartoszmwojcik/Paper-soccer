#!/bin/sh
# Installs ghc-wasm-meta at the pinned commit of wasm/ghc-wasm-meta.ref (FLAVOUR 9.10)
# into $PREFIX (default ~/.ghc-wasm). The one pin shared by CI's wasm job, release.yml
# and deploy/prodesk1.sh, so the engine that ships comes from the toolchain CI checked.
set -e
ref=$(tr -d ' \n\r' < "$(dirname "$0")/ghc-wasm-meta.ref")
prefix=${PREFIX:-$HOME/.ghc-wasm}
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
curl -fsSL "https://github.com/haskell-wasm/ghc-wasm-meta/archive/$ref.tar.gz" | tar xz -C "$dir" --strip-components=1
FLAVOUR=${FLAVOUR:-9.10} PREFIX="$prefix" "$dir/setup.sh"
echo "$ref" > "$prefix/ghc-wasm-meta.ref"
