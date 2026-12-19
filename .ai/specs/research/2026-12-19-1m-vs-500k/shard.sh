#!/usr/bin/env bash
# E49-S01 (#282): search-learned-mlp at 1M nodes against 500k, head to head,
# from the empty board with 3 random complete moves and +-15% node jitter.
# One shard of the 400-game match: seeds FIRST .. FIRST+N-1, both seats.
# Run from a job directory holding bot-tune, through offload with --cpu 3.
# Resumable: the tournament skips games already in the output file.
# Shards play exactly the games a single run would: every game's start and
# jitter are drawn from its own seed.
set -euo pipefail
first="$1"; n="$2"; big="${3:-search-learned-mlp:1000000}"; small="${4:-search-learned-mlp:500000}"
out="m-$first.csv"
./bot-tune tournament "$out" --empty --random 3 --jitter 0.15 --first "$first" --seeds "$n" "$big" "$small" +RTS -N3 -A64m -RTS
sha256sum bot-tune "$out"
