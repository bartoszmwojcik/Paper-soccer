#!/usr/bin/env bash
# Step 1 of the search-score follow-up (#232): playouts of 6 children per
# position (the bot's move and 5 random safe ones, 48 playouts each), then
# it08's score of every child: static, 10 000 and 200 000 nodes. Run from a
# job directory holding bot-tune (built from this commit), it06.json,
# it08.json and positions.txt (this folder), through offload with --cpu 3.
set -euo pipefail
./bot-tune playouts playouts.csv --model it06.json --nodes 10000 --random 4 \
  --positions positions.txt --seeds 48 --eps 0.1 --arms 6 +RTS -N3 -A64m -RTS
common=(--model it08.json --positions positions.txt --replay-model it06.json --replay-nodes 10000 --random 4 --arms 6)
./bot-tune score score-static.csv --static "${common[@]}" +RTS -N3 -A64m -RTS
./bot-tune score score-10k.csv --nodes 10000 "${common[@]}" +RTS -N3 -A64m -RTS
./bot-tune score score-200k.csv --nodes 200000 "${common[@]}" +RTS -N3 -A64m -RTS
sha256sum bot-tune it06.json it08.json positions.txt playouts.csv score-static.csv score-10k.csv score-200k.csv
