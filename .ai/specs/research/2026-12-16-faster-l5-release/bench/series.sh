#!/bin/bash
# waits for an idle machine before each run; interleaved before/after, both RTS settings, 3 rounds
idle() { while ps aux | grep -E "[g]hc|[c]abal |[b]ot-tune|[p]aper-soccer-test|[l]5match" | grep -v "series.sh" | grep -qv "paper-soccer-server"; do sleep 20; done; }
for r in 1 2 3; do
  for set in A64 N; do
    if [ $set = N ]; then rts="-N"; else rts="-N -A64m"; fi
    idle; ~/e48/s08/bench.sh before before-$set-$r search-learned-mlp $rts
    idle; ~/e48/s08/bench.sh after after-$set-$r search-learned-mlp $rts
  done
done
idle; ~/e48/s08/bench.sh after id-access search-access -N -A64m
idle; ~/e48/s08/bench.sh after id-g3 search-learned-g3 -N -A64m
echo done >> ~/e48/s08/bench/runs.txt
