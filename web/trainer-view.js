/* trainer-view.js — the trainer's screen parts, shared by the game page (app.js: a training game
 * and the review of an own game) and the admin view (admin.js: the review of any saved entry,
 * issue #407). Spec .ai/specs/2026-12-26-training-mode.md › UI/UX, .ai/specs/capabilities/training-review.md.
 *
 * The analysis runs in the browser (web/trainer.js and its Worker), loaded with import() only
 * when a trainer opens. It only advises: nothing it says reaches a game or the server. This
 * module reads the trainer's display state (trainer.js › API) and draws it: verdict pills for
 * the move list, the evaluation bar, the verdict badge on the board, the progress, the proven
 * result, the trainer's proposal and (a training game) the better move and the last-move box.
 *
 *   const tv = createTrainerView(host)
 *
 * The page owns its screens, its replay and its board; the host tells the view about them:
 *   t()           the page's strings (strings.js › STR[lang])
 *   active()      the trainer's parts may show on the screen now (a board screen)
 *   reviewing()   the screen is a review (a replay the trainer's proposal can stand in)
 *   playing()     the screen is the live training game
 *   rp()          the replay cursor (replay.js), or null
 *   shownCount()  the number of passes the live board shows (no replay)
 *   startBall()   the ball before any pass
 *   flip()        the board is turned
 *   canPass()     the player may pass now (a training game)
 *   busy()        a request is out or the bot's passes are drawn
 *   game()        the live game (a training game), or null
 *   render()      redraw the whole screen
 *   renderMoves() redraw the move list (the pills)
 *   stopReplay()  stop the replay's auto-play
 *   whose()       optional: the name of the side the bar follows, when the viewer is not a player
 *
 * The elements have the same ids on both pages: board, eval, eval-fill, eval-pct, eval-rung,
 * trainer-bar, trainer-status, trainer-proof, btn-proposal, proposal-note, trainer-last.
 */
import * as Board from "./board.js";

const ARROWS = { "0,-1": "↑", "1,-1": "↗", "1,0": "→", "1,1": "↘", "0,1": "↓", "-1,1": "↙", "-1,0": "←", "-1,-1": "↖" };
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;" })[c]);
const pct = (x) => Math.round(Math.max(0, Math.min(1, x)) * 100);
const seatName = (seat) => (seat === 0 ? "first" : "second");
function dir(flip, from, to) {
  const k = flip ? -1 : 1;
  return (k * (to.x - from.x)) + "," + (k * (to.y - from.y));
}

/* The trainer is usable here: the server serves the browser engine (Config `engine`) and the
 * browser has WebAssembly. */
export const engineOk = (config) => !!(config && config.engine === true) && typeof WebAssembly === "object";
/* The size name as on the wire ("10x8"). */
export const sizeName = (z) => (z && typeof z === "object" ? z.id || z.length + "x" + z.width : String(z || ""));
/* The game ended on the board (a goal or a stuck ball), not by a resignation or on time:
 * the last move is complete even when its last pass bounced (trainer.js › moveBoundaries). */
export const boardOver = (r) => !!r && r.kind !== "resign" && r.kind !== "timeout" && r.kind !== "invite-expired";

let trainerMod = null;
const trainerCache = new Map();      // finished rungs, shared by the trainers of this page (trainer.js › cache)

