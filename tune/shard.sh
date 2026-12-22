#!/usr/bin/env bash
# E50-S04 (#280): run one bot-tune job as shards on every free offload worker
# at once, re-run the shards that fail elsewhere, and merge the outputs into one
# file with a manifest. The work is done by tune/shard-run.py (Python 3,
# standard library only), which must sit next to this script.
#
# WHERE IT RUNS. As the account that owns offload (claude-admin on prodesk1),
# from a job directory that account can write, so each shard's offload job runs
# in place and its results come straight back. From bartek:
#
#   job=~/e50/s05                     # under claude-admin's home
#   ssh prodesk1-claude "mkdir -p $job"
#   rsync -a "$(cabal list-bin bot-tune)" tune/shard.sh tune/shard-run.py prodesk1-claude:$job/
#   ssh prodesk1-claude "cd $job && ./shard.sh . --seeds 30001 6 -- ./bot-tune ..."
#
# Long jobs: run the ssh in the background with its output in a log; the run
# is resumable (below).
#
# USAGE
#   shard.sh JOBDIR (--seeds FIRST N | --lines FILE [--header H]) [options] -- COMMAND...
#   shard.sh compare [--key seed] [--drop _ms] A.csv B.csv
#   shard.sh merge [--mode csv:seed|csv|concat] DEST FILE...
#
# JOBDIR holds the binary and every input. Each shard gets a copy of it in
# JOBDIR/shards/NN (with --lines, FILE there is replaced by the shard's slice:
# its H header lines, then its line range), and runs there through
#   offload --where HOST --cpu C --mem M --no-fallback --dir JOBDIR/shards/NN -- COMMAND
# COMMAND is any command; these placeholders are filled in for each shard:
#   {shard} NN   {out} the --out name   {cpu} C
#   seeds:  {first} {count} {last}      lines:  {lines} file name, {lo} {hi} {count}
#
# Options
#   --shards K|auto   auto (default): one shard per free group of C cores on the
#                     workers in `offload hosts` (hp-g6 7 free -> 2 shards of 3)
#   --cpu C           cores per shard (default 3); match +RTS -N in COMMAND
#   --mem SIZE --est DUR --timeout DUR   passed to offload (defaults 2G, -, offload's)
#   --out NAME        the shard's output file (default out-{shard}.csv)
#   --collect GLOB    files to collect and merge if not just --out (e.g. 'book-*.csv')
#   --merge MODE      csv:COL (default csv:seed): header once, rows sorted by COL,
#                     stable (rows of one seed keep their order); csv: header once,
#                     shard order; concat: bytes in shard order; none
#   --merged FILE     merged file in JOBDIR (default merged.csv)
#   --manifest FILE   (default manifest.json)
#   --hosts a,b       only these workers; --exclude-host H (repeatable)
#   --slots total|free  size each worker's slots by its core count (default) or by its free
#                     cores at the start; a busy worker refuses and cools down either way
#   --per-host S      at most S shards per worker at once
#   --retries R       re-runs of a failed shard (default 2), each on another worker
#                     when one is free. A failure is a non-zero exit (75 = the
#                     worker lost power) or no output. offload refusing a forced
#                     host (busy, down) is not a failure: the host cools down
#                     for --cooldown s (60) and the shard waits for another
#   --binary NAME     file whose sha256 goes in the manifest (default COMMAND's first word)
#   --offload PATH    (default ~/offload/bin/offload, or $SHARD_OFFLOAD)
#
# The manifest lists for every shard its range, every attempt (worker, exit
# code, wall time, log under shards/NN/attempt-K.log, a note on a retry or a
# fallback), the binary's and every output's sha256; and the merged file's
# sha256. Exit 0 only when every shard finished and the merge was written.
#
# RESUME. Commands that resume (bot-tune tournament and friends) make the whole
# run resumable: start it again with the same arguments and each shard
# continues from the output in its directory. A failed attempt's partial output
# also comes back (except when the worker lost power), so a re-run elsewhere
# continues too. A different split of an existing JOBDIR/shards is refused.
#
# EXAMPLES
#   # a seed-range tournament (S05), 2 games per seed, merged by seed
#   ./shard.sh . --seeds 30001 600 --est 2h -- ./bot-tune tournament '{out}' --empty \
#       --random 3 --jitter 0.15 --first '{first}' --seeds '{count}' \
#       search-learned-mlp:5000 search-learned-mlp:3000 +RTS -N3 -A64m -RTS
#   # a positions list (S02's book), 1 header line, entries concatenated in order
#   ./shard.sh . --lines positions.csv --header 1 --merge csv --out 'book-{shard}.csv' \
#       -- ./bot-tune SUBCOMMAND '{out}' '{lines}' ... +RTS -N3 -RTS
#   # host independence: compare two outputs without the time columns (*_ms*)
#   ./shard.sh compare a/merged.csv b/merged.csv
#
# Test: python3 tune/test_shard.py (a fake offload, no workers needed).
set -euo pipefail
exec python3 "$(dirname "$(readlink -f "$0")")/shard-run.py" "$@"
