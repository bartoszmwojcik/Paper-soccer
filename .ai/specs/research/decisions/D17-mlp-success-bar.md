# D17 — The MLP bot succeeds when it has the best Elo of all bots and beats G3, by node count and on the 1 s clock
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: E34 (#132) trains an MLP evaluation. The agent proposed "beats `search-access` on the 1 s clock with an interval excluding zero"; also offered were "beats G3 by counts" and "either measure". The owner chose their own bar: the best Elo of all other bots, plus beating G3 (`search-learned-g3:200000`, the strongest bot by node count in E33). Asked which measurement, the owner chose both counts and clock (agent's recommendation). Asked how strict, the owner chose the agent's recommendation.
- Decision and why:
  - Measurement: both a node-count tournament of the full panel (as E33 "By node count") and a 1 s clock series of the top bots (as E33 "On the 1 s clock"). The bar must hold on both.
  - "Beats G3": the difference MLP − G3, from the resampling over seeds (`final/diff.py`), has a 95% interval that excludes zero, on each measurement.
  - "Best Elo": first place by point estimate, with no other bot significantly above it (no difference other − MLP whose interval excludes zero), on each measurement.
- Consequences, and what would make us revisit it: an MLP that ties G3 within the noise does not pass, however high its point estimate. The bar may need more seeds than E33's 47 to resolve a small lead; the number of seeds is left to the spec.
- Status: active
