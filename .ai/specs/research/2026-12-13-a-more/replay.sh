#!/usr/bin/env bash
# E44-S02 (#234): round 1 of the 2026-11-30 tournament replayed, every game
# checked against its row, each position labelled by it08 at 10 000 nodes.
# Run through offload (--cpu 4) from a job directory holding bot-tune (built
# from this commit), it08.json and round1.csv. Resumable (bots.csv.done).
set -euo pipefail
./bot-tune botrows bots.csv round1.csv --model it08.json --nodes 10000 +RTS -N4 -A64m -RTS
sha256sum bot-tune it08.json round1.csv bots.csv
