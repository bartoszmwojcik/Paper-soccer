#!/usr/bin/env bash
# Replay of mlp-a data iterations 6-8 with the move-distance rows of #206. 3 of 4 cores (Q7).
cd ~/move-features
set -e
for spec in "it06 it01 1060000" "it07 it06 1070000" "it08 it06 1080000"; do
  set -- $spec
  echo "$(date -u +%FT%TZ) $1: start (model $2, seeds $3+5000)"
  nice -n 10 ./bot-tune-494c666 moverows data/$1.csv.gz --model models/$2.json --nodes 10000 --random 4 --first $3 --seeds 5000 +RTS -N3 -A64m -RTS > data/$1.log
  echo "$(date -u +%FT%TZ) $1: $(tail -1 data/$1.log)"
done
echo done > replay.end
