# D09 — Bot levels: weakest is alpha-beta at depth 2; stronger levels use deeper alpha-beta and MCTS
- Date, owner: 2026-11-27, product owner (session user)
- Context and the options weighed: asked for strength, number of levels and think time.
- Decision and why: "the weakest should be alpha beta depth 2 ... use MCST and stronger alpha beta too." (MCST read as Monte Carlo tree search.)
- Consequences, and what would make us revisit it: think-time limit per move not stated; whether "depth" counts moves or passes not stated.
- Status: active
