#!/usr/bin/env bash
# The learning loop (E31-S01-T03, #147; spec
# .ai/specs/2026-12-01-learned-eval-bot.md, L1-L5). The work is in loop.py,
# whose header explains it:
#
#   learn/loop.sh init learn/runs/NAME
#   learn/loop.sh run learn/runs/NAME
exec python3 "$(dirname "$0")/loop.py" "$@"
