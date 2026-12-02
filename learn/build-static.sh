#!/usr/bin/env bash
# Build a statically linked bot-tune for the pods (spec
# .ai/specs/2026-12-01-learned-eval-bot.md, R2): no build, no checkout and no
# matching libraries are needed there.
#
#   learn/build-static.sh OUT [BUILDDIR]
set -euo pipefail
out=$(realpath -m "${1:?usage: learn/build-static.sh OUT [BUILDDIR]}")
dir=${2:-dist-static}
cd "$(dirname "$0")/.."
mkdir -p "$dir"
dir=$(cd "$dir" && pwd)
gcc -O -fPIC -c learn/static-compat.c -o "$dir/static-compat.o"
flags=(--enable-executable-static "--builddir=$dir" "--ghc-options=-optl$dir/static-compat.o")
cabal build exe:bot-tune "${flags[@]}"
strip -o "$out" "$(cabal list-bin exe:bot-tune "${flags[@]}")"
if readelf -d "$out" | grep -q NEEDED; then echo "$out still needs shared libraries" >&2; exit 1; fi
sha256sum "$out"
