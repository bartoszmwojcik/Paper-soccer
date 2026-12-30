// mock-admin.mjs — the admin endpoints of test/web/mock-server.mjs (spec
// .ai/specs/2026-12-07-admin-view.md, "Admin endpoints"): a canned history of
// games, series, bot matches, bot series and person-vs-person games (kind `pvp`,
// spec 2026-12-24-person-vs-person, H-PvP3–H-PvP5) built once at start with the mock's
// own small rules model, so every pass in it is one the server could have sent.
//
// DEV / TEST TOOL ONLY. The history is canned: games played on the mock are not
// added to it. The shapes are the spec's EntryList, EntryDetail and Stats; the
// browser id of an entry is kept off the wire (H4: never in the list). Every
// entry has `account` (E54, H9): null, except one canned game of "ola"; one pvp game carries
// `tournament` {id, match} (E66, #436), the others no such field; a pvp
// entry also has `guestAccount` (H14): null, except the canned game Ben O'Neil
// joined as "ben".
//
//   createAdmin({ newGame, applyPass, legal, seeded, sizes, now }) → { list(query), detail(kind, id), stats(query) }
// Each returns { status, body } (400 for a malformed query, 404 for an unknown entry).

const KINDS = ["game", "series", "match", "match-series", "pvp"];
const STATES = ["on", "over", "abandoned"];
const MIN = 60000;
const iso = (ms) => new Date(ms).toISOString();

/* ---------- Entry shapes, shared with the own-history endpoints of mock-server.mjs (E54) ---------- */
const hidden = (o, k, v) => Object.defineProperty(o, k, { value: v, enumerable: false });
const movesOf = (passes) => (passes.length ? passes[passes.length - 1].move + 1 : 0);
const lastAt = (startedAt, passes) => (passes.length ? iso(Date.parse(startedAt) + passes.length * 4100 + 123) : null);
/** A game against a bot as an EntryDetail. `o`: {startedAt, state?, admin?, browser?, series?, account?}; `account`
 * is the username of an own-history entry (spec 2026-12-25-own-game-history, H2), else null. */
export function gameEntry(g, o) {
  const passes = g.passes.map((p) => ({ from: p.from, to: p.to, by: p.by, move: p.move, bounce: p.bounce }));
  const e = {
    kind: "game", id: g.id, startedAt: o.startedAt, lastMoveAt: o.lastMoveAt !== undefined ? o.lastMoveAt : lastAt(o.startedAt, passes), size: g.size, level: g.level, bots: null,
    starter: g.human === 0 ? "human" : "bot", state: g.result ? "over" : o.state || "abandoned", result: g.result,
    winner: g.result ? g.result.winner : null, moves: movesOf(passes), bestOf: null, score: null, games: 1, admin: !!o.admin, account: o.account || null,
    human: g.human === 0 ? "first" : "second", passes, series: o.series || null
  };
  return hidden(e, "browser", o.browser || null);
}
/** A person-vs-person game as an EntryDetail: passes by seat; `players` is [first, second] by nickname, or
 * [host, null] while waiting. `o`: {id, size, startedAt, lastMoveAt?, result, state, host, guest, hostSeat, admin?,
 * account?, guestAccount?, you?, browser?, guestBrowser?}. `account` and `guestAccount` are the host's and the guest's
 * own-history marks (spec 2026-12-25-own-game-history, H14), else null; `you` ("first" | "second", the reading
 * account's seat, H16) is set only on an own-history entry. */
