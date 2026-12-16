#!/bin/bash
# usage: bench.sh BIN TAG LEVEL rts...   (full corpus, identity check against LEVEL ref)
cd ~/e48/s08/new
B=$1; T=$2; L=$3; shift 3
echo "$(date -u +%FT%TZ) start $T load $(cut -d" " -f1-3 /proc/loadavg) others: $(ps aux | grep -E "[g]hc|[c]abal |[p]aper-soccer-test|[l]5match|[b]ot-tune" | grep -v "bench/$B" | grep -v grep | wc -l)" >> ../bench/runs.txt
../bench/$B bench bench/corpus.csv --with $L:250000 --out ../bench/$T.csv --check bench/ref-$L-250000.csv +RTS "$@" -RTS > ../bench/$T.log 2>&1
echo "$(date -u +%FT%TZ) end $T exit $? $(grep "total" ../bench/$T.log | sed "s/.*total //") $(grep checksum ../bench/$T.log) $(grep -c "identical to the reference" ../bench/$T.log)" >> ../bench/runs.txt
