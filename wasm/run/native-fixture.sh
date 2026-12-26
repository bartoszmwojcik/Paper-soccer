#!/bin/sh
# Writes the native side of the wasm identity test (wasm/run/identity.mjs):
# the fixture game test/fixtures/training-game.txt graded by
# `bot-tune grade --scheme 1b --no-ladder` with the release model (it08) at
# 20 000 and 200 000 nodes, rows and evaluations (--evals), into
# test/fixtures/training-game-N.csv and training-game-N.jsonl. Run it from
# anywhere after an engine change that moves native results (the haskell
# CI job checks the 20 000-node files; the wasm job checks wasm against all four).
set -e
cd "$(dirname "$0")/../.."
bin=${BOT_TUNE:-$(cabal list-bin bot-tune)}
for n in 20000 200000; do
  "$bin" grade "test/fixtures/training-game-$n.csv" test/fixtures/training-game.txt \
    --model learn/runs/mlp-a/models/it08.json --nodes "$n" --scheme 1b --no-ladder \
    --evals "test/fixtures/training-game-$n.jsonl"
done
