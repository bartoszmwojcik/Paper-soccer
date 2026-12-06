# The bots of the E34 final tournament (spec .ai/specs/2026-12-01-learned-eval-bot.md,
# E34 addendum J1-J3). Sourced by the scripts next to it. The MLP ids name
# their files relative to the repository root, so every script runs from there.
A=search-learned:200000@learn/runs/mlp-a/models/it08.json   # variant (a), best by control (+412)
B=search-learned:200000@learn/runs/mlp-b/models/it02.json   # variant (b), best by control (+347)
G3=search-learned-g3:200000
IT24=search-learned:200000                                   # the release model, it24
# the eight bots of E33's tournament by node count
E33=($IT24 $G3 search-access:200000 strong ab-phase:4 ab-access:4 ab-trap:4 ab-guard:4)
# the clock panel (J3): the variants, G3, it24, search-access, strong (anchor)
CLOCK=($A $B $G3 $IT24 search-access strong)
NEW_FIRST=600001   # J1: new openings, seeded passes plus 2 random complete moves
RANDOM_MOVES=2
