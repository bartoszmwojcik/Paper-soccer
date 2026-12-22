#!/usr/bin/env bash
# E50-S03 (#269): the timed guard match on prodesk1. Level 5 with the opening
# book against today's level 5, both on the server's clock (Bot.chooseMoveTimed,
# 1 s per move; the book through Server.bookThinker), from the empty board
# after 2 random complete moves, 400 games, one game per core in the server's
# runtime settings. Run as claude-admin from a directory holding bot-tune and
# level5.book:  nohup ./run.sh > run.log 2>&1 &
# Waits until no build or other bot-tune runs on prodesk1; logs the load and
# the live server's CPU every minute (watch.log). Resumable: the tournament
# skips games already in guard.csv.
set -euo pipefail
BK="search-learned-mlp+book:level5.book"; L5="search-learned-mlp"
busy() { ps -eo comm= | grep -E "^(ghc|cabal|bot-tune|paper-soccer-te)" | grep -q .; }
while busy; do sleep 30; done
echo "$(date -u +%FT%TZ) match start load $(cut -d' ' -f1-3 /proc/loadavg)" >> watch.log
( while true; do
    s=$(pgrep -f "paper-soccer-server --port 8090" | head -1)
    echo "$(date -u +%FT%TZ) load $(cut -d' ' -f1-3 /proc/loadavg) server-cpu $(ps -o %cpu= -p "$s" 2>/dev/null) others $(ps -eo comm= | grep -cE '^(ghc|cabal)')" >> watch.log
    sleep 60
  done ) &
W=$!
/usr/bin/time -v ./bot-tune tournament guard.csv --timed --empty --random 2 --first 47001 --seeds 200 "$BK" "$L5" +RTS -N -A64m -RTS 2> time.out
echo "$(date -u +%FT%TZ) match exit $?" >> watch.log
kill $W
./bot-tune starts starts.csv --random 2 --first 47001 --seeds 200 | tee starts.out
./bot-tune elo guard.csv --anchor "$L5" --boot 1000 --clusters starts.csv | tee elo.out
python3 classes.py guard.csv "$BK" | tee classes.out
sha256sum bot-tune level5.book starts.csv guard.csv
