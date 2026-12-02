#!/usr/bin/env bash
# Run one job on a RunPod pod, within the 30 h budget (spec
# .ai/specs/2026-12-01-learned-eval-bot.md, R1-R5; #138).
#
#   learn/pod-block.sh HOURS --block NAME --type TYPE --job SCRIPT --out DIR [--file FILE ...]
#
#   HOURS   the most time the pod may run; the job is cut off then
#   TYPE    gpu-3090 (RTX 3090, at least 16 vCPU, D4) or a CPU-only
#           instance id such as cpu3c-16-32 (flavour-vCPU-RAM, Q5)
#   SCRIPT  runs on the pod as `bash SCRIPT VCPUS` in /root/work, next to the
#           --file files; whatever it writes to /root/work/out is pulled to
#           DIR every POLL seconds and once more at the end
#
# Runs on prodesk1 as claude-admin, the only holder of the RunPod API key
# (R5, Q4). The key is read from a mode-600 file and reaches curl through a
# pipe: never an argument, a log line or the pod. The pod gets the binary,
# the scripts and a public SSH key, nothing else (R2).
#
# The hours: the ledger is checked before anything is created, and HOURS plus
# the grace below are reserved in it, so a crash counts too much and never too
# little. The real hours replace that once the pod is known to be gone. When
# that cannot be confirmed the block says CHECK THE ACCOUNT and keeps its
# reservation: once the account shows no ps-learn- pod, write the row's end and
# real hours by hand. The budget is per ledger file: run blocks from one place,
# and bring the rows into the repo before running them from another.
# The pod ends by whichever comes first: this script's cleanup (also on
# errors and signals); a detached watchdog on this host at HOURS; a dead-man
# switch on the pod at HOURS + 15 min, which needs no contact with this host.
# The switch starts with the container and removes the pod with the pod-scoped
# key RunPod itself puts there. (RunPod's `terminateAfter` is accepted but was
# not enforced when tried on 2026-12-02, so it is set only as an extra.) A
# container that never starts has no switch; then only this host ends the pod.
# Pods are terminated, not stopped: a stopped pod keeps billing its disk.
set -euo pipefail
umask 077

here=$(cd "$(dirname "$0")" && pwd)
KEY_FILE=${RUNPOD_KEY_FILE:-$HOME/.config/runpod/api_key}
SSH_KEY=${RUNPOD_SSH_KEY:-$HOME/.ssh/id_ed25519_runpod}
LEDGER=${RUNPOD_LEDGER:-$here/runpod-hours.csv}
URL=https://api.runpod.io/graphql
IMAGE=${RUNPOD_IMAGE:-runpod/base:2.1.1-ubuntu2404}
BUDGET_H=30
MAX_USD_H=${MAX_USD_H:-0.60}   # a dearer pod is terminated at once
GRACE_MIN=${GRACE_MIN:-15}
POLL=${POLL:-30}
SSH_WAIT=${SSH_WAIT:-420}
LATE=${LATE:-300}   # how long to look for a pod whose create call was lost
PREFIX=ps-learn-
# EU first (R1), then anywhere
DATACENTERS=${DATACENTERS-"EU-RO-1 EU-CZ-1 EU-NL-1 EU-SE-1 EU-FR-1 EUR-IS-1 EUR-IS-2 EUR-IS-3 EUR-NO-1"}

# the reader of our output may go away (tee, a dropped ssh); the block must not
trap '' PIPE
say() { printf '%s %s\n' "$(date -u +%H:%M:%SZ)" "$*" 2>/dev/null || true; }
die() { say "ERROR: $*" >&2; exit 1; }
calc() { python3 -I -c 'import sys; print(eval(sys.argv[1], {"__builtins__": {}}, {"round": round, "max": max}))' "$1"; }
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }

# A GraphQL call: query and variables as arguments, the answer's data on
# stdout. Fails with 2 when RunPod says there is no stock (nothing was
# created), and with 1 on anything else, after which a create is uncertain.
gql() {
  local answer
  answer=$(jq -nc --arg q "$1" --argjson v "${2:-{\}}" '{query: $q, variables: $v}' |
    curl -sS --max-time 45 -H @<(printf 'Authorization: Bearer %s\n' "$(tr -d '\r\n ' <"$KEY_FILE")") \
      -H 'Content-Type: application/json' --data-binary @- "$URL") || return 1
  if ! jq -e '.data != null and (.errors | not)' <<<"$answer" >/dev/null 2>&1; then
    local why
    why=$(jq -r '[.errors[]?.message] | join("; ")' <<<"$answer" 2>/dev/null) || why="unreadable answer"
    say "RunPod: $why" >&2
    [[ $why == *"no longer any instances available"* ]] && return 2
    return 1
  fi
  jq -c .data <<<"$answer"
}

