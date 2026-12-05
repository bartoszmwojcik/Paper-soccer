# D19 — A series against a bot is best of 3 or best of 5; first player random, then alternating; board and bot fixed
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: the agent asked whether the length is set at the start or open-ended, and proposed alternating the first move (the alternative: the human always starts).
- Decision and why: two options, "best of 3 games (2:0 finishes the series) and best of 5 games (3:0 or 4:1 also finishes the series)". The agent pointed out that 4:1 cannot happen, because a series is over at 3:1, and asked whether best of 5 means first to 3 wins; the owner answered "you're right". The first game's starting player is random, then the start alternates. The board size and the bot stay the same for the whole series.
- Consequences, and what would make us revisit it: a series never has a draw, because every game has a winner (D18). The owner's wording "I imagine 2 options" is read as the player choosing between them when starting a series.
- Status: active
