#!/usr/bin/env bash
# E44-S01 (#233): the A-more fits, their static scores of E43's children and
# the report. Run through offload (--cpu 3) from a job directory holding
# learn/*.py, data/ (mlp-a's data iterations), base-cache.npz (#204's
# cache.npz), wheels/ (numpy and the torch CPU wheels), uv, bot-tune (built
# from this commit), it06.json and positions.txt (E43's).
set -euo pipefail
./uv venv -q --python 3.12 venv
./uv pip install -q --python venv/bin/python --no-index --find-links wheels torch numpy
PY=venv/bin/python
mkdir -p out
$PY learn/a_more.py cache out/cache.npz base-cache.npz data > out/cache.log
fit() { $PY learn/a_more.py fit out/cache.npz "$2" "out/pred-$1-$2.npz" --iterations "$3" --json "out/$1-$2.json" > "out/fit-$1-$2.log" 2>&1; }
fit base 64 6-8 & fit more3-22 64 3-22 & fit more6-22 64 6-22 & wait
fit base 128 6-8 & fit more3-22 128 3-22 & fit more6-22 128 6-22 & wait
specs=()
for m in base-64 more3-22-64 more6-22-64 base-128 more3-22-128 more6-22-128; do
  ./bot-tune score "out/score-$m.csv" --static --model "out/$m.json" --positions positions.txt \
    --replay-model it06.json --replay-nodes 10000 --random 4 --arms 6 +RTS -N3 -A64m -RTS > "out/score-$m.log"
  specs+=("${m%-*}/${m##*-}=out/score-$m.csv")
done
echo "${specs[@]}" > out/specs.txt
sha256sum bot-tune it06.json positions.txt base-cache.npz out/*.json out/score-*.csv
