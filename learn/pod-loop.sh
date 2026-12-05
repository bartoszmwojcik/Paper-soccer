#!/usr/bin/env bash
# Run the learning loop for one block on a pod (E31-S02, #138; spec
# .ai/specs/2026-12-01-learned-eval-bot.md, R2, R3): learn/loop.sh there, on
# every core, instead of here.
#
#   learn/pod-loop.sh HOURS BLOCK RUN [run | selfplay FIRST-LAST | control MODEL]
#
#   HOURS, BLOCK  as for learn/pod-block.sh, which does the pod's whole life and
#                 the budget; `run` (the default) gets HOURS minus 9 minutes, for
#                 the start of the pod and the last pull, as its own budget
#   RUN           the run directory (learn/loop.sh init); what the pod has done is
#                 pulled into learn/runs/.pod-BLOCK while it works and copied into
#                 RUN at the end, also after a failure. Run the same command again
#                 (another BLOCK), or learn/loop.sh here, to go on.
#
# $BOT_TUNE is a static binary from learn/build-static.sh, $TYPE the pod type
# (cpu3c-16-32, measured in R0). The pod gets that binary, the loop's scripts,
# the reference games, numpy and the run with its last data window: no checkout,
# no build, no credential. numpy comes as its wheel from PyPI, fetched here once
# into $WHEELS (~/.cache/ps-learn). An MLP run (config "model": "mlp", E34) also
# gets mlp.py, train_mlp.py and torch for the CPU with its dependencies, as the
# wheels listed with their checksums in learn/torch-wheels.sha256.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
usage="usage: BOT_TUNE=FILE learn/pod-loop.sh HOURS BLOCK RUN [run | selfplay FIRST-LAST | control MODEL]"
hours=${1:?$usage} block=${2:?$usage} run=${3:?$usage}
shift 3
bin=${BOT_TUNE:?$usage}
numpy=2.1.3 python=3.12   # python: that of the pod image, Ubuntu 24.04
# PyPI's checksum of numpy-2.1.3-cp312-cp312-manylinux_2_17_x86_64.manylinux2014_x86_64.whl
numpy_sha=2312b2aa89e1f43ecea6da6ea9a810d06aae08321609d8dc0d0eda6d946a541b
wheels=${WHEELS:-$HOME/.cache/ps-learn}
[[ $hours =~ ^[0-9]*\.?[0-9]+$ && $block =~ ^[A-Za-z0-9-]+$ && -f $run/config.json && -f $bin ]] || { echo "$usage" >&2; exit 2; }
if readelf -d "$bin" | grep -q NEEDED; then echo "$bin is not static, build it with learn/build-static.sh" >&2; exit 2; fi
run=$(cd "$run" && pwd)
out=$here/runs/.pod-$block
[[ ! -d $out ]] || rmdir "$out" 2>/dev/null || true   # empty: a try that got no pod
[[ ! -e $out ]] || { echo "$out exists: give the block another name, or merge it into the run and remove it" >&2; exit 2; }

(($#)) || set -- run
if [[ $1 == run ]]; then
  left=$(python3 -I -c 'import sys; print(round(float(sys.argv[1]) - 0.15, 3))' "$hours")
  # 9 minutes here and 15 for the control match leave nothing to play in less
  [[ $(python3 -I -c 'import sys; print(float(sys.argv[1]) >= 0.5)' "$hours") == True ]] || { echo "$hours h is too short for a run, the least is 0.5" >&2; exit 2; }
  set -- "$@" --hours "$left" --control-minutes 15
fi

# a command that cannot start must not cost a pod
"$here/loop.sh" "$1" "$run" "${@:2}" --check --bot-tune "$bin"

# one loop at a time on a run, here or on a pod
exec 8>"$run/.lock"
flock -n 8 || { echo "a loop is working on $run" >&2; exit 1; }

mkdir -p "$wheels"
whl=$(find "$wheels" -name "numpy-$numpy-cp${python/./}-*x86_64.whl" | head -1)
if [[ -z $whl ]]; then
  python3 -m pip download -q --no-deps --only-binary :all: --python-version $python --platform manylinux2014_x86_64 -d "$wheels" "numpy==$numpy"
  whl=$(find "$wheels" -name "numpy-$numpy-cp${python/./}-*x86_64.whl" | head -1)
fi
echo "$numpy_sha  $whl" | sha256sum -c --quiet
mlp=$([[ $(jq -r '.model // "linear"' "$run/config.json") == mlp ]] && echo 1 || true)
if [[ -n $mlp ]]; then
  tw=$wheels/torch
  mkdir -p "$tw"
  if ! (cd "$tw" && sha256sum -c --quiet "$here/torch-wheels.sha256" 2>/dev/null); then
    python3 -m pip download -q --only-binary :all: --python-version $python --platform manylinux_2_28_x86_64 \
      --platform manylinux2014_x86_64 --platform manylinux_2_17_x86_64 -d "$tw" "torch==2.15.0" \
      --index-url https://download.pytorch.org/whl/cpu --extra-index-url https://pypi.org/simple
    (cd "$tw" && sha256sum -c --quiet "$here/torch-wheels.sha256")
  fi
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
b=$tmp/bundle
mkdir -p "$b/learn" "$b/pylib" "$b/run"
cp "$bin" "$b/bot-tune"
chmod +x "$b/bot-tune"
cp "$here"/{loop.sh,loop.py,train.py,load.py} "$b/learn/"
python3 -m zipfile -e "$whl" "$b/pylib"
if [[ -n $mlp ]]; then
  cp "$here"/{mlp.py,train_mlp.py} "$b/learn/"
  awk '{print $2}' "$here/torch-wheels.sha256" | while read -r w; do python3 -m zipfile -e "$tw/$w" "$b/pylib"; done
fi
printf '%s\n' "$@" >"$b/args"
python3 -I - "$run/config.json" <<'PY' >"$tmp/reference"
import json, sys
print("\n".join(json.load(open(sys.argv[1]))["reference"]))
PY
window=$(jq .window "$run/config.json")
(cd "$root" && cp --parents $(<"$tmp/reference") "$b/")
# the run without its scratch, and of the data only what the next window needs
rsync -a --exclude data --exclude work --exclude .lock --exclude '*.tmp' "$run/" "$b/run/"
mkdir -p "$b/run/data"
[[ ! -d $run/data ]] || (cd "$run/data" && find . -mindepth 1 -maxdepth 1 -type d | sort | tail -n "$window" | xargs -r cp -r -t "$b/run/data")
tar czf "$tmp/loop.tgz" -C "$tmp" bundle

# In the background, so that a signal to this script ends the block in order
# (the pod is terminated, the last results pulled) and the merge still happens.
pid=''
trap '[[ -z $pid ]] || kill -TERM "$pid" 2>/dev/null || true' INT TERM HUP
"$here/pod-block.sh" "$hours" --block "$block" --type "${TYPE:-cpu3c-16-32}" --job "$here/job-loop.sh" --file "$tmp/loop.tgz" --out "$out" 8>&- &
pid=$!
while :; do
  status=0
  wait "$pid" || status=$?   # also returns on a signal, with the block still ending
  kill -0 "$pid" 2>/dev/null || break
done
trap '' INT TERM HUP
if [[ -d $out/run ]]; then
  rsync -a --exclude '*.tmp' --exclude .lock "$out/run/" "$run/"
  echo "the results are in $run"
fi
exit "$status"
