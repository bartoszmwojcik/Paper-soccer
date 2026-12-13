#!/usr/bin/env bash
# Step 0 of the search-score labels (#218): it08 scores #205's 150 playout
# positions at 200 000 and 1 000 000 nodes. Run from a job directory holding
# bot-tune (built from this commit), it06.json, it08.json and positions.txt
# (#205's early/positions.txt), through offload with --cpu 3.
set -euo pipefail
for n in 200000 1000000; do
  case $n in 200000) out=score-200k.csv ;; 1000000) out=score-1m.csv ;; esac
  ./bot-tune score "$out" --model it08.json --nodes "$n" --positions positions.txt \
    --replay-model it06.json --replay-nodes 10000 --random 4 +RTS -N3 -A64m -RTS
done
sha256sum bot-tune it06.json it08.json positions.txt score-200k.csv score-1m.csv
