/* api.js — the client of the v1 game API (docs/api.md). Plain request and
 * response, same origin, no SSE (ADR 0001 §5). The server is the only source
 * of rules; this module only carries JSON. */

const BASE = "/api/v1";

/** An API failure: `status` is the HTTP status (0 = no connection), `code` and
 * `reason` come from the Error body when the server sent one. */
export class ApiError extends Error {
  constructor(status, code, reason, message) {
    super(message || code || "request failed");
    this.status = status; this.code = code || null; this.reason = reason || null;
  }
}

async function call(method, path, body) {
  let res;
  try {
    res = await fetch(BASE + path, {
      method,
      headers: body !== undefined ? { "Content-Type": "application/json", Accept: "application/json" } : { Accept: "application/json" },
      body: body !== undefined ? JSON.stringify(body) : undefined
    });
  } catch (e) {
    throw new ApiError(0, "network", null, String(e && e.message || e));
  }
  let data = null;
  try { data = await res.json(); } catch { /* empty or not JSON */ }
  if (!res.ok) {
    const err = data && data.error ? data.error : {};
    throw new ApiError(res.status, err.code, err.reason, err.message);
  }
  return data;
}

export const getConfig = () => call("GET", "/config");
/** newGame({size, level, first}) — every field optional (defaults from config). */
export const newGame = (opts) => call("POST", "/games", opts || {});
export const getGame = (id) => call("GET", "/games/" + encodeURIComponent(id));
export const pass = (id, to) => call("POST", "/games/" + encodeURIComponent(id) + "/passes", { to: { x: to.x, y: to.y } });
export const resign = (id) => call("POST", "/games/" + encodeURIComponent(id) + "/resign", {});

/* Creator mode (docs/api.md, "Match"): two catalogue bots play each other, one
 * complete move per `next` request. The endpoints answer 404 with the switch off. */
/** newMatch({first, second, size, seed}) — `first` and `second` are catalogue ids. */
export const newMatch = (opts) => call("POST", "/matches", opts);
export const getMatch = (id) => call("GET", "/matches/" + encodeURIComponent(id));
export const nextMove = (id) => call("POST", "/matches/" + encodeURIComponent(id) + "/next");
