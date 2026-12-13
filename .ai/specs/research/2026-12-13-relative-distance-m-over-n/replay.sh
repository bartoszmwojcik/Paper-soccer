#!/usr/bin/env bash
# #209: replay of mlp-a data iterations 6-8 with the move rows of #206 plus free_field.
# Run through offload (--cpu 6); the three iterations in parallel, 2 cores each.
set -e
cd "$(dirname "$0")"
run() {
  echo "$(date -u +%FT%TZ) $1: start (model $2, seeds $3+5000)"
  ./bot-tune-192ec73 moverows data/$1.csv.gz --model models/$2.json --nodes 10000 --random 4 --first $3 --seeds 5000 +RTS -N2 -A64m -RTS > data/$1.log
  echo "$(date -u +%FT%TZ) $1: $(tail -1 data/$1.log)"
}
run it06 it01 1060000 & a=$!
run it07 it06 1070000 & b=$!
run it08 it06 1080000 & c=$!
wait $a; wait $b; wait $c
echo done > data/replay.end
