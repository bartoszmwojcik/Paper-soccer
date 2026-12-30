/* version.js — the installed version line (issue #411), at the bottom of the start screen and
 * of every tab of the admin view. The server sends it in Config `build` (docs/api.md › Config):
 * {version: "X.Y.Z" or null, commit: hex} from the version file written when packing a release
 * or deploying, or null when unknown (started by hand from a working copy).
 *
 *   exactly a release     "v0.4.0"    links to that release on GitHub
 *   any other commit      "aac96e6"   links to that commit on GitHub
 *   unknown (null)        "dev"       no link
 *
 * Only `X.Y.Z` and 7–40 hex characters make a link; anything else in `build` hides the line,
 * as does a Config that did not load. The link is followed by the user, never loaded by the page. */

/** The public repository (README.md). */
export const REPO = "https://github.com/bartoszmwojcik/Paper-soccer";

const SEMVER = /^\d{1,9}\.\d{1,9}\.\d{1,9}$/;
const COMMIT = /^[0-9a-f]{7,40}$/;

/** What the line shows for a loaded Config `cfg`, or null to hide it:
 * {text, href (or null), aria}. `s` holds the page's strings (strings.js › version). */
export function versionLine(cfg, s) {
  if (!cfg || typeof cfg !== "object" || !("build" in cfg)) return null;
  const b = cfg.build;
  if (b === null) return { text: "dev", href: null, aria: s.dev };
  if (!b || typeof b !== "object" || typeof b.commit !== "string" || !COMMIT.test(b.commit)) return null;
  if (typeof b.version === "string") {
    if (!SEMVER.test(b.version)) return null;
    return { text: "v" + b.version, href: REPO + "/releases/tag/v" + b.version, aria: s.release(b.version) };
  }
  if (b.version != null) return null;
  const short = b.commit.slice(0, 7);
  return { text: short, href: REPO + "/commit/" + b.commit, aria: s.commit(short) };
}

/** Fills the line's element `el` (hidden when there is nothing to show). */
export function renderVersion(el, cfg, s) {
  const v = versionLine(cfg, s);
  el.hidden = !v;
  if (!v) { el.textContent = ""; return; }
  const key = v.text + "|" + v.href + "|" + v.aria;
  if (el.dataset.key === key) return;
  el.dataset.key = key;
  el.textContent = "";
  const a = document.createElement(v.href ? "a" : "span");
  a.className = "foot-link version-link";
  a.id = el.id + "-text";
  a.textContent = v.text;
  a.setAttribute("aria-label", v.aria);
  if (v.href) { a.href = v.href; a.rel = "noopener"; }
  else a.setAttribute("role", "text");
  el.appendChild(a);
}
