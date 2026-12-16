#!/usr/bin/env bash
# The opening clock at the server's budget (E50-S01d, #278): level 5 at 500k
# nodes (the server's 1 s) with 2M for its first 10 own moves (4 s) against
# plain level 5 at 500k. The starts, the match, the Elo and the classes (the
# rule's inputs), then the node calibration on the bench corpus and the
# move-agreement diagnostic (reported only). Run from a job directory holding
# bot-tune built from origin/main, classes.py and corpus.csv
# (bench/corpus.csv), through offload with --cpu 3. Resumable: the tournament
# skips games already in oc.csv.
set -euo pipefail
deep="search-learned-mlp:500000+open:10:2000000"
plain="search-learned-mlp:500000"
./bot-tune starts starts.csv --random 3 --first 10001 --seeds 200 | tee starts.out
./bot-tune tournament oc.csv --empty --random 3 --jitter 0.15 --first 10001 --seeds 200 "$deep" "$plain" +RTS -N3 -A64m -RTS
./bot-tune elo oc.csv --anchor "$plain" --boot 1000 --clusters starts.csv | tee elo.out
python3 classes.py oc.csv | tee classes.out
# calibration: the played iteration's nodes and depth at both budgets, one
# position at a time, on the 300 positions of the bench corpus
./bot-tune bench corpus.csv --with search-learned-mlp:500000 --out bench-500k.csv +RTS -N1 -A64m -RTS > bench-500k.out &
p500=$!
./bot-tune bench corpus.csv --with search-learned-mlp:2000000 --out bench-2m.csv +RTS -N1 -A64m -RTS > bench-2m.out &
p2m=$!
wait "$p500"
wait "$p2m"
./bot-tune agree agree.csv oc.csv --who "$plain" --deep search-learned-mlp:2000000 --kmax 20 --first 10001 --seeds 60 --empty --random 3 --jitter 0.15 +RTS -N3 -A64m -RTS | tee agree.out
sha256sum bot-tune starts.csv oc.csv bench-500k.csv bench-2m.csv agree.csv
