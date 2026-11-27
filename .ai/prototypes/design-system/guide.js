/* guide.js — fills the living guide: live swatches with contrast checks, pen
 * strips, board anatomy, spacing scale and the token table. ?theme=dark and
 * ?grey=1 are supported for screenshots. */
(function () {
  "use strict";
  var B = window.PSBoard, Game = window.PSGame.Game;
  var params = new URLSearchParams(location.search);

  /* ---------- Colour maths (WCAG 2) ---------- */
  function parse(c) {
    c = c.trim();
    var m = /^#([0-9a-f]{6})$/i.exec(c);
    if (m) return [parseInt(m[1].slice(0, 2), 16), parseInt(m[1].slice(2, 4), 16), parseInt(m[1].slice(4, 6), 16), 1];
    m = /^rgba?\(([^)]+)\)$/i.exec(c);
    if (m) { var p = m[1].split(",").map(function (x) { return parseFloat(x); }); return [p[0], p[1], p[2], p.length > 3 ? p[3] : 1]; }
    return null;
  }
  function over(fg, bg) { var a = fg[3]; return [0, 1, 2].map(function (i) { return fg[i] * a + bg[i] * (1 - a); }).concat(1); }
  function lum(c) {
    var v = c.slice(0, 3).map(function (x) { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); });
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2];
  }
  function ratio(a, b) { var la = lum(a), lb = lum(b); return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05); }

  var SWATCHES = [
    ["paper", "page", null], ["paper-sheet", "board sheet", null], ["grid", "ruling (decorative)", null],
    ["margin-line", "margin line (decorative, paler than red pen)", null],
    ["ink", "text, outline, ball", 4.5], ["ink-soft", "secondary text", 4.5],
    ["pen-blue", "first player's pen", 3], ["pen-red", "second player's pen", 3],
    ["warn-ink", "warning icon", 3], ["highlighter", "last move (behind lines)", null],
    ["warn-mark", "warning highlight (behind text)", null], ["sticky", "main action", null],
    ["selected-fill", "selected choice (with tick)", null], ["tape", "tape", null]
  ];

  function fillSwatches() {
    Array.prototype.forEach.call(document.querySelectorAll("[data-swatches]"), function (table) {
      var cs = getComputedStyle(table), paper = parse(cs.getPropertyValue("--paper"));
      var html = "<tr><th></th><th>token</th><th>value</th><th>use</th><th>vs paper</th></tr>";
      SWATCHES.forEach(function (s) {
        var v = cs.getPropertyValue("--" + s[0]).trim(), c = parse(v), check = "";
        if (c && s[2]) {
          var r = ratio(over(c, paper), paper);
          check = "<span class=\"" + (r >= s[2] ? "ok" : "bad") + "\">" + r.toFixed(1) + ":1</span> <span class=\"t-soft\">(≥ " + s[2] + ")</span>";
        }
        if (s[0] === "sticky" && c) {
          var r2 = ratio(over(c, paper), parse(cs.getPropertyValue("--sticky-ink")));
          check = "text " + "<span class=\"" + (r2 >= 4.5 ? "ok" : "bad") + "\">" + r2.toFixed(1) + ":1</span>";
        }
        if (s[0] === "margin-line") {
          var red = parse(cs.getPropertyValue("--pen-red"));
          var paler = ratio(over(c, paper), paper) < ratio(red, paper);
          check = "<span class=\"" + (paler ? "ok" : "bad") + "\">" + (paler ? "paler than red pen" : "not paler than red pen") + "</span>";
        }
        html += "<tr><td><span class=\"chipcolor\" style=\"background:var(--" + s[0] + ")\"></span></td><td><code>" + s[0] + "</code></td><td><code>" + v + "</code></td><td>" + s[1] + "</td><td>" + check + "</td></tr>";
      });
      table.innerHTML = html;
    });
  }

  /* ---------- Boards ---------- */
  var R8 = window.PSRules.create({ W: 8, L: 8 });
  var playing = new Game({ W: 8, L: 8, seed: 11 });
  for (var i = 0; i < 18 && !playing.result; i++) playing.pass(playing.botPass());
  var decided = Game.findOutcome("goal", 8, 8, 200, 24);

  function drawBoards() {
    Array.prototype.forEach.call(document.querySelectorAll("[data-strip]"), function (svg) {
      B.draw(svg, { R: R8, passes: playing.passes, ball: playing.state.ball, lastMove: playing.passes[playing.passes.length - 1].move, compact: true });
    });
    B.draw(document.getElementById("anatomy"), {
      R: playing.R, passes: playing.passes, ball: playing.state.ball, touched: playing.state.touched, dots: true,
      lastMove: playing.passes[playing.passes.length - 1].move,
      targets: playing.targets(), targetPlayer: playing.player, onTarget: function () {},
      labels: { top: "tu strzelasz ty", bottom: "tu strzela bot" },
      dirName: function (dx, dy) { return "target " + dx + "," + dy; },
      ariaLabel: "Board anatomy sample"
    });
    if (decided) {
      B.draw(document.getElementById("anatomy-result"), {
        R: decided.R, passes: decided.passes, ball: decided.state.ball, lastMove: decided.passes[decided.passes.length - 1].move,
        goalMark: decided.R.goalOf(decided.state.ball), labels: { top: "tu strzelasz ty", bottom: "tu strzela bot" }, ariaLabel: "A decided game: goal"
      });
    }
    Array.prototype.forEach.call(document.querySelectorAll("svg[data-pen]"), function (svg) { B.penSample(svg, Number(svg.dataset.pen)); });
  }

  /* ---------- Spacing and tokens ---------- */
  function fillSpacing() {
    var box = document.getElementById("space-scale");
    box.innerHTML = [1, 2, 3, 4, 5, 6].map(function (n) {
      var v = B.css("space-" + n);
      return "<div><code>space-" + n + "</code> " + v + "<div class=\"bar\" style=\"width:var(--space-" + n + ")\"></div></div>";
    }).join("");
  }

  function fillTokens() {
    var table = document.getElementById("tokens-table"), rootRule = null, darkRule = null;
    try {
      Array.prototype.forEach.call(document.styleSheets, function (sh) {
        if (!sh.href || !/tokens\.css$/.test(sh.href)) return;
        Array.prototype.forEach.call(sh.cssRules, function (r) {
          if (r.selectorText === ":root") rootRule = r;
          if (r.selectorText === "[data-theme=\"dark\"]") darkRule = r;
        });
      });
    } catch (e) { /* file:// may block rule access */ }
    if (!rootRule) { table.innerHTML = "<tr><td>Open the guide over http to list tokens here, or read <code>tokens.json</code>.</td></tr>"; return; }
    var html = "<tr><th>token</th><th>light / shared</th><th>night</th></tr>";
    for (var i = 0; i < rootRule.style.length; i++) {
      var name = rootRule.style[i];
      if (name.indexOf("--") !== 0) continue;
      var dv = darkRule ? darkRule.style.getPropertyValue(name).trim() : "";
      html += "<tr><td><code>" + name.slice(2) + "</code></td><td><code>" + rootRule.style.getPropertyValue(name).trim() + "</code></td><td>" + (dv ? "<code>" + dv + "</code>" : "<span class=\"t-soft\">same</span>") + "</td></tr>";
    }
    table.innerHTML = html;
  }

  /* ---------- Controls ---------- */
  function setTheme(t) {
    document.documentElement.setAttribute("data-theme", t);
    Array.prototype.forEach.call(document.querySelectorAll("[data-page-theme]"), function (b) { b.setAttribute("aria-pressed", String(b.dataset.pageTheme === t)); });
    drawBoards();
  }
  document.addEventListener("click", function (e) {
    var b = e.target.closest("button");
    if (!b) return;
    if (b.dataset.pageTheme) setTheme(b.dataset.pageTheme);
    else if (b.id === "greyscale") {
      var on = b.getAttribute("aria-pressed") !== "true";
      b.setAttribute("aria-pressed", String(on));
      document.querySelector(".guide").classList.toggle("grey", on);
    }
  });

  fillSwatches();
  fillSpacing();
  fillTokens();
  setTheme(params.get("theme") === "dark" ? "dark" : "light");
  if (params.get("grey") === "1") document.getElementById("greyscale").click();
})();
