# D31 — The admin view and its statistics use only what is in server memory
- Date, owner: 2026-12-06, product owner (session user)
- Context and the options weighed: games, matches and series live in memory, up to 1000 of each kind, and every restart (each deploy) clears them (D21, `docs/api.md` Limits). The alternative was saving games to disk, which would reverse D21 and N05.
- Decision and why: "tak, obecnie wystarczy to co jest w pamięci". No storage is added.
- Consequences, and what would make us revisit it: the list and statistics start empty after each deploy and hold at most the last 1000 of each kind. Revisit if the owner needs traffic over a longer period.
- Status: superseded by D35 (2026-12-06)
