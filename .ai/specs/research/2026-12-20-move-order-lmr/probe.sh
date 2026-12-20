#!/usr/bin/env bash
# E49-S02 (#298): the blind-spot diagnostic on one shard of E49-S01's match
# (a CSV of ../2026-12-19-1m-vs-500k/, copied into the job directory): the
# last 3 moves of every game search-learned-mlp:500000 lost, probed against
# search-learned-mlp:4000000+lmr:off. No games are played.
set -euo pipefail
first="$1"
./bot-tune blindspots "p-$first.csv" "m-$first.csv" --who search-learned-mlp:500000 --deep search-learned-mlp:4000000+lmr:off --last 3 --first "$first" --seeds 50 --empty --random 3 --jitter 0.15 +RTS -N3 -A64m -RTS
sha256sum bot-tune "p-$first.csv"
