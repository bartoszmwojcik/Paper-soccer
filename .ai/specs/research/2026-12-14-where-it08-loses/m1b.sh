#!/usr/bin/env bash
# Measurement 1b of the where-it08-loses note: level 5's search and model at
# 250 000 nodes (its 1 s clock on prodesk1, measured by probe/) against the
# same at N nodes (500000 or 1000000), seeds 7201-7400, both seats, bot-tune's
# 4 seeded opening passes. Run from a job directory holding bot-tune built
# from main 30139ce, through offload with --cpu 3.
set -euo pipefail
n="${1:?usage: m1b.sh NODES (500000 or 1000000)}"
base=search-learned-mlp:250000
./bot-tune tournament "m1b-$n.csv" --first 7201 --seeds 200 --with "$base" "$base" "search-learned-mlp:$n" +RTS -N3 -A64m -RTS
sha256sum bot-tune "m1b-$n.csv"
