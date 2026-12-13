#!/usr/bin/env bash
# E45-S02 (#236): A with and without extra targets on the it08 window. Run
# from a job directory holding extra.py, learn/ (the repository's learn/*.py),
# bot-tune (built from this commit), start.json, it06.json and the inputs
# below, through offload on prodesk1 with --cpu 3 (the torch venv of #204 is
# only there).
set -euo pipefail
PY="${PY:-$HOME/node-matrix/venv/bin/python} -B"
export LEARN="$PWD/learn"
DATA=$HOME/learn-e34/learn/runs/mlp-a/data
$PY extra.py prepare data.npz $DATA/it06 $DATA/it07 $DATA/it08 --check $HOME/node-matrix/out/cache.npz > prepare.json
printf '%s\n' 0 0.1 0.3 1 3 | xargs -P 3 -I{} sh -c "$PY extra.py fit data.npz start.json {} out > fit-{}.log 2>&1"
names=()
for m in out/model-L*.json; do
  n=$(basename "$m" .json); n=${n#model-}
  ./bot-tune score "score-$n.csv" --static --model "$m" --positions ranking/positions.txt \
    --replay-model it06.json --replay-nodes 10000 --random 4 --arms 6 +RTS -N3 -A64m -RTS
  names+=("$n=score-$n.csv")
done
$PY extra.py report data.npz out --early205 early205/playouts.csv early205/positions.txt --forced step0/score-200k.csv \
  --ranking ranking/playouts.csv static=ranking/score-static.csv 200k=ranking/score-200k.csv "${names[@]}" \
  --json report.json > report.log
sha256sum bot-tune start.json it06.json data.npz out/model-L*.json score-L*.csv report.json