# The ids of the live pods with this name (a name is unique to one block).
pods_named() {
  local d
  d=$(gql '{ myself { pods { id name } } }') || return 1
  jq -r --arg n "$1" '.myself.pods[] | select(.name == $n) | .id' <<<"$d"
}

# Terminates every pod with this name, and the pod with this id if given,
# until the list shows none twice in a row (one empty list right after a
# create proves nothing). By name too: a create call that timed out may still
# have made a pod. Sets found=1 when it saw one. With an id, empty lists count
# only once the pod is known to have been visible (found, or it answered SSH)
# or RunPod has accepted its termination: the list may lag behind a create.
found=0 visible=0
terminate() { gql 'mutation($i: PodTerminateInput!) { podTerminate(input: $i) }' "$(jq -nc --arg p "$1" '{i: {podId: $p}}')" >/dev/null 2>&1; }
end_pods() { # name id tries
  local ids id i empty=0
  for ((i = 0; i < $3; i++)); do
    if [[ -n $2 ]] && ((empty == 0)) && terminate "$2"; then visible=1; fi
    if ids=$(pods_named "$1"); then
      if [[ -z $ids ]]; then
        if [[ -z $2 ]] || ((visible || found)); then empty=$((empty + 1)); fi
        ((empty >= 2)) && return 0
      else
        empty=0
        found=1
        for id in $ids; do terminate "$id" || true; done
      fi
    fi
    sleep "${RETRY:-5}"
  done
  return 1
}

if [[ ${1:-} == --watchdog ]]; then
  # --watchdog NAME EPOCH: ends the block's pod at EPOCH, whatever became of
  # the script that started it
  while (($(date +%s) < $3)); do sleep 10; done
  until end_pods "$2" "" 60; do sleep 30; done
  exit 0
fi

exec </dev/null   # started in the background of a terminal, nothing may wait for input
hours=${1:-}
[[ $hours =~ ^[0-9]*\.?[0-9]+$ ]] || die "usage: pod-block.sh HOURS --block NAME --type TYPE --job SCRIPT --out DIR [--file FILE ...]"
shift
block='' type='' job='' out='' files=()
while (($#)); do
  [[ $# -ge 2 ]] || die "incomplete option $1"
  case $1 in
    --block) block=$2 ;;
    --type) type=$2 ;;
    --job) job=$2 ;;
    --out) out=$2 ;;
    --file) files+=("$2") ;;
    *) die "unknown option $1" ;;
  esac
  shift 2
done
[[ $block =~ ^[A-Za-z0-9-]+$ ]] || die "--block needs a name of letters, digits and dashes"
[[ $type == gpu-3090 || $type =~ ^cpu[0-9][a-z]-[0-9]+-[0-9]+$ ]] || die "--type must be gpu-3090 or a CPU instance id such as cpu3c-16-32"
[[ -n $out ]] || die "--out is missing"
for f in "$job" ${files[@]+"${files[@]}"}; do [[ -f $f ]] || die "no such file: $f"; done

# One block at a time, so two blocks cannot both pass the budget check.
exec 9>>"$LEDGER.lock"
flock -n 9 || die "another block is running (lock $LEDGER.lock)"

# The budget (R4), before any contact with RunPod.
[[ $(head -1 "$LEDGER") == block,start,end,pod_type,usd_per_h,hours ]] || die "$LEDGER is not the hours ledger"
used=$(python3 -I - "$LEDGER" <<'PY'
import csv, sys
print(round(sum(float(r["hours"]) for r in csv.DictReader(open(sys.argv[1]))), 3))
PY
) || die "$LEDGER cannot be read"
reserve=$(calc "round($hours + $GRACE_MIN / 60, 3)" 2>/dev/null) || reserve=nan
# only a clear True passes: a bad number in HOURS or in the ledger refuses
if [[ $(calc "$hours > 0 and $used + $reserve <= $BUDGET_H" 2>/dev/null) != True ]]; then
  say "REFUSED: $used h used, $hours h asked and $GRACE_MIN min of grace do not fit the $BUDGET_H h budget (or HOURS is not a positive number)" >&2
  exit 3
fi
[[ $(stat -c %a "$KEY_FILE") == 600 ]] || die "$KEY_FILE must have mode 600"
[[ -f $SSH_KEY && -f $SSH_KEY.pub ]] || die "no SSH key $SSH_KEY (ssh-keygen -t ed25519 -N '' -f $SSH_KEY)"

