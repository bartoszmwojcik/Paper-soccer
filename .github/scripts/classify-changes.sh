#!/usr/bin/env bash
# Decide which CI route a change takes:
#   docs — every changed file is documentation, so only the light check runs;
#   code — anything else, so the full gate (Haskell + web) runs as well.
#
# Usage: classify-changes.sh <base-sha> <head-sha>
# Prints "kind=docs" or "kind=code" (append it to $GITHUB_OUTPUT in CI).
# An unknown base (first push, force push) falls back to "code".
set -euo pipefail

base="${1:-}"
head="${2:-HEAD}"

if [[ -z "$base" || "$base" =~ ^0+$ ]] || ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "classify: no usable base, running the full gate" >&2
  echo "kind=code"
  exit 0
fi

# Documentation-only paths. Keep this list narrow: when in doubt, a path is code.
is_doc() {
  case "$1" in
    *.md|*.markdown|*.txt) return 0 ;;
    docs/*) return 0 ;;
    .ai/specs/*|.ai/runs/*|.ai/analysis/*|.ai/qa/*) return 0 ;;
    *.png|*.jpg|*.jpeg|*.gif|*.webp) return 0 ;;
    LICENSE|LICENSE.*|.gitignore) return 0 ;;
  esac
  return 1
}

kind=docs
count=0
while IFS= read -r -d '' file; do
  count=$((count + 1))
  if ! is_doc "$file"; then
    echo "classify: code change -> $file" >&2
    kind=code
    break
  fi
done < <(git diff -z --name-only "$base" "$head")

if [[ "$kind" == docs ]]; then
  echo "classify: $count changed file(s), all documentation" >&2
fi
echo "kind=$kind"
