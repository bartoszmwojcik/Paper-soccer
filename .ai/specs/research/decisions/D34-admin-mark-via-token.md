# D34 — A game gets the admin mark when its start request carries the admin token
- Date, owner: 2026-12-06, product owner (session user)
- Context and the options weighed: D33 marks the admin's games, but under D32 the token went only to the admin endpoints, so the server could not tell who started a game (found by the independent review). Options: the admin's browser also sends the token with requests that start a game, series or match; or the server remembers browser ids that presented the token (simpler, but anyone copying that id would get the mark).
- Decision and why: the token with start requests, the agent's recommendation ("Token przy starcie gry"). The server marks the new game only when the token matches; any other token is ignored and the game starts unmarked.
- Consequences, and what would make us revisit it: the token travels with more requests, always in a header. Revisit with login (N02).
- Status: active
