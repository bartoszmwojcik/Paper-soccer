#!/usr/bin/env bash
# E49-S02 (#298): a search variant of level 5 against plain level 5 at
# 500k nodes, from the empty board with 3 random complete moves and +-15%
# node jitter. One shard of a 400-game match: seeds FIRST .. FIRST+N-1, both
# seats. VARIANT is the modifier: lmr:off (match a) or order:leaf (match b).
# Run from a job directory holding bot-tune, through offload with --cpu 3.
# Resumable: the tournament skips games already in the output file. Shards
# play exactly the games a single run would: every game's start and jitter
# are drawn from its own seed.
set -euo pipefail
first="$1"; n="$2"; variant="$3"
base="search-learned-mlp:500000"
case "$variant" in
  lmr:off) tag=a ;;
  order:leaf) tag=b ;;
  *) echo "unknown variant $variant" >&2; exit 2 ;;
esac
out="$tag-$first.csv"
./bot-tune tournament "$out" --empty --random 3 --jitter 0.15 --first "$first" --seeds "$n" "$base+$variant" "$base" +RTS -N3 -A64m -RTS
sha256sum bot-tune "$out"