export function pvpDetail(gamePasses, o) {
  const passes = gamePasses.map((p) => ({ from: p.from, to: p.to, by: p.by, move: p.move, bounce: p.bounce }));
  const joined = o.guest !== null;
  const nick = (seat) => (!joined ? null : seat === o.hostSeat ? o.host : o.guest);
  const result = o.result || null;
  const e = {
    kind: "pvp", id: o.id, startedAt: o.startedAt, lastMoveAt: o.lastMoveAt !== undefined ? o.lastMoveAt : lastAt(o.startedAt, passes), size: o.size, level: null, bots: null,
    players: joined ? [nick("first"), nick("second")] : [o.host, null], starter: nick("first"),
    state: result ? "over" : o.state, result, winner: result && result.winner ? nick(result.winner) : null,
    moves: movesOf(passes), bestOf: null, score: null, games: 1, admin: !!o.admin, account: o.account || null, guestAccount: o.guestAccount || null,
    host: o.host, guest: o.guest, hostSeat: joined ? o.hostSeat : null, joinedAt: joined ? o.joinedAt || iso(Date.parse(o.startedAt) + 30000) : null, passes
  };
  if (o.you) e.you = o.you;
  hidden(e, "guestBrowser", o.guestBrowser || null);
  return hidden(e, "browser", o.browser || null);
}
const DETAIL_ONLY = ["human", "passes", "series", "items", "first", "second", "seed", "opening", "host", "guest", "hostSeat", "joinedAt"];
/** An EntryDetail as an EntryList item: no passes, no items, the size by its id. */
export function listItem(e) {
  const o = {};
  for (const [k, v] of Object.entries(e)) if (!DETAIL_ONLY.includes(k)) o[k] = v;
  o.size = e.size.id;
  o.players = e.players || null;
  return o;
}

