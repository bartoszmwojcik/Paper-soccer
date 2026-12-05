# D22 — A series between two bots opens each game with seeded random passes, which never go too close to the mover's own goal and score when the opponent's goal is reachable
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: two search bots play the same game every time from the same start. The agent listed four ways to vary the games of a bot series: (1) seeded random opening passes, as `bot-tune` plays four; (2) a random choice among exactly equal moves for the search bots; (3) a random choice among nearly equal moves; (4) seeded noise in the evaluation. The agent recommended option 1.
- Decision and why: "option 1 is fine. the only important point: cannot go too close to own goal and if opponents goal is accesible, should score."
- Consequences, and what would make us revisit it: the random passes are constrained. How close counts as "too close", and how many random passes are played, are left to the spec. When the side making the random passes can reach the opponent's goal, it scores. Options 2–4 stay a possible later study.
- Status: active
