#!/usr/bin/env bash
# Playouts of early and late positions (PR #204, follow-up). 3 of 4 cores (Q7).
cd ~/node-matrix
nice -n 10 ./bot-tune-ec3ed4b playouts early/playouts.csv --model models/it06.json --nodes 10000 --random 4 --positions early/positions.txt --seeds 24 --eps 0.1 +RTS -N3 -A64m -RTS > early/playouts.log 2>&1 || { echo "playouts failed" > early.end; exit 1; }
venv/bin/python learn/early_positions.py report early/playouts.csv early/sample.npz --json early/report.json > early/report.log 2>&1
venv/bin/python learn/early_positions.py phases out/cache.npz out/pred-linear.npz out/pred-A128.npz out/pred-B128.npz > early/phases.json 2>&1
echo "done $?" > early.end
