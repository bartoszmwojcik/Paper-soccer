#!/usr/bin/env bash
# The opening's ceiling, follow-up with 3 random moves (E50-S01c, epic #266):
# rule 3 of E50-S01b (#274). The new starts and match, then the Elo and classes
# of the new games pooled with S01b's. Run from a job directory holding
# bot-tune built from this branch, classes.py and S01b's starts.csv and oc.csv
# (as starts2.csv and oc2.csv), through offload with --cpu 3. Resumable: the
# tournament skips games already in oc3.csv.
set -euo pipefail
deep="search-learned-mlp:250000+open:10:1000000"
plain="search-learned-mlp:250000"
./bot-tune starts starts3.csv --random 3 --first 9601 --seeds 200 | tee starts3.out
./bot-tune tournament oc3.csv --empty --random 3 --jitter 0.15 --first 9601 --seeds 200 "$deep" "$plain" +RTS -N3 -A64m -RTS
{ cat starts2.csv; tail -n +2 starts3.csv; } > starts-pooled.csv
{ cat oc2.csv; tail -n +2 oc3.csv; } > oc-pooled.csv
./bot-tune elo oc2.csv oc3.csv --anchor "$plain" --boot 1000 --clusters starts-pooled.csv | tee elo-pooled.out
./bot-tune elo oc3.csv --anchor "$plain" --boot 1000 --clusters starts3.csv | tee elo3.out
python3 classes.py oc-pooled.csv | tee classes-pooled.out
python3 classes.py oc3.csv | tee classes3.out
sha256sum bot-tune starts3.csv oc3.csv starts-pooled.csv oc-pooled.csv
