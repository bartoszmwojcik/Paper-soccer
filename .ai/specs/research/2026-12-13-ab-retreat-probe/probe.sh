#!/usr/bin/env bash
# E47 (#240): the probe of a control match, as learn/loop.py plays it, for
# it08 (the released level-5 model): ab-retreat:4 against
# search-learned:200000@models/it08.json on the control seeds 3001-3030, both
# seats, no random moves, then the games ab-retreat:4 won replayed for how
# they ended. Run from a job directory holding bot-tune (built from this
# commit) and models/it08.json (learn/runs/mlp-a/models/it08.json), through
# offload with --cpu 3.
set -euo pipefail
me=search-learned:200000@models/it08.json
./bot-tune tournament it08-probes.csv --first 3001 --seeds 30 --with "$me" "$me" ab-retreat:4 +RTS -N3 -A64m -RTS
./bot-tune endings it08-probes-won.csv it08-probes.csv --loser "$me" +RTS -N3 -A64m -RTS
sha256sum bot-tune models/it08.json it08-probes.csv it08-probes-won.csv
