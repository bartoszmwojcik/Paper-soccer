#!/usr/bin/env bash
# The opening's ceiling, confirmed with games that differ (E50-S01b, #274):
# the starts, the match, the move-agreement diagnostic, the Elo and the
# classes of this note. Run from a job directory holding bot-tune built from
# the PR and classes.py, through offload with --cpu 3. Resumable: the
# tournament skips games already in oc.csv.
set -euo pipefail
deep="search-learned-mlp:250000+open:10:1000000"
plain="search-learned-mlp:250000"
./bot-tune starts starts.csv --random 2 --first 9201 --seeds 200 | tee starts.out
./bot-tune tournament oc.csv --empty --random 2 --jitter 0.15 --first 9201 --seeds 200 "$deep" "$plain" +RTS -N3 -A64m -RTS
./bot-tune agree agree.csv oc.csv --who "$plain" --deep search-learned-mlp:1000000 --kmax 20 --first 9201 --seeds 60 --empty --random 2 --jitter 0.15 +RTS -N3 -A64m -RTS | tee agree.out
./bot-tune elo oc.csv --anchor "$plain" --boot 1000 --clusters starts.csv | tee elo.out
python3 classes.py oc.csv | tee classes.out
sha256sum bot-tune starts.csv oc.csv agree.csv
