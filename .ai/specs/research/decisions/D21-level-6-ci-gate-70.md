# D21 — Level 6 must also clear the CI ordering gate at 70% against `search-access`
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: `test/BotSpec.hs` asks a search level to win at least 70% (14 of 20 seeded games at 20 000 nodes) against the level below it. R13 does not imply that (in E33, G3 won 53 of 94 against `search-access` on the clock). Offered: keep 70%; "more than half", as `strong` over `ab-retreat4` got (issue #60); leave it to the spec. The owner chose to keep 70%.
- Decision and why: the pair `search-access` < level 6 keeps the 70% bar. A variant must pass both R13 and this gate to become level 6.
- Consequences, and what would make us revisit it: a variant can pass R13 and still not ship. Revisit only by a superseding owner decision.
- Status: active
