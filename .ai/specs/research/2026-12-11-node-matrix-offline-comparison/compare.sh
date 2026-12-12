#!/usr/bin/env bash
# After replay.sh: fidelity of it08, then Stage 1 and 2 (PR #204). Stops on any mismatch.
cd ~/node-matrix
while [ ! -f replay.end ]; do sleep 60; done
PY="nice -n 10 venv/bin/python learn/matrix_compare.py"
for i in it06 it07 it08; do
  $PY fidelity data/$i.csv.gz ~/learn-e34/learn/runs/mlp-a/data/$i > fidelity-$i.json || { echo "fidelity $i failed" > compare.end; exit 1; }
done
mkdir -p out
$PY cache out/cache.npz data/it06.csv.gz data/it07.csv.gz data/it08.csv.gz > out/cache.json
$PY linear out/cache.npz out/pred-linear.npz
run() { $PY fit out/cache.npz $1 $2 out/pred-$1$2.npz > out/fit-$1$2.log 2>&1; }
run A 64 & run B 64 & run C 64 & wait
run A 128 & run B 128 & run C 128 & wait
$PY report out/cache.npz out/pred-*.npz --json out/report.json > out/report.log 2>&1
echo "done $?" > compare.end
