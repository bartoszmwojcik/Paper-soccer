#!/usr/bin/env bash
# Training mode, step 1: every move of games.txt graded at 200 000 and at
# 1 000 000 nodes. Run from a job directory holding bot-tune (built from this
# commit), it08.json and games.txt, through offload with --cpu 3.
set -euo pipefail
for n in 200000 1000000; do
  case $n in 200000) tag=200k ;; 1000000) tag=1m ;; esac
  ./bot-tune grade "grades-$tag.csv" games.txt --model it08.json --nodes "$n" \
    --times "times-$tag.csv" +RTS -N3 -A64m -RTS
done
sha256sum bot-tune it08.json games.txt grades-200k.csv grades-1m.csv
