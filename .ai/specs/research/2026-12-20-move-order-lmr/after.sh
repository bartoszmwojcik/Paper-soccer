#!/usr/bin/env bash
# after.sh PID LABEL -- chain args...: wait for an orphaned offload client, log it, then run chain.sh
pid="$1"; label="$2"; shift 3
while kill -0 "$pid" 2>/dev/null; do sleep 20; done
echo "$(date -u +%FT%TZ) $label finished (exit not captured; see its offload-*.out)" >> ~/e49/s02/chain.log
exec ~/e49/s02/chain.sh "$@"
