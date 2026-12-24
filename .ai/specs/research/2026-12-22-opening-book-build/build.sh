#!/usr/bin/env bash
# E50-S02 (#268): the real build of level 5's opening book, layer by layer.
# Run as claude-admin on prodesk1 from a directory holding bot-tune, shard.sh,
# shard-run.py and humans.txt (the people's games, never in the repository):
#   nohup ./build.sh > build.log 2>&1 &
# Each layer J = level 5's own move J (plies 2J-2, 2J-1) from the empty board:
#   frontier  layers 1-2 as one offload job on hp-g6 (small); from layer 3 sharded (150 lines each) by line
#             ranges of layer J-1 with --min-weight 0, joined and cut by
#             book-frontier-merge (byte-identical to one run, tested);
#   entries   search-learned-mlp at 8M nodes, sharded (100 positions each; 300 for layers 1-3, changed during the build to shorten the wait for the slowest shard);
#   pack      book-J.book from every entries file so far.
# Resumable: a finished step (its output exists) is skipped, and shard.sh
# resumes its shards. Every step's manifest stays in its directory.
set -euo pipefail
LAYERS="${LAYERS:-10}"; CUT0="${CUT:-0.003}"; NODES="${NODES:-8000000}"
# from layer LATE on the cut is CUT_LATE: changed during the build (2026-12-23), when
# layers 4-6 (3849, 8011, 8905 positions) showed the 0.003 cut far over ~24 h
LATE="${LATE:-7}"; CUT_LATE="${CUT_LATE:-0.01}"
SH=(--cpu 3 --mem 3G --exclude-host prodesk1 --merge)
top=$(pwd)
stamp() { date -u +%FT%TZ; }
job() { mkdir -p "$1"; cp --update=none bot-tune shard.sh shard-run.py humans.txt "$1"/; }
for J in $(seq 1 "$LAYERS"); do
  if [ "$J" -ge "$LATE" ]; then CUT="$CUT_LATE"; else CUT="$CUT0"; fi
  L=$(printf L%02d "$J"); P=$(printf L%02d $((J - 1)))
  # frontier
  if [ ! -s "$L.pos" ]; then
    echo "$(stamp) $L frontier"
    if [ "$J" -le 2 ]; then
      ~/offload/bin/offload --cpu 3 --mem 3G --est 15m --name e50-book-frontier --no-fallback --where hp-g6 \
        -- ./bot-tune book-frontier "$L.pos.tmp" --layer "$J" --humans humans.txt --min-weight "$CUT" +RTS -N3 -RTS
      mv "$L.pos.tmp" "$L.pos"
    else
      d="$L-frontier"; job "$d"; cp --update=none "$P.pos" "book-$P.book" "$d"/
      n=$(wc -l < "$P.pos"); k=$(( (n + 149) / 150 ))
      (cd "$d" && ./shard.sh . --lines "$P.pos" --header 0 --shards "$k" --est 1h "${SH[@]}" concat --out 'f-{shard}.pos' \
        -- ./bot-tune book-frontier '{out}' --layer "$J" --prev '{lines}' --book "book-$P.book" --humans humans.txt --min-weight 0 +RTS -N3 -RTS)
      ./bot-tune book-frontier-merge "$L.pos.tmp" "$d/merged.csv" --min-weight "$CUT"
      mv "$L.pos.tmp" "$L.pos"
    fi
  fi
  # entries
  if [ ! -s "$L.entries.csv" ]; then
    echo "$(stamp) $L entries: $(wc -l < "$L.pos") positions at $NODES nodes"
    d="$L-entries"; job "$d"; cp --update=none "$L.pos" "$d"/
    n=$(wc -l < "$L.pos"); k=$(( (n + 99) / 100 ))
    (cd "$d" && ./shard.sh . --lines "$L.pos" --header 0 --shards "$k" --est 1h "${SH[@]}" csv --out 'e-{shard}.csv' \
      -- ./bot-tune book-entries '{out}' '{lines}' --nodes "$NODES" +RTS -N3 -A64m -RTS)
    cp "$d/merged.csv" "$L.entries.csv"
  fi
  # pack
  if [ ! -s "book-$L.book" ]; then
    ./bot-tune book-pack "book-$L.book" L*.entries.csv
  fi
  echo "$(stamp) $L done"
done
cp "book-$(printf L%02d "$LAYERS").book" level5.book
sha256sum bot-tune humans.txt level5.book L*.pos L*.entries.csv
echo "$(stamp) build done"
