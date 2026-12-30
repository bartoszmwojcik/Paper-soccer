# D58 — Bots are full contestants in a tournament
- Date, owner: 2026-12-30, product owner (session user)
- Context and the options weighed: (a) full contestants: the creator picks the bots and their levels, every person plays every bot whenever they like, and the server plays the bot-against-bot games itself (agent recommendation); (b) outside the ranking: games against bots give people points, but a bot has no place in the table and does not play other bots.
- Decision and why: (a), "Boty jako pełnoprawni zawodnicy". It accepts the agent's recommendation; no further reason was given.
- Consequences, and what would make us revisit it: a bot can win a tournament. The server plays games with nobody watching, which it does not do today for players. Two search bots repeat the same game when the same side starts, so bot-against-bot games need the variety that D22 and R16 give a bot series.
- Status: active (extends D56)
