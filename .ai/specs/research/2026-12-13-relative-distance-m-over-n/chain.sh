#!/usr/bin/env bash
# #209 on prodesk1 as claude-admin, in ~/move-q, after the replay:
# fidelity, the #206 columns, the cache (#206's rows), the fits, the report,
# the weights of linear-NQ. #206's outputs are in ~/move-features.
# Stops on any mismatch.
cd ~/move-q
set -eu
OLD=~/move-features
PY="nice -n 10 $OLD/venv/bin/python learn/move_features.py"
mkdir -p out
for i in it06 it07 it08; do
  $PY fidelity data/$i.csv.gz ~/learn-e34/learn/runs/mlp-a/data/$i > out/fidelity-$i.json || { echo "fidelity $i failed" > chain.end; exit 1; }
done
# the seven columns of #206 equal #206's replay, row for row
for i in it06 it07 it08; do
  cmp <(zcat data/$i.csv.gz | cut -d, -f1-27) <(zcat $OLD/data/$i.csv.gz) || { echo "columns $i differ from #206" > chain.end; exit 1; }
done
echo "$(date -u +%FT%TZ) fidelity and #206 columns: identical" >> chain.log
$PY cache out/cache.npz data/it06.csv.gz data/it07.csv.gz data/it08.csv.gz --keep-seeds $OLD/seeds204.txt.gz > out/cache.json
# the cache is #206's rows: then #206's predictions stand as they are
$OLD/venv/bin/python - <<'PYEOF' || { echo "cache differs from #206" > chain.end; exit 1; }
import os, numpy as np
a, b = np.load("out/cache.npz"), np.load(os.path.expanduser("~/move-features/out/cache.npz"))
for k in ("seed", "ply", "seal", "x", "y2", "part"):
    assert np.array_equal(a[k], b[k]), k
assert np.array_equal(a["mv"][:, :7], b["mv"]), "mv"
# n + ply is one constant per game, 60 to 63 (the research note)
c = a["mv"][:, 7].astype(int) + a["ply"]
lo = np.minimum.reduceat(c, np.r_[0, np.flatnonzero(np.diff(a["seed"])) + 1])
hi = np.maximum.reduceat(c, np.r_[0, np.flatnonzero(np.diff(a["seed"])) + 1])
assert (lo == hi).all() and lo.min() >= 60 and hi.max() <= 63, (lo.min(), hi.max())
print("cache equals #206's; n + ply per game:", dict(zip(*np.unique(lo, return_counts=True))))
PYEOF
for p in linear-A A64 A128 linear-AN AN64 AN128 linear-NB NB64 NB128 linear-N N64 N128 hand; do cp $OLD/out/pred-$p.npz out/; done
for s in NQ NQR AQ; do $PY linear out/cache.npz $s out/pred-linear-$s.npz; done
$PY hand out/cache.npz out/pred-hand-NQ.npz --set NQ
$PY weights out/cache.npz out/linear-NQ.txt --set NQ
run() { $PY fit out/cache.npz $1 $2 out/pred-$1$2.npz > out/fit-$1$2.log 2>&1; }
run NQ 64 & run NQR 64 & run AQ 64 & wait
run NQ 128 & run NQR 128 & run AQ 128 & wait
$PY report out/cache.npz out/pred-*.npz --json out/report.json > out/report.log 2>&1
echo "$(date -u +%FT%TZ) offline done" >> chain.log
echo done > chain.end
