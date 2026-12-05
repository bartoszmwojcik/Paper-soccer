# D18 — Scoring: every game is +1 for the winner and −1 for the loser, however it ends
- Date, owner: 2026-12-05, product owner (session user)
- Context and the options weighed: Q02 left the loser's points after a goal and the opponent's points after an own goal open. The agent offered "symmetric" (loser −1, opponent +1) or "loser gets 0". The owner chose symmetric "with change of score for got stuck - got stuck will be the same as a lost of goal".
- Decision and why: a goal: scorer +1, opponent −1. An own goal: its scorer −1, opponent +1. Stuck: stuck player −1, opponent +1. The agent pointed out that the ending then no longer changes points and a series result is simply games won; the owner confirmed ("yes").
- Consequences, and what would make us revisit it: supersedes D06 and the scoring half of D08 (the half point for stuck). D08's rule that being stuck ends the game at once stays. Q02 is closed.
- Status: active (supersedes D06; supersedes D08 for scoring)
