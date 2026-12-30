#!/usr/bin/env bash
# Prints the version file of the installed version (#411) for a git ref, as JSON:
#   {"version": "0.4.0", "commit": "<40 hex>"}   the ref is exactly the tag v0.4.0
#   {"version": null, "commit": "<40 hex>"}      any other commit (a tag must be on the commit itself)
#
# Usage: deploy/build-info.sh [--repo DIR] [REF]       (default: the current directory, HEAD)
#
# The server reads it from its web directory as build.json at start (docs/api.md › Config.build).
# deploy/prodesk1.sh writes it beside the binary it has just built; release.yml writes the same
# shape from the tag and GITHUB_SHA. Without the tag in that checkout, the commit is shown, which
# is still true.
set -euo pipefail
REPO=.
if [ "${1:-}" = --repo ]; then REPO="${2:?--repo needs a directory}"; shift 2; fi
REF="${1:-HEAD}"
g() { git -c safe.directory='*' -C "$REPO" "$@"; }
commit=$(g rev-parse --verify --quiet "$REF^{commit}") || { echo "build-info: no commit $REF" >&2; exit 1; }
version=null
# the release tags of exactly this commit, newest version first; only vX.Y.Z counts
tag=$(g tag --points-at "$commit" --list 'v*' | grep -E '^v[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}$' | sort -V | tail -1 || true)
[ -n "$tag" ] && version="\"${tag#v}\""
printf '{"version": %s, "commit": "%s"}\n' "$version" "$commit"
