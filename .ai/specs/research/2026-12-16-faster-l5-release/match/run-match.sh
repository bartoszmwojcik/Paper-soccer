#!/bin/bash
# waits for the bench series to end and for an idle machine, then plays the match;
# a watcher logs every minute the load, other heavy processes and server connections
cd ~/e48/s08/match
until grep -q "^done" ~/e48/s08/bench/runs.txt 2>/dev/null; do sleep 30; done
while ps aux | grep -E "[g]hc|[c]abal |[b]ot-tune|[p]aper-soccer-test" | grep -qv "paper-soccer-server"; do sleep 30; done
echo "$(date -u +%FT%TZ) match start load $(cut -d" " -f1-3 /proc/loadavg)" >> watch.log
( while true; do
    echo "$(date -u +%FT%TZ) load $(cut -d" " -f1-3 /proc/loadavg) others: $(ps aux | grep -E "[g]hc|[c]abal |[b]ot-tune|[p]aper-soccer-test" | grep -v paper-soccer-server | awk "{print \$11}" | sort | uniq -c | tr "\n" " ") server-cpu: $(ps -o %cpu= -p $(pgrep -f "paper-soccer-server --port 8090" | head -1) 2>/dev/null) conns8090: $(ss -tn state established "( sport = :8090 )" | tail -n +2 | wc -l)" >> watch.log
    sleep 60
  done ) &
W=$!
./l5match match.csv nodes.csv 9401 200 +RTS -N -A64m -RTS > match.log 2>&1
echo "$(date -u +%FT%TZ) match exit $?" >> watch.log
kill $W
