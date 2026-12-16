#!/usr/bin/env bash
# The opening's ceiling (E50-S01, #267): the match and the move-agreement
# diagnostic of this note. Run from a job directory holding bot-tune built
# from the PR, through offload with --cpu 3. Resumable: the tournament skips
# games already in oc.csv.
set -euo pipefail
deep="search-learned-mlp:250000+open:10:1000000"
plain="search-learned-mlp:250000"
./bot-tune tournament oc.csv --empty --jitter 0.15 --first 9001 --seeds 200 "$deep" "$plain" +RTS -N3 -A64m -RTS
./bot-tune agree agree.csv oc.csv --who "$plain" --deep search-learned-mlp:1000000 --kmax 20 --first 9001 --seeds 60 --empty --jitter 0.15 +RTS -N3 -A64m -RTS | tee agree.out
./bot-tune elo oc.csv --anchor "$plain" --boot 1000 | tee elo.out
sha256sum bot-tune oc.csv agree.csv
