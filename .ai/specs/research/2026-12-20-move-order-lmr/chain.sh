#!/usr/bin/env bash
# run job dirs one after another on one offload host: chain.sh HOST EXTRA -- DIR...
# retries while the host refuses the job (its load still high from the last one)
host="$1"; extra="$2"; shift 3
for d in "$@"; do
  cd ~/e49/s02/$d
  case "$d" in
    a-*) cmd=(./shard.sh "${d#a-}" 50 lmr:off) ;;
    b-*) cmd=(./shard.sh "${d#b-}" 50 order:leaf) ;;
    p-*) cmd=(./probe.sh "${d#p-}") ;;
  esac
  for try in $(seq 1 30); do
    ~/offload/bin/offload --where "$host" $extra --cpu 3 --mem 3G --est 1h --timeout 6h --name "e49s02-$d" --dir . -- "${cmd[@]}" > "offload-$d.out" 2>&1
    rc=$?
    grep -q "cannot take the job" "offload-$d.out" || break
    sleep 60
  done
  echo "$(date -u +%FT%TZ) $d exit $rc (tries $try)" >> ~/e49/s02/chain.log
done
