#!/usr/bin/env bash
# Write the chunk lists of the E34 final tournament (J1-J3).
#
#   plan.sh counts|clock|replay
#
# counts (the pod, J2): the two variants against each other and E33's eight
#   bots on E33's seeds 1001-1050 (its other pairs are reused from E33's files),
#   and all ten bots on the 150 new openings.
# clock (prodesk1, J3): the six top bots with 1 s per move on E33's seeds and
#   the first 53 new openings. Not reproducible: it depends on the machine.
# replay: E33's eight bots on seeds 1002-1004, to check that E33's games can be
#   reused with this build (the bots are deterministic by node count).
set -euo pipefail
. "$(dirname "$0")/bots.sh"
case ${1:?usage: plan.sh counts|clock|replay} in
  counts)
    for s in $(seq 1001 1050); do echo "counts-old-a $s --with $A $A $B ${E33[*]}"; done
    for s in $(seq 1001 1050); do echo "counts-old-b $s --with $B $B ${E33[*]}"; done
    for s in $(seq $NEW_FIRST $((NEW_FIRST + 149))); do echo "counts-new $s --random $RANDOM_MOVES $A $B ${E33[*]}"; done ;;
  clock)
    for s in $(seq 1001 1050); do echo "clock-old $s --timed ${CLOCK[*]}"; done
    for s in $(seq $NEW_FIRST $((NEW_FIRST + 52))); do echo "clock-new $s --timed --random $RANDOM_MOVES ${CLOCK[*]}"; done ;;
  replay)
    for s in 1002 1003 1004; do echo "replay $s ${E33[*]}"; done ;;
esac
