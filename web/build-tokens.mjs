#!/usr/bin/env node
// build-tokens.mjs — turns tokens.json into tokens.css (developer tool, not served logic).
//   node web/build-tokens.mjs           write web/tokens.css
//   node web/build-tokens.mjs --check   exit 1 when tokens.css is out of date
// Shared and light values go to :root; themed values also go to
// [data-theme="light"] and [data-theme="dark"] ("night"). Never edit tokens.css by hand.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
export const TOKENS_JSON = join(here, "tokens.json");
export const TOKENS_CSS = join(here, "tokens.css");

const NAME = /^[a-z][a-z0-9-]*$/;
const UNSAFE = /[;{}\\<>]|url\s*\(|image-set\s*\(|@import/i;

function value(name, v) {
  if (typeof v !== "string" || !v.trim() || UNSAFE.test(v)) throw new Error(`token ${name}: unsafe or empty value`);
  return v;
}

/** Builds the text of tokens.css from the parsed tokens.json. */
export function buildTokensCss(src) {
  const base = [], light = [], dark = [];
  for (const [name, t] of Object.entries(src.tokens)) {
    if (!NAME.test(name)) throw new Error(`bad token name: ${name}`);
    const hasValue = "value" in t, hasThemes = "light" in t || "dark" in t;
    if (hasValue === hasThemes) throw new Error(`token ${name}: give either value, or light and dark`);
    if (hasValue) base.push(`  --${name}: ${value(name, t.value)};`);
    else {
      if (!("light" in t && "dark" in t)) throw new Error(`token ${name}: needs both light and dark`);
      base.push(`  --${name}: ${value(name, t.light)};`);
      light.push(`  --${name}: ${value(name, t.light)};`);
      dark.push(`  --${name}: ${value(name, t.dark)};`);
    }
  }
  return `/* tokens.css — GENERATED from tokens.json by build-tokens.mjs. Do not edit. */
/* ${src.name} ${src.version} */
:root {
${base.join("\n")}
}

[data-theme="light"] {
${light.join("\n")}
}

[data-theme="dark"] {
${dark.join("\n")}
}
`;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const css = buildTokensCss(JSON.parse(readFileSync(TOKENS_JSON, "utf8")));
  if (process.argv.includes("--check")) {
    let current = "";
    try { current = readFileSync(TOKENS_CSS, "utf8"); } catch { /* missing */ }
    if (current !== css) { console.error("tokens.css is out of date: run node web/build-tokens.mjs"); process.exit(1); }
    console.log("tokens.css is up to date");
  } else {
    writeFileSync(TOKENS_CSS, css);
    console.log("wrote web/tokens.css");
  }
}
