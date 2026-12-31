# Paper Soccer vs Bot — product brief

- Date: 2026-11-27; refreshed 2026-12-01 (move replay); refreshed 2026-12-05 (series of games, epic E05); refreshed 2026-12-05 (E34, the MLP bot); refreshed 2026-12-06 (admin view of games and statistics); refreshed 2026-12-22 (person vs person, login, own game history); refreshed 2026-12-27 (the trainer's proposal); refreshed 2026-12-30 (tournament)
- Mode: own (2026-11-27, 2026-12-06 and 2026-12-22, the latter two on the running product, with its compatibility checks added); existing for the 2026-12-01 and 2026-12-05 refreshes, with the own-mode assumption checks kept; own for 2026-12-27 and 2026-12-30 (stated by the owner), on the running product with its compatibility checks added; Owner: product owner (session user); Pass: full
- Evidence basis:
  - There is no user research, usage data or benchmark from anyone other than the owner.
  - Every claim is either the owner's decision (records D01–D37), a measurement of bots against bots (E34 only), an observation of the code or the running server, or an untested belief.
  - Three direct accounts, all from the owner and covering the owner's own wishes:
    - 2026-12-06: as the server's operator, the owner wants to know the traffic, how many games there are and their statistics. No recent situation was described.
    - 2026-12-01: as the bots' creator, the owner misses move replay whenever they analyse bot matches.
    - 2026-12-05: the owner wants to play a few games in a row, and reports that one person, not named, asked them for this. That request is second-hand and has no detail.
  - The owner believes paper soccer is fairly popular in Poland and that people would welcome a way to play it (A04). This is a belief about other people, not an observation.
  - The rules are the owner's own house rules, stated directly. The Wikipedia page the owner referenced could not be read in this session, so nothing here is checked against it.
  - The most consequential untested belief is that people other than the owner want to play paper soccer against a bot on the web (A01).
  - The 2026-12-27 refresh covers the trainer's proposal only. It rests on a fifth direct account from the owner (interview note 2026-12-27): one sentence stating a wish, with no situation described. The owner did not answer the follow-up questions and asked the agent to proceed on its own assumptions, so only D53 is the owner's; every detail of the flow is an agent proposal. It also reads the shipped training mode in `web/app.js` and its spec. The training mode itself (spec `.ai/specs/2026-12-26-training-mode.md`, #367, #368) was specified from a separate brief and is not described in this brief beyond D52 and D53.
  - The 2026-12-01 refresh covered move replay only; the first 2026-12-05 refresh covers series of games only. Creator mode, the bot catalogue and the bot-strength work (E13–E33) shipped after 2026-11-27 and are documented in `README.md`, `docs/engine.md` and `docs/api.md`, not here.
  - The second 2026-12-05 refresh covers E34 only: the owner's decisions D23–D29 about an MLP bot, and the measured results of the learned-evaluation study (E29–E33) they rest on. Those results are measurements of bots against bots, not of players. Whether players want a stronger level 6 is untested (A08).
  - The 2026-12-06 refresh covers the admin view only: the owner's decisions D30–D37, and what `src/PaperSoccer/Server.hs`, `Api.hs`, `docs/api.md` and the running server on prodesk1 show about the games held in memory.
  - The 2026-12-22 refresh covers person vs person, login and each player's own history only. It rests on the owner's decisions D39–D51 and a fourth direct account from the owner (interview note 2026-12-22), with no recent situation described. The request for person vs person is second-hand, from one person not named. It also uses the first usage data: the public server's admin statistics for 2026-12-07 to 2026-12-22, which show no human game by anyone but the owner.
  - The 2026-12-30 refresh covers the tournament only. It rests on a sixth direct account from the owner (interview note 2026-12-30): a user, not named, wants to hold a tournament in their own team. The request is second-hand. The team's size, how it plays today and whether this is the person behind an earlier request are unknown, so it is not counted as independent of them. The owner's decisions are D56–D60; the repository was read the same day.
- Coverage: 255 claims — 194 sourced (interview 11, data 6, document 161, product 16, benchmark 0), 0 synthetic, 61 assumed; 3 entries on the collection plan. Before the 2026-12-30 refresh it was 216 by the same rule (the header said 212; later rows were not counted). Before the 2026-12-27 refresh it was 191 by the same rule (the header said 190; the D52 row was added later). Before the 2026-12-22 refresh it was 130 by the same rule (the header said 129; the D38 row was added later). Before the 2026-12-06 refresh it was 100; before the E34 refresh, 78; the 2026-12-01 header said 53. The 2026-11-27 header said 39; recounting that version by the same rule gives 41. These are tagged lines, not independent sources: every interview line is the owner's.
- Synthetic hypotheses outside Coverage: 0
- Definition of Ready signed by: product owner (session user), 2026-11-27.
  - Ready for: implementation planning of the first version (Scope › Now).
  - This rests on the owner's decision to proceed with outside demand untested (D12). Problems and Target group have no support beyond the owner's decisions.
  - Not ready for: public-launch work (A01).
  - Move replay (D14–D16): ready for a feature spec. Signed by the owner (session user), 2026-12-01. See the Definition of Ready addendum (existing).
  - Series of games (D17–D22): ready for a feature spec. Signed by the owner (session user), 2026-12-05. See the Definition of Ready addendum (existing) — series of games.
  - E34, the MLP bot (D23–D29): ready for a spec addendum to `.ai/specs/2026-12-01-learned-eval-bot.md` and the backlog of E34. Promotion to level 6 waits for #154 and a passing result. Signed by the owner (session user), 2026-12-05. See the Definition of Ready addendum (existing) — E34.
  - Admin view of games and statistics (D30–D37): ready for a feature spec. Shipping the anonymous browser id to the public server waits for Q16. Signed by the owner (session user), 2026-12-06. See the Definition of Ready addendum — admin view.
  - Person vs person, login and own history (D39–D51): ready for feature specs; login on the public server waited for Q24, answered on 2026-12-30 (D61). Signed by the owner (session user), 2026-12-22. See the Definition of Ready addendum — person vs person, login and own history, 2026-12-22.
  - The trainer's proposal (D53): the review half is ready for a spec addendum to the training-mode spec, whose proposals the owner confirms there; the training-game half waits for Q30 and Q32. Not signed in the session: the owner asked the agent to proceed without confirmation (2026-12-27). See the Definition of Ready addendum — the trainer's proposal, 2026-12-27.
  - Tournament (D56–D60): ready for the test by hand and a feature spec; not for implementation. Signed by the owner (session user), 2026-12-30, with the agent's proposals kept as proposals. See the Definition of Ready addendum — tournament, 2026-12-30.
- Sources (2026-12-30): `.ai/specs/research/interviews/2026-12-30-owner-multi-player-tournament.md`; `research/decisions/D56-tournament-many-contestants.md` … `D60-tournament-needs-account.md`; `docs/api.md` (PvpGame, Accounts and login, Limits), `README.md`, `BACKWARD_COMPATIBILITY.md`, `.ai/specs/2026-12-24-person-vs-person.md`, `.ai/specs/2026-12-05-series-of-games.md`, issue #157, as read on 2026-12-30.
- Sources (2026-12-27): `.ai/specs/research/interviews/2026-12-27-owner-trainer-proposal.md`; `research/decisions/D53-trainer-proposal.md`; `web/app.js` (`renderTrainer`, `renderTrainerLast`), `web/board.js` (`line`), `web/strings.js` (`trainer`), `.ai/specs/2026-12-26-training-mode.md`, as read on 2026-12-27.
- Sources (2026-12-22): `.ai/specs/research/interviews/2026-12-22-owner-history-and-pvp.md`; `research/decisions/D39-person-vs-person-online.md` … `D51-login-month-from-last-visit.md`; `GET /api/v1/admin/stats` on the public server, read 2026-12-22; `docs/api.md` (Request headers, Admin view, Limits), `src/PaperSoccer/History.hs`, `web/api.js`, `docs/adr/0001-frontend-plain-js-svg.md` §5, `BACKWARD_COMPATIBILITY.md`, `~/ps/deploy.sh` on prodesk1, as read on 2026-12-22.
- Sources: `.ai/specs/research/decisions/D01-target-audience.md` … `D37-unfinished-games-history-only.md`; `.ai/specs/research/interviews/2026-12-01-owner-bot-match-analysis.md`, `2026-12-05-owner-tournament-request.md`, `2026-12-06-owner-admin-traffic.md`; for the admin view, `src/PaperSoccer/Server.hs`, `src/PaperSoccer/Api.hs` (`GameRecord`), `docs/api.md` (Limits, Creator mode), `BACKWARD_COMPATIBILITY.md`, and the server process and `deploy.sh` on prodesk1, as read on 2026-12-06; the session requests (2026-11-27, 2026-12-01, 2026-12-05); epic E05 (#8); `docs/api.md`, `web/app.js` as read on 2026-12-01; `docs/api.md`, `docs/engine.md`, `src/PaperSoccer/Bot.hs` (`chooseMove`), `BACKWARD_COMPATIBILITY.md` as read on 2026-12-05; for E34, `.ai/specs/2026-12-01-learned-eval-bot.md`, `.ai/specs/research/2026-12-learned-eval/README.md`, `learn/runpod-hours.csv`, issues #132 and #154, `docs/api.md` and `test/BotSpec.hs` as read on 2026-12-05.

## Decision summary

**Current decision (2026-12-30): a tournament of many contestants, people and bots, played over a period its creator sets (D56–D60).**

A user told the owner they want to hold a tournament in their own team (interview note 2026-12-30). This is one second-hand request with no detail. The owner decided:
- **Who plays:** invited people, each with an account and signed up for the tournament (D60), and one or more bots as full contestants (D58).
- **How:** everyone plays everyone. The creator picks the match settings and how long the tournament lasts. Each game is played in one sitting, at any time in that period (D56, D57).
- **A game nobody started** by the end scores zero for both sides (D57). What a half-played series scores is open (Q39).
- **Finding it again:** "My tournaments" on the start screen, and past tournaments under the tab with the player's username. A lost link does not matter, because the account knows the player's tournaments (D60).

Everything else in Key flows › Tournament is the agent's proposal: points, ties, closing the list at the start, no public list.

This changes two earlier choices. D17 used "tournament" for a series between two opponents, which stays as it is. D43 lets people play each other with only a nickname; a tournament is the one exception.

**Cost and risk:**
- The largest part is a tournament that outlives a server restart: contestants, results and the table must be saved, while today's live games are not (D21, D37). A game cut off by a restart would be played again (proposal).
- Accounts must be on. They are on at the public server since release 0.4.0 (#408), and the owner has confirmed what is kept and deleted (D61), so tournaments can run there; the privacy page names their data since #439 (#437).
- Every contestant sets up an authenticator app before their first game. The agent advised against requiring an account for this reason; the owner chose it so that nobody loses their tournament (A16).
- Everyone against everyone grows fast: 8 contestants make 28 matches. Both people must be online together, there is no email to remind them (N13), and whether anyone but the owner has played another person here is unknown (A15).

**Not ready to build yet:** we know what the user asked for, not what their team does today or what fails. Two beliefs are untested, and the owner has not decided whether to go ahead without testing them: that a team arranges and plays its matches in time (A15), and that its members will create accounts (A16).

**What could change this:** A15 most of all. The cheapest check needs no new code: the person who asked runs a small tournament by hand, with today's invite links and a results sheet.

**Not in the first version:** a cup, games by correspondence, reminders, a public list of tournaments (N17–N20).

**Next action:** the owner asks the user about their team (collection plan) and whether they would run the test by hand. A feature spec can be written alongside.

**Earlier decision (2026-12-27): the trainer can show its best move in place of the player's move, as a proposal (D53).**

The owner wants this in a training game and in the review of a game. They want to ask the trainer for its best move "instead of my move". It is drawn as a proposal, looks different from the player's moves, and stays until the player goes on to make their move (interview note 2026-12-27). The owner described no case where it was missing. They did not say why today's trainer is not enough. They then asked the agent to proceed on its own assumptions, so everything below beyond D53 is the agent's proposal, not confirmed.

What the shipped training mode already does (`web/app.js`, read 2026-12-27):
- **The engine's line:** when "Pokaż linię" is on, the default, the board shows the engine's move and up to 4 replies from the position on the board. They are dashed passes in each side's pen. The first move is drawn at full strength with a dashed ring where the ball stops, and the replies are paler. The line disappears with the player's first pass. So in a training game, at the player's turn, the trainer's best move is already on the board. It is set apart from the player's pens and stays until the player moves: most of what D53 asks for in a game exists, unless the owner meant something else (Q30, Q32).
- **After the player's move in a training game:** "Lepszy był: …" gives the engine's move as arrows under the board, not on it.
- **In a review:** clicking a move shows the position after it, and the line starts there. The trainer's alternative to a played move appears only one step back, with nothing linking it to that move.

Proposed (Key flows › Trainer's proposal):
- A "Propozycja trenera" button.
  - In a review, on one of the player's own moves, the board shows the position before that move. The played move is hidden and the proposal is drawn in its place. Stepping to another move removes it. This half is new: nothing draws the alternative where the played move was.
  - In a training game at the player's turn, it would add only two things to today's line: being asked for, and dropping the replies. This half waits for the owner's answer to Q30 and Q32.
- Only the best complete move, with all its passes and no replies. It has a look of its own, not the dashed pens of the line or of a random opening. "Pokaż linię" stays as it is.
- It reuses the evaluation the trainer already computes and shows its depth label. The change is to `web/` only: no server, wire-format or engine change. It never makes a pass for the player (R22, proposal).

**Cost and risk:** the agent's estimate is small and reversible, in `web/` only. Besides drawing, it touches the trainer's queue: asking for a proposal in a review puts that position first.
- A proposal shown at 20k can change when the analysis reaches 200k or 1M.
- Early moves show no grade ("—") because their verdicts were unstable between budgets. Whether the best move itself is stable there was not measured.
- The proposal overlaps with the line, so it may add little (A14).

**What could change this:**
- How the proposal should differ from the line in practice (Q30).
- Whether it also covers the bot's moves in a review (Q31).
- Whether, in a training game, it also replaces the player's move just played (Q32).
- Whether it also reaches replays without a trainer today, such as bot matches (Q33).

**Next action:**
- The owner answers Q30 and Q32: at their turn the first dashed move is already the trainer's best move, so did they mean that, or something after their move?
- Then an addendum to the training-mode spec (`om-spec-writing`) for the review half, where the owner confirms or changes the proposals. The review half can be specified now; the game half waits for those answers.

**Earlier decision (2026-12-22): person vs person on separate devices, login, and a history of one's own games, as separate stories (D44; the split into three is the agent's).**

The owner wants two things (interview note 2026-12-22):
- People playing each other. Someone asked the owner for exactly this; who, and how they play today, is unknown.
- A history of a player's own games, so the player can review them "for training purposes".

Neither wish comes with a recent case. From 2026-12-07 to 2026-12-22 the public server recorded 7 human-vs-bot games, all the owner's, and no human game by anyone else; whether the link was shared in that time is not recorded (Problems). The agent's reading: this does not argue against the idea, but nothing yet shows outside players.

The owner decided:
- **Person vs person (D39, D43, R20):** each player is on their own phone or computer. One starts a game and sends an invite link; the other opens it. Each gives only a nickname, and no login is needed to play. The waiting side checks for the other's move by polling, which ADR 0001 §5 allows. Today's screens never poll: the bot's move comes back in the answer to the player's pass, so polling is new client behaviour.
- **Login (D41, D45):** accounts with a username and a 6-digit code from an authenticator app on the phone, no password and no email. It must be "very easy to use"; installing the app once is acceptable (D49). After logging in, the player stays logged in on that device until a month passes without a visit, and logging out ends that device's login only (D50, D51, R21). A lost phone means the administrator resets the account. This brings login out of Later (supersedes N02). Play stays open without an account.
- **Own history (D40, R19, D54):** a logged-in player who ticks "I want to store my games for future review" sees their games in a history and can open each one with the replay of a finished game (D14–D16). Unticking the box stops future games from appearing; games already there stay, and games played while unticked never enter it (D48). The box governs only the player's own history. Since D54 (2026-12-28) the form that creates an account offers the box ticked at first: storing one's own games is a feature of the account that the player can turn off at any time, not a consent. The admin view keeps saving every game as now, with person-vs-person nicknames but no account link unless the box is ticked (D47), so Q16 stays open.
- **Personal data (D46):** none beyond the account a player creates and the nicknames players type; N09 is narrowed to that.

The scope is in Scope › Now; the steps are in Key flows › Person vs person and › Login and own history.

**Cost and risk:**
- Login is the largest part. For the first time the server stores personal data: accounts, each with a secret for its codes that must be protected like a password, kept as persisted data. That needs a privacy notice and a way to delete an account (Q24). Sign-in also needs a session, password hashing and a guard against password guessing.
- Person vs person adds a new kind of game: an invite, two seats held by two people, and handling a player who leaves (Q23).
- Both are additive changes to the wire format and to the saved history format (`BACKWARD_COMPATIBILITY.md`).
- The only demand is the owner's own wish and one second-hand request (A11, A12). The two features are separate stories, so person vs person, the smaller one, can test that request without waiting for login.

**What could change this:**
- Whether players manage the one-time setup of an authenticator app (A13). This changes the login story, not person vs person.
- Whether a logged-in player's nickname is reserved for them, and whether their person-vs-person games go into their history (Q20).
- Whether the person who asked for person vs person can be reached to try it (collection plan).

**Next action:**
- The owner talks to the person who asked for person vs person: how they picture it, and whether they would try it (collection plan). This is the cheapest check of A11 and needs no spec.
- A feature spec of person vs person (`om-spec-writing`) can start now.
- A feature spec of login and history can start. Q24, which had to be answered for login on the public server, was answered on 2026-12-30 (D61).

**Earlier decision (2026-12-06): an admin view of the games on the server, with statistics.**

The owner, as the server's operator, wants to know the traffic, how many games there are and their statistics (interview note 2026-12-06). Today the server keeps no list of games: a game is fetched only by its id, and nothing records when it was played or by whom. The owner decided:
- **What the view shows (D30):**
  - a list of the games, series and bot matches held in server memory, with the details that tell them apart;
  - a review of any entry, like the replay of one's own finished game (D14–D16);
  - statistics. These are games by kind and by bot level, results by how the game ended, average length in moves, and games started per hour and per day.
  - To count traffic, the server starts recording each game's start time and last-move time.
- **Saved to disk (D35, superseding D31):** the server had restarted that morning after a reboot, so a memory-only window could be under a day. Games are now written to disk, and the list and statistics survive deploys and reboots. Saved games are kept for three years (D36). A player's unfinished game is not restored after a restart; it stays in the admin's history as unfinished (D37, so D21 holds for players).
- **Who the administrator is (D32, R18):** whoever presents the one secret token the server reads from a file at start. The token is given once per browser after `#admin=`. Without the flag that names the file, the admin endpoints do not exist. The admin's browser also sends the token when it starts a game, series or match, and that is how a game gets the admin mark (D34).
- **Telling players apart (D33):** games started from the admin's browser are marked, so the owner's own play can be left out. Each browser gets an anonymous random id, so distinct players can be counted. No IP addresses are stored (N09).

The scope is in Scope › Now; the steps are in Key flows › Admin view.

**Cost and risk:**
- A server change: new admin endpoints, and new fields on the stored game (times, browser id, admin mark).
- Saving to disk (D35) is the largest part:
  - saved games become persisted data, a protected surface. After the first release every format change needs a migration tested both ways (`BACKWARD_COMPATIBILITY.md`);
  - the store must live outside `~/ps/src`, which `deploy.sh` replaces with `rsync --delete` on every deploy;
  - a long-kept browser id is a pseudonymous online identifier, which may count as personal data under the GDPR. With three years of retention (D36), that makes Q16 weigh more.
- An additive change to how `web/` starts games: it sends the browser id. This touches the protected wire format (`BACKWARD_COMPATIBILITY.md`).
- A new CLI flag, which is also a protected surface.
- Counts of players are approximate: one person on two devices, in a private window, or after clearing storage counts more than once (A10).

**What could change this:**
- Storing an id in the visitor's browser for counting may need a notice or consent under the rules on storing information on a user's device (Q16). That blocks only the browser id on the public server.
- Whether unfinished games open in the review, and when a game counts as abandoned, are for the spec (Q15, Q17).

**Next action:** a feature spec for the admin view (`om-spec-writing`). It proposes the storage format and answers to Q15 and Q17. The owner answers Q16 before the browser id goes live on the public server.

**Side observation:** the public server at papersoccer.byst.re runs with `--creator` (process list on prodesk1, 2026-12-06). Every visitor therefore has creator mode, including bot matches whose moves may think up to 60 s each. This brief does not decide whether that is intended.

**Earlier decision (2026-12-05): E34 — train an MLP evaluation for the bot, and what result makes it a public level.**

The learned-evaluation study (E29–E33) ended with the self-play loop's champion `it24` level with `search-access`; three settings of the loop stopped in the same region. The G3 model, trained once on games of the E08 weights, is 57 Elo above `search-access` by node count (+15 to +99) and +34 (−11 to +81) on the clock, and 44 above `it24` by node count; on the clock G3 and `it24` were even. An MLP on the same features was parked as E34 (#132). The owner decided on 2026-12-05:
- **Train two MLP variants and compare them (D25).** One learns from zero by self-play, as the study's spec decision D2 requires. The other starts from G3/E08 games or weights, then continues by self-play.
- **Success bar (D23, R17).** A variant passes only if it meets both conditions, by node count and on the 1 s clock:
  - it has the best Elo of all bots, with no bot significantly above it;
  - it beats G3, with the 95% interval of the difference excluding zero.
- **Placement (D24).** A passing MLP becomes public level 6, above `search-access`. The five existing levels stay as they are. A failing one does not go public.
- **Budget (D26).** E34 may use all 19.35 remaining December pod-hours. Each pod block is still approved before it starts.

The scope is in Scope › Now. Path B (policy/value networks with MCTS) stays out (N08).

**Cost and risk:**
- Two variants roughly double the self-play of the planned single MLP block (4 h, spec R6).
- Level 6 adds a public level: an additive change to Config and the level list (`docs/api.md`), and a new ordering pair in `test/BotSpec.hs`.
- It also needs the hard limit per move on the clock (#154) first, as the owner's G5 decision of 2026-12-05 requires.
- The CI ordering gate asks a search level to win 70% (14 of 20) against the level below at 20 000 nodes (`test/BotSpec.hs`). R17 does not imply that: in E33, G3 won 53 of 94 against `search-access` on the clock. The owner kept the 70% bar (D27), so a variant can pass R17 and still not ship.
- Money: the RunPod balance was $9.98 on 2026-12-05. 19.35 h at $0.48/h is about $9.30, so the balance, not the hours, is the tighter limit.

**What could change this:**
- The MLP may not beat the linear models at all (A05).
- Its slower leaf may cost its lead on the clock (A06).
- The bar may need more games than E33's 47 openings to show a lead over G3, and the seeded openings give only about 60 different starts (A07).

If both pass, the one with the higher Elo on the clock becomes level 6 and the other joins the classic group (D28). A failing variant joins the experiment group (D29). Level 6 must also win 70% against `search-access` in the CI ordering gate (D27).

**Next action:** an E34 addendum to the learned-eval spec (`om-spec-writing`), then its backlog.

**Also decided on 2026-12-05 (first refresh): series of games move from Later into scope (epic E05).**

The owner wants to play a few games in a row, and reports that one person asked them for "tournaments" (interview note 2026-12-05). The owner clarified that a tournament means a series of games between the same two opponents. They decided:
- **Two kinds of series (D17):**
  - a **series against a bot**, for every player and in `--creator`;
  - a **series between two bots**, in `--creator` only, with any catalogue bot on either side.

  A round robin of many bots, and two humans against each other, are not in scope (N06, N07, proposals). User login stays in Later (N02): the agent's default, which the owner did not challenge.
- **Scoring (D18, D20, R13):** every game is +1 for the winner and −1 for the loser, however it ends, resignation included. Being stuck now costs the same as conceding a goal; the half point of D06 and D08 is gone. A series result is therefore simply games won.
- **A series (D19, R14, R15):** best of 3 (first to 2 wins) or best of 5 (first to 3). The first game's starting side is random, then the start alternates. The board and the opponents stay the same for the whole series.
- **Variety in a bot series (D22, R16):** two search bots play the same game every time from the same start. So each game of a bot series opens with a few seeded random passes. They never go too close to the mover's own goal, and they score when the opponent's goal is reachable.
- **Storage (D21):** a series lives in server memory and is lost on a restart; accepted for now.

**What could change this:**
- The only evidence of need is the owner's own wish and one second-hand request. Interest from other players is the owner's belief (A04), accepted untested (D17).
- How many random passes, and how close to the own goal is "too close", are for the spec (Q11).

**Next action:** a feature spec for series of games (`om-spec-writing`). It settles Q11, and whether a series needs a server change or can be chained from today's games and matches in `web/`.

**Earlier decision (2026-12-01): what move replay after the end of a game contains.**

The owner analyses bot-vs-bot matches and misses a way to step back through their moves every time (interview note 2026-12-01). They decided:
- **Where:** replay opens once a game or match is over (D14). It covers every kind of game the app runs:
  - the result screen of a game against a public level, with or without `--creator`;
  - the result screen of a game against a catalogue bot, `--creator` only;
  - the match screen after a bot-vs-bot match ends, `--creator` only, because matches do not exist without the flag.

  This counts a resigned game as finished. The owner confirmed that "every launch mode" means every kind of game.
- **Step size:** a whole move or a single pass. The user switches between the two (D15).
- **Controls:** clicking the move list, step buttons, keys and an optional auto-play. These were proposed by the agent and the owner accepted them in full (D16, see Key flows).

The scope is in Scope › Now. Replay of an unfinished game and any server change are excluded (N04, N05).

**Cost and risk:** every finished Game and Match already carries all its passes with their move index (`docs/api.md`), including a resigned game. The agent's reading is that replay can live in `web/` alone and the wire format can stay as it is; the spec should confirm this.

**What could change this:** nothing known blocks it. The only evidence of need is the owner's own analysis work. Whether other players use replay after a human-vs-bot game is unknown and does not block, because the owner chose to include it (D14).

**Next action:** a feature spec for move replay (`om-spec-writing` or `om-auto-write-spec`). Done: move replay shipped in #125 (issue #119).

**Earlier decision (2026-11-27):** what the first playable version contains and which rules it follows. The owner agreed on the content below and signed off on 2026-11-27, including the default rules R01, R04 and R06 (D11).

There is no observed problem or user yet. The owner wants a public web app where anyone can play paper soccer against a bot (D01). No evidence shows whether outside players want it; the owner chose to proceed without testing that (A01, D12).

**Now:** a single game against the bot (D03), in one responsive web app for desktop and phone (D02).
- **Rules:** the owner's house rules (R01–R07).
- **Bot:** several levels, from alpha-beta at depth 2 up to deeper alpha-beta and MCTS (R11).
- **Backend:** Haskell, in two implementations, both in the first version (D04, D10). A readable reference engine, and a bitboard engine that must match it move for move (R10).

**Later:** tournaments using the scoring in R08–R09, and user login (D01, D03). On 2026-12-05 series of games moved into scope with new scoring (D17, D18); login stays later.

**What could change this:**
- No outside demand is known (A01).
- The think-time limit per move is unset (Q03), which affects whether the stronger levels are practical (A02).
- Edge cases at the goal mouth are still open (Q07).

The 2026-11-27 next action (specify the rules engines, then time the bot levels) is superseded. Both engines and the bot levels have since been built (`README.md`), and Q07 was closed by D13. Q03 is still open in this brief.

## Vision

Anyone with a browser, on desktop or phone, can play paper soccer against a computer opponent. The owner gets a readable Haskell engine they can study and improve, with a faster bitboard engine behind it. This is the owner's intended direction, not a demonstrated benefit. `[DOCUMENT]` D01, D02, D04

## Target group and stakeholders

- Customer (pays): none; no payment model has been discussed. Deferred until it matters.
- User (uses): anyone who can reach the web app, playing anonymously at first. `[DOCUMENT]` D01
- Outside players want to play paper soccer against a bot online. `[ASSUMPTION]` owner's belief, no material (A01)
- Stakeholders: the owner, who builds the engines, reads the readable one and proposes improvements. `[DOCUMENT]` D04
- The owner, as the bots' creator, analyses bot-vs-bot matches in creator mode. `[INTERVIEW]` owner, 2026-12-01 (`research/interviews/2026-12-01-owner-bot-match-analysis.md`)
- The owner wants to play a few games in a row themselves. `[INTERVIEW]` owner, 2026-12-05 (`research/interviews/2026-12-05-owner-tournament-request.md`)
- One person, not named, asked the owner for tournaments. Reported by the owner; who they are and what exactly they asked for is unknown. `[INTERVIEW]` owner, 2026-12-05 (second-hand)
- Paper soccer is fairly popular in Poland, and people would welcome a way to play it. `[ASSUMPTION]` owner's belief, no material (A04)
- The owner studies and tunes the bots; E34 is the owner's study of a learned MLP evaluation. `[DOCUMENT]` #132, D25
- If the MLP passes, its users are players of the public levels, who would get a sixth, strongest level. `[DOCUMENT]` D24
- Players want a level stronger than `search-access`. `[ASSUMPTION]` owner's belief, no material (A08)
- The owner also runs the public server and wants to know its traffic, how many games are played and their statistics. They are the only administrator. `[INTERVIEW]` owner, 2026-12-06 (`research/interviews/2026-12-06-owner-admin-traffic.md`)
- Any player who wants it can keep a history of their own games, to review them. `[DOCUMENT]` D40
- Players want to review their past games to improve. `[ASSUMPTION]` owner's belief ("for training purposes - quite natural"), no player described it (A12)
- One person, not named, asked the owner for games of person against person. Reported by the owner; who they are, and whether it is the same person who asked for tournaments, is unknown. `[INTERVIEW]` owner, 2026-12-22 (second-hand, `research/interviews/2026-12-22-owner-history-and-pvp.md`)
- Two players of a person-vs-person game are each on their own phone or computer. `[DOCUMENT]` D39
- One user, not named, wants to hold a tournament in their own team. Reported by the owner; what kind of team it is, its size and how they play today are unknown. `[INTERVIEW]` owner, 2026-12-30 (second-hand, `research/interviews/2026-12-30-owner-multi-player-tournament.md`)
- A tournament is for people who know each other and are invited; its creator chooses the contestants. `[ASSUMPTION]` agent reading of the request and N12
- Decider for scope decisions: the product owner (session user)

## Problems, with evidence

- No observed problem has been recorded. There are no accounts from players who wanted to play paper soccer online, and none about what they use today. See the collection plan.
- The owner wants an engine they can read and understand, and a separate fast one. This is the owner's goal, a decision rather than a user problem. `[DOCUMENT]` D04
- When analysing bot matches, the owner misses a way to step through the moves "every time". This is one account of the owner's own work. How often they analyse matches, and what the missing replay costs them, were not described. `[INTERVIEW]` owner, 2026-12-01
- Today the move list is shown as arrows only and is not interactive. The board always shows every pass drawn so far. `[PRODUCT]` `web/app.js` `renderMoves`, `renderBoard`, read 2026-12-01
- Whether players other than the owner want replay after a human-vs-bot game is unknown. The owner chose to include it anyway (D14). Deferred: it does not change this decision.
- The owner wants to play a few games in a row ("play myself few games in raw"); that the opponent is a bot follows from their choice of a series against a bot (D17). How they do it today, and what is missing, was not described. `[INTERVIEW]` owner, 2026-12-05
- Today every game stands alone: a result screen offers a new game, and nothing keeps a running score across games. `[PRODUCT]` `docs/api.md` (NewGame, Game), read 2026-12-05
- In creator mode, two bots meet only in a single match. A match plays no random opening, and the search bots (`strong`, `search-access`, the learned bots) ignore the seed, so two of them play the same game whenever the same side starts. Alpha-beta bots already break exact ties by seed, and MCTS uses it for its playouts. `[PRODUCT]` `docs/api.md` (NewMatch), `src/PaperSoccer/Bot.hs` `chooseMove`, read 2026-12-05
- E34 starts from a research question rather than a player's problem: how far a learned evaluation can go beyond the linear models. The observations below are bot-against-bot measurements from the study (`.ai/specs/research/2026-12-learned-eval/README.md`).
- The linear self-play loop reached the level of `search-access` within six iterations and then stayed there. More iterations, five times the nodes and more varied games added nothing measurable (control matches +236 to +282 Elo against `search-access` at +237, seeds 3001–3030, 2026-12-03). `[DATA]` research README, "The control Elo curve"
- G3, the same features and linear form trained once on games of the E08 weights, is 57 Elo above `search-access` by node count (+15 to +99) and +34 on the clock (−11 to +81). It is 44 Elo above the loop's champion `it24` by node count (+3 to +89); on the 1 s clock the difference is +4 for `it24` (−52 to +61). `[DATA]` research README, "The differences, with their intervals" (47 seeds, 2026-12-04)
- Both learned bots lose long games much more often than `search-access`: in games of 45 complete moves or more, G3 scored 52% and `it24` 48%, against 76% for `search-access`. In the endgame with both goals sealed the two models disagree on the parity weight, and such positions are about 0.4% of the training rows. `[DATA]` research README, "Games by length", "What the model learned"
- On the 1 s clock a search move can take far longer than 1 s late in a game (up to 77 s for G3, 38 s for the public `search-access`). `[DATA]` research README, "On the 1 s clock"; #154
- The owner does not know the server's traffic, how many games are played, or how they end, and wants to. How they check it today, and what a recent case looked like, was not described. `[INTERVIEW]` owner, 2026-12-06
- The server has no list of games: a game, match or series is fetched only by its id. A stored game records its level, seat, seed, passes, resignation and series, but no time and nothing about who played it. `[PRODUCT]` `docs/api.md` (Endpoints), `src/PaperSoccer/Api.hs` `GameRecord`, read 2026-12-06
- Games, matches and both kinds of series live in memory only, up to 1000 of each kind, the oldest dropped first. Every restart clears them, and `deploy.sh` restarts the server on each deploy. `[PRODUCT]` `docs/api.md` (Limits), `src/PaperSoccer/Server.hs` `maxGames`, `deploy.sh` on prodesk1, read 2026-12-06
- The running server started on 2026-12-06 at 06:03 after a machine reboot; the deploy before it was on 2026-12-05 at 16:54. No history of earlier deploys or reboots is kept, and the server log records no requests. `deploy.sh` replaces `~/ps/src` with `rsync --delete` on every deploy. `[PRODUCT]` `~/ps/reboot.log`, `DEPLOYED`, `server.log` and the process list on prodesk1, 2026-12-06
- The public server runs with `--creator`, so creator mode (catalogue bots, bot matches) is open to every visitor and cannot mark the administrator. `[PRODUCT]` server process on prodesk1, 2026-12-06
- From 2026-12-07 to 2026-12-22 the public server's history holds 7 human-vs-bot games, all marked as the admin's and all in 2 series (4 at `ab4`, 3 at `ab-retreat4`), plus 195 bot matches and 53 bot series. `[DATA]` `GET /api/v1/admin/stats`, `hideAdmin=0`, read 2026-12-22
- With the admin's entries left out, the same history holds no human game and 3 bot matches, all from one browser on 2026-12-07. Nobody but the owner is seen playing a game. It counts only what the server saved; whether the public link was ever shared is not recorded. `[DATA]` `GET /api/v1/admin/stats`, `hideAdmin=1`, read 2026-12-22
- No player can see past games today: the history is reachable only with the admin token. Every saved entry carries the browser id of the browser that started it, but that id never grants anything. `[PRODUCT]` `docs/api.md` (Request headers, Admin view), read 2026-12-22
- Every game is a human against a bot, or two bots; there is no game between two people. `[PRODUCT]` `docs/api.md` (Endpoints), read 2026-12-22
- The owner wants players to be able to review their own games "for training purposes". No recent case of wanting to look back at a game was described. `[INTERVIEW]` owner, 2026-12-22
- In a training game and in the review of a game, the owner wants to see the trainer's best move in place of their own, as a proposal that looks different from their move and stays until they go on. No case where it was missing was described, nor why the existing line falls short. `[INTERVIEW]` owner, 2026-12-27 (`research/interviews/2026-12-27-owner-trainer-proposal.md`)
- The trainer draws the engine's line (its move and up to 4 replies) as dashed passes in each side's pen, from the position on the board, only when the board stands on a move boundary and "Pokaż linię" is on; it is on by default and remembered per browser. The first move is drawn at full opacity with a dashed ring where the ball stops, the replies at 0.7; after the player's first pass of a move the board is off the boundary and the line is gone. `[PRODUCT]` `web/app.js` `renderTrainer`, `trainerAt`, `web/board.js` `line`, read 2026-12-27
- In a training game, after the player's move, the engine's preferred move is given only as arrows under the board ("Lepszy był: …"), and only when the verdict says the move was not the engine's. `[PRODUCT]` `web/app.js` `renderTrainerLast`, read 2026-12-27
- In a review, selecting a move shows the position after it, so the line starts after the played move; the trainer's alternative to it is drawn only when the player steps back one move, with nothing tying it to the move played. `[PRODUCT]` `web/replay.js` (cursor after the move), `web/app.js` `trainerAt`, read 2026-12-27
- What the user who wants a team tournament does today, and what goes wrong without one, was not described. The request names a solution, not a problem; see the collection plan.
- A person-vs-person game links two people for one game and its rematches; nothing joins several people or keeps a table of results. `[PRODUCT]` `docs/api.md` (PvpGame, Rematch), read 2026-12-30
- Live games of every kind are lost on a restart, an invite expires after 1 hour, and a turn after 10 minutes. `[PRODUCT]` `docs/api.md` (Limits), read 2026-12-30

## Product and how it stands out

- What it is: a browser game of paper soccer against a bot with several strength levels and a Haskell backend (see Scope). `[DOCUMENT]` D02, D04, D09
- What makes it different: the owner chose house rules (board sizes, half-point stuck scoring) and several bot levels. No comparison with existing apps has been made. `[ASSUMPTION]` no material (A03)

| reference | what it does well | where it falls short for our users | checked on | link |
|---|---|---|---|---|

Deferred: no existing paper-soccer apps were checked. This becomes relevant if public reach is the goal (A01, Q05).

## Goals and success criteria

- Business goal: not stated. Whether this is a learning project, a portfolio piece or a product with an audience is open (Q05).
- User outcome: a player can finish a full game against the bot at a chosen level, on desktop or phone, under rules R01–R07. `[DOCUMENT]` D02, D03, D09
- User outcome (2026-12-05): a player can play a best-of-3 or best-of-5 series against one bot and see the series score after each game and the series winner at the end (R13–R15). In `--creator`, the owner can run such a series between any two catalogue bots, with games that differ (R16). `[DOCUMENT]` D17–D22
- Primary metric, baseline, threshold, date: not set; nothing has been measured and no target was chosen.
- What must not get worse: the bitboard engine's agreement with the readable engine (R10). `[DOCUMENT]` D04
- E34 outcome: an MLP bot that meets the bar in R17 becomes public level 6; otherwise the study records what the MLP learned and no public level changes. `[DOCUMENT]` D23, D24
- E34 must not make the existing public levels worse: they stay as they are, and their ordering test stays green. `[DOCUMENT]` D24
- Admin outcome (2026-12-06): the administrator can see, across restarts, how many games were started per hour and per day, how they split by kind, level and ending, and their average length in moves, and can open any of them for review. `[DOCUMENT]` D30, D35
- The counts can leave out the owner's own games and count distinct browsers (D33). No target for traffic was set. `[DOCUMENT]` D33
- The admin view must not change play for anyone else: no login, no new step before a game, and no slower answers. `[ASSUMPTION]` agent proposal, follows from D01 and N02
- Person vs person outcome (2026-12-22): two people, each on their own device, can play a full game under R01–R07 and R12 after one sends the other a link, with only a nickname each. `[DOCUMENT]` D39, D43
- History outcome (2026-12-22): a logged-in player who ticked the box can list their games and open any of them with the replay controls. `[DOCUMENT]` D40, D41
- Person vs person needs no account, except in a tournament (D60). `[DOCUMENT]` D43
- Play against a bot also stays possible without an account; login is never a step before a game. `[ASSUMPTION]` agent reading of D41 ("for the history") and D01
- No target was set for how many people should play each other or keep a history.
- Trainer's proposal outcome (2026-12-27): in a training game and in a review, the player can ask for the trainer's best move in place of their own and see it, distinct from their moves, until they go on. `[DOCUMENT]` D53
- No target was set for how often the proposal is used.
- Tournament outcome (2026-12-30): a person can invite several people and add bots, set the period and the match settings, and every contestant gets a place in one table. `[DOCUMENT]` D56–D58
- Contestants see the results and the table during the tournament and after it ends. `[ASSUMPTION]` agent proposal
- No target was set for how many tournaments are created or how many of their matches are played.

## Scope

- **Now (first playable version):**
  - A single game: one human against the bot (D03).
  - The rules: R01–R07.
  - Bot levels per R11.
  - Readable Haskell engine and bitboard Haskell engine, with tests that check they agree (D04, D10, R10).
  - A responsive web UI for desktop and phone (D02).
  - Anonymous play (D01).
  - Added 2026-12-01: move replay once a game or match is over (D14). It covers the result screen of every game, plus a finished bot match in `--creator`. The step is a whole move or a single pass (D15), with the controls in D16. Frontend only, in `web/`. See Key flows › Move replay.
  - This list predates creator mode, the bot catalogue and bot-vs-bot matches (E13–E24). Those are described in `README.md` and `docs/api.md`.
  - Added 2026-12-05 (epic E05), series of games (D17):
    - a series against a bot, for every player at the public levels and in `--creator` against any catalogue bot;
    - a series between two catalogue bots, in `--creator` only, opening each game per R16 (D22).

    Both are best of 3 or best of 5, scored per R13 and run per R14–R15 (D18–D21). See Key flows › Series of games.
  - Added 2026-12-05, E34 (#132):
    - an MLP evaluation on the study's features (spec M4), in two variants, from zero and bootstrapped (D25);
    - their training within the pod budget (D26);
    - a final tournament against every bot by node count and on the 1 s clock, judged by R17 (D23);
    - if a variant passes, public level 6 (D24), after the hard limit per move on the clock (#154).
    - The research record gets the result either way.
  - Added 2026-12-06, the admin view (D30–D33):
    - a list of the games, series and bot matches in server memory, with the details that tell them apart;
    - a review of each entry, like the replay of a finished game (D14–D16);
    - statistics per D30;
    - saving games to disk, so the list and statistics survive restarts (D35), kept for three years (D36); unfinished games are history only (D37);
    - start and last-move times, an admin mark and an anonymous browser id on each new game;
    - one admin token read from a file, with the endpoints absent without it, also sent with the admin's start requests to mark their games (D32, D34, R18).

    See Key flows › Admin view.
  - Added 2026-12-22, as three separate stories (D44):
    - **person vs person:** a single game between two people on their own devices, started by an invite link, with a nickname each and no login (D39, D43, R20);
    - **login:** accounts with a username and a code from an authenticator app, no password and no email; the administrator resets an account whose phone is lost (D41, D45);
    - **own history:** for a logged-in player whose box "I want to store my games" is ticked (on by default for a new account, D54), a list of their games, each opened with the replay of a finished game (D40, R19). It depends on login.

    See Key flows › Person vs person and › Login and own history.
  - Added 2026-12-27: the trainer's proposal (D53), in the training game and in the review of an own game, in `web/` only. The owner said "the review of a game"; limiting it to own games, the only replay with a trainer today, is the agent's reading (Q33). The game half waits for Q30 and Q32. See Key flows › Trainer's proposal. The training mode it extends was specified separately (`.ai/specs/2026-12-26-training-mode.md`, shipped in #367 and #368).
  - Added 2026-12-30: the tournament (D56–D60).
    - Everyone against everyone, over a period the creator sets, with a choice of board size and of a single game or a series (D56, D57).
    - Invited people, each with an account, and bots as full contestants (D58, D60).
    - "My tournaments" on the start screen, and past tournaments under the username (D60).
    - A series between two people, as a match setting of a tournament only (D56).

    It depends on login. See Key flows › Tournament.
- **Later:**
  - ~~Tournaments of many games, scored per R08–R09 (D03).~~ Moved to Now on 2026-12-05 as series of games (D17).
  - Variety inside the bots themselves (a random choice among equal or nearly equal moves, or evaluation noise), if ever wanted: a measured study, not part of this scope (D22).
  - ~~User login (D01).~~ Moved to Now on 2026-12-22 (D41).
  - A series between two people (best of 3 or 5). Not discussed; the agent's reading is that D39 asks for single games. `[ASSUMPTION]` agent reading
  - The same series outside a tournament stays here (#157).
  - A cup, where the winner of each pairing goes on (D57). It needs a winner of every pairing and a deadline per round.
- **Not doing:** see Non-goals

## Domain glossary

| Term | Meaning | Owned by | Visible to |
|---|---|---|---|
| Pass | one step of the ball along one segment to a neighbouring grid point (R02) | owner | players |
| Move | a player's sequence of passes. It ends when a pass lands on a point that was not occupied (R03). | owner | players |
| Occupied point | a point that a used segment touches, or any point on the board sides (R03) | owner | players |
| Stuck | the player whose turn it is has no legal pass (R07). The owner's phrase is "finished in the corner". | owner | players |
| Board 8×8 / 10×8 | length × width in squares: 10×8 is 10 long (goal to goal) and 8 wide; 8×8 is square (R05) | owner | players |
| Readable engine | the reference Haskell implementation, written for understanding (D04) | owner | developers |
| Bitboard engine | the performance Haskell implementation, which must agree with the readable engine (D04, R10) | owner | developers |
| Series | a best-of-3 or best-of-5 run of games between the same two opponents (a player and a bot, or two bots) on one board size; it ends when one side reaches 2 or 3 wins (R14). The owner's word was "tournament"; it is not `bot-tune tournament`, the offline round robin in `docs/engine.md` | owner | players |
| Score | +1 for the winner and −1 for the loser of every game (R13); a series is decided by games won | owner | players |
| Random opening | the few seeded random passes that start each game of a bot series (R16) | owner | the owner |
| G3 | `search-learned-g3:200000`: the linear learned model trained once on self-play games of the E08 weights (E31); the strongest bot by node count in E33 | owner | creator mode (classic group) |
| MLP | a small neural network (one or two hidden layers) evaluating positions from the study's features (spec M4) | owner | developers |
| By node count / on the clock | two ways bots are measured: each move searches a fixed number of positions (200 000), or thinks up to 1 s as the public levels do on the server | owner | developers |
| Admin view | the list, per-game review and statistics of the games held in server memory, open only with the admin token (D30, D32) | owner | the administrator |
| Admin token | the one secret string the server reads from a file at start; presenting it makes a browser the administrator's (R18) | owner | the administrator |
| Browser id | an anonymous random id a browser keeps in `localStorage` and sends with the games it starts, used only to count distinct players (D33) | owner | the administrator |
| Person vs person | a game between two people, each on their own device, joined by an invite link (D39) | owner | players |
| Nickname | the name a player gives to play person vs person; it proves nothing about who they are (D43) | owner | both players |
| Account | a username a player logs in with, using a 6-digit code from an authenticator app on their phone; no password, no email (D45) | owner | the player; the administrator can reset its password |
| Own history | the list of a logged-in player's games played while their box "I want to store my games" was ticked (D40, R19, D54); a feature of the account, not a consent | owner | that player only |
| Engine line | the engine's preferred move and up to 4 replies from the position on the board, drawn as dashed passes when "Pokaż linię" is on (training-mode spec) | owner | players with the trainer on |
| Trainer's proposal | the trainer's best complete move, shown on request in place of the player's own move, looking different from the player's moves, until the player goes on (D53) | owner | players with the trainer on |
| Tournament | several contestants, people and bots, each playing one match against every other within a period the creator sets, with one table (D56–D58). Not a series, which is two opponents, and not `bot-tune tournament` | owner | its contestants |
| Contestant | a person with an account who signed up for the tournament, or a bot at a chosen level (D58, D60) | owner | its contestants |
| Tournament match | the meeting of two contestants: a single game or a best-of-3 or best-of-5 series, as the creator set | owner | its contestants |
| Tournament creator | the person who sets up the tournament, its period, match settings and bots, and invites people (D56, D58) | owner | its contestants |

## Key flows

- Current state: deferred; there is no current product and no observed player workflow.
- Future state (agent proposal):
  - The player opens the app on desktop or phone.
  - They choose the board size and bot level (Q04), then start a game.
  - The player and the bot take turns making moves, each move made of passes.
  - The game ends on a goal, an own goal or a stuck player (R06, R07).
  - The result is shown.
  - Who moves first is open (Q04). `[ASSUMPTION]` agent proposal

### Move replay (D14–D16)

- When it opens: a human-vs-bot game has a result (goal, own goal, stuck or resign), against a public level or, in `--creator`, a catalogue bot. A bot match opens replay once it has a result and its last pass is drawn; matches exist only in `--creator`. `[DOCUMENT]` D14
- What it uses: the Game's or Match's `passes`, each carrying its `move` index. A resigned game keeps its passes. `[PRODUCT]` `docs/api.md` (Game, Match); `src/PaperSoccer/Api.hs` resign
- The board is redrawn from a prefix of that list, without any server request. This was the agent's proposal and the owner confirmed it (D16, N05). `[DOCUMENT]` D16
- Step size: a whole move or a single pass, switched by the user. `[DOCUMENT]` D15
- The flow below was proposed by the agent and confirmed by the owner (D16):
  - The board first shows the final position, as today. A replay bar under the board shows ⏮ ◀ ▶ ⏭, ⏯, a step switch "ruch | podanie" and a position indicator, e.g. "ruch 12 / 31 · podanie 2 / 3".
  - Clicking an entry in the move list shows the board right after that move. Passes after it disappear from the board. Later entries stay in the list, faded, so the user can jump forward again. The current entry is highlighted and scrolled into view.
  - ◀ ▶ and the ← → keys step by the chosen unit. Shift+← → steps by the other unit. Home and End (and ⏮ ⏭) go to the empty board and to the final position.
  - ⏯ plays forward from the current position and stops at the end. Its speed uses the slow/normal/fast choice the match screen already has (`SPEEDS` in `web/app.js`). The replay bar shows the same speed choice, so it is also there on the result screen, which has none today.
  - The goal or stuck mark and the result card show only at the final position. Stepping back hides the mark, and the card shows "przeglądasz pozycję po ruchu N".
  - A single forward step draws with the pen animation; a jump redraws at once.
  - "New game" and "new match" work as today and leave replay.

### Series of games (D17–D22)

- Decided steps:
  - A series is best of 3 or best of 5, between the same two opponents on one board size. `[DOCUMENT]` D19, R14
  - The first game's starting side is drawn at random; after that the start alternates. `[DOCUMENT]` D19, R15
  - Each game is played under R01–R07 and R12. Its winner gets +1 and its loser −1, a resignation included (R13).
  - The series ends as soon as one side has 2 wins (best of 3) or 3 wins (best of 5) (R14).
  - In a series between two bots, each game opens with seeded random passes under R16; then the bots play. `[DOCUMENT]` D22
  - A series lives in server memory and may be lost on a restart (D21).
- Proposed steps, for the spec to confirm:
  - The player chooses best of 3 or best of 5 when starting a series, together with the board size and the bot (or, in `--creator`, the two bots). This is the agent's reading of "I imagine 2 options". `[ASSUMPTION]` agent reading of D19
  - After each game the result screen shows the series score and offers the next game; after the last game it shows the series winner. `[ASSUMPTION]` agent proposal

### Admin view (D30–D35)

- Decided steps:
  - The server is started with a flag naming a file that holds the admin token (the flag's name is for the spec). Once per browser, the administrator opens the app with `#admin=<token>`. The page keeps the token in `localStorage` and removes it from the address bar. It sends the token in a header to the admin endpoints and with the requests that start a game, series or match; the server marks a game the admin's only when the token matches. `[DOCUMENT]` D32, D34, R18
  - The admin view lists the games, series and bot matches the server has saved (D35), with the details that tell them apart. `[DOCUMENT]` D30
  - Opening an entry shows it as the replay of a finished game does: the move list, step controls and auto-play (D14–D16). `[DOCUMENT]` D30
  - Added 2026-12-28 (#407): the review also has the trainer of the player's review of an own game, off by default: grades, the win-chance bar naming whose chance it is (the player's in a game against a bot, else the side that started), and "Propozycja trenera". It runs in the administrator's browser only and changes nothing. On the public server, with accounts off, this is the only review of a saved game with the trainer. `[ASSUMPTION]` agent proposal, issue #407
  - The statistics show games by kind and level, results by ending, average length in moves, and games started per hour and per day since the last restart. They cover every saved game, not only the time since the last restart, can leave out games marked as the admin's, and count distinct browser ids. `[DOCUMENT]` D30, D33, D35
- Proposed steps, for the spec to confirm:
  - The list shows per entry: kind, start time and last move, board size, level or the two bots, who started, state and how it ended, number of moves, series and its score, and whether it is the admin's. It is newest first, can be filtered by kind and state, and has a switch to hide the admin's games. An unfinished game opens read-only at its current position, with replay up to it (Q15). A game whose last move is old counts as abandoned (Q17). `[ASSUMPTION]` agent proposal
  - After a restart, a player's unfinished game or series is not restored; it appears in the admin's history as unfinished. Saved games older than three years are deleted automatically. `[DOCUMENT]` D36, D37

### Person vs person (D39, D43)

- Decided steps:
  - Two people play one game, each on their own phone or computer. `[DOCUMENT]` D39
  - Each gives a nickname to play; no login is needed. `[DOCUMENT]` D43
  - The side waiting for the other's move learns of it by polling the server; there is no SSE or WebSocket. `[DOCUMENT]` `docs/adr/0001-frontend-plain-js-svg.md` §5 (allows polling)
  - No screen polls today: the bot's move comes back in the answer to the player's pass. `[PRODUCT]` `docs/api.md` (Bot replies), read 2026-12-22
- Proposed steps, for the spec to confirm:
  - The first player chooses "play a person", the board size and their nickname, and gets an invite link to send by any means (a message, a chat). `[ASSUMPTION]` agent proposal
  - The second player opens the link, gives a nickname and the game starts. Who starts is drawn at random, as the first game of a series is (R15). `[ASSUMPTION]` agent proposal
  - Each sees the other's passes appear a moment after they are made. The usual result screen and replay follow the end; resigning works as against a bot. `[ASSUMPTION]` agent proposal
  - A link can be used by one second player only. A player who stops moving for a while loses or the game is abandoned (Q23). `[ASSUMPTION]` agent proposal
  - The administrator sees these games in the admin view as a new kind. `[ASSUMPTION]` agent proposal

### Login and own history (D40–D51)

- Decided steps:
  - A player can create an account with a username and log in on any device with a 6-digit code from an authenticator app on their phone; there is no password and no email. `[DOCUMENT]` D41, D45
  - Using it must be very easy, with "no looking for an app" at each login. `[DOCUMENT]` D45 (owner's words), read with D49
  - A player whose phone is lost has the account reset by the administrator. `[DOCUMENT]` D45
  - Installing an authenticator app once, at setup, is acceptable. `[DOCUMENT]` D49
  - After logging in, a player stays logged in on that device until a month passes without a visit; logging out ends that device's login only (R21). `[DOCUMENT]` D50, D51
  - Games played while the box was unticked never enter the history, even after ticking it again. `[DOCUMENT]` D48
  - A logged-in player can tick "I want to store my games for future review". From then on their games go into their own history (R19). `[DOCUMENT]` D40
  - The form that creates an account shows that box ticked at first, before the account is made; the new account starts with what the player left there (R19). `[DOCUMENT]` D54
  - Opening a game from the history shows it with the replay of a finished game (D14–D16). `[DOCUMENT]` D40 ("for future review")
  - Unticking stops future games from going into the history; games already in it stay visible. `[DOCUMENT]` D40
  - The box does not change what the admin view saves. `[DOCUMENT]` D40
- Proposed steps, for the spec to confirm:
  - The history lists newest first: date, opponent (bot level or the other's nickname), board size, result and number of moves. `[ASSUMPTION]` agent proposal
  - A player can delete their account on the account screen with a fresh code; the games stay without the person: the account mark, and in person-vs-person seats the nickname (shown as "deleted account") and the browser id are removed; the other player keeps the game (#408). `[DOCUMENT]` D61
  - Creating an account shows a QR code to scan with the phone, and a player who plays on the phone itself can add the code there (owner: "phone either available or user uses it to play directly"). `[ASSUMPTION]` agent reading of D45
  - How the administrator resets an account (a command on the server, or the admin view) is for the spec. `[ASSUMPTION]` agent proposal

### Trainer's proposal (D53)

- Decided:
  - In a training game and in the review of a game, the player can ask to see the trainer's best move in place of their own move. `[DOCUMENT]` D53
  - The proposal is shown as a proposal, looking different from the player's moves. `[DOCUMENT]` D53
  - It stays visible until the player goes on to make their move. `[DOCUMENT]` D53
- Proposed steps, for the spec to confirm (the owner asked the agent to proceed without confirming them, 2026-12-27):
  - A "Propozycja trenera" / "Trainer's move" button sits beside "Pokaż linię" whenever the trainer is on. `[ASSUMPTION]` agent proposal
  - In a training game, the button works at the player's turn, before their first pass. It draws the trainer's best complete move from the current position. The player's first pass removes it; pressing the button again also removes it. Today's line already shows this move, so the difference is being asked for, the trainer's green pen (Q30, owner 2026-12-27) and having no replies. Help is for the next move only; for a move already played, the player uses "Cofnij" and asks again (Q32, owner 2026-12-27). `[ASSUMPTION]` agent reading of "until I go on, that is, I want to make my move"
  - In a review of an own game (Q33 for other replays), the button works on one of the player's own moves (Q31 for the bot's). The board shows the position before that move, with the played move hidden and the proposal drawn in its place. The move list keeps the move selected. Stepping to another move, or pressing the button again, removes it. `[ASSUMPTION]` agent reading of "instead of my move" in a review
  - The proposal is the trainer's best complete move, with all its passes, without the replies of the line. `[ASSUMPTION]` agent reading of "the best proposal"
  - It has a look of its own, not the dashed pen used for the line and for a random opening. The spec picks it from the design system, with a text equivalent ("Propozycja trenera: ↗↗") for screen readers. `[ASSUMPTION]` agent proposal
  - It reuses the evaluation the trainer already has for the position before the move (the first move of that position's line), and shows its depth label (`20k`, `200k`, `1M`, `✓ dowód`). It redraws in place when a deeper rung finishes. Until the position has an evaluation, the button says the analysis is running, and in a review asking puts that position first. `[ASSUMPTION]` agent proposal
  - "Pokaż linię" and "Lepszy był: …" stay as they are. `[ASSUMPTION]` agent proposal
  - A position with one complete move, or with a win in one move, shows that move, as the line does. `[ASSUMPTION]` agent proposal, follows the training-mode spec's line
  - When the player's move was the trainer's move, the proposal equals it and the screen says so. `[ASSUMPTION]` agent proposal

### Tournament (D56–D60)

- Decided steps:
  - The creator sets how long the tournament lasts and the match settings. `[DOCUMENT]` D56
  - The creator picks the bots and their levels. `[DOCUMENT]` D58
  - A person opens the invitation, signs up, and must have an account to take part. `[DOCUMENT]` D60
  - Everyone plays everyone, each game in one sitting at any time in the period. `[DOCUMENT]` D57
  - A person plays a bot whenever they like; the server plays the bot-against-bot matches itself. `[DOCUMENT]` D58
  - A player in at least one tournament has "My tournaments" on the start screen, so a lost link is never needed. `[DOCUMENT]` D60
  - Past tournaments are viewed under the tab with the player's username. `[DOCUMENT]` D60
- Proposed steps, for the spec to confirm:
  - Each pair meets once, and all matches have the same board size and length. `[ASSUMPTION]` agent proposal
  - The creator must have an account too, and says whether they play. `[ASSUMPTION]` agent proposal
  - Someone without an account who opens the invitation creates one and comes back to the sign-up. `[ASSUMPTION]` agent proposal
  - The creator starts the tournament; from then on nobody joins. `[ASSUMPTION]` agent proposal
  - Two people agree on a time outside the app. One opens their match and waits, and the other joins from the tournament page. Today's limits hold: 1 hour of waiting and 10 minutes per turn. A match whose waiting ran out was not started and can be tried again. `[ASSUMPTION]` agent proposal
  - A game cut off by a server restart is played again; finished results are kept. `[ASSUMPTION]` agent proposal
  - A game started before the end of the period may finish and counts. `[ASSUMPTION]` agent proposal
  - The table shows points, matches played and matches left, to contestants and anyone with the tournament's link. There is no public list. `[ASSUMPTION]` agent proposal
  - A tournament still running is listed in "My tournaments"; one that ended moves under the username. `[ASSUMPTION]` agent reading of D60
  - Bot-against-bot matches open with a few random passes, as a bot series does (R16). `[ASSUMPTION]` agent proposal

## Business rules

| Id | Rule | Applies to | Source | Status | Review by | Required path to change | Owner | Supersedes |
|---|---|---|---|---|---|---|---|---|
| R01 | The ball starts at the centre point of the board. | both engines, UI | `[DOCUMENT]` D11 (accepted agent proposal) | active | any rule change | owner approves a superseding row | owner | none |
| R02 | A pass moves the ball from its current point to one of the 8 neighbouring grid points, along a segment that has not been used. Segments on the board sides count as used, so the ball never passes along a side. | both engines | `[DOCUMENT]` D07 | active | any rule change | owner approves a superseding row | owner | none |
| R03 | A move is one player's sequence of passes. It ends when a pass lands on a point that was not occupied before. A point is occupied if a used segment touches it, or if it lies on a board side. Landing on an occupied point means the same player must pass again. | both engines | `[DOCUMENT]` D07 | active | any rule change | owner approves a superseding row | owner | none |
| R04 | Passing the ball into the opponent's goal wins the game. Passing it into your own goal loses it. | both engines | `[DOCUMENT]` D11 (accepted agent proposal) | active | any rule change | owner approves a superseding row | owner | none |
| R05 | The board is 8×8 or 10×8 squares. The longer side is the length, goal to goal. Each goal is 2 segments wide on a short side. | both engines, UI | `[DOCUMENT]` D05, D07 | active | any rule change | owner approves a superseding row | owner | none |
| R06 | The game ends at once on a goal or an own goal. | both engines | `[DOCUMENT]` D11 (accepted agent proposal) | active | any rule change | owner approves a superseding row | owner | none |
| R07 | If the player whose turn it is has no legal pass, they are stuck and the game ends at once. | both engines | `[DOCUMENT]` D08 | active | any rule change | owner approves a superseding row | owner | none |
| R08 | Scores: a goal gives the scorer +1. An own goal gives the scorer −1. A stuck player gets −0.5 and their opponent +0.5. | tournaments (later) | `[DOCUMENT]` D06, D08 | superseded by R13 (2026-12-05) | tournament epic start | owner approves a superseding row | owner | none |
| R09 | Two scores are undefined: the loser's points after a normal goal, and the opponent's points after an own goal. | tournaments (later) | `[DOCUMENT]` D06, D08 (gap, Q02) | superseded by R13 (2026-12-05) | tournament epic start | owner decides | owner | none |
| R10 | For any position, the bitboard engine returns the same legal moves and game result as the readable engine. | both engines | `[DOCUMENT]` D04 | active | any rule change | owner approves a superseding row | owner | none |
| R11 | Bot levels: the weakest is alpha-beta search at depth 2. Stronger levels use deeper alpha-beta and Monte Carlo tree search. | bot | `[DOCUMENT]` D09 | active | Q03 answered | owner approves a superseding row | owner | none |
| R12 | Goal line exception to R02 and R03: the middle point of the goal line is not occupied, and a pass may run along the goal line (between the goal posts, inside the goal mouth). The two goal posts stay on the board side and remain occupied. | both engines, UI | `[DOCUMENT]` D13 | active | any rule change | owner approves a superseding row | owner | R02, R03 (goal-line part only) |
| R13 | Every game gives its winner +1 and its loser −1. A goal is won by the scorer, an own goal by the opponent of its scorer, a stuck game by the opponent of the stuck player, and a resigned game by the opponent of the side that resigned. | series | `[DOCUMENT]` D18, D20 | active | any scoring change | owner approves a superseding row | owner | R08, R09 |
| R14 | A series is best of 3 or best of 5. It ends as soon as one side has 2 wins (best of 3) or 3 wins (best of 5). | series | `[DOCUMENT]` D19 | active | unknown | owner approves a superseding row | owner | none |
| R15 | In a series, the first game's starting side is drawn at random, and the start alternates from game to game. The board size and the two opponents stay the same for the whole series. | series | `[DOCUMENT]` D19 | active | unknown | owner approves a superseding row | owner | none |
| R16 | Each game of a series between two bots opens with a few random passes, chosen by the series' seed. A random pass never brings the ball too close to the mover's own goal, and when the mover can reach the opponent's goal, it scores. The number of passes and the distance are set by the spec (Q11). | series between two bots | `[DOCUMENT]` D22 | active | unknown | owner approves a superseding row | owner | none |
| R17 | An E34 MLP variant becomes a public level only if it meets both conditions, both by node count (tournament of the full panel) and on the 1 s clock (series of the top bots): (1) it is first by Elo point estimate, with no other bot significantly above it; (2) its difference to G3 (`search-learned-g3:200000`) has a 95% interval, from resampling over seeds, that excludes zero. It also needs the hard limit per move on the clock (#154) first. | public levels, E34 | `[DOCUMENT]` D23, D24; G5 decision of 2026-12-05 (research README) | active | when E34's final tournament is planned | owner approves a superseding row | owner | none |
| R18 | The admin endpoints exist only when the server is started with the admin token file, and answer only a request carrying exactly that token. Any other request is refused. A request that starts a game, series or match and carries exactly that token marks the new game as the admin's; any other token is ignored and the game starts unmarked. There is one token; replacing the file and restarting revokes the old one. | server, admin view | `[DOCUMENT]` D32, D34 (accepted agent recommendations) | active | with login (N02) | owner approves a superseding row | owner | none |
| R19 | A player's own history holds only the games they played while logged in with the box "I want to store my games for future review" ticked, and a finished game its player saved to it on request (D55). Unticking it stops later games from being added; games already in it stay. Only that player sees their history. The box does not change what the admin view saves. A new account starts with the box as the create-account form left it, ticked at first; it is a feature of the account the player can turn off, and no text calls it a consent (D54, superseding the consent wording of D40). | server, web, own history | `[DOCUMENT]` D40, D54 | active | when Q16 or Q24 is answered | owner approves a superseding row | owner | none |
| R20 | A person-vs-person game needs only a nickname from each player; no player has to log in to play it. | person vs person | `[DOCUMENT]` D43 | active; superseded by R26 for tournament matches (2026-12-30) | when Q20 is answered | owner approves a superseding row | owner | none |
| R21 | A login keeps the player logged in on that device until a month passes without a visit; each visit starts the month again, and no new code is asked for within it. Logging out ends the login on that device only. The administrator's account reset ends every login of the account. | login | `[DOCUMENT]` D50, D51; the reset ending every login is the agent's reading of D51's consequence | active | unknown | owner approves a superseding row | owner | none |
| R22 | Showing the trainer's proposal never draws, plays or sends a pass. The player draws every pass of their move, and the server judges it like any pass. | web, training game, review | `[DOCUMENT]` D53 ("I see it as a proposal"); the training-mode spec ("Nothing the Worker says changes a game"); writing it as a rule is the agent's proposal | proposal | with the training-mode addendum | owner approves | owner | none |
| R23 | In a tournament, every contestant plays every other contestant, people and bots alike. | tournament | `[DOCUMENT]` D57, D58 | active | when a cup is planned | owner approves a superseding row | owner | none |
| R24 | A tournament game not started by the end of the period scores zero for both contestants. | tournament | `[DOCUMENT]` D57; that it also holds against a bot is the agent's reading; a series begun but not decided is Q39 | active | if many matches in a real tournament are never started | owner approves a superseding row | owner | none |
| R25 | A won tournament match gives 1 point and a lost one 0; a series counts as one match. Equal points share a place. | tournament | `[ASSUMPTION]` agent proposal; D57 gives only the zero of R24 | proposal | with the tournament spec | owner approves | owner | none |
| R26 | Only a person logged in to an account can sign up for a tournament and play its matches as a contestant. | tournament | `[DOCUMENT]` D60 | active | if people drop out at creating an account (A16) | owner approves a superseding row | owner | R20 (tournament matches only) |

## Non-goals

| Id | We are not building | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|
| N01 | Tournaments or multi-game series in the first version | deferred to a later epic | owner | superseded by D17 (2026-12-05) | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` D03 | none |
| N02 | User accounts or login in the first version | deferred to a later stage | owner | superseded by D41 (2026-12-22) | unknown | owner approves a superseding row | `[DOCUMENT]` D01 | none |
| N03 | Native mobile apps | one responsive web app covers desktop and phone | owner | active | if store presence or offline play becomes needed | owner approves a superseding row | `[DOCUMENT]` D02 | none |
| N04 | Replay or take-back during an unfinished game or match | the owner asked for replay after the end (D14); take-back would change a live game | owner | superseded by D52 for training games only (2026-12-26) and by D62 for the unconfirmed passes of the player's own move (2026-12-31); active for confirmed moves in ordinary games, series, pvp and matches | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01) | none |
| N05 | Server or wire-format changes, saved or exported replays, move notation | the finished Game and Match already carry every pass; persistence and notation would become protected surfaces once they exist (`BACKWARD_COMPATIBILITY.md`) | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01); data presence per `docs/api.md` | none |
| N06 | Two humans playing each other, in a single game or a series | the owner chose series against a bot and between bots, not human against human | owner | superseded by D39 for single games (2026-12-22); a series between two people is in Later, and in Now only as a tournament's match setting (D56, 2026-12-30) | when two-player play is raised | owner approves | `[DOCUMENT]` D17 (option (c) not chosen; recording it as a non-goal is the agent's proposal) | none |
| N07 | A round robin of many bots in the browser | the owner clarified that a tournament means a series between the same two opponents; the round robin stays offline in `bot-tune tournament` | owner | superseded in part by D58 (2026-12-30): a tournament may hold several bots, which play each other; a tournament of bots alone was not discussed and stays a proposal | unknown | owner approves | `[DOCUMENT]` D17 clarification (recording it as a non-goal is the agent's proposal) | none |
| N08 | Path B in E34: policy/value networks with MCTS, or a network on the raw board alone | E34 keeps the learned evaluation inside the existing search (path A) on the study's hand-designed features; spec Q2 still allows a small raw part next to them | owner | active | if the MLP stage fails R17 | owner approves a superseding row | `[DOCUMENT]` spec `.ai/specs/2026-12-01-learned-eval-bot.md` D1 and Q2 (owner, 2026-12-01) | none |
| N09 | Storing IP addresses or any other personal data to tell players apart | the anonymous browser id is enough to count players; an IP address is personal data under the GDPR | owner | superseded by N15 (D46, 2026-12-22) | unknown | owner approves a superseding row | `[DOCUMENT]` D33 (option (d) not chosen) | none |
| N10 | Keeping games or statistics across a server restart | the owner was content with what is in memory | owner | superseded by D35 (2026-12-06) | if traffic over a longer period is needed | owner approves a superseding row | `[DOCUMENT]` D31 | none |
| N11 | Several administrators with their own tokens, or admin login | one administrator today; the agent proposed a single token and the owner did not object | owner | proposal | when a second administrator is needed | owner approves | `[DOCUMENT]` D32 (agent proposal, not separately confirmed) | none |
| N12 | Matchmaking with strangers: a lobby, a queue or a list of open games | no outside players are seen yet (Problems); an invite link covers a person one already knows | owner | proposal | if people other than the owner play person vs person | owner approves | `[DOCUMENT]` agent proposal in the 2026-12-22 session, not separately confirmed | none |
| N15 | Storing personal data beyond the account a player creates and the nicknames players type, including IP addresses | narrows N09 now that login exists | owner | active | when Q24 is answered | owner approves a superseding row | `[DOCUMENT]` D46 | N09 |
| N13 | Email, reset by email, and sign-in through Google or another provider | the owner chose a login with no email (D42, kept by D45) | owner | active | when Q21 is answered | owner approves a superseding row | `[DOCUMENT]` D42 (options b and c not chosen) | none |
| N16 | Playing the trainer's proposal for the player, and limiting or counting how often it is asked for | D53 asks to see a proposal (R22); a training game counts nowhere, and the review is of a finished game | owner | proposal | if the owner wants a "play it" button | owner approves | `[DOCUMENT]` agent proposal in the 2026-12-27 session, not confirmed | none |
| N17 | A cup or any system but everyone against everyone in the first version | it needs a winner of every pairing and a deadline per round | owner | active | after the first real tournament | owner approves a superseding row | `[DOCUMENT]` D57 | none |
| N18 | Tournament games by correspondence, a move whenever a player has time | the owner chose one sitting; it would need new limits and a way to notify players | owner | active | if people cannot find a common time (A15) | owner approves a superseding row | `[DOCUMENT]` D57 | none |
| N19 | Reminders and notifications about matches | there is no email (N13); people agree on a time outside the app | owner | proposal | if many matches are never started | owner approves | `[ASSUMPTION]` agent proposal in the 2026-12-30 session, not confirmed | none |
| N20 | A public list of tournaments, or joining one without an invitation | keeps N12: people one already knows | owner | proposal | when N12 is reviewed | owner approves | `[ASSUMPTION]` agent proposal in the 2026-12-30 session, not confirmed | none |
| N14 | A history for players who are not logged in, tied to the browser | the owner chose login for the history over the browser id (D41) | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D41 (option a not chosen) | none |

## Decisions

| Id | Date | Decision | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|---|
| D01 | 2026-11-27 | Open to anyone who can reach the web app; login later | reason not stated | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D01-target-audience.md | none |
| D02 | 2026-11-27 | One responsive web app for desktop and phone | one codebase; native apps were considered (they give store presence and offline play). Accepted agent recommendation. | owner | active | if store presence or offline play is needed | owner approves a superseding row | `[DOCUMENT]` research/decisions/D02-responsive-web.md | none |
| D03 | 2026-11-27 | A single game against the bot now; tournaments in a later epic | reason not stated; a running-score series was considered | owner | superseded by D17 for tournaments (2026-12-05); the first version it shaped has shipped | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D03-single-game-first.md | none |
| D04 | 2026-11-27 | Haskell backend in two versions: the readable engine is the reference, and the bitboard engine (if applicable) must agree with it | the owner wants to read and improve the logic, and wants performance. Also considered: a throwaway prototype, or both engines selectable at runtime. Accepted agent recommendation; the cost is keeping both in sync. | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D04-two-engines.md | none |
| D05 | 2026-11-27 | Adopt the board sizes and goal width in R05 | the owner's house rules | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D05-board-and-goal.md | none |
| D06 | 2026-11-27 | Adopt goal and own-goal scoring (R08) | a half-point stuck penalty "makes sense during tournament of many games" (owner) | owner | superseded by D18 (2026-12-05) | tournament epic start | owner approves a superseding row | `[DOCUMENT]` research/decisions/D06-scoring.md | none |
| D07 | 2026-11-27 | Adopt the pass and move rules (R02, R03) and measure sizes in squares | the owner corrected the agent's proposed base rules | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D07-move-and-pass-rules.md | none |
| D08 | 2026-11-27 | Being stuck ends the game at once, scored −0.5 / +0.5 (R07, R08) | reason not stated; fills the gap D06 left | owner | active for the game end (R07); its scoring superseded by D18 (2026-12-05) | tournament epic start | owner approves a superseding row | `[DOCUMENT]` research/decisions/D08-stuck-outcome.md | none |
| D09 | 2026-11-27 | Bot levels per R11 | reason not stated | owner | active | Q03 answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D09-bot-levels.md | none |
| D10 | 2026-11-27 | The bitboard engine is part of the first playable version | reason not stated; the alternative was to ship it after the first version | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D10-bitboard-in-first-version.md | none |
| D11 | 2026-11-27 | Confirm R01, R04 and R06 | accepted agent proposals at sign-off; keeping them as proposals was the alternative | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D11-confirmed-default-rules.md | none |
| D12 | 2026-11-27 | Proceed to implementation planning with A01 untested | the owner's choice to take the risk; interviewing players first was the alternative. Not evidence of demand. | owner | active | before public-launch work, or if Q05 is answered "product" | owner approves a superseding row | `[DOCUMENT]` research/decisions/D12-accept-demand-risk-untested.md | none |
| D13 | 2026-11-27 | At the goal mouth the middle point of the goal line is not occupied, and a pass may run along the goal line (R12) | the owner's answer to Q07 | owner | active | any rule change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D13-goal-line-rules.md | R02, R03 (goal-line part only) |
| D14 | 2026-12-01 | Move replay once a game or match is over: the result screen of every human-vs-bot game, and a finished bot match (`--creator` only) | the owner misses it whenever they analyse bot matches | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D14-move-replay-after-the-end.md | none |
| D15 | 2026-12-01 | Replay steps by a whole move or by a single pass; the user switches | the owner's choice; the agent had recommended whole moves only | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D15-replay-step-move-or-pass.md | none |
| D16 | 2026-12-01 | Replay controls as in Key flows › Move replay (a clickable move list, a replay bar with a step switch and speeds, keys, auto-play), plus exclusions N04 and N05 | the owner asked the agent to propose something convenient and accepted the proposal in full | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D16-replay-controls.md | none |
| D17 | 2026-12-05 | Series of games move into scope: a series against a bot for every player and in `--creator`, and a series between any two catalogue bots in `--creator` only. Login stays later (the agent's stated default, not challenged). | one person asked the owner for "tournaments", and the owner wants to play a few games in a row. The options offered were a series against a bot, bots against each other, or human against human; the owner then clarified that a tournament means a series between the same two opponents. Outside interest is untested (A04); the agent said it would record proceeding anyway and the owner did not object. | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D17-tournaments-in-scope.md | N01; D03 (tournaments) |
| D18 | 2026-12-05 | Scoring per R13: every game +1 for the winner, −1 for the loser, whatever the ending | the owner chose the symmetric option and made being stuck count like conceding a goal. The other option offered was "loser gets 0". The owner confirmed that the ending then no longer changes points. | owner | active | any scoring change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D18-scoring-win-loss.md | D06; D08 (scoring) |
| D19 | 2026-12-05 | A series is best of 3 or best of 5 (R14); the first side is random, then alternating, with board and opponents fixed (R15) | the owner's own format; their "3:0 or 4:1" for best of 5 was corrected to first-to-3 and the owner agreed. Alternating the start was the agent's proposal, accepted; the alternative was the human always starting. | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D19-series-format.md | none |
| D20 | 2026-12-05 | A resignation counts as a lost game in a series (R13) | the owner's answer to Q09 | owner | active | any scoring change | owner approves a superseding row | `[DOCUMENT]` research/decisions/D20-resign-loses-series-game.md | none |
| D21 | 2026-12-05 | A series lives in server memory and may be lost on a restart; no storage for now | the owner's answer to Q10; storage and login (N02) were the alternative | owner | active | when login (N02) is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D21-series-in-memory.md | none |
| D22 | 2026-12-05 | Games of a bot series open with seeded random passes, constrained per R16 | the agent offered four ways to vary the games (random opening; random choice among equal or nearly equal moves; evaluation noise) and recommended the random opening as cheap, proven in `bot-tune` and needing no bot change. The owner accepted it and added the constraint. | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D22-bot-series-random-opening.md | none |
| D23 | 2026-12-05 | The MLP bot's success bar, by node count and on the 1 s clock: the best Elo of all bots and a lead over G3 whose interval excludes zero (R17) | the owner's own bar; measurement and strictness were the agent's recommendations, accepted. The agent's first proposal, beating `search-access` on the clock, was not taken | owner | active | when E34's final tournament is planned | owner approves a superseding row | `[DOCUMENT]` research/decisions/D23-mlp-success-bar.md | none |
| D24 | 2026-12-05 | ~~A passing MLP bot becomes public level 6, above `search-access`; the five existing levels stay~~ superseded by D38 (2026-12-07) | the owner's choice over replacing level 5 or the catalogue only | owner | active | if level 6 is too slow on the server, or if a sixth level confuses players | owner approves a superseding row | `[DOCUMENT]` research/decisions/D24-mlp-public-level-6.md | none |
| D25 | 2026-12-05 | Train two MLP variants, from zero by self-play and bootstrapped from G3/E08 games or weights, and compare them | G3 suggests the training games matter; the owner chose to test both rather than pick one | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D25-mlp-two-training-variants.md | spec D2 (2026-12-01), for the bootstrapped variant only |
| D26 | 2026-12-05 | E34 may use all remaining December pod-hours (19.35 h); each block is still approved before it starts | the owner's choice over 8 h or 12 h | owner | active | if other December work needs pod time | owner approves a superseding row | `[DOCUMENT]` research/decisions/D26-e34-pod-budget.md | none |
| D27 | 2026-12-05 | Level 6 must also win at least 70% (14 of 20 at 20 000 nodes) against `search-access` in the CI ordering gate | the owner kept the bar of every search pair rather than lower it as issue #60 did | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D27-level-6-ci-gate-70.md | none |
| D28 | 2026-12-05 | If both MLP variants pass, the one with the higher Elo on the 1 s clock becomes level 6; the other joins the classic group | accepted agent proposal; preferring the from-zero variant was the alternative | owner | active | if the two cannot be told apart on the clock | owner approves a superseding row | `[DOCUMENT]` research/decisions/D28-both-pass-higher-clock-elo.md | none |
| D29 | 2026-12-05 | An MLP variant that fails R17 joins the catalogue's experiment group with its measured Elo | accepted agent proposal, as spec I3 did for `search-learned:N`; classic-if-strong and not catalogued were the alternatives | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D29-failing-variant-experiment-group.md | none |
| D30 | 2026-12-06 | An admin view: a list of the games, series and bot matches in memory, a review of each like a finished game's replay, and statistics (games by kind and level, results by ending, average length, games per hour and per day); the server records each game's start and last-move time | the owner wants to know traffic, game counts and statistics. The statistics set and the times were the agent's proposal, accepted ("1 ok") | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D30-admin-game-browser.md | none |
| D31 | 2026-12-06 | The admin view and its statistics use only what is in server memory; nothing is saved to disk | the owner's answer; saving games was the alternative | owner | superseded by D35 (2026-12-06) | if traffic over a longer period is needed | owner approves a superseding row | `[DOCUMENT]` research/decisions/D31-admin-view-in-memory.md | none |
| D32 | 2026-12-06 | The administrator is recognised by one secret token read from a file named by a server flag, given once per browser after `#admin=` (R18) | accepted agent recommendation; an SSH tunnel to 127.0.0.1, basic auth on the proxy and full login were the alternatives | owner | active | with login (N02) | owner approves a superseding row | `[DOCUMENT]` research/decisions/D32-admin-token.md | none |
| D33 | 2026-12-06 | Games started from the admin's browser are marked; each browser sends an anonymous random id to count distinct players; no IP addresses | the owner chose option (c), the agent's recommendation, over nothing, the admin mark alone, and IP addresses | owner | active | when Q16 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D33-anonymous-player-id.md | none |
| D34 | 2026-12-06 | A game gets the admin mark when the request that starts it carries the admin token; any other token is ignored (R18) | accepted agent recommendation; the server remembering browser ids that presented the token was the alternative, rejected because a copied id would carry the mark | owner | active | with login (N02) | owner approves a superseding row | `[DOCUMENT]` research/decisions/D34-admin-mark-via-token.md | none |
| D35 | 2026-12-06 | Games are saved to disk so the admin view and statistics survive deploys and reboots | the owner's choice after learning that the server had restarted that morning after a reboot (A09); memory only (D31) was the alternative | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D35-save-games-to-disk.md | D31, N10 |
| D36 | 2026-12-06 | Saved games are kept for three years, then deleted automatically | the owner's own value; 90 days, 1 year, no limit and deciding later were offered | owner | active | if Q16's answer requires a shorter period | owner approves a superseding row | `[DOCUMENT]` research/decisions/D36-retention-three-years.md | none |
| D37 | 2026-12-06 | After a restart, a player's unfinished game or series is not restored; it stays in the admin's history as unfinished, and D21 holds for players | accepted agent recommendation; restoring it for the player was the alternative | owner | active | with login (N02) | owner approves a superseding row | `[DOCUMENT]` research/decisions/D37-unfinished-games-history-only.md | none |
| D38 | 2026-12-07 | The MLP trained from zero (`search-learned-mlp`) replaces public level 5; the bootstrapped MLP joins the classic group; no level 6 | after E34's final tournament: both variants about 110 Elo above G3, level with each other; the owner's choice "in this case and after feedback from players" over a sixth level (D24) or none | owner | active | if players find level 5 too strong or too slow | owner approves a superseding row | `[DOCUMENT]` research/decisions/D38-mlp-replaces-level-5.md | D24 |
| D39 | 2026-12-22 | Two people can play each other, each on their own phone or computer | one person asked the owner for person vs person (second-hand); one device passed between two people was the alternative | owner | active | if nobody plays it (A11) | owner approves a superseding row | `[DOCUMENT]` research/decisions/D39-person-vs-person-online.md | N06 (single games) |
| D40 | 2026-12-22 | Any player may keep a history of their own games by ticking "I want to store my games for future review"; the box governs only their own history; unticking hides future games only (R19) | the owner's idea of consent; making the box also govern the admin view's browser id was the alternative | owner | active; its description of the box as the player's opt-in consent is superseded by D54 | when Q16 or Q24 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D40-opt-in-own-history.md | none |
| D41 | 2026-12-22 | Login and user authentication come into scope, for the history | the owner's choice over the agent's recommendation of a history tied to the browser id; the reason was not stated (the agent's reading: a history that survives clearing the browser and changing device) | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D41-login-now.md | N02; D01 (login later) |
| D42 | 2026-12-22 | Log in with a username and password, no email; the administrator resets a lost password | accepted agent recommendation (least personal data, no outside service), chosen as "1a or is there any other easy way"; email with reset and Google sign-in were the alternatives | owner | superseded by D45 (2026-12-22) for the password; no email stays | when Q21 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D42-username-password.md | none |
| D43 | 2026-12-22 | A person-vs-person game needs only a nickname from each player, no login (R20) | "this should be as the easiest rule" (owner); requiring both to log in was the alternative | owner | active; exception for tournaments in D60 | when Q20 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D43-nickname-only-for-pvp.md | none |
| D44 | 2026-12-22 | Person vs person, login and own history are separate stories; their order is not set | the owner's answer to the agent's proposal to ship person vs person first | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D44-separate-stories.md | none |
| D45 | 2026-12-22 | Log in with a username and a 6-digit code from an authenticator app, no password and no email; it must be very easy to use, "no looking for an app" | the owner's answer to Q21, over password only (agent recommendation), password plus a later passkey, and a passkey | owner | active | when Q28 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D45-login-authenticator-code.md | D42 (password) |
| D46 | 2026-12-22 | N09 is narrowed: no personal data beyond the account a player creates and the nicknames players type | the owner's answer to Q25; dropping N09 was the alternative | owner | active | when Q24 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D46-n09-narrowed.md | N09 |
| D47 | 2026-12-22 | Without the history box, the admin view's entries keep person-vs-person nicknames but no link to an account | the owner's answer to Q26, over account and nickname on every game, or neither | owner | active | when Q16 or Q24 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D47-admin-entries-nickname-only.md | none |
| D48 | 2026-12-22 | Games played while the history box was unticked never enter the history, even after ticking it again (R19) | the owner's answer to Q27, confirming the agent's reading | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` research/decisions/D48-no-retick-backfill.md | none |
| D49 | 2026-12-22 | Installing an authenticator app once is acceptable; codes stay (D45) | the owner's answer to Q28, over a passkey or a password | owner | active | if players give up at setup (A13) | owner approves a superseding row | `[DOCUMENT]` research/decisions/D49-one-time-app-install-ok.md | none |
| D50 | 2026-12-22 | A player who logs in stays logged in for a month (R21) | the owner's requirement ("important"), raised after the brief was confirmed; no alternatives discussed | owner | active | when Q29 is answered | owner approves a superseding row | `[DOCUMENT]` research/decisions/D50-stay-logged-in-a-month.md | none |
| D51 | 2026-12-22 | The month of a login counts from the last visit; logging out ends only that device's login (R21) | the owner's answer to Q29, over counting from the login and logging out everywhere | owner | active | if a stolen login is used | owner approves a superseding row | `[DOCUMENT]` research/decisions/D51-login-month-from-last-visit.md | none |
| D52 | 2026-12-26 | N04 is superseded for training games only: a training game (spec `.ai/specs/2026-12-26-training-mode.md`, phase 3) allows unlimited takebacks of the player's last complete move with the bot's reply, and a takeback reopens a finished training game. Ordinary games, series, person vs person and matches keep N04 | the owner chose unlimited takebacks in the training-mode brief (Resolved unknowns, "Where it appears") and asked for phase 3 (E61) to be performed on 2026-12-26; a training game is never saved and counts nowhere, so a takeback changes no live result that matters | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` brief `.ai/specs/briefs/2026-12-26-training-mode-grading-stability.md`; owner's request to perform E59–E61 (2026-12-26) | N04 (training games only) |
| D53 | 2026-12-27 | In a training game and in the review of a game, the player can ask to see the trainer's best move in place of their own move, shown as a proposal that looks different from their moves, until they go on to make their move | the owner's request in the 2026-12-27 session; reason not stated; no alternatives weighed. The flow's details are agent proposals (Key flows › Trainer's proposal) | owner | active | when the training-mode addendum is written, or if A14 proves false | owner approves a superseding row | `[DOCUMENT]` research/decisions/D53-trainer-proposal.md | none |
| D54 | 2026-12-28 | The form that creates an account offers "I want to store my games for future review" ticked at first, and the account is saved with the choice in one write. Storing one's own games is described as a feature of the account that the player can turn off at any time, never as a consent; the form, the account screen and the privacy page say the same. Existing accounts keep their choice; a reset keeps it too | the owner's request on issue #409 (2026-12-28): a new player's first games were lost for the history until they found the box. Background: under the GDPR a box ticked in advance is not consent (CJEU C-673/17 *Planet49*), so the history does not rest on consent. Not legal advice | owner | active | if the privacy page or Q24's answer requires otherwise | owner approves a superseding row | `[DOCUMENT]` research/decisions/D54-store-games-on-by-default.md, issue #409 | D40 (its consent wording only) |
| D55 | 2026-12-30 | A guest analysing a game just ended may log in or create an account there and keep that one finished game in their own history: a game against the bot (single or of a series, which then takes the finished games of the series along), or their own seat of a person-vs-person game. Proof of who played: the browser id the game started with, or the seat token. An exception to R19 (only games played while logged in with the box ticked), for one game saved by its own player on request; D48 stays (ticking the box brings back no earlier games), training games are never saved (D35), and it answers Q22 for this case only | the owner's request on issue #415 (2026-12-29), implemented in the one PR of #418 | owner | active | when Q22 is answered in general | owner approves a superseding row | `[DOCUMENT]` issue #415; spec `.ai/specs/2026-12-25-own-game-history.md`, #415 addendum | none |
| D56 | 2026-12-30 | A tournament of many contestants, invited people and bots, played over a period its creator sets; the creator chooses the system and the match settings | the owner's choice over a tournament live in one sitting (agent recommendation); no reason stated | owner | active | after the first real tournament | owner approves a superseding row | `[DOCUMENT]` research/decisions/D56-tournament-many-contestants.md | none; extends D17 and D39 |
| D57 | 2026-12-30 | Each game in one sitting; the first version is everyone against everyone; a game not started scores zero for both | accepts the agent's recommendations, over correspondence play, a cup from the start and a draw (a point for a draw would reward not playing) | owner | active | if many matches are never started | owner approves a superseding row | `[DOCUMENT]` research/decisions/D57-tournament-one-sitting-round-robin.md | none |
| D58 | 2026-12-30 | Bots are full contestants: they have a place in the table and play each other | accepts the agent's recommendation, over bots outside the ranking | owner | active | after the first real tournament | owner approves a superseding row | `[DOCUMENT]` research/decisions/D58-bots-full-contestants.md | N07 in part |
| D59 | 2026-12-30 | A contestant returns by nickname and a personal link, and must be registered | the owner's answer; no reason stated | owner | active; clarified by D60: the account, not the link, says who a contestant is | — | owner approves a superseding row | `[DOCUMENT]` research/decisions/D59-tournament-return-and-registration.md | none |
| D60 | 2026-12-30 | Taking part needs an account and signing up; "My tournaments" on the start screen for a player in at least one; past tournaments under the username | a player who loses the link still finds the tournament; over signing up without an account (agent recommendation) | owner | active | if people drop out at creating an account (A16) | owner approves a superseding row | `[DOCUMENT]` research/decisions/D60-tournament-needs-account.md | D43 for tournaments only |
| D61 | 2026-12-30 | What is kept about an account, what the privacy page says and what deleting an account removes: as proposed in #408 and shipped in #410. A nickname stays in games played with the history box off | the owner confirms the agent's proposal; replacing every saved nickname equal to the username would also catch other people | owner | active | if new personal data is stored, or on legal advice | owner approves a superseding row | `[DOCUMENT]` research/decisions/D61-account-data-privacy-and-deletion.md | none |
| D62 | 2026-12-31 | A player can take back the last pass of their own move until the move is confirmed; the pass that ends the move waits for "Zatwierdź ruch" (or confirms itself after a minute where a turn limit applies); every person in every game has it (spec `.ai/specs/2026-12-31-confirm-and-take-back-a-pass.md`) | the owner's request in #440: one slip of the finger, easy on a phone, could lose a game | owner | active | if confirming proves a burden in practice | `[DOCUMENT]` #440 | none |

## Riskiest assumptions

| Id | Assumption | Importance | Evidence today | If false | Smallest test | Owner | By when | Result |
|---|---|---|---|---|---|---|---|---|
| A01 | People other than the owner want to play paper soccer against a bot online `[ASSUMPTION]` owner's belief, no material | high if public reach is the goal (Q05); low for a personal or learning project | none | public hosting, polish and later login lose their purpose | interview a few recent paper-soccer players about the last time they played and how. Then share a playable build and see whether they finish games without prompting. | owner | before public-launch work | accepted untested (D12) |
| A02 | The stronger alpha-beta and MCTS levels can answer within an acceptable time on the server `[ASSUMPTION]` no material; the time limit is unset (Q03) | medium | none | the strongest levels need tuning or are cut | after both engines exist, time each level per move on 10×8 against the Q03 limit | owner | after the engines | untested |
| A03 | The house rules and bot levels set this apart from existing paper-soccer apps `[ASSUMPTION]` no comparison made | low for the first version | none | it only matters if public reach is the goal | check two or three existing apps against R01–R11 | owner | unknown | untested |
| A04 | Paper soccer is fairly popular in Poland, and people would welcome a way to play it `[ASSUMPTION]` owner's belief, 2026-12-05 | low for the owner's own play and the bot series; high if the series is meant to draw public players (Q05) | one second-hand request (interview note 2026-12-05) | the series is still useful to the owner, but polish aimed at outside players loses its purpose | ask the person who requested tournaments what they wanted and how they play today; once the series ships, see whether anyone other than the owner finishes one | owner | before public-launch work | accepted untested (D17) |
| A05 | An MLP on the study's features plays measurably stronger than the linear models `[ASSUMPTION]` the owner's and the study's bet; the linear plateau is measured, its cause is not | high: it is the reason for E34 | none for the MLP; the linear plateau and G3's lead are measured (Problems) | E34 ends with no public level, and the record says what the MLP learned | E34's own tournament, judged by R17 | owner | E34's final tournament | untested |
| A06 | The MLP's leaf is cheap enough that its lead survives the 1 s clock `[ASSUMPTION]` no material; the linear leaf was measured (spec M2), an MLP leaf was not | high for level 6, which plays on the clock | none | a variant may pass by node count and fail on the clock, and R17 fails | measure the MLP leaf cost per 200 000 nodes against the linear `LearnedEval`, as spec M2, before training at scale | owner | before the first E34 pod block | untested |
| A07 | A lead over G3 large enough for R17 can be shown with the games the budget allows `[ASSUMPTION]` no material; E33's 47 openings gave intervals of about ±40 Elo by node count and ±50–60 on the clock, and four seeded passes give only about 60 different openings, all already seen by the learned bots | medium | E33 interval widths; research README, "The final tournament", setup | a real but small lead shows as "not significant", and the bar fails | before E34's final tournament, size it from E33's interval widths and decide where the extra openings come from if about 60 are not enough | owner | when the final tournament is planned | untested |
| A08 | Players want a level stronger than `search-access` `[ASSUMPTION]` owner's belief, no material | low for the study; matters for level 6 if public reach is the goal (Q05) | none | level 6 adds a public level nobody plays | see A01; watch whether anyone picks level 6 once it exists | owner | unknown | untested |
| A09 | The time between deploys is long enough for the statistics to say something about traffic `[ASSUMPTION]` no material; deploys and machine reboots restart the server and clear memory (D31); the current run started after a reboot on 2026-12-06 at 06:03 | was medium; moot since D35 | none | the owner sees only a few hours or days at a time, and N10 is revisited | from now on, note each deploy and reboot date; after the view ships, note how many days each window covered | owner | — | closed: moot, superseded by D35 |
| A10 | Distinct browser ids approximate distinct players well enough for the owner's purpose `[ASSUMPTION]` no material | low: the count is a rough trend, not a figure anyone relies on | none | the player count overstates people (several devices, private windows, cleared storage) | none needed beyond labelling the count "browsers", not "people" | owner | when the view ships | untested |
| A11 | The person who asked for person vs person, and others they invite, will play it once it exists `[ASSUMPTION]` one second-hand request, no detail | high for person vs person: it is the only reason given | one request reported by the owner (interview note 2026-12-22); no outside human game seen 2026-12-07 to 2026-12-22 (Problems) | the feature serves nobody, and login built for players has no users either | once person vs person ships, send the requester an invite link and see whether they finish a game; then watch the admin view for person-vs-person games the owner did not start | owner | when person vs person ships | untested |
| A12 | Players want to review their own past games to improve `[ASSUMPTION]` owner's belief ("for training purposes - quite natural") | medium: it is the reason for login and the history | none; the owner's own use of replay to study bot matches (2026-12-01) is the closest account | login and the history serve few people | ask the requester and any other player what they do after a lost game; after release, count accounts with the box ticked and history games opened | owner | unknown | untested |
| A14 | Drawing the trainer's best move in place of the player's own move helps the player more than the existing line and the "Lepszy był" text `[ASSUMPTION]` follows from D53; the owner did not say why the line falls short | low: a small change in `web/` only, easy to remove | the owner's request (interview note 2026-12-27) | the button duplicates the line and adds clutter to the trainer bar | before the addendum: show the owner today's line at their turn (its first move is already the trainer's best) and a sketch of the review proposal, and ask which they meant (Q30, Q32); after it ships: the owner notes, over a few training games and reviews, when the proposal showed what the line did not | owner | before the addendum, then after it ships | untested |
| A13 | Players can set up and use an authenticator code easily, and accept that only the administrator can reset an account whose phone is lost `[ASSUMPTION]` follows from D45, no material | medium: the owner's condition is "very easy to use" | none | players give up at account creation, or ask the owner for resets; D45 is revisited (Q28) | watch one or two people create an account unaided; note every reset the owner is asked for | owner | after login ships | untested |
| A15 | People in a team arrange a common time and play their matches before the period ends `[ASSUMPTION]` follows from D57, no material | high: without it the table is mostly zeros | unknown: the statistics were last read on 2026-12-22, before person vs person shipped, and the owner did not answer whether anyone else has played by link since | the tournament needs another form: live in one sitting, correspondence, or fewer matches | the person who asked runs a small tournament by hand, with today's invite links and a results sheet; count the matches played, ask why the others were not, and note what was awkward by hand; if the sheet and links were enough, the feature may not be needed | owner | before building; date unknown | untested |
| A16 | Team members create an account with an authenticator app in order to take part `[ASSUMPTION]` follows from D60, no material | high: anyone who does not is left out | none (see A13) | the tournament loses contestants at the door, and D60 is revisited | on a server with accounts on, ask the same team to create accounts and count who finishes; the test by hand for A15 does not need accounts and does not answer this | owner | before building; date unknown | untested |

## Kill criteria

Not decided. The owner has not said what result would lead them to stop or change direction. This matters only if public reach is the goal (A01, Q05).

E34: if no MLP variant meets R17 and the CI gate (D27), no public level changes; a failing variant joins the experiment group (D29). The result is recorded in the research record (D23, D24). Whether a slow MLP leaf (A06) stops E34 before the pod blocks is not decided.

Trainer's proposal (2026-12-27): not decided. A natural trigger is the owner finding, in use, that it shows nothing the line did not (A14); the owner did not state one.

Person vs person, login and own history (2026-12-22): not decided. What result would stop the login and history stories, for example no person-vs-person game by anyone but the owner after the requester gets the link (A11), was not discussed.

Tournament (2026-12-30): not decided. The agent suggests reviewing D57 and D60 if the test by hand leaves most matches unplayed or people refuse to create accounts; the owner has not set what counts as failure.

## Hypotheses to test

None. No synthetic walkthrough was run.

## Open questions

| Id | Question | Blocking | Who can answer | Status |
|---|---|---|---|---|
| Q01 | Base rules | — | owner | closed: settled by D07 and D11 |
| Q02 | In a tournament, how many points does the loser get after a normal goal, and the opponent after an own goal? | no; blocks only the tournament epic | owner | closed: settled by D18 and R13 (2026-12-05) |
| Q03 | How long may the bot think per move at each level? Does search depth count moves or passes? | no for the engines; yes for tuning the bot levels | owner | open (levels set by D09) |
| Q04 | Does the player choose the board size and bot level before each game? Who moves first? | no; the spec can set a default | owner | open (for a series, the first side is set by R15) |
| Q05 | What is the project for: learning, a portfolio piece, or a product with players? | no, but it decides how much A01 matters | owner | open |
| Q06 | When does the bitboard engine ship? | — | owner | closed: first version (D10) |
| Q07 | At the goal mouth: is the middle point of the goal line occupied like other side points, and can a pass run along the goal line? | yes for the engine spec; the spec should resolve it | owner | closed: settled by D13 and R12 |
| Q08 | How do the games of a series between two bots differ, and in what format is a bot "tournament" played? | yes for the bot series | owner | closed: a series between the same two bots (D17 clarification), with a random opening (D22, R16) |
| Q09 | Does a resignation count as a lost game in a series (+1 / −1)? | no | owner | closed: yes, D20 and R13 |
| Q10 | Games live in server memory only, so a series is lost on a restart, and there is no login to resume it elsewhere. Is that acceptable for now? | no | owner | closed: acceptable, D21 |
| Q11 | How many random opening passes does a bot series play, and how close to the mover's own goal is "too close" (R16)? | no; the spec proposes values and the owner approves them | owner | open |
| Q12 | If both MLP variants pass R17, which one becomes level 6? | — | owner | closed: settled by D28 |
| Q13 | Where does an MLP variant that fails R17 go? | — | owner | closed: settled by D29 |
| Q14 | Must level 6 also clear the CI ordering gate's 70% against `search-access`? | — | owner | closed: yes, settled by D27 |
| Q15 | Does the admin view open a game that is still on, and how (a read-only snapshot with replay up to the current position, or not at all)? | no; the spec proposes and the owner approves | owner | open |
| Q16 | Does storing the anonymous browser id in a visitor's `localStorage` for counting need a notice or consent? The rules on storing information on a user's device (ePrivacy, in Poland the electronic communications law) usually exempt only what is strictly necessary for the service the user asked for, and counting players may not be. This is a question for the owner, not legal advice. | yes for shipping the browser id on the public server; not for the rest of the view | owner (with advice if needed) | open; weighs more with D35, since a browser id kept on disk is a pseudonymous online identifier |
| Q17 | After how long without a move does an unfinished game count as abandoned in the statistics? | no; the spec proposes a value | owner | open |
| Q18 | How long are saved games kept, and are old ones deleted automatically? | — | owner | closed: three years, deleted automatically (D36) |
| Q19 | After a restart, does a player's unfinished game or series come back, or does it only appear in the admin's history? | — | owner | closed: history only (D37) |
| Q20 | Is a logged-in player's username reserved as their nickname, so nobody else can play under it? Do their person-vs-person games go into their history, and does the other player's nickname show there? | no for person vs person without login; yes for joining it with the history | owner; the spec proposes | open |
| Q21 | Instead of (or besides) a password: a username with a code from an authenticator app (the owner's "code of any app"), or a passkey (the device's fingerprint, face or PIN, on any modern phone or computer, no secret stored on the server; the agent's option)? | yes for the login story's method; not for person vs person | owner | closed: authenticator code (D45); its fit with "no looking for an app" is Q28 |
| Q22 | Can games played before logging in, or before ticking the box, be added to the history later (for example by the browser id)? | no; the spec proposes | owner | open; answered for one finished game saved by its player on request (D55) |
| Q23 | In person vs person: what happens when a player stops moving or closes the page (a time limit, a loss, an abandoned game), and how long may an unused invite link stay open? | yes for the person-vs-person spec; the spec proposes values | owner | open |
| Q24 | What is kept about an account, what the privacy notice says, and what deleting an account removes (the account, its history, its games in the admin view)? Retention of saved games is three years (D36). This is a question for the owner, not legal advice. | — | owner (with advice if needed) | closed: confirmed by the owner on 2026-12-30 (D61), as proposed by the agent in #408: (1) kept about an account: the username, the creation date, the encrypted code key, its logins (start and last visit, no IP address or device), the history box and the count of history opens; (2) the privacy notice is `web/privacy.html` (what, why, how long, what is not stored, deletion and rights, others such as the host's logs), with the operator's name and contact from `--operator-file`; (3) deleting removes the account, its key and every login, frees the username and leaves the saved games for the statistics without the account mark, and in person-vs-person seats without the nickname and the browser id; the other player keeps the game. Backups follow the operator's stated period |
| Q25 | Does login supersede N09 ("no personal data to tell players apart"), or narrow it to "no personal data beyond an account the player creates and the nicknames players type"? | yes for saving accounts and nicknames; the specs need the answer | owner | closed: narrowed (D46, N15) |
| Q26 | May the admin view's saved entries carry the account or nickname of a player who never ticked the box (R19, D40 option a)? | yes for the history and person-vs-person storage | owner | closed: nickname only (D47) |
| Q27 | A player unticks the box, plays, then ticks it again: should the games played in between appear in their history? R19 records the agent's reading (no); the owner's words were "only future games won't be visible". | no for person vs person; yes for the history spec | owner | closed: no (D48) |
| Q28 | The owner chose authenticator codes (D45) and asked for "no looking for an app". Can players get a code on their phone without installing anything, or does the usual setup need an authenticator app first? If it needs an app, does the owner keep codes, or switch to a passkey (fingerprint, face or PIN) or a password? The agent did not check which phones show such codes built in. | yes for the login spec's method; not for person vs person or the history list | the login spec checks; the owner decides | closed: one-time installation is acceptable (D49) |
| Q29 | Does the month of R21 count from the login or from the last visit, and how does a player log out (on this device, or everywhere)? | no; the login spec proposes | owner | closed: from the last visit; this device only (D51) |
| Q30 | How should the trainer's proposal differ in practice from the engine's line that is already drawn at the player's turn: only by its look and by being asked for, or also by replacing the played move in a review? The owner described no case where the line fell short. | yes for the training-game half of the addendum; not for the review half | owner | answered 2026-12-27 (owner): the proposal is drawn in the trainer's green pen; recorded in the training-mode spec's Addendum (E62, E63) |
| Q31 | In a review, does the proposal also cover the bot's moves, or only the player's own ("instead of my move")? The proposal is the player's own moves only. | no; the addendum proposes | owner | open; the Addendum ships own moves only (E62) |
| Q32 | In a training game, after the player's move, should the proposal also be drawn in place of the move just played, as a drawn "Lepszy był"? The agent proposes no: it works before the player's move, and "Lepszy był" stays as text. Because the line already covers the player's turn, this may be what the owner meant. | yes for the training-game half of the addendum | owner | answered 2026-12-27 (owner): help is for the next move only; for a move already played, "Cofnij" and ask again. "Lepszy był" stays text (E63) |
| Q33 | Should the proposal also work in replays that have no trainer today (a bot match, the admin view's review), or only in the own-history review, where the trainer exists? The owner said "the review of a game"; the agent read it as own games. | no for the own-history review; yes for extending the trainer elsewhere | owner | open |
| Q34 | How many people are in the team that wants the tournament, how long should it last, and what limits should the first version have (contestants, bots, period)? | no for starting the spec, which proposes limits; yes for judging whether the matches fit in the period | the user who asked, through the owner | open |
| Q35 | Which name does a contestant play under: the username, or a nickname of their choice for the tournament? D59 named a nickname; D60 added the account. The agent proposes the username filled in, which the player can change. | no; the spec proposes | owner | open; related to Q20 |
| Q36 | What stays in a tournament when a contestant deletes their account? The agent proposes that results stay under "deleted account", as for person-vs-person games. | — | owner | closed: as proposed, accepted by the owner with the tournament backlog (2026-12-30, #437) |
| Q37 | Do past tournaments and their games show under the username when "I want to store my games" is off (R19)? The agent proposes: the tournament and its table always, the replays of games only as R19 allows. | yes for the past-tournaments story | owner; the spec proposes | open |
| Q38 | What happens to a contestant who gives up or whom the creator removes after the start, and can the creator end the tournament early or extend it? | no; the spec proposes | owner | open |
| Q39 | What does a series score when it has begun but is not decided by the end of the period (for example 1–0)? The agent proposes that the contestant ahead wins the match, and a level score gives zero to both. | no for starting the spec; yes for offering series in a tournament | owner; the spec proposes | open |

## Definition of Ready addendum (own)

- **Support for Problems and Target group:** none beyond the owner's decisions. The owner accepted A01 untested (D12); that is permission to take the risk, not evidence.
- **Decisions still open in Now:** Q07 (goal-mouth edge case, which the spec must resolve) and Q03 (think time, needed to tune the bot levels).
- **Ready for:** implementation planning of Scope › Now. Signed by the owner on 2026-11-27.
- **Not ready for:** public-launch work (A01).

## Definition of Ready addendum (existing) — move replay, 2026-12-01

- **Support for the problem:** one account from the owner about their own bot-match analysis (interview note 2026-12-01). It supports the owner's need. It does not support a need among other players, and the owner chose to include the human-vs-bot result screen anyway (D14).
- **Affected screens:** the result screen (`#result/<id>`) and the match screen after the end (`#match/<id>`), on desktop and phone. The start screen and the screen of a game still in progress are unchanged.
- **Affected users:** every player after a finished game, and the owner in creator mode after a bot match.
- **What stays unchanged:** rules and both engines, the bot, the API, and play during a game.
- **Impact on existing data:** none; games stay in server memory only.
- **Compatibility surfaces touched:** none, provided N05 holds. The frontend checks (`node web/check.mjs`) and the creator-mode browser test (`.ai/specs/2026-11-30-creator-mode-browser-test.md`) must stay green.
- **Migration and rollback:** a frontend-only change; rollback is reverting `web/`.
- **Decisions still open:** none. D16, N04, N05 and the reading of "every launch mode" were confirmed on 2026-12-01.
- **For the spec, not the owner:**
  - A game resigned mid-move, after a bounce, ends with a partial move.
  - A game can be resigned before any pass.
  - Today the goal and stuck marks are computed from the final ball, not from the position on screen.
- **Ready for:** a feature spec. Signed by the owner (session user), 2026-12-01.

## Definition of Ready addendum (existing) — series of games, 2026-12-05

- **Support for the problem:** the owner's own wish to play a few games in a row, and one second-hand request (interview note 2026-12-05). Interest from other players is a belief, accepted untested (A04, D17).
- **Affected screens:** the start screen (start a series), the game screen (series score) and the result screen (next game, series winner), on desktop and phone; in `--creator` also the "Bot kontra bot" section and the match screen.
- **Affected users:** every player who starts a series; single games stay as they are. The owner in creator mode.
- **What stays unchanged:** the rules and both engines (R01–R07, R10, R12), the bots' own move choice, single games and single matches, and move replay.
- **Impact on existing data:** none. Games, matches and series live in server memory only (D21).
- **Compatibility surfaces touched:**
  - possibly the wire format. A series against a bot might be chained in `web/` from today's NewGame, which already takes `first`, or need a new server resource;
  - the random opening (R16) needs a server change for matches, which play none today;
  - `docs/api.md` (Result) still says "No score is reported. Tournament scoring (R08) is out of scope (N01)", which the spec must update.

  The project is pre-release, so the change is allowed, additive, with `docs/api.md`, `test/ApiSpec.hs` and `web/` changed together (`BACKWARD_COMPATIBILITY.md`). The spec decides.
- **Migration and rollback:** nothing to migrate; rollback is reverting the change.
- **Decisions still open:** Q11 (values for R16), which the spec proposes.
- **Ready for:** a feature spec of both kinds of series. Signed by the owner (session user), 2026-12-05.
- **Tracker:** epic E05 (#8) still describes tournaments and login as parked. Its scope should be split when the backlog is filed: series of games become stories, login stays parked.
## Definition of Ready addendum (existing) — E34, the MLP bot, 2026-12-05

- **Support for the problem:** the study's measurements of bots against bots (Problems). They support a research question, how far a learned evaluation can go. They do not support a player need for a stronger level (A08).
- **Affected users:** the owner, who runs the study. If a variant passes, players of the public levels, who get a sixth level.
- **What stays unchanged:** the rules and both engines. The five public levels and their ids, ranks and clocks also stay, and so do the catalogue bots and their recorded results.
- **Compatibility surfaces touched, only on promotion:**
  - Config's public level list gains rank 6, an additive change. The rank-6 entry needs an `evaluation` value for the learned evaluation, which the public list does not carry today (`docs/api.md`). `docs/api.md`, `test/ApiSpec.hs` and `web/` change together (`BACKWARD_COMPATIBILITY.md`).
  - The ordering test in `test/BotSpec.hs` gains the pair `search-access` < level 6, and its exact list of level ids changes. That pair keeps the 70% bar (D27).
  - The training itself touches only `learn/`, `bot-tune` and the learned evaluation.
- **Prerequisite for promotion:** #154, a hard limit per move on the clock (owner's G5 decision, 2026-12-05).
- **Migration and rollback:** none for data; rollback of a promotion is removing rank 6, before the first release a pre-release change.
- **Decisions still open:** whether to stop if the MLP leaf is too slow (A06, Kill criteria); it does not block the spec. Q12–Q14 were settled by D27–D29.
- **For the spec, not the owner:**
  - the network's size within M4;
  - how variant (b) bootstraps, from G3/E08 games or from G3's weights;
  - the iteration plan within D26;
  - the number of games and the source of openings for R17 (A07);
  - whether to add spec Q2's small raw part next to the features;
  - the clock series for R17 runs after #154, so it measures the bots as the server will play them;
  - the clock panel ("the top bots");
  - the `layers` format of the model file.
- **Ready for:** an E34 addendum to `.ai/specs/2026-12-01-learned-eval-bot.md`, then its backlog. Signed by the owner (session user), 2026-12-05.
- **Not ready for:** promoting a bot to level 6 until a variant passes R17 and the 70% gate (D27), and #154 is done.

## Definition of Ready addendum — admin view, 2026-12-06

- **Support for the problem:** the owner's own wish, as the server's operator, to know traffic, game counts and statistics (interview note 2026-12-06). No recent situation was described. The view is for the owner alone, so no outside demand is needed for it.
- **Affected screens:** a new admin view (list, review, statistics), reached only with the token. Every player's screens are unchanged, except that `web/` sends the browser id when it starts a game, a series or a match.
- **Affected users:** the owner as administrator. Players notice nothing, unless Q16 requires a notice.
- **What stays unchanged:** rules and both engines, the bots, play, move replay, series, and `--creator`.
- **Impact on existing data:** nothing to migrate from today, since games so far live only in memory. From the release on, games are saved to disk (D35) with start and last-move times, an admin mark and a browser id. Saved games become persisted data: `BACKWARD_COMPATIBILITY.md` gains a row for their format. After the first release, a format change needs a migration tested both ways.
- **Storage for the spec:**
  - the format (for example one file per game or an append-only log) and whether a library is needed;
  - writing without slowing a move (A02);
  - surviving a crash in the middle of a write;
  - a data directory outside `~/ps/src`, named by a flag;
  - deleting games older than three years (D36).
- **Compatibility surfaces touched:**
  - the wire format gains the admin endpoints and a browser id sent with new games, series and matches. Both are additive. `docs/api.md`, `test/ApiSpec.hs` and `web/` change together;
  - new CLI flags for the token file and the data directory, added to `README.md`, `app/Main.hs` and the protected flag list in `BACKWARD_COMPATIBILITY.md`;
  - `deploy.sh` on prodesk1 needs to pass both flags, keep the token file readable only by its account and keep the data directory outside `~/ps/src`, and the reverse proxy must keep serving HTTPS. Both are outside the repository.
- **Security for the spec (agent proposals):**
  - The token travels only in a request header, never in a query string. HTTPS comes from the reverse proxy in front of papersoccer.byst.re, outside the repository; the server itself listens on 127.0.0.1 without TLS (`app/Main.hs`).
  - It is compared in constant time.
  - Removing `#admin=…` from the address bar does not remove a typed URL from browser history, autocomplete or synced history, and the token then sits in `localStorage` beside the app's preferences. The spec should say how the admin clears it (a "log out" in the view).
  - The admin endpoints are not cached.
  - The browser id must not be accepted as proof of being the administrator.
- **Migration and rollback:** start the server without the flags, or revert the change. Saved files stay on disk until deleted.
- **Decisions still open:**
  - Q16 blocks only the browser id on the public server.
  - Q15 and Q17 are for the spec to propose.
  - N11 is a proposal.
- **Ready for:** a feature spec of the admin view. Signed by the owner (session user), 2026-12-06.

## Definition of Ready addendum — person vs person, login and own history, 2026-12-22

- **Support for the problem:** the owner's own wish and one second-hand request for person vs person (interview note 2026-12-22). No player described a situation. The live history shows no outside human game in 15 days (Problems). The owner proceeds with A11 and A12 untested; that is a decision about risk, not evidence.
- **Affected screens:** the start screen (play a person, log in), a new screen for joining by link and for waiting for the other's move, the result screen and replay (also for person vs person), a new account screen (create, log in, the consent box) and a new history screen. The admin view gains a new kind of game and possibly the password reset.
- **Affected users:** every player sees the new choices; play against a bot needs no account, as today. The owner as administrator.
- **What stays unchanged:** rules and both engines, the bots, games and series against a bot, bot matches and move replay. What the admin view saves is unchanged by the consent box (D40); whether its entries gain accounts or nicknames is Q26.
- **To review now that login is in scope:** R18 and D37 both name "with login (N02)" as their review point; the login spec says whether the admin stays a token or becomes an account, and whether a logged-in player's unfinished game comes back after a restart.
- **Impact on existing data:** saved entries gain a new kind (person vs person) and possibly a player account on each game. Accounts become new persisted data, each with the secret behind its codes. A migration tested both ways is needed after the first release (`BACKWARD_COMPATIBILITY.md`, "Saved history entries").
- **Compatibility surfaces touched:**
  - the wire format gains endpoints for person-vs-person games, accounts, sessions and the history, all additive; `docs/api.md`, `test/ApiSpec.hs` and `web/` change together;
  - the saved history format, and a new saved account store under `--data-dir`, both added to `BACKWARD_COMPATIBILITY.md`;
  - possibly new CLI flags (for example for the account reset), added to the protected flag list;
  - the reverse proxy keeps serving HTTPS, which login needs; outside the repository.
- **Security for the spec (agent proposals):** each account's code secret stored protected (a stolen secret lets anyone make that account's codes), never logged or shown again after setup; a code accepted once only; a login that lasts a month (R21) is a long-lived session, so it must be revocable (log out, account reset); a session cookie or token that is `HttpOnly` and `Secure`; a limit on failed logins; the browser id never proves an account; an invite link carries an unguessable id and is used once.
- **Decisions still open:** Q24 was answered on 2026-12-30 (D61). Q20, Q22 and Q23 are for the specs to propose. N12 is a proposal. Q21 and Q25–Q29 were settled by D45–D51.
- **Ready for:** a feature spec of person vs person; a feature spec of login and own history. Not ready for: login on the public server until Q24 is answered (answered 2026-12-30, D61); public-launch work (A01, A11). Signed by the owner (session user), 2026-12-22, with A11 and A12 untested.

## Definition of Ready addendum — the trainer's proposal, 2026-12-27

- **Support for the problem:** the owner's one-sentence wish (interview note 2026-12-27). No case was described where it was missing. No player other than the owner asked for it. Like the training mode itself, it rests on A12 and adds A14, both untested.
- **Affected screens:** the training game screen and the replay of an own game with the trainer on, on desktop and phone. They gain a button, a new drawn layer on the board and its text equivalent. The start screen, ordinary games, series, person vs person and the admin view are unchanged.
- **Affected users:** players who turn the trainer on. Following the training-mode spec (its Q9), a review needs a logged-in player on their own history, and anyone can play a training game; that this holds for the proposal is the agent's reading.
- **What stays unchanged:** rules and both engines, the bots, the wasm engine and its exports, the server, the line, the verdicts and "Lepszy był".
- **Impact on existing data:** none. Nothing is stored, and the proposal is recomputed in the browser like the grades.
- **Compatibility surfaces touched:** none, if the proposal stays in `web/` (no wire, saved-format or CLI change). New strings in both languages and possibly a design token; `node web/check.mjs` must pass.
- **Migration and rollback:** a frontend-only change; rollback is reverting `web/`.
- **Decisions still open:** Q30 and Q32 block the training-game half: today's line already shows the trainer's best move at the player's turn, so what the owner meant there is unknown. Q31, Q33, R22 and N16 are for the addendum to propose and the owner to confirm.
- **Ready for:** a spec addendum to `.ai/specs/2026-12-26-training-mode.md` for the review half (the proposal in place of a played move), and one story. Not ready for: the training-game half, until Q30 and Q32 are answered. Not signed in the session: the owner asked the agent to proceed without confirmation (2026-12-27).

## Definition of Ready addendum — tournament, 2026-12-30

- **Support for the problem:** one second-hand request from a user who wants a tournament in their team (interview note 2026-12-30). It says what they want, not what they do today or what fails. A15 and A16 are untested. The owner has not been asked to accept them untested.
- **Affected screens:** the start screen (create a tournament; "My tournaments" for a player in at least one), new screens to set up a tournament, sign up, and see the table and matches, the game and result screens within a tournament, and the account area with past tournaments. The admin view needs to show tournament games.
- **Affected users:** people who take part, who need an account. Everyone else plays as today without one.
- **What stays unchanged:** rules and both engines, the bots' levels, games and series against a bot, person vs person by link with only a nickname, training.
- **Impact on existing data:** tournaments, contestants and results become new persisted data tied to accounts, kept through restarts. How long they are kept follows D36 unless the owner says otherwise (agent proposal).
- **Compatibility surfaces touched:** new endpoints and a new saved kind, both added without changing existing ones (`BACKWARD_COMPATIBILITY.md`); the privacy page, which must name the new data.
- **Decisions still open:** Q24 and Q36 are answered (D61, #437). Q37 blocks the past-tournaments story. Q34, Q35, Q38, R25, N19 and N20 are for the spec to propose.
- **Ready for:** the test by hand (A15), and a feature spec that proposes the open points. Not ready for: implementation, until there is some account of what the team needs and the owner has decided what to do about A15 and A16; tournaments on the public server, until the privacy page names what they store (#437). Signed by the owner (session user), 2026-12-30, with the agent's proposals kept as proposals.

## Collection plan
### What does the user who wants a team tournament need, and will their team play one?

- What decision or work needs it: building the tournament at all (A15), requiring accounts (A16), and the limits of the first version (Q34)
- Who can answer it: the user who asked the owner
- How: a short talk about the last time the team played something together or tried to, how many they are, and how long the tournament should last; then, if they agree, a small tournament by hand with today's invite links and a results sheet
- Owner and by when: owner; unknown
- Template: `.ai/specs/research/templates/interview-note.md`

### How did the person who asked for person vs person picture it, and will they play it?

- What decision or work needs it: whether person vs person serves anyone but the owner (A11), and therefore whether login and history are worth building for players (A12)
- Who can answer it: the person who asked the owner for person vs person
- How: a short talk about the last time they played paper soccer with someone, and how; once person vs person ships, send them an invite link and see whether they finish a game
- Owner and by when: owner; unknown
- Template: `.ai/specs/research/templates/interview-note.md`

The admin view (D30, D33, D35) may become the first observation of whether people other than the owner play (A01, A04): games not marked as the admin's, from several browser ids, finished without prompting. It counts behaviour, not reasons, so the interviews below still answer the question.

### Do players outside the team want to play paper soccer online against a bot?

- What decision or work needs it: whether public hosting and polish are worth doing (A01), and whether a series is worth polishing for outside players (A04); relevant if Q05 is answered "product"
- Who can answer it: people who have played paper soccer recently, starting with the person who asked the owner for tournaments
- How: short interviews about the last time they played and how, including whether they played several games in a row
- Owner and by when: owner; unknown
- Template: `.ai/specs/research/templates/interview-note.md`
