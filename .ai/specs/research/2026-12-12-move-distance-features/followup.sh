#!/usr/bin/env bash
# #206 follow-up (the ball's position) on prodesk1 as claude-admin, in ~/move-features,
# after chain.sh: NB = the six + progress, centre. 2 cores.
cd ~/move-features
set -eu
PY="nice -n 10 venv/bin/python learn/move_features.py"
$PY linear out/cache.npz NB out/pred-linear-NB.npz
$PY fit out/cache.npz NB 64 out/pred-NB64.npz > out/fit-NB64.log 2>&1 &
$PY fit out/cache.npz NB 128 out/pred-NB128.npz > out/fit-NB128.log 2>&1 &
wait
$PY report out/cache.npz out/pred-*.npz --json out/report-followup.json > out/report-followup.log 2>&1
echo done > followup.end
