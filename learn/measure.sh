#!/usr/bin/env bash
# Measurement M1-M3 of the learned evaluation (E30-S01, spec
# .ai/specs/2026-12-01-learned-eval-bot.md, "Measurement (stage 1)"), on the
# machine it runs on. Self-play uses 3 cores (Q7: the app keeps one).
#
#   learn/measure.sh OUTDIR [BOT_TUNE]
#
# M1: games per hour at 2 000, 10 000 and 50 000 nodes, zero weights and the
#     E08 weights mapped to the model (bot-tune selfplay prints it).
# M2: the leaf cost per 200 000-node search (bot-tune leafcost).
# M3: rows per game, bytes per 1000 games, load time (learn/load.py).
#
# Seeds 900001 and up: outside the training (100000+), gate (500000+) and
# control (3001-3030) ranges, so no later series reuses them.
set -euo pipefail
out=${1:?usage: learn/measure.sh OUTDIR [BOT_TUNE]}
bt=${2:-$(cabal list-bin bot-tune)}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
cd "$out"
"$bt" model zero.json --weights zero
"$bt" model e08.json --weights e08
# games per budget: about the same wall time each
declare -A games=([2000]=300 [10000]=150 [50000]=60)
for w in zero e08; do
  for n in 2000 10000 50000; do
    f="m1-$w-$n.csv.gz"
    echo "== M1 $w $n nodes, ${games[$n]} games"
    "$bt" selfplay "$f" --model "$w.json" --nodes "$n" --first 900001 --seeds "${games[$n]}" +RTS -N3 | tail -1 | tee "m1-$w-$n.txt"
    python3 "$here/load.py" "$f" | tee -a "m1-$w-$n.txt"
  done
done
echo "== M2 leaf cost, one core"
"$bt" leafcost --seeds 4 --model zero.json --model e08.json +RTS -N1 | tee m2.txt
echo "== M3 a window of three files"
python3 "$here/load.py" m1-zero-2000.csv.gz m1-e08-2000.csv.gz m1-zero-10000.csv.gz | tee m3.txt
