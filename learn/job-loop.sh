#!/usr/bin/env bash
# The loop's job on a pod (E31-S02, #138), started by learn/pod-block.sh and
# sent by learn/pod-loop.sh: unpack the bundle, then run learn/loop.sh on all
# cores. The run directory is in ./out, which pod-block.sh pulls while the job
# works, so an interruption loses at most the iteration in progress.
#
#   bash job-loop.sh CORES      (next to loop.tgz)
set -euo pipefail
c=${1:?usage: job-loop.sh CORES}
cd "$(dirname "$0")"
tar xzf loop.tgz
mkdir -p out
[[ -d out/run ]] || mv bundle/run out/run
export PYTHONPATH=$PWD/bundle/pylib PYTHONDONTWRITEBYTECODE=1
python3 -c 'import sys, numpy; print("python", sys.version.split()[0], "numpy", numpy.__version__)'
{ lscpu | grep -E "Model name|^CPU\(s\)"; echo "cores used: $c"; sha256sum bundle/bot-tune; } | tee out/machine.txt
printf '[{"host": "local", "cores": %d}]\n' "$c" >bundle/machines.json
mapfile -t args <bundle/args
exec bundle/learn/loop.sh "${args[0]}" out/run "${args[@]:1}" --bot-tune "$PWD/bundle/bot-tune" --machines bundle/machines.json --work "$PWD/work"
