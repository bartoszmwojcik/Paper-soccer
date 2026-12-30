/* privacy.js — the privacy page (issue #408): what the site stores, why, for how
 * long and whom to ask, in Polish and English, in both themes. No login. The text
 * is web/privacy-text.js; who runs the site comes from GET /api/v1/config
 * (`operator`, from the server's --operator-file), and the account parts show only
 * when the config says `accounts: true`, with them the form that asks for an account to be deleted
 * (#417, POST /api/v1/account/delete-request). Language and theme are the game page's
 * (localStorage, or ?lang= and ?theme=). */
import { getConfig, deleteRequest, ApiError } from "./api.js";
import { PRIVACY, STORAGE_KEYS, COOKIE } from "./privacy-text.js";

const $ = (id) => document.getElementById(id);
const esc = (v) => String(v).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;" })[c]);
const params = new URLSearchParams(location.search);
function stored(key) { try { return localStorage.getItem("paper-soccer." + key); } catch { return null; } }
function store(key, v) { try { localStorage.setItem("paper-soccer." + key, v); } catch { /* private mode */ } }
const pick = (q, s, ok, def) => (ok.includes(q) ? q : ok.includes(s) ? s : def);
const ui = {
  lang: pick(params.get("lang"), stored("lang"), ["pl", "en"], "pl"),
  theme: pick(params.get("theme"), stored("theme"), ["light", "dark"], "light")
};
/* The config once it answered: null while loading, false when it could not be read. */
let config = null;
/* #417: the deletion request form — what is typed (kept across a language switch), whether it is
 * sending, and the last outcome: "sent" (the server's one answer), "network", "failed" or "empty". */
const req = { value: "", busy: false, result: null };

const list = (items) => "<ul>" + items.map((x) => "<li>" + esc(x) + "</li>").join("") + "</ul>";
const section = (id, h, body) => "<section class=\"privacy-part\" id=\"" + id + "\"><h2 class=\"t-heading\">" + esc(h) + "</h2>" + body + "</section>";

function render() {
  const p = PRIVACY[ui.lang];
  document.documentElement.lang = ui.lang;
  document.documentElement.setAttribute("data-theme", ui.theme);
  document.title = p.title;
  $("privacy-h").textContent = p.heading;
  $("privacy-back").textContent = p.back;
  $("lbl-lang").textContent = p.langLabel;
  $("lbl-theme").textContent = p.themeLabel;
  $("theme-light").textContent = p.light;
  $("theme-dark").textContent = p.night;
  document.querySelectorAll("[data-set-lang]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setLang === ui.lang)));
  document.querySelectorAll("[data-set-theme]").forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.setTheme === ui.theme)));
  const body = $("privacy-body");
  body.dataset.ready = String(config !== null);
  if (config === null) return;
  const accounts = !!(config && config.accounts === true);
  const op = config && config.operator && typeof config.operator.name === "string" && typeof config.operator.contact === "string" ? config.operator : null;
  const days = op && Number.isInteger(op.backupDays) ? op.backupDays : null;
  body.dataset.accounts = String(accounts);
  const keys = STORAGE_KEYS.map((k) => "<li><code class=\"storage-key\">" + esc(k.key.endsWith(".") ? k.key + "…" : k.key) + "</code> " + esc(p.keys[k.what]) + "</li>").join("");
  body.innerHTML =
    "<p class=\"t-soft\">" + esc(p.intro) + "</p>" +
    section("privacy-who", p.whoH, "<p id=\"privacy-operator\">" + esc(op ? p.who(op.name, op.contact) : p.noContact) + "</p>") +
    section("privacy-what", p.whatH,
      "<h3 class=\"t-small privacy-sub\">" + esc(p.gameH) + "</h3>" + list(p.game) +
      "<h3 class=\"t-small privacy-sub\">" + esc(p.accountH) + "</h3>" + (accounts ? list(p.account) : "<p id=\"privacy-accounts-off\">" + esc(p.accountsOff) + "</p>") +
      // Tournaments (#437) exist only with accounts on.
      (accounts ? "<h3 class=\"t-small privacy-sub\" id=\"privacy-tour\">" + esc(p.tourH) + "</h3>" + list(p.tour) : "") +
      "<h3 class=\"t-small privacy-sub\">" + esc(p.browserH) + "</h3><p>" + esc(p.browserIntro) + "</p>" +
      "<ul id=\"privacy-storage\">" + (accounts ? "<li><code class=\"storage-cookie\">" + esc(COOKIE) + "</code> " + esc(p.cookie) + "</li>" : "") + keys + "</ul>" +
      "<p class=\"note\">" + esc(p.browserNote) + "</p>") +
    section("privacy-not", p.notH, list(p.not)) +
    section("privacy-long", p.howLongH, list((accounts ? p.howLong.concat([p.howLongTour]) : p.howLong.slice(2)).concat([days !== null ? p.backups(days) : p.noBackups]))) +
    (accounts ? section("privacy-delete", p.deleteH, list(p.delete) + requestForm(p) + "<p>" + esc(p.rights) + "</p>") : section("privacy-rights", p.deleteH, "<p>" + esc(p.rights) + "</p>")) +
    section("privacy-others", p.othersH, "<p>" + esc(p.others) + "</p>");
  if (accounts) { $("delete-request-username").value = req.value; renderRequest(); }
}

