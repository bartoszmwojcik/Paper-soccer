// mock-tournaments.mjs — the tournament endpoints of test/web/mock-server.mjs (E64–E66,
// docs/api.md "Tournaments", spec .ai/specs/2026-12-30-tournament.md), with the contract's
// shapes, status codes and error codes. Only with --accounts (otherwise every path is 404).
//
// DEV / TEST TOOL ONLY. Everything is in memory. The differences from the server:
// - Bot-against-bot matches are decided at the start, at once: the contestant with the lower
//   number wins every game (no worker, no seeded openings).
// - A person's game against a bot is an ordinary mock game (startBotGame), with no turn clock.
// - The first game's starting side is (a + b) % 2 (0: `a` starts), not drawn; then it alternates.
// - No retention, no restart, no history marks for tournament games.
// The test hooks (POST, JSON body):
//   /__mock/tournament/{id}/join {"account": "bob", "name": "Bob"} → 200 Tournament: a person signs up
//     without a browser session (the account need not exist).
//   /__mock/tournament/{id}/play {"account": "bob", "match": n} → 200 {"game": TournamentGame}: that
//     person's `play`, as the other browser would send it.
//   /__mock/tournament/{id}/end → 200 Tournament: the end time is now; the table becomes final.
//
//   createTournaments({ now, sizes, levels, nickname, startBotGame, botWinner, openPvp, joinPvp, pvpOutcome })
//     → { handle(method, path, body, user) → {status, body} | null, hook(path, body) → {status, body} | null, forget(username) }
// startBotGame({size, level, humanFirst, tournament}) → game id; botWinner(id) → "human" | "bot" | null (on) | undefined (gone);
// openPvp({size, nickname, tournament}) → {id, token}; joinPvp(id, nickname) → token;
// pvpOutcome(id) → {state: "waiting"|"on"|"over"|"expired"|"gone", winner: "host"|"guest"|null}.
import { randomBytes } from "node:crypto";

const HOUR = 3600000;
const MAX_PEOPLE = 16, MAX_BOTS = 8, MAX_OPEN = 5;
const iso = (ms) => (ms === null || ms === undefined ? null : new Date(ms).toISOString());

