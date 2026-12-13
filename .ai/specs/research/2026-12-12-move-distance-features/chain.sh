#!/usr/bin/env bash
# #206 on prodesk1 as claude-admin, in ~/move-features, after replay.sh:
# fidelity, the offline comparison, the fitted weights, then the matches.
# 3 of 4 cores (Q7). Stops on any fidelity mismatch.
cd ~/move-features
set -u
while [ ! -f replay.end ]; do sleep 60; done
BIN=$(ls bot-tune-* | tail -1)
PY="nice -n 10 venv/bin/python learn/move_features.py"
mkdir -p out games
for i in it06 it07 it08; do
  $PY fidelity data/$i.csv.gz ~/learn-e34/learn/runs/mlp-a/data/$i > out/fidelity-$i.json || { echo "fidelity $i failed" > chain.end; exit 1; }
done
# exactly the games of #204 (its cache.npz): a dedupe on these columns would drop more
$PY cache out/cache.npz data/it06.csv.gz data/it07.csv.gz data/it08.csv.gz --keep-seeds seeds204.txt.gz > out/cache.json
for s in A N AN; do $PY linear out/cache.npz $s out/pred-linear-$s.npz; done
$PY hand out/cache.npz out/pred-hand.npz
$PY weights out/cache.npz out/linear-N.txt
run() { $PY fit out/cache.npz $1 $2 out/pred-$1$2.npz > out/fit-$1$2.log 2>&1; }
run A 64 & run N 64 & run AN 64 & wait
run A 128 & run N 128 & run AN 128 & wait
$PY report out/cache.npz out/pred-*.npz --json out/report.json > out/report.log 2>&1
echo "$(date -u +%FT%TZ) offline done" >> chain.log
# the matches: both bots against the four opponents, seeds 1001-1050, both colours
opp=(search-access:200000 strong search-learned-g3:200000 search-learned:200000@learn/runs/mlp-a/models/it08.json)
cp out/linear-N.txt games/linear-N.txt
series() {
  local name=$1; shift
  local i from to pids=()
  for i in 0 1 2; do
    from=$((1001 + 50 * i / 3)) to=$((1001 + 50 * (i + 1) / 3))
    nice -n 10 ./$BIN tournament games/$name.part$i.csv --first $from --seeds $((to - from)) "$@" +RTS -N1 -A64m >> games/$name.part$i.log 2>&1 &
    pids+=($!)
  done
  for i in "${pids[@]}"; do wait "$i"; done
  head -1 games/$name.part0.csv > games/$name.csv
  for i in 0 1 2; do tail -n +2 games/$name.part$i.csv; done >> games/$name.csv
  echo "$(date -u +%FT%TZ) $name: $(($(wc -l < games/$name.csv) - 1)) games" >> chain.log
}
series hand --with search-moves:200000 search-moves:200000 "${opp[@]}"
series fitted --with search-moves:200000@games/linear-N.txt search-moves:200000@games/linear-N.txt "${opp[@]}"
echo done > chain.end
