# Paper Soccer vs Bot — product brief

- Date: 2026-11-27; refreshed 2026-12-01 (move replay); refreshed 2026-12-05 (series of games, epic E05); refreshed 2026-12-05 (E34, the MLP bot); refreshed 2026-12-06 (admin view of games and statistics)
- Mode: own (2026-11-27 and 2026-12-06, the latter on the running product, with its compatibility checks added); existing for the 2026-12-01 and 2026-12-05 refreshes, with the own-mode assumption checks kept; Owner: product owner (session user); Pass: full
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
  - The 2026-12-01 refresh covered move replay only; the first 2026-12-05 refresh covers series of games only. Creator mode, the bot catalogue and the bot-strength work (E13–E33) shipped after 2026-11-27 and are documented in `README.md`, `docs/engine.md` and `docs/api.md`, not here.
  - The second 2026-12-05 refresh covers E34 only: the owner's decisions D23–D29 about an MLP bot, and the measured results of the learned-evaluation study (E29–E33) they rest on. Those results are measurements of bots against bots, not of players. Whether players want a stronger level 6 is untested (A08).
  - The 2026-12-06 refresh covers the admin view only: the owner's decisions D30–D37, and what `src/PaperSoccer/Server.hs`, `Api.hs`, `docs/api.md` and the running server on prodesk1 show about the games held in memory.
- Coverage: 129 claims — 110 sourced (interview 7, data 4, document 91, product 8, benchmark 0), 0 synthetic, 19 assumed; 1 entry on the collection plan. Before the 2026-12-06 refresh it was 100; before the E34 refresh, 78; the 2026-12-01 header said 53. The 2026-11-27 header said 39; recounting that version by the same rule gives 41. These are tagged lines, not independent sources: every interview line is the owner's.
- Synthetic hypotheses outside Coverage: 0
- Definition of Ready signed by: product owner (session user), 2026-11-27.
  - Ready for: implementation planning of the first version (Scope › Now).
  - This rests on the owner's decision to proceed with outside demand untested (D12). Problems and Target group have no support beyond the owner's decisions.
  - Not ready for: public-launch work (A01).
  - Move replay (D14–D16): ready for a feature spec. Signed by the owner (session user), 2026-12-01. See the Definition of Ready addendum (existing).
  - Series of games (D17–D22): ready for a feature spec. Signed by the owner (session user), 2026-12-05. See the Definition of Ready addendum (existing) — series of games.
  - E34, the MLP bot (D23–D29): ready for a spec addendum to `.ai/specs/2026-12-01-learned-eval-bot.md` and the backlog of E34. Promotion to level 6 waits for #154 and a passing result. Signed by the owner (session user), 2026-12-05. See the Definition of Ready addendum (existing) — E34.
  - Admin view of games and statistics (D30–D37): ready for a feature spec. Shipping the anonymous browser id to the public server waits for Q16. Signed by the owner (session user), 2026-12-06. See the Definition of Ready addendum — admin view.