export function createTournaments({ now, sizes, levels, nickname, startBotGame, botWinner, openPvp, joinPvp, pvpOutcome }) {
  const all = new Map();
  const err = (status, code, message, reason) => ({ status, body: { error: Object.assign({ code }, reason ? { reason } : {}, { message }) } });
  const bad = (reason, message) => err(400, "bad-request", message || "malformed " + reason, reason);
  const target = (bestOf) => (bestOf + 1) / 2;
  const isPerson = (c) => c.kind === "person";

  /* T10: a match decided by its games, or at the end by who is ahead (level: zero for both). */
  function decide(t, m, final) {
    const wa = m.wins.filter((w) => w === m.a).length, wb = m.wins.filter((w) => w === m.b).length;
    if (wa >= target(t.bestOf)) m.result = { winner: m.a };
    else if (wb >= target(t.bestOf)) m.result = { winner: m.b };
    else if (final) m.result = { winner: wa > wb ? m.a : wb > wa ? m.b : null };
  }
  /* A finished game enters the table at the next read; past the end time the tournament ends (T11). */
  function refresh(t) {
    if (t.state !== "running") return;
    for (const m of t.matches) {
      const l = m.live;
      if (!l) continue;
      if (l.kind === "game") {
        const w = botWinner(l.id);
        if (w === undefined) { m.live = null; continue; }
        if (w === null) continue;
        const person = isPerson(t.contestants[m.a]) ? m.a : m.b;
        m.wins.push(w === "human" ? person : person === m.a ? m.b : m.a);
        m.live = null; decide(t, m, false);
      } else if (l.kind === "pvp") {
        const o = pvpOutcome(l.id);
        if (o.state === "gone" || o.state === "expired") { m.live = null; continue; }
        if (o.state !== "over") continue;
        const other = l.by === m.a ? m.b : m.a;
        if (o.winner) m.wins.push(o.winner === "host" ? l.by : other);
        m.live = null; decide(t, m, false);
      }
    }
    if (now() >= t.endsAt && !t.matches.some((m) => m.live)) {
      for (const m of t.matches) if (!m.result) decide(t, m, true);
      t.state = "ended"; t.endedAt = Math.max(now(), t.endsAt);
    }
  }
  function table(t) {
    if (t.state === "open" || (t.state === "cancelled" && !t.matches.length)) return [];
    const rows = t.contestants.map((c) => {
      const mine = t.matches.filter((m) => m.a === c.no || m.b === c.no);
      return { no: c.no, points: mine.filter((m) => m.result && m.result.winner === c.no).length, played: mine.filter((m) => m.result).length, left: mine.filter((m) => !m.result).length };
    });
    for (const r of rows) r.place = 1 + rows.filter((x) => x.points > r.points).length;
    return rows.sort((x, y) => x.place - y.place || x.no - y.no).map((r) => ({ no: r.no, place: r.place, points: r.points, played: r.played, left: r.left }));
  }
  function you(t, user) {
    if (!user) return null;
    const c = t.contestants.find((x) => isPerson(x) && x.username === user);
    const creator = t.creator === user;
    return creator || c ? { creator, no: c ? c.no : null } : null;
  }
  function view(t, user) {
    return {
      id: t.id, title: t.title, state: t.state, now: iso(now()), createdAt: iso(t.createdAt), startedAt: iso(t.startedAt), endsAt: iso(t.endsAt), endedAt: iso(t.endedAt),
      hours: t.hours, size: t.size, bestOf: t.bestOf,
      contestants: t.contestants.map((c) => ({ no: c.no, kind: c.kind, name: c.kind === "bot" || c.deleted ? null : c.name, level: c.kind === "bot" ? c.level : null, deleted: !!c.deleted })),
      table: table(t),
      matches: t.matches.map((m) => ({ no: m.no, a: m.a, b: m.b, wins: m.wins.slice(), score: [m.wins.filter((w) => w === m.a).length, m.wins.filter((w) => w === m.b).length],
        result: m.result, live: m.live ? { kind: m.live.kind, by: m.live.by, waiting: m.live.kind === "pvp" ? pvpOutcome(m.live.id).state === "waiting" : false } : null })),
      you: you(t, user)
    };
  }
  function summary(t, user) {
    const v = view(t, user), row = v.you && v.you.no !== null && t.state !== "open" ? v.table.find((r) => r.no === v.you.no) : null;
    return { id: t.id, title: t.title, state: t.state, createdAt: v.createdAt, startedAt: v.startedAt, endsAt: v.endsAt, endedAt: v.endedAt,
      contestants: t.contestants.length, you: v.you, place: row ? row.place : null, points: row ? row.points : null,
      // #442: the names of the opponents who opened a match with this user's contestant and wait
      waiting: t.state === "running" && v.you && v.you.no !== null ? v.matches.filter((m) => !m.result && m.live && m.live.waiting && m.live.by !== v.you.no && (m.a === v.you.no || m.b === v.you.no))
        .map((m) => v.contestants[m.live.by]).filter((c) => c && c.name).map((c) => c.name) : [] };
  }
  function addPerson(t, username, name) {
    if (t.contestants.some((c) => isPerson(c) && c.username === username)) return null;
    if (t.state !== "open") return err(409, "sign-up-closed", "the sign-up is closed");
    if (t.contestants.length >= MAX_PEOPLE) return err(409, "tournament-full", "the tournament has 16 contestants");
    // People come before the bots (the creator first when they play): renumber.
    const people = t.contestants.filter(isPerson), bots = t.contestants.filter((c) => !isPerson(c));
    people.push({ kind: "person", username, name, deleted: false });
    t.contestants = people.concat(bots).map((c, i) => Object.assign(c, { no: i }));
    return null;
  }
  function start(t) {
    t.state = "running"; t.startedAt = now(); t.endsAt = now() + t.hours * HOUR;
    let no = 0;
    for (let a = 0; a < t.contestants.length; a++) for (let b = a + 1; b < t.contestants.length; b++) {
      const m = { no: no++, a, b, first: (a + b) % 2, wins: [], result: null, live: null };
      // Bot against bot: decided by the mock at once (the lower number wins every game).
      if (!isPerson(t.contestants[a]) && !isPerson(t.contestants[b])) { while (!m.result) { m.wins.push(a); decide(t, m, false); } }
      t.matches.push(m);
    }
  }

  function create(b, user) {
    if (!b || typeof b !== "object") return bad("hours", "expected a NewTournament");
    let title = null;
    if (b.title !== undefined && b.title !== null) {
      if (typeof b.title !== "string") return bad("title");
      const tt = b.title.trim();
      if (tt && ([...tt].length > 40 || !/^[\p{L}\p{M}\p{N} _.'-]+$/u.test(tt) || tt.includes("  "))) return bad("title", "the title is at most 40 letters, digits, spaces or - _ . '");
      title = tt || null;
    }
    const size = sizes.find((z) => z.id === (b.size ?? "10x8"));
    if (!size) return bad("size", "unknown size");
    const bestOf = b.bestOf ?? 1;
    if (![1, 3, 5].includes(bestOf)) return bad("bestOf", "bestOf is 1, 3 or 5");
    if (!Number.isInteger(b.hours) || b.hours < 1 || b.hours > 720) return bad("hours", "hours is a whole number from 1 to 720");
    const bots = b.bots ?? [];
    if (!Array.isArray(bots) || bots.length > MAX_BOTS || !bots.every((id) => levels.some((l) => l.id === id))) return bad("bots", "0 to 8 public level ids");
    if (b.play !== undefined && typeof b.play !== "boolean") return bad("play", "play is true or false");
    const play = b.play === true;
    let name = null;
    if (play) { name = nickname(b.name); if (!name) return bad("nickname", "the name is 1–20 letters, digits, spaces or - _ . '"); }
    if ((play ? 1 : 0) + bots.length > MAX_PEOPLE) return bad("bots", "at most 16 contestants in all");
    if ([...all.values()].filter((t) => t.creator === user && (t.state === "open" || t.state === "running")).length >= MAX_OPEN) return err(409, "too-many-tournaments", "5 tournaments not ended");
    const t = { id: randomBytes(16).toString("hex"), title, createdAt: now(), creator: user, size, bestOf, hours: b.hours, contestants: [], state: "open",
      startedAt: null, endsAt: null, endedAt: null, matches: [] };
    if (play) t.contestants.push({ kind: "person", username: user, name, deleted: false });
    for (const id of bots) t.contestants.push({ kind: "bot", level: id });
    t.contestants.forEach((c, i) => { c.no = i; });
    all.set(t.id, t);
    return { status: 201, body: view(t, user) };
  }

  /* `play` by person `user` on match `no` (docs/api.md "Playing a match"). */
  function play(t, no, user) {
    refresh(t);
    const m = t.matches.find((x) => x.no === no);
    if (!m) return err(404, "not-found", "no such match");
    const ca = t.contestants[m.a], cb = t.contestants[m.b];
    const meC = [ca, cb].find((c) => isPerson(c) && !c.deleted && c.username === user);
    if (!meC) return err(403, "not-your-match", "not one of this match's people");
    if (t.state !== "running" || now() >= t.endsAt || m.result) return err(409, "match-closed", "the match is closed");
    const other = meC === ca ? cb : ca;
    const index = m.wins.length, starter = (m.first + index) % 2 === 0 ? m.a : m.b;
    if (!isPerson(other)) {
      if (!m.live) m.live = { kind: "game", id: startBotGame({ size: t.size, level: other.level, humanFirst: starter === meC.no, tournament: { id: t.id, match: m.no } }), by: meC.no };
      return { status: 200, body: { tournament: view(t, user), game: { kind: "game", id: m.live.id } } };
    }
    if (!m.live) {
      const g = openPvp({ size: t.size, nickname: meC.name, tournament: { id: t.id, match: m.no } });
      m.live = { kind: "pvp", id: g.id, by: meC.no, tokens: { [meC.no]: g.token } };
    } else if (!m.live.tokens[meC.no]) {
      m.live.tokens[meC.no] = joinPvp(m.live.id, meC.name);
    }
    return { status: 200, body: { tournament: view(t, user), game: { kind: "pvp", id: m.live.id, seatToken: m.live.tokens[meC.no] } } };
  }

  /* One request to an /api/v1/tournaments… path (the session's username or null); null for another path. */
  function handle(method, path, b, user) {
    if (path !== "/api/v1/tournaments" && !path.startsWith("/api/v1/tournaments/")) return null;
    if (path === "/api/v1/tournaments") {
      if (!user) return err(401, "unauthorized", "no valid session");
      if (method === "GET") {
        const list = [...all.values()].filter((t) => t.creator === user || t.contestants.some((c) => isPerson(c) && c.username === user));
        list.forEach(refresh);
        list.sort((x, y) => y.createdAt - x.createdAt);
        return { status: 200, body: { tournaments: list.map((t) => summary(t, user)) } };
      }
      if (method === "POST") return create(b, user);
      return err(404, "not-found", "unknown API path");
    }
    const m = path.match(/^\/api\/v1\/tournaments\/([^/]+)(?:\/(join|start)|\/matches\/(\d+)\/play)?$/);
    if (!m) return err(404, "not-found", "unknown API path");
    const t = all.get(m[1]);
    if (method === "GET" && !m[2] && m[3] === undefined) {
      if (!t) return err(404, "not-found", "no such tournament");
      refresh(t);
      return { status: 200, body: view(t, user) };
    }
    if (method !== "POST" || (!m[2] && m[3] === undefined)) return err(404, "not-found", "unknown API path");
    if (!user) return err(401, "unauthorized", "no valid session");
    if (!t) return err(404, "not-found", "no such tournament");
    refresh(t);
    if (m[2] === "join") {
      const name = nickname(b && b.name);
      if (!name) return bad("nickname", "the name is 1–20 letters, digits, spaces or - _ . '");
      const e = addPerson(t, user, name);
      return e || { status: 200, body: view(t, user) };
    }
    if (m[2] === "start") {
      if (t.creator !== user) return err(403, "not-creator", "only the creator starts it");
      if (t.state !== "open") return err(409, "sign-up-closed", "the sign-up is closed");
      if (t.contestants.length < 2) return err(409, "too-few-contestants", "at least 2 contestants");
      start(t);
      return { status: 200, body: view(t, user) };
    }
    return play(t, Number(m[3]), user);
  }

  /* The mock-only hooks (see the header). */
  function hook(path, b) {
    const m = path.match(/^\/__mock\/tournament\/([^/]+)\/(join|play|end)$/);
    if (!m) return null;
    const t = all.get(m[1]);
    if (!t) return err(404, "not-found", "no such tournament");
    const user = b && typeof b.account === "string" ? b.account : null;
    if (m[2] === "join") {
      const name = nickname(b && b.name);
      if (!user || !name) return bad("nickname", "account and name");
      const e = addPerson(t, user, name);
      return e || { status: 200, body: view(t, null) };
    }
    if (m[2] === "play") {
      const r = play(t, Number(b && b.match), user);
      return r.status === 200 ? { status: 200, body: { game: r.body.game } } : r;
    }
    if (t.state === "running") { t.endsAt = now(); refresh(t); }
    return { status: 200, body: view(t, null) };
  }

  /* T13: a deleted account keeps its results as "deleted account"; before the start the sign-up goes;
   * a creator deleted before the start cancels the tournament. */
  function forget(u) {
    for (const t of all.values()) {
      if (t.state === "open") {
        if (t.creator === u) { t.state = "cancelled"; t.creator = null; t.endedAt = now(); }
        t.contestants = t.contestants.filter((c) => !(isPerson(c) && c.username === u)).map((c, i) => Object.assign(c, { no: i }));
        continue;
      }
      if (t.creator === u) t.creator = null;
      for (const c of t.contestants) if (isPerson(c) && c.username === u) Object.assign(c, { username: null, name: null, deleted: true });
    }
  }

  return { handle, hook, forget };
}
