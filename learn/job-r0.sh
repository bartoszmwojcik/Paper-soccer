#!/usr/bin/env bash
# Block R0 (E30-S02, #136; spec .ai/specs/2026-12-01-learned-eval-bot.md, R6):
# games per hour at the M1 budgets, on a pod (through learn/pod-block.sh) or
# on prodesk1. The same script, binary and games everywhere, so the numbers
# compare; the checksums show that the games really are the same.
#
#   bash job-r0.sh CORES      (next to bot-tune; writes ./out)
#
# CORES is given, not read from nproc: a container sees all the host's cores.
set -euo pipefail
c=${1:?usage: job-r0.sh CORES}
mkdir -p out
chmod +x bot-tune
# bot-tune's default is one thread per CPU it sees, all the host's in a
# container. 256 of them need more than the 1024 open files a pod allows, and
# it fails (the first 3090 try). An explicit +RTS -N still wins over this.
export GHCRTS=-N$c
{ lscpu | grep -E "Model name|^CPU\(s\)|Thread|MHz|L2|L3"; echo "cpu.max: $(cat /sys/fs/cgroup/cpu.max 2>/dev/null || echo none)"; echo "cores used: $c"; sha256sum bot-tune; } >out/machine.txt
./bot-tune model zero.json
./bot-tune model e08.json --weights e08

# one process on all cores
one() { # label weights nodes games rts...
  local l=$1 w=$2 n=$3 g=$4 rate sum
  shift 4
  rm -f "$l".csv.gz*
  # assigned first, so that a failed bot-tune fails the job
  rate=$(./bot-tune selfplay "$l.csv.gz" --model "$w.json" --nodes "$n" --first 900001 --seeds "$g" +RTS "-N$c" "$@" | tail -1)
  echo "$l: $rate" | tee -a out/rates.txt
  sum=$(zcat "$l.csv.gz" | md5sum | cut -d' ' -f1)
  echo "$sum $l" >>out/md5.txt
}
# c single-threaded processes, the seeds split between them; the rate is the
# sum of theirs, so an uneven split at the end does not count against it
split() { # label weights nodes games rts...
  local l=$1 w=$2 n=$3 g=$4 k per pid pids=()
  shift 4
  per=$((g / c))
  rm -f "$l"-*.csv.gz* "$l"-*.log
  for ((k = 0; k < c; k++)); do
    ./bot-tune selfplay "$l-$k.csv.gz" --model "$w.json" --nodes "$n" --first $((900001 + k * per)) --seeds "$per" +RTS -N1 "$@" >"$l-$k.log" &
    pids+=($!)
  done
  # a bare wait would hide a failed process
  for pid in "${pids[@]}"; do wait "$pid"; done
  echo "$l: $(tail -qn1 "$l"-*.log | sed -E 's/.*\(([0-9.]+) games per hour.*/\1/' | awk -v c="$c" '{s += $1} END {printf "%.1f games per hour, the sum of %d processes", s, c}')" | tee -a out/rates.txt
}

: >out/rates.txt
: >out/md5.txt
# the layout, at the budget of G2 (10 000 nodes)
one layout-default zero 10000 450
split layout-split zero 10000 450 -A64m
# M1
for w in zero e08; do
  one "m1-$w-10000" "$w" 10000 450 -A64m
  one "m1-$w-2000" "$w" 2000 900 -A64m
  one "m1-$w-50000" "$w" 50000 180 -A64m
done
