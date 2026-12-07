#!/usr/bin/env bash
# The pod's job for block FT (E34-S04, #165), started by learn/pod-block.sh:
# unpack the bundle (bot-tune, the two MLP files, these scripts, the chunk
# list) and play every chunk on all cores. Results go to ./out, which
# pod-block.sh pulls while the job works.
#
#   bash job-ft.sh CORES      (next to ft.tgz)
set -euo pipefail
c=${1:?usage: job-ft.sh CORES}
cd "$(dirname "$0")"
tar xzf ft.tgz
mkdir -p out
{ lscpu | grep -E "Model name|^CPU\(s\)"; echo "cores used: $c"; sha256sum bundle/bot-tune; } | tee out/machine.txt
cd bundle
chmod +x bot-tune
bash .ai/specs/research/2026-12-learned-eval/e34/final/chunks.sh "$PWD/bot-tune" "$PWD/../out" "$c" list
