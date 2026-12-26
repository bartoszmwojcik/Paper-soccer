#!/usr/bin/env bash
# Training mode, step 1b: the held-out matches (held.txt) and step 1's
# people's games (people.txt) graded under scheme 1b at 200 000 and 1 000 000
# nodes. Run from a job directory holding bot-tune (built from this commit),
# it08.json, held.txt and people.txt, through offload with --cpu 3.
set -euo pipefail
for set in held people; do
  for n in 200000 1000000; do
    case $n in 200000) tag=200k ;; 1000000) tag=1m ;; esac
    ./bot-tune grade "$set-$tag.csv" "$set.txt" --model it08.json --nodes "$n" --scheme 1b \
      --times "$set-times-$tag.csv" +RTS -N3 -A64m -RTS
  done
done
sha256sum bot-tune it08.json held.txt people.txt held-200k.csv held-1m.csv people-200k.csv people-1m.csv
