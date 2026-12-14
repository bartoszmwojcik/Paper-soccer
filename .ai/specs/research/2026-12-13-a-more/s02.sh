#!/usr/bin/env bash
# E44-S02 (#234): A-more (more3-22/64, chosen by validation in S01) refitted
# with the bot rows of replay.sh, S01's fits carried to the new cache, the
# new model's static scores of E43's children. Run through offload (--cpu 1)
# from a job directory holding s01.sh's inputs plus bots.csv (replay.sh) and
# s01's out/pred-{base,more3-22}-64.npz and out/{base,more3-22}-64.json.
set -euo pipefail
./uv venv -q --python 3.12 venv
./uv pip install -q --python venv/bin/python --no-index --find-links wheels torch numpy
PY=venv/bin/python
$PY learn/a_more.py cache out/cache-bots.npz base-cache.npz data --bots bots.csv > out/cache-bots.log
for m in base-64 more3-22-64; do
  $PY learn/a_more.py extend out/cache-bots.npz "out/pred-$m.npz" "out/$m.json" "out/pred-$m-bots.npz"
done
$PY learn/a_more.py fit out/cache-bots.npz 64 out/pred-more3-22+bots-64.npz --iterations 3-22 --bots --json out/more3-22+bots-64.json > out/fit-more3-22+bots-64.log 2>&1
./bot-tune score out/score-more3-22+bots-64.csv --static --model out/more3-22+bots-64.json --positions positions.txt \
  --replay-model it06.json --replay-nodes 10000 --random 4 --arms 6 +RTS -N1 -A64m -RTS > out/score-more3-22+bots-64.log
sha256sum bots.csv out/more3-22+bots-64.json out/score-more3-22+bots-64.csv