- Sources: `.ai/specs/research/decisions/D01-target-audience.md` … `D37-unfinished-games-history-only.md`; `.ai/specs/research/interviews/2026-12-01-owner-bot-match-analysis.md`, `2026-12-05-owner-tournament-request.md`, `2026-12-06-owner-admin-traffic.md`; for the admin view, `src/PaperSoccer/Server.hs`, `src/PaperSoccer/Api.hs` (`GameRecord`), `docs/api.md` (Limits, Creator mode), `BACKWARD_COMPATIBILITY.md`, and the server process and `deploy.sh` on prodesk1, as read on 2026-12-06; the session requests (2026-11-27, 2026-12-01, 2026-12-05); epic E05 (#8); `docs/api.md`, `web/app.js` as read on 2026-12-01; `docs/api.md`, `docs/engine.md`, `src/PaperSoccer/Bot.hs` (`chooseMove`), `BACKWARD_COMPATIBILITY.md` as read on 2026-12-05; for E34, `.ai/specs/2026-12-01-learned-eval-bot.md`, `.ai/specs/research/2026-12-learned-eval/README.md`, `learn/runpod-hours.csv`, issues #132 and #154, `docs/api.md` and `test/BotSpec.hs` as read on 2026-12-05.

## Decision summary

**Current decision (2026-12-06): an admin view of the games on the server, with statistics.**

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
- **Later:**
  - ~~Tournaments of many games, scored per R08–R09 (D03).~~ Moved to Now on 2026-12-05 as series of games (D17).
  - Variety inside the bots themselves (a random choice among equal or nearly equal moves, or evaluation noise), if ever wanted: a measured study, not part of this scope (D22).
  - User login (D01).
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
  - The statistics show games by kind and level, results by ending, average length in moves, and games started per hour and per day since the last restart. They cover every saved game, not only the time since the last restart, can leave out games marked as the admin's, and count distinct browser ids. `[DOCUMENT]` D30, D33, D35
- Proposed steps, for the spec to confirm:
  - The list shows per entry: kind, start time and last move, board size, level or the two bots, who started, state and how it ended, number of moves, series and its score, and whether it is the admin's. It is newest first, can be filtered by kind and state, and has a switch to hide the admin's games. An unfinished game opens read-only at its current position, with replay up to it (Q15). A game whose last move is old counts as abandoned (Q17). `[ASSUMPTION]` agent proposal
  - After a restart, a player's unfinished game or series is not restored; it appears in the admin's history as unfinished. Saved games older than three years are deleted automatically. `[DOCUMENT]` D36, D37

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

## Non-goals

| Id | We are not building | Why | Owner | Status | Review by | Required path to change | Source | Supersedes |
|---|---|---|---|---|---|---|---|---|
| N01 | Tournaments or multi-game series in the first version | deferred to a later epic | owner | superseded by D17 (2026-12-05) | when the tournament epic is planned | owner approves a superseding row | `[DOCUMENT]` D03 | none |
| N02 | User accounts or login in the first version | deferred to a later stage | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D01 | none |
| N03 | Native mobile apps | one responsive web app covers desktop and phone | owner | active | if store presence or offline play becomes needed | owner approves a superseding row | `[DOCUMENT]` D02 | none |
| N04 | Replay or take-back during an unfinished game or match | the owner asked for replay after the end (D14); take-back would change a live game | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01) | none |
| N05 | Server or wire-format changes, saved or exported replays, move notation | the finished Game and Match already carry every pass; persistence and notation would become protected surfaces once they exist (`BACKWARD_COMPATIBILITY.md`) | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D16 (agent proposal, confirmed 2026-12-01); data presence per `docs/api.md` | none |
| N06 | Two humans playing each other, in a single game or a series | the owner chose series against a bot and between bots, not human against human | owner | proposal | when two-player play is raised | owner approves | `[DOCUMENT]` D17 (option (c) not chosen; recording it as a non-goal is the agent's proposal) | none |
| N07 | A round robin of many bots in the browser | the owner clarified that a tournament means a series between the same two opponents; the round robin stays offline in `bot-tune tournament` | owner | proposal | unknown | owner approves | `[DOCUMENT]` D17 clarification (recording it as a non-goal is the agent's proposal) | none |
| N08 | Path B in E34: policy/value networks with MCTS, or a network on the raw board alone | E34 keeps the learned evaluation inside the existing search (path A) on the study's hand-designed features; spec Q2 still allows a small raw part next to them | owner | active | if the MLP stage fails R17 | owner approves a superseding row | `[DOCUMENT]` spec `.ai/specs/2026-12-01-learned-eval-bot.md` D1 and Q2 (owner, 2026-12-01) | none |
| N09 | Storing IP addresses or any other personal data to tell players apart | the anonymous browser id is enough to count players; an IP address is personal data under the GDPR | owner | active | unknown | owner approves a superseding row | `[DOCUMENT]` D33 (option (d) not chosen) | none |
| N10 | Keeping games or statistics across a server restart | the owner was content with what is in memory | owner | superseded by D35 (2026-12-06) | if traffic over a longer period is needed | owner approves a superseding row | `[DOCUMENT]` D31 | none |
| N11 | Several administrators with their own tokens, or admin login | one administrator today; the agent proposed a single token and the owner did not object | owner | proposal | when a second administrator is needed | owner approves | `[DOCUMENT]` D32 (agent proposal, not separately confirmed) | none |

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

## Kill criteria

Not decided. The owner has not said what result would lead them to stop or change direction. This matters only if public reach is the goal (A01, Q05).

E34: if no MLP variant meets R17 and the CI gate (D27), no public level changes; a failing variant joins the experiment group (D29). The result is recorded in the research record (D23, D24). Whether a slow MLP leaf (A06) stops E34 before the pod blocks is not decided.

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

## Collection plan

The admin view (D30, D33, D35) may become the first observation of whether people other than the owner play (A01, A04): games not marked as the admin's, from several browser ids, finished without prompting. It counts behaviour, not reasons, so the interviews below still answer the question.

### Do players outside the team want to play paper soccer online against a bot?

- What decision or work needs it: whether public hosting and polish are worth doing (A01), and whether a series is worth polishing for outside players (A04); relevant if Q05 is answered "product"
- Who can answer it: people who have played paper soccer recently, starting with the person who asked the owner for tournaments
- How: short interviews about the last time they played and how, including whether they played several games in a row
- Owner and by when: owner; unknown
- Template: `.ai/specs/research/templates/interview-note.md`