me=$(gql '{ myself { clientBalance pods { id name } } }') || die "RunPod does not answer"
other=$(jq -r --arg p "$PREFIX" '.myself.pods[] | select(.name | startswith($p)) | .name' <<<"$me")
[[ -z $other ]] || die "a pod of an earlier block is still there: $other"
balance=$(jq -r .myself.clientBalance <<<"$me")
[[ $(calc "$balance >= $reserve * $MAX_USD_H") == True ]] || die "the balance, \$$balance, does not cover the block"

mkdir -p "$out"
known=$(mktemp)
start=$(date +%s)
name="$PREFIX$block-$start"
secs=$(calc "round($hours * 3600)")
deadline=$((start + secs))
kill_at=$((deadline + GRACE_MIN * 60))
row_start=$(iso "$start")
usd=$MAX_USD_H
id='' state=none ssh_at='' pulled=0 watchdog=''

# Writes this block's ledger row: a new one, or the one reserved at the start.
ledger_row() { # end hours
  python3 -I - "$LEDGER" "$block" "$row_start" "$1" "$type" "$usd" "$2" <<'PY'
import csv, os, sys
path, *row = sys.argv[1:]
rows = list(csv.reader(open(path)))
rows = [r for r in rows if not (r[0] == row[0] and r[1] == row[1])] + [row]
with open(path + ".tmp", "w", newline="") as f:
    csv.writer(f, lineterminator="\n").writerows(rows)
os.chmod(path + ".tmp", os.stat(path).st_mode & 0o777)
os.replace(path + ".tmp", path)
PY
}