export function createAdmin({ newGame, applyPass, legal, seeded, sizes, now }) {
  const r = seeded(20261207);
  const hex = (n) => Array.from({ length: n }, () => Math.floor(r() * 16).toString(16)).join("");
  const BROWSERS = [hex(32), hex(32), hex(32), hex(32), hex(32)];
  const ADMIN_BROWSER = hex(32);
  const big = sizes.find((z) => z.id === "10x8"), small = sizes.find((z) => z.id === "8x8");
  const LEVELS = ["ab2", "ab4", "ab-retreat4", "search-access", "search-learned-mlp"];

  /* Random legal passes until a result, or at most `max` passes. The first
   * `opening` passes of a bot-series match are marked as its random opening. */
  function play(g, max, opening) {
    while (!g.result && g.passes.length < max) {
      const opts = legal(g);
      applyPass(g, opts[Math.floor(r() * opts.length)]);
      if (g.passes.length <= (opening || 0)) g.passes[g.passes.length - 1].opening = true;
    }
    return g;
  }
  function matchEntry(g, o) {
    const passes = g.passes.map((p) => Object.assign({ from: p.from, to: p.to, by: p.by, move: p.move, bounce: p.bounce }, p.opening ? { opening: true } : {}));
    const e = {
      kind: "match", id: g.id, startedAt: o.startedAt, lastMoveAt: lastAt(o.startedAt, passes), size: g.size, level: null, bots: [o.first, o.second],
      starter: o.first, state: g.result ? "over" : o.state || "abandoned", result: g.result,
      winner: g.result ? (g.result.winner === "first" ? o.first : o.second) : null, moves: movesOf(passes), bestOf: null, score: null, games: 1,
      admin: !!o.admin, account: null, first: o.first, second: o.second, seed: o.seed, opening: o.opening || 0, passes, series: o.series || null
    };
    return hidden(e, "browser", o.browser || null);
  }
  /* A PvP game of the canned history (see pvpDetail). */
  const pvpEntry = (g, o) => pvpDetail(g.passes, Object.assign({ id: hex(32), size: g.size }, o, { result: o.result || g.result }));
  const later = (a, b) => (a && (!b || a > b) ? a : b);
  const activity = (e) => e.lastMoveAt || e.startedAt;

  function seriesEntry(id, o) {
    const items = [], score = { human: 0, bot: 0 }, target = (o.bestOf + 1) / 2;
    let t = Date.parse(o.startedAt);
    for (let i = 0; i < o.bestOf && score.human < target && score.bot < target; i++) {
      const human = (i % 2 === 0) === o.humanFirst ? "human" : "bot";
      const g = play(newGame(o.size, o.level, human), o.cut && i === o.cut.game ? o.cut.passes : 400);
      const it = gameEntry(g, { startedAt: iso(t), admin: o.admin, browser: o.browser, state: o.state, series: { id, index: i }, account: o.account });
      items.push(it);
      if (!g.result) break;
      score[g.result.winner]++;
      t = Date.parse(activity(it)) + 20000;
    }
    const w = score.human >= target ? "human" : score.bot >= target ? "bot" : null;
    const e = {
      kind: "series", id, startedAt: o.startedAt, lastMoveAt: items.map((x) => x.lastMoveAt).reduce(later, null), size: o.size, level: o.level, bots: null,
      starter: items[0].starter, state: w ? "over" : items[items.length - 1].state === "over" ? o.state || "abandoned" : items[items.length - 1].state,
      result: null, winner: w, moves: items.reduce((n, x) => n + x.moves, 0), bestOf: o.bestOf, score, games: items.length, admin: !!o.admin, account: o.account || null, items
    };
    return hidden(e, "browser", o.browser || null);
  }
  function matchSeriesEntry(id, o) {
    const items = [], score = [0, 0], target = (o.bestOf + 1) / 2;
    let t = Date.parse(o.startedAt);
    for (let i = 0; i < o.bestOf && score[0] < target && score[1] < target; i++) {
      const f = i % 2 === 0 ? o.firstBot : 1 - o.firstBot;
      const g = Object.assign(newGame(o.size, null, "bot"), { match: true, human: -1 });
      play(g, 400, 4);
      const it = matchEntry(g, { startedAt: iso(t), admin: o.admin, browser: o.browser, first: o.bots[f], second: o.bots[1 - f], seed: o.seed + i, opening: 4, series: { id, index: i } });
      items.push(it);
      if (!g.result) break;
      score[o.bots.indexOf(it.winner)]++;
      t = Date.parse(activity(it)) + 20000;
    }
    const w = score[0] >= target ? 0 : score[1] >= target ? 1 : null;
    const e = {
      kind: "match-series", id, startedAt: o.startedAt, lastMoveAt: items.map((x) => x.lastMoveAt).reduce(later, null), size: o.size, level: null, bots: o.bots,
      starter: o.bots[o.firstBot], state: w !== null ? "over" : "abandoned", result: null, winner: w === null ? null : o.bots[w],
      moves: items.reduce((n, x) => n + x.moves, 0), bestOf: o.bestOf, score, games: items.length, admin: !!o.admin, account: null, items
    };
    return hidden(e, "browser", o.browser || null);
  }

  /* ---------- The canned history ---------- */
  const top = [];
  const ago = (min) => iso(now - min * MIN + 123);
  const single = (size, level, first, o, max) => { const g = play(newGame(size, level, first), max || 400); if (o.resign) g.result = { kind: "resign", by: "human", winner: "bot", rule: null }; return gameEntry(g, o); };
  top.push(single(big, "ab2", "human", { startedAt: ago(12), browser: BROWSERS[0], state: "on" }, 14));                 // still on
  top.push(single(big, "search-access", "bot", { startedAt: ago(20), browser: BROWSERS[1], account: "ola" }));        // in the own history of "ola" (E54, H9)
  top.push(single(small, "ab4", "human", { startedAt: ago(33), browser: BROWSERS[2], resign: true }, 9));                 // resigned
  top.push(single(big, "ab2", "human", { startedAt: ago(41), admin: true, browser: ADMIN_BROWSER }));                    // the admin's own
  top.push(single(big, "ab-retreat4", "bot", { startedAt: ago(300), browser: null, state: "abandoned" }, 8));             // abandoned, no browser id
  top.push(seriesEntry(hex(16), { startedAt: ago(55), size: big, level: "ab4", bestOf: 3, humanFirst: true, browser: BROWSERS[0] }));
  top.push(seriesEntry(hex(16), { startedAt: ago(25), size: small, level: "ab2", bestOf: 5, humanFirst: false, browser: BROWSERS[3], state: "on", cut: { game: 1, passes: 10 } }));
  const m = Object.assign(newGame(small, null, "bot"), { match: true, human: -1 });
  play(m, 400);
  top.push(matchEntry(m, { startedAt: ago(70), admin: true, browser: ADMIN_BROWSER, first: "ab-trap:4", second: "ab:3", seed: 7 }));
  top.push(matchSeriesEntry(hex(16), { startedAt: ago(90), size: small, bots: ["ab-trap:4", "ab:3"], bestOf: 3, firstBot: 1, seed: 42, admin: true, browser: ADMIN_BROWSER }));
  // Person vs person (E52): a decided game, a resignation, a timeout, an expired invite, one on (the admin joined it) and one abandoned.
  const duel = (size, max) => play(Object.assign(newGame(size, null, "bot"), { match: true, human: -1 }), max);
  top.push(pvpEntry(duel(big, 400), { startedAt: ago(15), host: "Ala", guest: "Ola", hostSeat: "second", browser: BROWSERS[0], guestBrowser: BROWSERS[4] }));
  top.push(pvpEntry(duel(small, 12), { startedAt: ago(28), host: "Zażółć", guest: "Ben O'Neil", hostSeat: "first", browser: BROWSERS[1], guestBrowser: BROWSERS[2], guestAccount: "ben",
    result: { kind: "resign", by: "second", winner: "first", rule: null } }));
  top.push(pvpEntry(duel(big, 7), { startedAt: ago(48), host: "Ola", guest: "Ala", hostSeat: "first", browser: BROWSERS[4], guestBrowser: BROWSERS[0],
    result: { kind: "timeout", by: "second", winner: "first", rule: null } }));
  // E66 (#436): a tournament game carries the tournament's {id, match}; every other canned entry has no such field (an older file).
  top[top.length - 1].tournament = { id: "7c0e9d3a5b2d4c609f3c1a7e5b2d4c60", match: 2 };
  top.push(pvpEntry(duel(big, 0), { startedAt: ago(140), host: "Łucja", guest: null, browser: BROWSERS[3],
    result: { kind: "invite-expired", by: null, winner: null, rule: null } }));
  top.push(pvpEntry(duel(small, 8), { startedAt: ago(6), host: "Ala", guest: "Admin", hostSeat: "first", browser: BROWSERS[0], guestBrowser: ADMIN_BROWSER, admin: true, state: "on" }));
  // #408: the host's account was deleted: the server's neutral nickname, no browser id
  top.push(pvpEntry(duel(small, 10), { startedAt: ago(400), host: "(deleted account)", guest: "Ola", hostSeat: "second", browser: null, guestBrowser: null, state: "abandoned" }));
  // Filler: finished single games spread over five days, so the list pages (100 at a time) and the charts have something to show.
  for (let i = 0; i < 120; i++) {
    top.push(single(i % 3 ? small : big, LEVELS[i % LEVELS.length], i % 2 ? "bot" : "human", { startedAt: ago(130 + i * 57), browser: i % 7 ? BROWSERS[i % BROWSERS.length] : null, resign: i % 11 === 0 }, i % 11 === 0 ? 6 : 400));
  }
  const byKey = new Map();
  for (const e of top) { byKey.set(e.kind + "/" + e.id, e); for (const it of e.items || []) byKey.set(it.kind + "/" + it.id, it); }

  /* ---------- Queries ---------- */
  const bad = (message) => ({ status: 400, body: { error: { code: "bad-request", message } } });
  const flag = (q, name) => { const v = q.get(name); return v === null ? { ok: true, on: false } : v === "1" || v === "0" ? { ok: true, on: v === "1" } : { ok: false }; };
  const nat = (v, def) => (v === null ? def : /^\d+$/.test(v) ? Number(v) : NaN);

  function list(q) {
    const kind = q.get("kind"), state = q.get("state"), hide = flag(q, "hideAdmin");
    const offset = nat(q.get("offset"), 0), limit = nat(q.get("limit"), 100);
    if (kind !== null && !KINDS.includes(kind)) return bad("kind must be game, series, match, match-series or pvp");
    if (state !== null && !STATES.includes(state)) return bad("state must be on, over or abandoned");
    if (!hide.ok) return bad("hideAdmin must be 1");
    if (!Number.isSafeInteger(offset) || !Number.isSafeInteger(limit) || limit < 1 || limit > 500) return bad("offset and limit are whole numbers, limit 1–500");
    const all = top.filter((e) => (kind === null || e.kind === kind) && (state === null || e.state === state) && !(hide.on && e.admin))
      .sort((a, b) => (a.startedAt < b.startedAt ? 1 : a.startedAt > b.startedAt ? -1 : a.id < b.id ? -1 : a.id > b.id ? 1 : 0));
    return { status: 200, body: { total: all.length, entries: all.slice(offset, offset + limit).map(listItem) } };
  }

  function detail(kind, id) {
    const e = KINDS.includes(kind) && byKey.get(kind + "/" + id);
    if (!e) return { status: 404, body: { error: { code: "not-found", message: "no such entry" } } };
    return { status: 200, body: e };
  }

  function stats(q) {
    const hide = flag(q, "hideAdmin");
    if (!hide.ok) return bad("hideAdmin must be 1");
    const counted = top.filter((e) => !(hide.on && e.admin));
    const games = [], matches = [], series = [], mseries = [], pvp = [];
    for (const e of counted) {
      if (e.kind === "game") games.push(e);
      else if (e.kind === "pvp") pvp.push(e);
      else if (e.kind === "match") matches.push(e);
      else if (e.kind === "series") { series.push(e); games.push(...e.items); }
      else { mseries.push(e); matches.push(...e.items); }
    }
    const byLevel = new Map();
    for (const g of games) byLevel.set(g.level, (byLevel.get(g.level) || 0) + 1);
    const endings = { humanWon: 0, botWon: 0, resign: 0, stuck: 0, unfinished: 0, abandoned: 0 };
    for (const g of games) {
      if (g.state === "on") endings.unfinished++;
      else if (g.state === "abandoned") endings.abandoned++;
      else if (g.result.kind === "resign") endings.resign++;
      else if (g.result.kind === "stuck") endings.stuck++;
      else endings[g.result.winner === "human" ? "humanWon" : "botWon"]++;
    }
    const mean = (xs) => (xs.length ? Math.round((xs.reduce((n, x) => n + x.moves, 0) / xs.length) * 10) / 10 : null);
    const pvpEndings = { won: 0, resign: 0, timeout: 0, inviteExpired: 0, unfinished: 0, abandoned: 0 };
    for (const e of pvp) {
      if (e.state === "on") pvpEndings.unfinished++;
      else if (e.state === "abandoned") pvpEndings.abandoned++;
      else if (e.result.kind === "resign") pvpEndings.resign++;
      else if (e.result.kind === "timeout") pvpEndings.timeout++;
      else if (e.result.kind === "invite-expired") pvpEndings.inviteExpired++;
      else pvpEndings.won++;
    }
    const started = games.concat(matches, pvp).map((e) => Date.parse(e.startedAt));
    const H = Math.floor(now / 3600000) * 3600000;
    const perHour = [];
    for (let h = H - 47 * 3600000; h <= H; h += 3600000) perHour.push({ hour: iso(h).slice(0, 16) + "Z", games: started.filter((s) => s >= h && s < h + 3600000).length });
    const perDay = [];
    if (started.length) {
      const D = 86400000, today = Math.floor(now / D) * D;
      for (let d = Math.floor(Math.min(...started) / D) * D; d <= today; d += D) perDay.push({ day: iso(d).slice(0, 10), games: started.filter((s) => s >= d && s < d + D).length });
    }
    const browsers = new Set(counted.concat(games, matches).map((e) => e.browser).concat(pvp.map((e) => e.guestBrowser)).filter(Boolean)).size;
    return {
      status: 200, body: {
        generatedAt: iso(Date.now()), abandonAfterMinutes: 60,
        totals: { games: games.length, series: series.length, matches: matches.length, matchSeries: mseries.length, pvp: pvp.length },
        byKind: { single: games.filter((g) => !g.series).length, inSeries: games.filter((g) => g.series).length, match: matches.length, pvp: pvp.length },
        byLevel: [...byLevel].map(([level, n]) => ({ level, games: n })).sort((a, b) => b.games - a.games || (a.level < b.level ? -1 : 1)),
        endings, pvpEndings,
        averageMoves: { game: mean(games.filter((g) => g.state === "over")), match: mean(matches.filter((x) => x.state === "over")),
          pvp: mean(pvp.filter((x) => x.state === "over" && x.result.kind !== "invite-expired")) },
        perHour, perDay, browsers
      }
    };
  }
  return { list, detail, stats, browsers: BROWSERS.concat(ADMIN_BROWSER) };
}
