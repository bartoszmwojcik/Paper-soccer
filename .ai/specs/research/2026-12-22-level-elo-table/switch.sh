#!/usr/bin/env bash
# stops run.sh (its running ladder pair finishes), then resumes with run2.sh: the same
# matches (finished ones are kept), the hit rate through offload instead of on prodesk1
cd ~/e50/s05
kill 221878
while pgrep -f "shard-run.py . --seeds" >/dev/null; do sleep 30; done
echo "$(date -u +%FT%TZ) switched to run2.sh" >> run.log
exec ./run2.sh >> run.log 2>&1
