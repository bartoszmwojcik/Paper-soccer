# D04 — Readable Haskell engine is the reference; bitboard engine must match it move for move
- Date, owner: 2026-11-27, product owner (session user)
- Context and the options weighed: (a) readable = reference, bitboard tested against it; (b) readable = throwaway prototype; (c) both selectable in production. Agent recommended (a); trade-off: two implementations to keep in sync when rules change.
- Decision and why: "a" — accepted agent recommendation. Original request: one version to read, understand and propose improvements to; a final, more performant one on bitboards if applicable.
- Consequences, and what would make us revisit it: every rule change lands in both engines; equivalence tests gate the bitboard engine.
- Status: active
