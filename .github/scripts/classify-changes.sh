#!/usr/bin/env bash
# Decide which CI route a change takes:
#   docs  — every changed file is documentation, so only the light check runs;
#   learn — documentation plus at least one training-tool file at the top of
#           learn/ (Python, shell, the pod ledger), so the light check and the
#           learn/ Python tests run, without the Haskell build;
#   code  — anything else, so the full gate (Haskell + web + learn) runs.
# Separately, whether the wasm job runs: wasm=true when a file that is not
# documentation changed under src/, wasm/ or bench/, or the fixture game of
# the wasm identity test (test/fixtures/training-game*), so the engine built
# for the browser is checked against native (training mode, E59-S05).
#
# Usage: classify-changes.sh <base-sha> <head-sha>
# Prints "kind=docs", "kind=learn" or "kind=code", then "wasm=true" or
# "wasm=false" (append them to $GITHUB_OUTPUT in CI).
# An unknown base (first push, force push) falls back to "code" and wasm=true.
set -euo pipefail

base="${1:-}"
head="${2:-HEAD}"

if [[ -z "$base" || "$base" =~ ^0+$ ]] || ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "classify: no usable base, running the full gate" >&2
  echo "kind=code"
  echo "wasm=true"
  exit 0
fi

# Documentation-only paths. Keep this list narrow: when in doubt, a path is code.
is_doc() {
  case "$1" in
    test/fixtures/*) return 1 ;;  # read by the tests, whatever the extension
    *.md|*.markdown|*.txt) return 0 ;;
    docs/*) return 0 ;;
    .ai/specs/*|.ai/runs/*|.ai/analysis/*|.ai/qa/*) return 0 ;;
    *.png|*.jpg|*.jpeg|*.gif|*.webp) return 0 ;;
    LICENSE|LICENSE.*|.gitignore) return 0 ;;
  esac
  return 1
}

# Training-tool files the Haskell build and tests never read. Only the top of
# learn/: learn/runs/ holds the model files that `cabal test` checks, and
# learn/*.c, *.json and *.sha256 feed the pod image, so they stay code.
is_learn() {
  case "$1" in
    learn/*/*) return 1 ;;
    learn/*.py|learn/*.sh|learn/runpod-hours.csv) return 0 ;;
  esac
  return 1
}

# The paths whose change runs the wasm job (documentation under them does not).
is_wasm() {
  case "$1" in
    src/*|wasm/*|bench/*|test/fixtures/training-game*) return 0 ;;
  esac
  return 1
}

kind=docs
wasm=false
count=0
while IFS= read -r -d '' file; do
  count=$((count + 1))
  if is_doc "$file"; then
    continue
  elif is_learn "$file"; then
    [ "$kind" = code ] || kind=learn
  else
    [ "$kind" = code ] || echo "classify: code change -> $file" >&2
    kind=code
    if is_wasm "$file"; then
      [ "$wasm" = true ] || echo "classify: wasm job -> $file" >&2
      wasm=true
      break
    fi
  fi
done < <(git diff -z --name-only "$base" "$head")

case "$kind" in
  docs) echo "classify: $count changed file(s), all documentation" >&2 ;;
  learn) echo "classify: $count changed file(s), documentation and learn/ tools only" >&2 ;;
esac
echo "kind=$kind"
echo "wasm=$wasm"