/* #417: one field and a button; the status line is a live region, so the outcome is read out. */
function requestForm(p) {
  return "<form class=\"delete-request\" id=\"delete-request\" novalidate aria-labelledby=\"delete-request-h\">" +
    "<h3 class=\"t-small privacy-sub\" id=\"delete-request-h\">" + esc(p.requestH) + "</h3>" +
    "<p id=\"delete-request-intro\">" + esc(p.requestIntro) + "</p>" +
    "<div class=\"delete-request-row\"><label class=\"picker\"><span class=\"lbl\">" + esc(p.requestLabel) + "</span>" +
    "<input type=\"text\" id=\"delete-request-username\" name=\"username\" autocomplete=\"username\" autocapitalize=\"none\" autocorrect=\"off\" spellcheck=\"false\" maxlength=\"40\" enterkeyhint=\"send\" aria-describedby=\"delete-request-intro delete-request-status\"></label>" +
    "<button type=\"submit\" class=\"btn-sticky\" id=\"delete-request-send\"></button></div>" +
    "<p class=\"delete-request-status\" id=\"delete-request-status\" role=\"status\"></p></form>";
}
function renderRequest() {
  const p = PRIVACY[ui.lang], btn = $("delete-request-send"), st = $("delete-request-status");
  if (!btn) return;
  btn.disabled = req.busy;
  btn.textContent = req.busy ? p.requestSending : p.requestSend;
  st.textContent = { sent: p.requestSent, network: p.requestNetwork, failed: p.requestFailed, empty: p.requestEmpty }[req.result] || "";
  st.dataset.result = req.result || "";
}
async function sendRequest() {
  if (req.busy) return;
  const name = req.value.trim();
  if (!name) { req.result = "empty"; renderRequest(); $("delete-request-username").focus(); return; }
  req.busy = true; req.result = null; renderRequest();
  try {
    await deleteRequest(name);
    req.result = "sent"; req.value = "";
    if ($("delete-request-username")) $("delete-request-username").value = "";
  } catch (e) {
    // a network failure is never shown as a sent request
    req.result = e instanceof ApiError && e.status === 0 ? "network" : "failed";
  }
  req.busy = false;
  renderRequest();
}
document.addEventListener("input", (e) => { if (e.target.id === "delete-request-username") req.value = e.target.value; });
document.addEventListener("submit", (e) => { if (e.target.id === "delete-request") { e.preventDefault(); sendRequest(); } });

document.addEventListener("click", (e) => {
  const b = e.target.closest("button");
  if (!b) return;
  if (b.dataset.setLang) { ui.lang = b.dataset.setLang; store("lang", ui.lang); render(); }
  else if (b.dataset.setTheme) { ui.theme = b.dataset.setTheme; store("theme", ui.theme); render(); }
});

render();
getConfig().then((c) => { config = c || false; }, () => { config = false; }).then(render);
