#!/usr/bin/env bash
# Play a list of one-seed tournament chunks, PROCS at a time, each a single
# threaded bot-tune (the garbage collector of one process on many cores costs
# more than it gains, R0). Each chunk is its own resumable CSV; the series are
# joined at the end.
#
#   chunks.sh BOT_TUNE OUTDIR PROCS LIST
#
# LIST has one chunk per line: NAME SEED ARGS... (ARGS: tournament options and
# levels). Run from the repository root (or a bundle with the same layout).
set -euo pipefail
bot=$1 out=$2 procs=$3 list=$4
mkdir -p "$out/parts"
export bot out
one() {
  local name=$1 seed=$2; shift 2
  "$bot" tournament "$out/parts/$name.$seed.csv" --first "$seed" --seeds 1 "$@" +RTS -N1 -A64m \
    >>"$out/parts/$name.$seed.log" 2>&1 || { echo "chunk $name $seed failed" >&2; return 1; }
}
export -f one
xargs -P "$procs" -L 1 bash -c 'one "$@"' _ <"$list"
# joined in seed order; globs, not `ls | head`, which pipefail turns into a
# SIGPIPE failure (status 141, block FT)
for name in $(cut -d' ' -f1 "$list" | sort -u); do
  mapfile -t parts < <(printf '%s\n' "$out/parts/$name".*.csv | sort -t. -k2 -n)
  head -n 1 "${parts[0]}" >"$out/$name.csv"
  for f in "${parts[@]}"; do tail -n +2 "$f"; done >>"$out/$name.csv"
  echo "$(date -u +%FT%TZ) $name: $(($(wc -l <"$out/$name.csv") - 1)) games"
done
