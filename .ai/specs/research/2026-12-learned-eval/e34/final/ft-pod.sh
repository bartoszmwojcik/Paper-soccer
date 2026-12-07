#!/usr/bin/env bash
# Block FT (E34-S04, #165; addendum J2): the final tournament by node count on
# a pod, through learn/pod-block.sh (ledger, budget, dead-man switch).
#
#   BOT_TUNE=static-bot-tune ft-pod.sh HOURS OUTDIR
#
# Run from the repository root (or a copy with learn/ and .ai/specs/research/):
# the bundle holds the static binary, the two MLP model files, these scripts
# and the chunk list of `plan.sh counts`. No checkout, no credential on the pod.
set -euo pipefail
hours=${1:?usage: ft-pod.sh HOURS OUTDIR} out=${2:?usage: ft-pod.sh HOURS OUTDIR}
bin=${BOT_TUNE:?set BOT_TUNE to a static bot-tune (learn/build-static.sh)}
here=.ai/specs/research/2026-12-learned-eval/e34/final
if readelf -d "$bin" | grep -q NEEDED; then echo "$bin is not static" >&2; exit 2; fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
b=$tmp/bundle
mkdir -p "$b"
cp "$bin" "$b/bot-tune"
cp --parents learn/runs/mlp-a/models/it08.json learn/runs/mlp-b/models/it02.json "$here"/{bots.sh,chunks.sh,plan.sh} "$b/"
"$here/plan.sh" counts >"$b/list"
tar czf "$tmp/ft.tgz" -C "$tmp" bundle
TYPE=${TYPE:-cpu3c-16-32}
learn/pod-block.sh "$hours" --block FT --type "$TYPE" --job "$here/job-ft.sh" --file "$tmp/ft.tgz" --out "$out"
