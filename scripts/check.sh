#!/usr/bin/env bash
# The project's checks, on an idle home machine when there is one, otherwise right here.
#
#   scripts/check.sh haskell          cabal build all, cabal test all
#   scripts/check.sh web              node web/check.mjs
#   scripts/check.sh cabal ARGS...    any cabal command whose output and exit code are all you need, e.g.
#                                       scripts/check.sh cabal test all --test-options='-p Pvp'
#
# The working tree is sent as it is, uncommitted changes included. Nothing comes back but the output and
# the exit code, which is the check's own: to get a binary, run `cabal build` yourself.
#
# On prodesk1 the work goes through `offload` (repo bartoszmwojcik/offload, profile `paper-soccer`) to a
# dedicated worker, which keeps the cabal store and build directories, so later runs are incremental.
# Without that setup, or with no worker free, the same commands run locally.
#   CHECK_LOCAL=1   always run here
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

usage() { sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}" >&2; exit 2; }

# The commands themselves. On a worker OFFLOAD_BUILD_DIR is set (a directory that outlives the job).
run_here() {
  local kind=$1; shift
  if [ "$kind" = web ]; then node web/check.mjs; return; fi
  local dir=()
  if [ -n "${OFFLOAD_BUILD_DIR:-}" ]; then
    # One build directory per running job: take the first one that is not locked.
    local n
    for n in 1 2 3 4; do
      exec 9>"$OFFLOAD_BUILD_DIR/slot-$n.lock"
      if flock -n 9; then dir=(--builddir="$OFFLOAD_BUILD_DIR/slot-$n"); break; fi
    done
    [ ${#dir[@]} -gt 0 ] || { echo "check: no free build directory" >&2; exit 1; }
    # The package index, fetched once a week.
    local stamp=$OFFLOAD_BUILD_DIR/cabal-update.stamp
    if [ -z "$(find "$stamp" -mtime -7 2>/dev/null)" ]; then
      (flock 8; cabal update; touch "$stamp") 8>"$OFFLOAD_BUILD_DIR/cabal-update.lock"
    fi
  fi
  if [ "$kind" = haskell ]; then
    cabal build all "${dir[@]}"
    cabal test all "${dir[@]}"
  else
    local sub=$1; shift
    cabal "$sub" "${dir[@]}" "$@"
  fi
}

[ $# -ge 1 ] || usage
if [ "$1" = --here ]; then shift; run_here "$@"; exit; fi
case $1 in
  haskell | web) [ $# -eq 1 ] || usage ;;
  cabal) [ $# -ge 2 ] || usage ;;
  *) usage ;;
esac

COORDINATOR=prodesk1-claude
if [ -z "${CHECK_LOCAL:-}" ] && [ "$(hostname)" = prodesk1 ]; then
  size=(--cpu 3 --mem 6G --est 10m)
  [ "$1" != web ] || size=(--cpu 1 --mem 2G --est 5m)
  remote=("cd" "$PWD" "&&" "~/offload/bin/offload" --project paper-soccer --where remote --no-results
    "${size[@]}" --timeout 1h --name "paper-soccer-$1" -- scripts/check.sh --here)
  code=0
  # shellcheck disable=SC2029  # expanded here on purpose: the arguments are quoted for the remote shell
  ssh -o BatchMode=yes -o ConnectTimeout=5 "$COORDINATOR" "${remote[*]} $(printf '%q ' "$@")" </dev/null || code=$?
  # 75: no worker ran it. 255: ssh itself failed. 127: offload is not installed.
  case $code in
    75 | 127 | 255) echo "check: no worker available (exit $code), running here" >&2 ;;
    *) exit "$code" ;;
  esac
fi
run_here "$@"
