#!/usr/bin/env bash
# Measurement 1 of the where-it08-loses note: level 5's search and model at
# 75 000 nodes against the same at N nodes (150000 or 300000), seeds
# 7001-7200, both seats, bot-tune's 4 seeded opening passes, no extra random
# moves. Run from a job directory holding bot-tune built from this commit,
# through offload with --cpu 3.
set -euo pipefail
n="${1:?usage: m1.sh NODES (150000 or 300000)}"
base=search-learned-mlp:75000
./bot-tune tournament "m1-$n.csv" --first 7001 --seeds 200 --with "$base" "$base" "search-learned-mlp:$n" +RTS -N3 -A64m -RTS
sha256sum bot-tune "m1-$n.csv"
