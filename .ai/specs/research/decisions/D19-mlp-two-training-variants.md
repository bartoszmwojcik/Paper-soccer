# D19 — E34 trains two MLP variants and compares them: one from zero by self-play, one bootstrapped
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: the learned-eval spec's decision D2 (2026-12-01) says the bot learns from zero weights by self-play only. In E33 the G3 model (same features and linear form, trained once on games of the E08 weights) came out 44 Elo above the loop's champion `it24` by node count (+3 to +89), even on the clock. Offered: self-play from zero only; bootstrap allowed (from G3/E08 games or weights, then self-play); both, compared. The owner chose both.
- Decision and why: two MLP variants are trained on the same features and compared in the final tournament: (a) from zero by self-play, keeping spec D2; (b) bootstrapped from G3/E08 games or weights, then self-play. For E34 this supersedes spec D2 for variant (b) only.
- Consequences, and what would make us revisit it: about twice the self-play of a single MLP; the record must keep the two apart, because only (a) answers the "self-taught" question (spec Q1).
- Status: active
