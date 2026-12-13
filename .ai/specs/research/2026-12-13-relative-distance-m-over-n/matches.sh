#!/usr/bin/env bash
# #209 matches, through offload: the direct bot (hand weights on NQ) and the
# fitted bot (linear-NQ) against #206's panel, seeds 1001-1050, both colours.
# 6 single-threaded processes: each bot's seeds in three parts. The MLP keeps
# the id of the E34 files, so its model lies at learn/runs/mlp-a/models/it08.json.
set -u
cd "$(dirname "$0")"
BIN=./bot-tune-192ec73
opp=(search-access:200000 strong search-learned-g3:200000 search-learned:200000@learn/runs/mlp-a/models/it08.json)
mkdir -p games
series() {
  local name=$1; shift
  local i from to
  for i in 0 1 2; do
    from=$((1001 + 50 * i / 3)) to=$((1001 + 50 * (i + 1) / 3))
    $BIN tournament games/$name.part$i.csv --first $from --seeds $((to - from)) "$@" +RTS -N1 -A64m > games/$name.part$i.log 2>&1 &
  done
}
series hand-q --with search-moveq:200000 search-moveq:200000 "${opp[@]}"
series fitted-q --with search-moveq:200000@games/linear-NQ.txt search-moveq:200000@games/linear-NQ.txt "${opp[@]}"
wait
for name in hand-q fitted-q; do
  head -1 games/$name.part0.csv > games/$name.csv
  for i in 0 1 2; do tail -n +2 games/$name.part$i.csv; done >> games/$name.csv
  echo "$(date -u +%FT%TZ) $name: $(($(wc -l < games/$name.csv) - 1)) games"
done
