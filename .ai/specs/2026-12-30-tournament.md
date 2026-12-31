# Tournament: many contestants over a period (E64, E65, E66)

- **Issue:** #438 (epics #423, #424, #425; stories #426–#437)
- **Design authority:** `.ai/specs/product-brief.md` (Key flows › Tournament; D56–D60, R23–R26;
  Definition of Ready addendum — tournament, 2026-12-30)
- **Status:** implemented on the same PR as this spec, at the owner's request ("Create one PR for
  them", #438). Written autonomously: every open point below marked **[default]** is the agent's
  proposal, kept until the owner overrides it.
- **On the public server:** allowed since 2026-12-30: Q24 is answered (D61) and Q36 is closed as
  proposed (#437).
  Tournaments exist only when accounts are on (`--accounts-key-file`).

## Summary

A logged-in person sets up a tournament: a period, the board size, single games or a best-of-3/5
series per match, and any number of bots at public levels. They send its link; invited people
sign up with their account. The creator starts it, which closes the sign-up and pairs everyone
with everyone (people and bots alike, R23) once. During the period each match is played in one
sitting: two people agree on a time outside the app, one opens the match and the other joins it
from the tournament page; a person plays a bot whenever they like; the server plays the
bot-against-bot matches by itself. A won match gives 1 point (R25). When the period ends, matches
not started score zero for both (R24) and the table is final. Running tournaments are under "My
tournaments" on the start screen; ended ones under the account (username) tab.

## Decisions (agent defaults, for override)

| # | Point | Default |
|---|---|---|
| T1 | Limits (Q34) | Period 1 to 720 hours (30 days), counted from the start. 2 to 16 contestants in all; 0 to 8 bots at creation. One account has at most 5 tournaments it created that have not ended. |
| T2 | Name of a contestant (Q35) | The username, filled in and editable at sign-up; any nickname by P6 (1–20 characters). |
| T3 | The creator (Key flows proposal) | Needs an account and says whether they play (`play`); with `play` they are the first contestant. |
| T4 | Pairing (R23, proposal) | Every pair once; all matches share the board size and length. |
| T5 | Start (proposal) | Only the creator starts it, with at least 2 contestants; from then nobody signs up. Sign-up stays open until then, the period runs from the start. |
| T6 | Giving up, removal, ending early, extending (Q38) | Not in the first version. A contestant who stops playing scores zero for matches they never start (R24); a person deleting their account is T13. |
| T7 | Person vs person (D57) | One opens the match and waits (PvP's 1 hour); only the opponent's account can join it, from the tournament page. Then PvP's 10 minutes per turn. A wait that ran out leaves the match not started; it can be opened again. No join code, no rematch. |
| T8 | Person vs bot (D58) | Starts at once with the tournament's size and the bot's level. The person has 10 minutes per turn, as in person vs person; a game left longer is lost (counts as a bot win). No takeback. |
| T9 | Bot vs bot (D58, R16) | One background worker plays them, one game at a time, from the start, each game opening with the series' seeded random passes (R16). Requests are never held up by it. |
| T10 | Series (R14, R15, Q39) | Best of 3 or 5 per match: the starting side of game 0 drawn at the start, then alternating. A series cut by the end of the period: the contestant ahead wins the match, level is zero for both. |
| T11 | End (R24, proposal) | At the end time no new game starts. A game already on finishes and counts. Then every match without a result is decided by T10 (zero when no game was won), and the tournament has ended. A server that was off at the end time ends it the same way when back. |
| T12 | Restart (proposal) | Tournaments are saved under the data directory; live games are not. A game cut by a restart is played again; finished games are kept. |
| T13 | Deleting an account (Q36) | The contestant's results stay as "deleted account": neither the username nor the chosen name is kept. Their matches without a result and without a game on are decided now by T10. Before the start the sign-up is simply removed. A creator deleted before the start cancels the tournament. A new account with the freed username gains nothing (the contestant is tied to the account's creation time, then forgotten). |
| T14 | Who sees what (N20) | No list of tournaments; anyone with the link sees the table, matches and names (no usernames). "My tournaments" is per session. Game ids and seat tokens go only to the contestant, through `play`. |
| T15 | History and admin (D47, R19, Q37) | Tournament games are ordinary entries (game, pvp, match) marked with the tournament's id; an account mark only as today (the box ticked). Bot-against-bot tournament games are listed too, as matches. A past tournament and its table show under the username whatever the box; its replays are in "Moje gry" only as R19 allows. |
| T16 | Retention (D36) | A tournament is deleted three years after it ended. |

## Data

One saved file per tournament: `DATA_DIR/tournaments/{id}.json` (format 1), written through a
temporary file and a rename under the tournament's own lock. Ids are 32 lowercase hex characters
from `/dev/urandom` (as PvP ids). The record (`PaperSoccer.League`): id, created at, creator
(username and account creation time, `null` once deleted), settings (size, bestOf, hours),
contestants (number, person `{username, since, name}` or bot `{level}`; a deleted person has all
three `null`), state (`open`, `running` with start and end, `ended`, `cancelled`), matches (the two
contestant numbers, who starts game 0, seed, the winner of each finished game, the result) and the
live game of each match (kind, id, who opened it; never saved).

The history (`DATA_DIR/entries`) gains one optional field on game, pvp and match files:
`"tournament": "{id}"`, written only when set, so every existing file keeps its bytes and loads as
before.

## API

`docs/api.md` › Tournaments is the contract. All paths are additive under `/api/v1/tournaments` and
exist only with accounts on (otherwise `404`).

## Scoring (pure, `PaperSoccer.League`)

- Match result: `won` by a contestant or `zero`. Points: 1 for a won match, 0 otherwise.
- Played = matches with a result; left = matches without one.
- Place = 1 + the number of contestants with more points (equal points share a place, R25).

## Testing

- `test/LeagueSpec.hs`: the pure rules (pairing, series decision, end, deletion, table), property
  tests for pairing and places, and the HTTP flows with a fake clock: create, refusals, sign-up,
  start, person-vs-bot, person-vs-person, bot-vs-bot through the worker's tick, series, the end,
  restart from the data directory, account deletion, history marks and the old files.
- `web/check.mjs` and the mock server cover the screens.

## Amendments (2026-12-31)

- **T8 (#441, #440):** a game against a bot carries `now`, `turnDeadline` and `confirmDeadline`, so the page shows
  the same turn clock as against a person; the server checks the limit on every request and every 5 s. A finished
  held move confirms itself after a minute, and the 10-minute loss is unchanged.
- **Who waits for you (#442):** TournamentSummary gains `waiting` (the names of opponents who opened a match and
  wait for this player; additive). "Twoje mecze" lists "Do rozegrania" first (who waits for you at the top, worded to
  the reader, marked ⏳), then "Rozegrane"; "Mecze" lists the unplayed pairs first with their count while the
  tournament runs. "Moje turnieje" on the start screen shows "⏳ X czeka na Ciebie" and is read again every 15 s while
  the screen is shown. T14 holds: only names, no usernames.

## Not doing

N17 (no cup), N18 (no correspondence games), N19 (no reminders), N20 (no public list), T6.

## Known limits

- When a person's game against a bot starts with the bot's move, the bot thinks (up to 1 s) while the tournament's lock is held; reads of that tournament wait for it.
- Lock order: a tournament's lock, then a game's or a pvp game's. The account store is never read under a tournament's lock (account deletion takes every tournament's lock while it holds the accounts').
