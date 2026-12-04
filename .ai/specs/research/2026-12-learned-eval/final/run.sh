#!/usr/bin/env bash
# The final tournament of the learned evaluation (E33-S01, #141), on prodesk1.
#
#   run.sh BOT_TUNE OUTDIR
#
# Three single-threaded processes split the seeds 1001-1050 (Q7 leaves the
# fourth core to the app), so the clock series is not disturbed by a shared
# garbage collector. Each part resumes; the parts are joined at the end.
set -euo pipefail
bot=$1 out=$2
learned=search-learned:200000 g3=search-learned-g3:200000
reference=(search-access:200000 strong ab-phase:4 ab-access:4 ab-trap:4 ab-guard:4)
mkdir -p "$out"

# series NAME FIRST SEEDS ARGS...: one process per third of the seeds
series() {
  local name=$1 first=$2 seeds=$3; shift 3
  local i from to pids=()
  for i in 0 1 2; do
    from=$((first + seeds * i / 3)) to=$((first + seeds * (i + 1) / 3))
    "$bot" tournament "$out/$name.part$i.csv" --first $from --seeds $((to - from)) "$@" \
      +RTS -N1 -A64m >>"$out/$name.part$i.log" 2>&1 &
    pids+=($!)
  done
  for i in "${pids[@]}"; do wait "$i"; done
  head -1 "$out/$name.part0.csv" >"$out/$name.csv"
  for i in 0 1 2; do tail -n +2 "$out/$name.part$i.csv"; done >>"$out/$name.csv"
  echo "$(date -u +%FT%TZ) $name: $(($(wc -l <"$out/$name.csv") - 1)) games"
}

# the reference bots still play the games of the record (three of its seeds)
series replay 1002 3 "${reference[@]}"
# by counts, on the tournament's openings: round1.csv and round2.csv hold the other pairs
series counts-learned 1001 50 --with $learned $learned $g3 "${reference[@]}"
series counts-g3 1001 50 --with $g3 $g3 "${reference[@]}"
# on the server's clock, 1 s per move
series clock 1001 50 --timed $learned $g3 search-access strong
