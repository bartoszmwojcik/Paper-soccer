#!/usr/bin/env bash
# E50-S05 (#281): one Elo table of the server's levels 1-5 and level 5 with
# the opening book, from the empty board, both seats per seed. The book match:
# 2 random complete moves (every start in the book's exhaustive plies) and
# +-15% node jitter. The ladder pairs: 3 random moves (482 starts); jitter
# only where both sides search by nodes (bot-tune refuses it for ab levels). Run as claude-admin on prodesk1 from
# a job directory holding bot-tune, shard.sh, shard-run.py, classes.py and
# level5.book (the S02 build):  nohup ./run.sh > run.log 2>&1 &
# Each match is one tune/shard.sh run over its seed range (resumable: run
# again with the same arguments); then the starts, the Elo, the classes and
# the book's hit rate.
set -euo pipefail
L1=ab2; L2=ab4; L3=ab-retreat4; L4=search-access:500000; L5=search-learned-mlp:500000
BK="$L5+book:level5.book"
match() { # NAME FIRST N SHARDS "START FLAGS" A B
  local d="$1"; mkdir -p "$d"; cp --update=none bot-tune shard.sh shard-run.py level5.book "$d"/
  (cd "$d" && ./shard.sh . --seeds "$2" "$3" --shards "$4" --cpu 3 --mem 3G --exclude-host prodesk1 --est 1h \
    -- ./bot-tune tournament '{out}' --empty $5 --first '{first}' --seeds '{count}' "$6" "$7" +RTS -N3 -A64m -RTS)
  cp "$d/merged.csv" "$d.csv"; cp "$d/manifest.json" "$d.manifest.json"
}
# the starts and their clusters: 2 moves for the book match, 3 for the ladder
./bot-tune starts starts2.csv --random 2 --first 40001 --seeds 2500 | tee starts.out
./bot-tune starts starts3.csv --random 3 --first 43801 --seeds 3200 | tee -a starts.out
{ cat starts2.csv; tail -n +2 starts3.csv; } > starts.csv
match book   40001 2500 25 "--random 2 --jitter 0.15" "$BK" "$L5"
match l4-l5  44201  400  4 "--random 3 --jitter 0.15" "$L4" "$L5"
match l3-l4  43801  400  4 "--random 3" "$L3" "$L4"
match l2-l3  44601 1200  6 "--random 3" "$L2" "$L3"
match l1-l2  45801 1200  6 "--random 3" "$L1" "$L2"
./bot-tune elo book.csv --anchor "$L5" --boot 1000 --clusters starts.csv | tee elo-book.out
./bot-tune elo book.csv l4-l5.csv l3-l4.csv l2-l3.csv l1-l2.csv --anchor "$L5" --boot 1000 --clusters starts.csv | tee elo-table.out
python3 classes.py book.csv "$BK" | tee classes.out
# the hit rate replays each game's opening by search, about as heavy as the match:
# through offload on a worker, on the first 200 seeds (400 games) of the book match
mkdir -p cov && cp --update=none bot-tune level5.book book.csv cov/
(cd cov && ~/offload/bin/offload --cpu 3 --mem 3G --est 1h --name e50-s05-coverage --where prodesk2 --no-fallback -- \
  ./bot-tune book-coverage level5.book book.csv --who "$BK" --empty --random 2 --jitter 0.15 --first 40001 --seeds 200 +RTS -N3 -RTS) | tee coverage.out
sha256sum bot-tune level5.book starts.csv book.csv l4-l5.csv l3-l4.csv l2-l3.csv l1-l2.csv