remote() { ssh -i "$SSH_KEY" -p "${ssh_at#*:}" "${ssh_opts[@]}" "root@${ssh_at%:*}" "$@"; }
ssh_opts=(-o IdentitiesOnly=yes -o BatchMode=yes -o ForwardAgent=no -o ConnectTimeout=10 -o ServerAliveInterval=10
  -o ServerAliveCountMax=3 -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$known" -o LogLevel=ERROR)
sync_files() { timeout 120 rsync -a -e "ssh -i $SSH_KEY -p ${ssh_at#*:} ${ssh_opts[*]}" "$@"; }
pull() { sync_files "root@${ssh_at%:*}:/root/work/out/" "$out/"; }

# state: none (no pod can exist), uncertain (a create call is out or its
# answer was lost) or sure (RunPod gave us a pod).
finish() {
  local code=$? end until
  trap - EXIT
  trap '' INT TERM HUP
  set +e
  if [[ $state == uncertain ]]; then
    say "a create call was lost; looking for its pod for $LATE s"
    until=$(($(date +%s) + LATE))
    while ((found == 0 && $(date +%s) < until)); do end_pods "$name" "" 4; done
    if ((found)); then state=sure; else
      say "ERROR: no pod showed up, but one still may. The watchdog (pid $watchdog) looks again at $(iso $deadline); the ledger keeps $reserve h. CHECK THE ACCOUNT." >&2
      rm -f "$known"
      exit 1
    fi
  fi
  if [[ $state == none ]]; then
    ledger_row "$(iso "$(date +%s)")" 0
    say "no pod was created"
  else
    [[ -n $ssh_at ]] && ((pulled == 0)) && { pull || say "the last pull failed"; }
    if end_pods "$name" "$id" 20; then
      end=$(date +%s)
      ledger_row "$(iso "$end")" "$(calc "round(($end - $start) / 3600 + 0.0005, 3)")"
      say "pod terminated after $((end - start)) s; no pod of this block is left"
    else
      say "ERROR: could not confirm that $name is gone. The watchdog (pid $watchdog) and the pod's own switch at $(iso $kill_at) remain; the ledger keeps $reserve h. CHECK THE ACCOUNT." >&2
      rm -f "$known"
      exit 1
    fi
  fi
  [[ -n $watchdog ]] && kill "$watchdog" 2>/dev/null
  rm -f "$known"
  exit "$code"
}

ledger_row '' "$reserve"
trap finish EXIT
trap 'exit 130' INT TERM HUP
setsid "$here/$(basename "$0")" --watchdog "$name" "$deadline" </dev/null >/dev/null 2>&1 9>&- &
watchdog=$!

# Create the pod, with the dead-man switch in its start command (R3). The
# switch has an absolute time, so a container restart does not push it back.
switch="bash -c '(while [ \$(date +%s) -lt $kill_at ]; do sleep 20; done; while :; do runpodctl remove pod \$RUNPOD_POD_ID; sleep 20; done) >/dev/null 2>&1 & exec /start.sh'"
common=$(jq -nc --arg sw "$switch" --arg n "$name" --arg img "$IMAGE" --arg pk "$(cat "$SSH_KEY.pub")" --arg end "$(iso $kill_at)" \
  '{name: $n, imageName: $img, containerDiskInGb: 10, ports: "22/tcp", startSsh: true, supportPublicIp: true,
    cloudType: "SECURE", terminateAfter: $end, dockerArgs: $sw, env: [{key: "PUBLIC_KEY", value: $pk}]}')
fields='{ id costPerHr vcpuCount memoryInGb machine { dataCenterId } }'
if [[ $type == gpu-3090 ]]; then
  create="mutation(\$i: PodFindAndDeployOnDemandInput!) { pod: podFindAndDeployOnDemand(input: \$i) $fields }"
  common=$(jq -c '. + {gpuTypeId: "NVIDIA GeForce RTX 3090", gpuCount: 1, minVcpuCount: 16, minMemoryInGb: 32, volumeInGb: 0}' <<<"$common")
else
  create="mutation(\$i: deployCpuPodInput!) { pod: deployCpuPod(input: \$i) $fields }"
  common=$(jq -c --arg t "$type" '. + {instanceId: $t}' <<<"$common")
fi
pod=''
for dc in $DATACENTERS any; do
  input=$common
  [[ $dc == any ]] || input=$(jq -c --arg d "$dc" '. + {dataCenterId: $d}' <<<"$common")
  rc=0
  state=uncertain
  answer=$(gql "$create" "$(jq -nc --argjson i "$input" '{i: $i}')") || rc=$?
  if ((rc == 2)); then
    state=none
    say "no pod in $dc"
    continue
  fi
  ((rc == 0)) || die "the create call failed"
  id=$(jq -r '.pod.id // empty' <<<"$answer")
  [[ -n $id ]] || die "the create call gave no pod"
  state=sure
  pod=$(jq -c .pod <<<"$answer")
  break
done
[[ -n $pod ]] || die "no $type available"
usd=$(jq -r .costPerHr <<<"$pod")
vcpus=$(jq -r '.vcpuCount | floor' <<<"$pod")
say "pod $id: $type, $vcpus vCPU, $(jq -r .memoryInGb <<<"$pod") GB, \$$usd/h, $(jq -r '.machine.dataCenterId // "?"' <<<"$pod"); ends by $(iso $deadline), the pod's own switch $(iso $kill_at)"
ledger_row '' "$reserve"
[[ $(calc "$usd <= $MAX_USD_H") == True ]] || die "the pod costs \$$usd/h, over \$$MAX_USD_H"
printf '%s\n' "$pod" >"$out/pod.json"

# Wait for SSH.
until [[ -n $ssh_at ]] && remote true 2>/dev/null; do
  (($(date +%s) < start + SSH_WAIT && $(date +%s) < deadline)) || { ssh_at=''; die "no SSH after $(($(date +%s) - start)) s"; }
  sleep "${RETRY:-5}"
  ssh_at=$(gql 'query($i: PodFilter!) { pod(input: $i) { runtime { ports { ip isIpPublic privatePort publicPort } } } }' "$(jq -nc --arg p "$id" '{i: {podId: $p}}')" |
    jq -r 'first(.pod.runtime.ports[]? | select(.privatePort == 22 and .isIpPublic)) | "\(.ip):\(.publicPort)"') || ssh_at=''
done
visible=1
say "SSH after $(($(date +%s) - start)) s"

# Copy, run detached, pull while it works.
remote 'mkdir -p /root/work/out'
sync_files "$job" ${files[@]+"${files[@]}"} "root@${ssh_at%:*}:/root/work/"
remote "cd /root/work && rm -f done && (setsid nohup sh -c 'bash ./$(basename "$job") $vcpus > out/job.log 2>&1; echo \$? > done' </dev/null >/dev/null 2>&1 &)"
say "job $(basename "$job") started"
status=''
while (($(date +%s) < deadline - 30)); do
  sleep "$POLL"
  pull || say "a pull failed, trying again"
  status=$(remote 'cat /root/work/done 2>/dev/null || true') || status=''
  [[ -z $status ]] || break
done
if [[ -z $status ]]; then die "the job did not finish within $hours h; its results so far are in $out"; fi
# the results after the job's end are the block's purpose: until they are here
# or the time is up, the pod stays
until pull; do
  (($(date +%s) < deadline)) || die "the job ended with status $status, but its last results could not be pulled"
  say "the last pull failed, trying again"
  sleep "${RETRY:-5}"
done
pulled=1
[[ $status == 0 ]] || die "the job failed with status $status, see $out/job.log"
say "job finished"
