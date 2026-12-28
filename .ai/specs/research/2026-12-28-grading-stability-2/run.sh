#!/usr/bin/env bash
# Issue #400: the held-out matches (held.txt), step 1's people's games
# (people.txt) and the fresh people's games (fresh.txt) graded under one
# scheme (the argument: 2, or 1b for the comparison) at 200 000 and
# 1 000 000 nodes. Run from a job directory holding bot-tune (built from
# this branch), it08.json and the three games files, through offload with
# --cpu 3.
set -euo pipefail
scheme=${1:?scheme: 2 or 1b}
for set in held people fresh; do
  for n in 200000 1000000; do
    case $n in 200000) tag=200k ;; 1000000) tag=1m ;; esac
    ./bot-tune grade "$set-$scheme-$tag.csv" "$set.txt" --model it08.json --nodes "$n" --scheme "$scheme" \
      --times "$set-$scheme-times-$tag.csv" +RTS -N3 -A64m -RTS
  done
done
sha256sum bot-tune it08.json held.txt people.txt fresh.txt ./*-"$scheme"-*.csv
