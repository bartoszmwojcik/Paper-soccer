#!/usr/bin/env bash
# Measurement 2b of the where-it08-loses note: the 30 first losses of
# search-learned-mlp:250000 in m1b-500000.csv, replayed, and 16 jittered games
# of the same matchup from the positions after the given ks. Run from a job
# directory holding bot-tune built from PR #249 (24669e3) and m1b-500000.csv,
# through offload with --cpu 3. The run is split by ks over two hosts:
# m2b.sh 0,30 and m2b.sh 10,20,40.
set -euo pipefail
ks="${1:?usage: m2b.sh KS (e.g. 0,30)}"
out="m2b-${ks//,/-}.csv"
./bot-tune from-positions "$out" m1b-500000.csv --loser search-learned-mlp:250000 --losses 30 --ks "$ks" --games 16 --jitter 0.15 +RTS -N3 -A64m -RTS
sha256sum bot-tune m1b-500000.csv "$out"