export function createTrainerView(host) {
  const t = () => host.t();
  const tr = { key: null, t: null, gen: 0, failed: false, mode: null, seat: 0, passes: [], n: -1, over: false, unsub: null, timer: null, isHuman: null, kept: null };

  /* ---------- Opening and closing ---------- */
  /* Opens, feeds or closes the trainer to match the screen's want `w` (or null): {key, mode,
   * size, passes, over, seat, isHuman}. A pass that bounces or a new move only feeds it
   * (nothing is cancelled); a takeback goes through takeback(). */
  function sync(w) {
    if (!w) { close(); return; }
    if (tr.key !== w.key) { close(); open(w); return; }
    if (w.passes.length !== tr.n || w.over !== tr.over) { tr.passes = w.passes; tr.n = w.passes.length; tr.over = w.over; if (tr.t) tr.t.setPasses(w.passes, w.over); }
  }

  async function open(w) {
    const my = ++tr.gen;
    Object.assign(tr, { key: w.key, t: null, failed: false, mode: w.mode, seat: w.seat, passes: w.passes, n: w.passes.length, over: w.over, isHuman: w.isHuman, kept: null });
    try {
      if (!trainerMod) trainerMod = await import("./trainer.js");
      if (my !== tr.gen) return;
      const tt = trainerMod.createTrainer({ size: w.size, passes: tr.passes, over: tr.over, mode: w.mode, isHuman: w.isHuman, cache: trainerCache });
      if (my !== tr.gen) { tt.close(); return; }
      tr.t = tt;
      tr.unsub = tt.subscribe(changed);
    } catch (e) {
      if (my !== tr.gen) return;
      console.error(e);
      tr.failed = true;
    }
    changed();
  }

  function close() {
    tr.gen++;
    if (tr.unsub) tr.unsub();
    if (tr.t) tr.t.close();
    clearTimeout(tr.timer);
    Object.assign(tr, { key: null, t: null, failed: false, mode: null, passes: [], n: -1, unsub: null, timer: null, isHuman: null, kept: null });
    prop.on = false; better.on = false;
  }

  /* Trainer events come in bursts: redraw its parts (not the whole screen) once. */
  function changed() {
    if (tr.timer) return;
    tr.timer = setTimeout(() => {
      tr.timer = null;
      if (!tr.key || !host.active()) return;
      host.renderMoves();
      render();
    }, 40);
  }

  const down = () => tr.failed || (!!tr.t && tr.t.status() === "unavailable");

  /* A takeback of the training game `key`: the trainer drops the removed grades (cancelling the Worker). */
  function takeback(key, passes, over) {
    if (tr.t && tr.key === key) { tr.passes = passes; tr.n = passes.length; tr.over = over; tr.t.takeback(passes, over); }
  }
  /* The player selected move k of a review: it goes to 1M first, past the device cap too (E60-S02). */
  function deepen(k) { if (tr.t && tr.mode === "review") tr.t.deepen(k); }

  /* ---------- The move list ---------- */
  /* For the move list: {graded, n: complete moves graded so far, down}. */
  function listState() {
    const graded = !!tr.key && host.active();
    return { graded, n: graded && tr.t ? tr.t.moveCount() : 0, down: graded && down() };
  }

  /* The verdict pill of complete move k: the icon tinted by depth, the rung label, the word in aria-label and title. */
  function verdictHtml(k) {
    const s = t().trainer, st = tr.t ? tr.t.move(k) : null;
    if (!st) return "";
    let icon = "·", word = s.pending, label = "", aria = s.pending, mark = "pending";
    if (st.status === "unavailable") { icon = s.icon.none; word = aria = s.unavailable; mark = "unavailable"; }
    else if (st.status === "error") { icon = s.icon.none; word = aria = s.verdict.none; mark = "none"; }
    else if (st.mark) {
      mark = st.mark; icon = s.icon[mark] || s.icon.none; word = s.verdict[mark] || s.verdict.none;
      label = s.rung[st.label] || st.label;
      aria = s.aria(word, s.depthAria[st.label] || st.label);
    }
    const running = st.running && st.mark ? " is-running" : "";
    return "<span class=\"verdict d" + st.depth + running + "\" data-k=\"" + k + "\" data-mark=\"" + mark + "\" data-label=\"" + esc(st.label || "") +
      "\" role=\"img\" aria-label=\"" + esc(aria) + "\" title=\"" + esc(aria) + "\"><span class=\"vi\" aria-hidden=\"true\">" + esc(icon) +
      "</span><span class=\"vr\" aria-hidden=\"true\">" + esc(label) + "</span></span>";
  }

  /* ---------- Positions ---------- */
  /* The position the board shows, as the trainer counts: i complete moves, and whether
   * the board stands exactly there (a replay cursor or the live board may stand mid-move). */
  function at() {
    const ends = trainerMod ? trainerMod.moveBoundaries(tr.passes, tr.over) : [0];
    // A review's proposal stands on the position before the selected move (E62).
    const rp = host.rp();
    const c = propCut >= 0 ? propCut : rp ? rp.cursor : host.shownCount();
    let i = 0;
    while (i + 1 < ends.length && ends[i + 1] <= c) i++;
    return { i, exact: ends[i] === c, ends };
  }
  /* The ball of position i. */
  function ballAt(i, ends) {
    if (i > 0) return tr.passes[ends[i] - 1].to;
    return tr.passes.length ? tr.passes[0].from : host.startBall();
  }
  /* The followed side's win chance in an Eval (docs/engine-protocol.md: `chance` is the side to move's). */
  function myChance(ev) {
    const me = seatName(tr.seat);
    if (ev.ended) return ev.winner === me ? 1 : 0;
    return ev.toMove === me ? ev.chance : 1 - ev.chance;
  }
  /* A proven position (#380, docs/engine-protocol.md › endIn): {win, n} from the followed seat, n that
   * side's own moves until the game ends (the side to move plays the odd ones); null when not proven. */
  function proofOf(ev) {
    if (!ev || ev.ended || !Number.isInteger(ev.endIn) || ev.endIn < 1 || (ev.fact !== "W" && ev.fact !== "L")) return null;
    const mine = ev.toMove === seatName(tr.seat);
    return { win: (ev.fact === "W") === mine, n: mine ? Math.ceil(ev.endIn / 2) : Math.floor(ev.endIn / 2) };
  }
  /* Its words: "Wygrana w 2 ruchach", "Przegrana w ruchu rywala", … */
  function proofText(pr) {
    const st = t().trainer;
    if (!pr) return "";
    if (pr.n === 0) return pr.win ? st.proofWinNow : st.proofLossNow;
    return pr.win ? st.proofWin(pr.n) : st.proofLoss(pr.n);
  }
  /* The arrows of a move given as the points the ball visits from `from` (screen directions). */
  function arrowsOf(from, pts, flip) {
    const s = t(), ds = [];
    let p0 = from;
    for (const p of pts) { ds.push(dir(flip, p0, p)); p0 = p; }
    return { arrows: ds.map((d) => ARROWS[d] || "·").join(""), said: ds.map((d) => s.dirs[d] || d).join(", ") };
  }

  /* ---------- The verdict badge on the board ----------
   * While the replay rests on the end of a complete move, that move's grade shows beside the
   * ball, and stays until the cursor moves on (as chess.com's game review). After a step it
   * waits for the pen to draw the stepped passes. Only while the trainer is on. */
  const stepped = { cursor: -1, at: 0, delay: 0 };
  function afterStep(cursor, delay) { Object.assign(stepped, { cursor, at: Date.now(), delay }); }
  /* The badge for the position on the board, or null. */
  function moveBadge(a) {
    const rp = host.rp();
    if (!rp || !tr.t || down()) return null;
    if (!a.exact || a.i < 1) return null;
    const st = tr.t.move(a.i - 1);
    if (!st || !st.mark) return null; // no grade yet: it shows when it arrives
    const icons = t().trainer.icon;
    if ((icons[st.mark] || icons.none) === icons.none) return null; // "—" (early, no choice, lost): no grade to show
    // The pen still drawing the step: the badge pops in after it; later, at once.
    const delay = stepped.cursor === rp.cursor ? Math.max(0, stepped.delay - (Date.now() - stepped.at)) : 0;
    return { at: ballAt(a.i, a.ends), icon: icons[st.mark], mark: st.mark, depth: st.depth, proof: st.label === "proof", seed: a.i, delay };
  }

  /* ---------- The bar, the progress, the proposal ---------- */
  /* The bar, the progress, the proposal and (a training game) the human's latest move. */
  function render() {
    const s = t(), st = s.trainer, on = !!tr.key && host.active();
    $("trainer-bar").hidden = !on;
    $("eval").hidden = !on;
    const board = $("board");
    if (!on) { const last = $("trainer-last"); if (last) last.hidden = true; Board.badge(board, null); Board.proposal(board, null); return; }
    const isDown = down(), ready = !!tr.t && tr.t.status() === "ready";
    // The progress: "Wczytuję analizę…", "Analiza 200k: 12 / 37", or "Analiza niedostępna".
    let status = st.loading;
    if (isDown) status = st.unavailable;
    else if (ready) {
      const p = tr.t.progress();
      status = p.total ? st.progress(trainerMod.rungLabel(p.rung), p.done, p.total) : "";
      if (tr.t.capped()) status += (status ? " · " : "") + (tr.t.deepening() ? st.deepening : st.capped);
    }
    const el = $("trainer-status");
    if (el.textContent !== status) el.textContent = status;
    el.dataset.state = isDown ? "unavailable" : ready ? "ready" : "loading";
    // The bar: the player's win chance in the position on the board.
    const a = at();
    // A review analyses the move on the board first, however the player got to it; with the
    // trainer's proposal asked for, the move it stands in for (E62: tr.t.look).
    const pa = proposalActive(), ba = betterActive();
    // A proposal or a better move that has lapsed (the trainer went down, a deeper rung agreed
    // with the played move) leaves the board cut, and a new one needs it cut: redraw it whole.
    if (cutWanted() !== propCut) { if (!pa) prop.on = false; if (!ba) better.on = false; host.render(); return; }
    if (ready && !isDown && tr.mode === "review") tr.t.look(pa ? pa.i : a.i ? a.i - 1 : null);
    // A green move on the board stands in for a played one (a training game's better move, a
    // review's proposal): the bar shows the position after it (#400), until then in progress (#391).
    // The live proposal of a training game keeps the position on the board.
    // A review's proposal on a position proven lost draws no move: the bar stays on the board.
    // So does one the trainer withdrew: clearly worse than the played move at the same rung (#421).
    const lostAt = (i) => { const q = tr.t && tr.t.position(i), e = q && q.eval; return !!e && e.ok !== false && !e.ended && e.fact === "L"; };
    const chk = pa && pa.mode === "review" && tr.t && !isDown ? tr.t.proposalCheck(pa.i) : null;
    const green = ba ? ba : pa && pa.mode === "review" && !lostAt(pa.i) && !(chk && chk.state === "worse") ? { k: pa.i, budget: null } : null;
    const pos = tr.t && !isDown ? (green ? tr.t.suggested(green.k, green.budget) : tr.t.position(a.i)) : null;
    const ev = pos && pos.eval && pos.eval.ok !== false ? pos.eval : null;
    const bar = $("eval");
    // A proof: "Wygrana w 2 ruchach" in the trainer bar under the board (#380).
    const proof = proofOf(ev), pEl = $("trainer-proof"), pTxt = proofText(proof);
    pEl.hidden = !proof;
    if (pEl.textContent !== pTxt) pEl.textContent = pTxt;
    if (proof) { pEl.dataset.result = proof.win ? "win" : "loss"; pEl.title = st.proofTitle; }
    if (ev) {
      const p = pct(myChance(ev)), depth = st.depthAria[pos.label] || pos.label;
      bar.dataset.depth = String(pos.depth);
      $("eval-fill").style.height = p + "%";
      $("eval-pct").textContent = st.chance(p);
      $("eval-rung").textContent = st.rung[pos.label] || pos.label;
      bar.setAttribute("aria-valuenow", String(p));
      const said = st.bar(p, depth) + (proof ? ". " + proofText(proof) : "");
      bar.setAttribute("aria-valuetext", said);
      bar.title = said;
      tr.kept = { key: tr.key, p };
    } else {
      // No result for this position yet (#391): the bar keeps the value it showed last (the
      // player's own chance, so it never flips with the side to move), marked provisional: no
      // depth tint, "…", and "analiza w toku" for a screen reader, never the old number as this
      // position's result. Neutral (50%, "—") with nothing to keep, with the trainer down, or on
      // a position the engine refused or crashed on (trainer.js › position().failed; a crash says
      // "Analiza niedostępna" as its move's pill does): those drop the kept value.
      const refused = !isDown && !!(pos && pos.failed);
      if (isDown || refused) tr.kept = null;
      const kept = tr.kept && tr.kept.key === tr.key ? tr.kept.p : null;
      const said = isDown || (refused && pos.failed === "crash") ? st.unavailable : refused ? st.verdict.none : st.pending;
      bar.dataset.depth = "0";
      $("eval-fill").style.height = (kept === null ? 50 : kept) + "%";
      $("eval-pct").textContent = kept === null ? "—" : st.chance(kept);
      $("eval-rung").textContent = isDown || refused ? "" : "…";
      bar.removeAttribute("aria-valuenow");
      bar.setAttribute("aria-valuetext", said);
      bar.title = said;
    }
    bar.setAttribute("aria-label", st.winChance);
    Board.badge(board, pa || ba ? null : moveBadge(a));
    renderProposal(pa, chk);
    renderBetter(ba);
    renderLast(ba);
  }

  /* ---------- The trainer's proposal (E62, E63; spec 2026-12-26-training-mode › Addendum) ----------
   * "Propozycja trenera" draws the trainer's best complete move — the first move of the line of
   * a position the trainer evaluates anyway — in the trainer's green pen (hollow, --pen-trainer).
   * In a review it stands in place of a played move of either side (#420: the player's own, or the
   * opponent's, a bot or a person): the board shows the position before that move, until the player
   * steps to another move; the bar stays the player's chance. There it is checked against its own
   * result (#421, trainer.js › proposalCheck): provisional until the position after it and the one
   * after the played move have a result at the same rung, and withdrawn ("no better move than the
   * played one") when it is more than 2 points worse for the mover there. In a training game it is for the
   * next move only, at the player's turn, until their first pass ("Cofnij", then ask, for a move
   * already played). It only advises: it never draws, plays or sends a pass, and nothing counts
   * or limits it (R22, N16). */
  const prop = { on: false, key: null, mode: null, i: -1, cursor: -1, n: -1 };
  let propCut = -1;                     // the board's cut (cutWanted): a review's proposal or a training game's better move, or -1

  /* Where a proposal could stand now, or null: {mode, i: the position (complete moves before it),
   * cut: its pass count, own: the move there is the player's (else the opponent's: only the texts
   * differ), ends, played: a review's played move}. */
  function proposalSpot() {
    if (!tr.t || !trainerMod || down()) return null;
    const ends = trainerMod.moveBoundaries(tr.passes, tr.over), rp = host.rp();
    if (tr.mode === "review" && host.reviewing() && rp && rp.cursor > 0) {
      // The move the selected pass belongs to: ends[k] < cursor ≤ ends[k + 1].
      let k = 0;
      while (k + 1 < ends.length && ends[k + 1] < rp.cursor) k++;
      if (k + 1 >= ends.length) return null; // an unfinished last move
      const first = tr.passes[ends[k]];
      return { mode: "review", i: k, cut: ends[k], ends, own: !!first && !!tr.isHuman && tr.isHuman(first), played: tr.passes.slice(ends[k], ends[k + 1]).map((p) => p.to) };
    }
    if (tr.mode === "game" && host.playing() && host.canPass()) {
      // The player's turn, before their first pass: the board stands on a move boundary.
      const n = host.shownCount(), i = ends.indexOf(n);
      if (n !== tr.passes.length || i < 0) return null;
      return { mode: "game", i, cut: n, ends, own: true, played: null };
    }
    return null;
  }

  /* The proposal on screen, or null: asked for, and the board still where it was asked. */
  function proposalActive() {
    if (!prop.on || !tr.key || prop.key !== tr.key) return null;
    const sp = proposalSpot();
    if (!sp || sp.mode !== prop.mode || sp.i !== prop.i || sp.cut !== prop.n) return null;
    if (sp.mode === "review" && host.rp().cursor !== prop.cursor) return null;
    return sp;
  }

  /* The board's cut now: a review's proposal (the position before the selected move), a training
   * game's better move (#385, the position before the move it stands in for), or -1. */
  function cutWanted() {
    const pa = host.rp() ? proposalActive() : null;
    if (pa && pa.mode === "review") return pa.cut;
    const ba = betterActive();
    return ba ? ba.cut : -1;
  }

  /* The board's cut for this render (after the replay and the trainer are synced): a review's
   * proposal (E62) shows the position before the selected move, so the played move is hidden
   * while the proposal stands in its place; a training game's better move (#385) cuts the live
   * board at render time. Returns the cut, or -1. */
  function syncCut() { propCut = cutWanted(); return propCut; }
  const cut = () => propCut;
  function resetCut() { propCut = -1; }

  /* The button: asks for the proposal, or removes it. */
  function toggleProposal() {
    if (proposalActive()) { prop.on = false; host.render(); return; }
    better.on = false; // the proposal stands on the live board
    const sp = proposalSpot();
    if (!sp) return;
    host.stopReplay();
    const rp = host.rp();
    Object.assign(prop, { on: true, key: tr.key, mode: sp.mode, i: sp.i, cursor: rp ? rp.cursor : -1, n: sp.cut });
    host.render();
  }

  /* The button, the green move on the board and its text equivalent; `chk` a review's check (#421). */
  function renderProposal(pa, chk) {
    const st = t().trainer, btn = $("btn-proposal"), note = $("proposal-note"), board = $("board");
    const where = (tr.mode === "review" && host.reviewing()) || (tr.mode === "game" && host.playing());
    btn.hidden = !where;
    const off = () => { note.hidden = true; note.innerHTML = ""; delete note.dataset.same; delete note.dataset.provisional; delete note.dataset.withdrawn; Board.proposal(board, null); };
    if (!where) return off();
    const sp = pa || proposalSpot();
    const pos = pa ? tr.t.position(pa.i) : null, ev = pos && pos.eval && pos.eval.ok !== false ? pos.eval : null;
    // A position proven lost for the side to move (either side's, #420) has no move worth proposing: every move loses.
    const lostAt = (i) => { const q = tr.t.position(i), e = q && q.eval; return !!e && e.ok !== false && !e.ended && e.fact === "L"; };
    const own = !sp || sp.own, lost = !!sp && lostAt(sp.i);
    // #421: a proposal clearly worse for the mover than the played move, at the same rung, is withdrawn.
    const worse = !!pa && !!chk && chk.state === "worse";
    const mv = ev && !ev.ended && !lost && !worse && Array.isArray(ev.line) && Array.isArray(ev.line[0]) && ev.line[0].length ? ev.line[0] : null;
    btn.disabled = !pa && !(sp && !lost);
    btn.setAttribute("aria-pressed", String(!!pa));
    btn.dataset.state = !pa ? "off" : !ev ? "pending" : worse ? "withdrawn" : "shown";
    btn.textContent = pa && !ev ? st.proposalPending : st.proposal;
    btn.title = lost ? (own ? st.proposalLost : st.proposalLostOpp) : own ? st.proposalTitle : st.proposalTitleOpp;
    if (!pa || !ev) return off();
    delete note.dataset.provisional;
    note.dataset.withdrawn = String(worse);
    if (!mv) {
      Board.proposal(board, null);
      delete note.dataset.same;
      const rl = worse ? st.rung[trainerMod.rungLabel(chk.rung)] || trainerMod.rungLabel(chk.rung) : "";
      note.textContent = lost ? (own ? st.proposalLost : st.proposalLostOpp) : worse ? (own ? st.proposalNoBetter : st.proposalNoBetterOpp) + " · " + rl : st.proposalNone;
      note.hidden = false;
      return;
    }
    const start = ballAt(pa.i, pa.ends), label = st.rung[pos.label] || pos.label || "", a = arrowsOf(start, mv, host.flip());
    Board.proposal(board, { start, pts: mv, label });
    const same = !!pa.played && pa.played.length === mv.length && pa.played.every((p, j) => p.x === mv[j].x && p.y === mv[j].y);
    // #421: until the result after it is known at the rung of the played move's, it is provisional.
    const provisional = pa.mode === "review" && !same && !!chk && chk.state === "pending";
    note.dataset.same = String(same);
    note.dataset.provisional = String(provisional);
    note.innerHTML = "<span class=\"pn-head\">" + esc(st.proposalSay) + "</span><span class=\"arrows\" aria-label=\"" + esc(a.said) + "\">" + esc(a.arrows) + "</span>" +
      (label ? " <span class=\"pn-rung\">· " + esc(label) + "</span>" : "") +
      (provisional ? " <span class=\"pn-prov\">(" + esc(st.proposalProvisional) + ")</span>" : "") +
      (same ? " <span class=\"pn-same\">" + esc(own ? st.proposalSame : st.proposalSameOpp) + "</span>" : "");
    note.hidden = false;
  }

  /* ---------- The trainer's better move on the board (#385) ----------
   * In a training game the last-move box names the engine's better move under the player's
   * move ("Lepszy był") and under the bot's ("Bot powinien był"). Pressing its arrows draws it
   * in the trainer's green pen in place of the played move: the board shows the position before
   * that move (for the player's move, the bot's reply after it goes too), without targets, until
   * the player presses the arrows again, presses Escape, taps the board, takes back, or the game
   * moves on. It only shows: it never draws, plays or sends a pass (R22). */
  const better = { on: false, key: null, k: -1, n: -1 };

  /* The engine's better move than complete move k, or null: {k, from, pts, label, cut, ends}.
   * The same test as the box's "Lepszy był" line. */
  function betterOf(k) {
    if (!tr.t || !trainerMod || down()) return null;
    const m = tr.t.move(k);
    if (!m || !trainerMod.showBetter(m)) return null;
    const ends = trainerMod.moveBoundaries(tr.passes, tr.over);
    if (k + 1 >= ends.length) return null;
    // The move the verdict judged: the first move of the line at the verdict's own rung (#400), so
    // the green move, its bar and the box's numbers are the same engine move whatever deeper rung
    // position k reached since (an early move's verdict stays at 20k while the board climbs).
    const sg = tr.t.suggested(k, m.budget), bl = sg && Array.isArray(sg.pts) ? sg.pts : null;
    if (!bl || !bl.length) return null;
    const pts = tr.passes.slice(ends[k], ends[k + 1]).map((p) => p.to);
    if (bl.length === pts.length && bl.every((p, j) => p.x === pts[j].x && p.y === pts[j].y)) return null;
    return { k, from: ballAt(k, ends), pts: bl, label: trainerMod.rungLabel(m.budget), budget: m.budget, cut: ends[k], ends, human: !!m.human };
  }

  /* The better move on the board, or null: asked for, on the live training game, still in the box. */
  function betterActive() {
    if (!better.on || !tr.key || better.key !== tr.key || tr.mode !== "game" || !host.playing() || host.rp()) return null;
    if (!host.game() || host.busy() || tr.passes.length !== better.n || host.shownCount() !== tr.passes.length) return null;
    if (!trainerMod.latestMoves(tr.t).includes(better.k)) return null;
    return betterOf(better.k);
  }

  /* The arrows in the box: show the better move than move k, or go back to the live board. */
  function toggleBetter(k) {
    if (host.busy()) return; // the bot's reply is still being drawn: nothing to stand in for yet
    if (betterActive() && better.k === k) better.on = false;
    else if (betterOf(k)) {
      Object.assign(better, { on: true, key: tr.key, k, n: tr.passes.length });
      prop.on = false; // one green move at a time
    } else return;
    host.render();
    // The box was redrawn: keep the keyboard on the pressed arrows.
    const b = document.querySelector("#trainer-last .tl-show[data-better=\"" + k + "\"]");
    if (b) b.focus();
  }
  function leaveBetter() { if (better.on) { better.on = false; host.render(); } }

  /* The green move, and its text equivalent under the board. After renderProposal. */
  function renderBetter(ba) {
    if (!ba) return;
    const st = t().trainer, note = $("proposal-note"), label = st.rung[ba.label] || ba.label || "";
    Board.proposal($("board"), { start: ba.from, pts: ba.pts, label });
    const a = arrowsOf(ba.from, ba.pts, host.flip());
    note.dataset.same = "false";
    note.innerHTML = "<span class=\"pn-head\">" + esc(ba.human ? st.better("") : st.botBetter("")) + "</span><span class=\"arrows\" aria-label=\"" + esc(a.said) + "\">" + esc(a.arrows) + "</span>" +
      (label ? " <span class=\"pn-rung\">· " + esc(label) + "</span>" : "") + " <span class=\"pn-back\">— " + esc(st.betterBack) + "</span>";
    note.hidden = false;
  }

  /* A training game: the latest complete move of each side, in game order, one line each —
   * the arrows in the side's pen, the verdict, and the player's win chance after the better of
   * the played and the engine's move → after the played one (#400: the numbers the grade
   * compares, at the verdict's rung; the verdict counts the mover's chance: flipped for the bot). Under the player's move,
   * "Lepszy był: …" when the engine preferred another move; under the bot's, "Bot powinien
   * był: …" only for a mistake or worse (a weak bot's inaccuracies would fill the box). */
  function renderLast(ba) {
    const box = $("trainer-last"), s = t(), st = s.trainer;
    if (!box) return;
    if (tr.mode !== "game" || !host.playing() || !tr.t || down()) { box.hidden = true; return; }
    const ks = trainerMod.latestMoves(tr.t);
    if (!ks.length) { box.hidden = true; return; }
    const ends = trainerMod.moveBoundaries(tr.passes, tr.over), flip = host.flip(), me = tr.seat;
    const html = ks.map((k) => {
      const m = tr.t.move(k), from = ballAt(k, ends), seat = m.human ? me : 1 - me;
      const pts = tr.passes.slice(ends[k], ends[k + 1]).map((p) => p.to), played = arrowsOf(from, pts, flip);
      const v = m.verdict, ch = trainerMod.playerChance(m);
      let head = "<strong>" + esc(m.human ? st.yourMove(k + 1) : st.botMove(k + 1)) + ":</strong> <span class=\"arrows\" aria-label=\"" + esc(played.said) + "\">" +
        esc(played.arrows) + "</span> " + verdictHtml(k) + (m.mark ? " <span class=\"tl-word\">" + esc(st.verdict[m.mark] || "") + "</span>" : "");
      if (ch) {
        const a = st.chance(pct(ch.best ?? ch.before)), b = st.chance(pct(ch.after)), said = st.bestThisSay(a, b);
        head += " <span class=\"tl-chance\" aria-label=\"" + esc(said) + "\" title=\"" + esc(said) + "\">· " + esc(st.bestThis(a, b)) + "</span>";
      } else if (!v && m.status === "pending") head += " <span class=\"note tl-deep\">· " + esc(st.pending) + "</span>";
      let row = "<p class=\"tl-head p" + seat + "\" data-side=\"" + (m.human ? "human" : "bot") + "\">" + head + "</p>";
      // The engine's move in the position before (its line's first move), when the verdict says it
      // differs: its arrows show it on the board in the trainer's green pen (#385).
      const bo = betterOf(k);
      if (bo) {
        const b = arrowsOf(from, bo.pts, flip), on = !!ba && ba.k === k;
        // A toggle keeps one name; aria-pressed carries the state (#385).
        row += "<p class=\"tl-better\">" + esc(m.human ? st.better("") : st.botBetter("")) +
          "<button type=\"button\" class=\"tl-show\" data-better=\"" + k + "\" aria-pressed=\"" + on + "\"" + (host.busy() ? " disabled" : "") +
          " aria-label=\"" + esc(b.said + " — " + st.betterShow) + "\" title=\"" + esc(on ? st.betterBack : st.betterShow) + "\">" +
          "<span class=\"arrows\" aria-hidden=\"true\">" + esc(b.arrows) + "</span></button></p>";
      }
      return row;
    }).join("");
    // Trainer events redraw the box: a focused better-move button keeps the focus (#385).
    const keep = document.activeElement && box.contains(document.activeElement) ? document.activeElement.dataset.better : null;
    if (box.innerHTML !== html) box.innerHTML = html;
    if (keep != null && !box.contains(document.activeElement)) { const b = box.querySelector(".tl-show[data-better=\"" + keep + "\"]"); if (b) b.focus(); }
    box.hidden = false;
  }

  return {
    sync, close, render, takeback, deepen,
    key: () => tr.key, mode: () => tr.mode,
    listState, verdictHtml, afterStep,
    syncCut, cut, resetCut,
    dropProposal() { prop.on = false; }, dropBetter() { better.on = false; },
    toggleProposal, toggleBetter, leaveBetter, betterActive
  };
}
