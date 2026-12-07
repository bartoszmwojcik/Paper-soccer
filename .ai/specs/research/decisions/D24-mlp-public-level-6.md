# D24 — A passing MLP bot becomes public level 6, above `search-access`
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: offered: a new public level 6; replacing `search-access` as level 5; the catalogue only (classic group, creator mode). The owner chose a new public level 6.
- Decision and why: if the MLP bot passes D23, it is added as the sixth and strongest public level; the five existing public levels stay as they are.
- Consequences, and what would make us revisit it:
  - The owner's G5 decision of 2026-12-05 (research README) requires a hard limit per move on the clock before any learned public level, so #154 is a prerequisite.
  - The public level list is a protected contract surface (`BACKWARD_COMPATIBILITY.md`, `docs/api.md`); the ordering test in `test/BotSpec.hs` gains a pair `search-access` < the new level.
  - Revisit if level 6 is too slow on the server or if a sixth level confuses players.
- Status: superseded by D30 (2026-12-07)
