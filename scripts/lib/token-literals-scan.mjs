import { existsSync, readFileSync } from "node:fs";

import { listAllBundleManifestFiles } from "../plugin-bundles/manifest-files.ts";

const root = process.argv[2];
const die = (message) => {
  console.error(`check-token-literals: ${message}`);
  process.exit(2);
};
process.on("uncaughtException", (error) => die(error.stack ?? String(error)));
const read = (path) => readFileSync(`${root}/${path}`, "utf8").replace(/\r\n?/g, "\n");

const TOKENS = "lib/html-tokens.css";
const COPIES = "scripts/shared-copies.txt";
const ALLOWLIST = "scripts/token-literals-allowlist.txt";
const manifestFiles = listAllBundleManifestFiles(root);
if (!existsSync(`${root}/${TOKENS}`)) die(`token layer ${TOKENS} not found`);
if (manifestFiles.length === 0) die(`${COPIES} not found`);

const tokens = read(TOKENS).replace(/\/\*.*?\*\//gs, "");
const declarations = (body) =>
  [...(body ?? "").matchAll(/--([A-Za-z0-9_-]+)[ \t]*:[ \t]*([^;]*);/g)].map(([, name, value]) => [
    name,
    value.trim(),
  ]);
const lightBody = /(?:^|\n):root[ \t]*\{([^}]*)\}/.exec(tokens)?.[1];
const darkBody = /:root\[data-theme=dark\][ \t]*\{([^}]*)\}/.exec(tokens)?.[1];
const GENERIC =
  /(?:^|,)[ \t]*(?:serif|sans-serif|monospace|cursive|fantasy|system-ui|ui-serif|ui-sans-serif|ui-monospace|ui-rounded|math|emoji|fangsong)[ \t]*$/;
const roles = declarations(darkBody)
  .filter(([, v]) => /^var\(--[A-Za-z0-9_-]+\)$/.test(v))
  .map(([n]) => n);
const stacks = declarations(lightBody)
  .filter(([, v]) => GENERIC.test(v))
  .map(([n]) => n);
if (roles.length === 0)
  die(`${TOKENS} names no palette role (no var() property in its :root[data-theme=dark] block)`);
if (stacks.length === 0)
  die(`${TOKENS} names no type stack (no light :root property ending in a generic font family)`);
const defined = new Set(declarations(tokens).map(([n]) => n));
const tokenRules = tokens
  .trim()
  .split("\n")
  .map((line) => line.replace(/^[ \t]+/, ""));
const styleBlock = /<style(?:[ \t\n][^>]*)?>(.*?)<\/style>/gis;
const copiesTokenRules = (lines) =>
  tokenRules.every((rule, i) => lines[i]?.replace(/^[ \t]+/, "") === rule);
const verbatimPreambleRanges = (text) => {
  const ranges = [];
  for (const match of text.matchAll(styleBlock)) {
    const bodyStart = match.index + match[0].indexOf(">") + 1;
    const lines = match[1].split("\n");
    const leading = lines.slice(
      0,
      lines.findIndex((line) => line.trim() !== ""),
    );
    const preamble = lines.slice(leading.length, leading.length + tokenRules.length);
    if (!copiesTokenRules(preamble)) continue;
    const start = bodyStart + leading.reduce((length, line) => length + line.length + 1, 0);
    ranges.push([start, start + preamble.join("\n").length]);
  }
  return ranges;
};

const bundleRows = manifestFiles.flatMap((file) =>
  read(file)
    .split("\n")
    .map((line) =>
      line
        .replace(/#.*/, "")
        .trim()
        .split(/[ \t]+/),
    )
    .filter(([canonical, copy]) => canonical && copy),
);
const exempt = new Set(
  bundleRows
    .filter(([canonical]) => canonical === TOKENS || canonical === "lib/html-chrome.html")
    .map(([, copy]) => copy),
);
const parseAllowlist = (text, bad) => {
  const entries = new Map();
  for (const line of text.split("\n")) {
    const entry = line.replace(/#.*/, "").trim();
    if (!entry) continue;
    const match = /^([^ \t]+)[ \t]+([1-9][0-9]*)$/.exec(entry);
    if (match) entries.set(match[1], Number(match[2]));
    else bad.push(entry);
  }
  return entries;
};
const badEntries = [];
const allowed = parseAllowlist(
  existsSync(`${root}/${ALLOWLIST}`) ? read(ALLOWLIST) : "",
  badEntries,
);
const baseMode = process.argv[3];
const baseAllowed = baseMode === "1" ? parseAllowlist(readFileSync(4, "utf8"), []) : undefined;

const PAGE = /\.(?:html?|css|[cm]?js|jsx|tsx?|svg)$/;
const NOT_PAGE = /(?:^|\/)(?:evals|tests?|__tests__|fixtures|probes)\/|\.(?:test|spec)\.[^/]+$/;
const sourceSet = new Set(
  readFileSync(3, "utf8")
    .split("\n")
    .filter(
      (p) => p && PAGE.test(p) && !NOT_PAGE.test(p) && !exempt.has(p) && existsSync(`${root}/${p}`),
    ),
);
const sourceReadPath = new Map();
for (const [canonical, copy] of bundleRows) {
  if (
    PAGE.test(copy) &&
    !NOT_PAGE.test(copy) &&
    !exempt.has(copy) &&
    existsSync(`${root}/${canonical}`) &&
    !existsSync(`${root}/${copy}`)
  ) {
    sourceSet.add(copy);
    sourceReadPath.set(copy, canonical);
  }
}
const sources = [...sourceSet];

const names = [...roles, ...stacks].join("|");
const declaration = new RegExp(`(?<![A-Za-z0-9_-])--(${names})(['"]?)[ \\t\\n]*:[ \\t\\n]*`, "g");
const setProperty = new RegExp(
  `setProperty\\([ \\t\\n]*(['"\`])--(${names})\\1[ \\t\\n]*,[ \\t\\n]*`,
  "g",
);
const quotedValue = /(['"`])((?:(?!\1)[^\n])*)\1/y;
const tokenRef = /^var\([ \t]*--([A-Za-z0-9_-]+)[ \t]*\)$/;
const enclosingQuote = (text, index) => {
  const before = text.slice(text.lastIndexOf("\n", index) + 1, index);
  return ['"', "'", "`"].find((q) => before.split(q).length % 2 === 0) ?? "";
};
const readValue = (text, start, quoted, stops) => {
  if (quoted) {
    quotedValue.lastIndex = start;
    const got = quotedValue.exec(text);
    if (got) return got[2];
  }
  const bare = new RegExp(`[^${stops}]*`, "y");
  bare.lastIndex = start;
  return bare.exec(text)[0];
};

const findings = new Map();
for (const path of sources) {
  const text = read(sourceReadPath.get(path) ?? path);
  const skipRanges = /\.html?$/.test(path) ? verbatimPreambleRanges(text) : null;
  const candidates = [];
  for (const match of text.matchAll(declaration)) {
    const [head, name, nameQuote] = match;
    const stops = `;}${nameQuote ? "," : ""}${enclosingQuote(text, match.index)}`;
    candidates.push([
      match.index,
      name,
      readValue(text, match.index + head.length, Boolean(nameQuote), stops),
    ]);
  }
  for (const match of text.matchAll(setProperty)) {
    const [head, , name] = match;
    candidates.push([match.index, name, readValue(text, match.index + head.length, true, ")")]);
  }
  candidates.sort((x, y) => x[0] - y[0]);
  for (const [index, name, raw] of candidates) {
    const value = raw.replace(/[ \t\n]+/g, " ").trim();
    if (defined.has(tokenRef.exec(value)?.[1])) continue;
    if (skipRanges?.some(([start, end]) => index >= start && index < end)) continue;
    const line = text.slice(0, index).split("\n").length;
    const list = findings.get(path) ?? [];
    list.push(`TOKEN LITERAL: ${path}:${line}: --${name}: ${value}`);
    findings.set(path, list);
  }
}

let failed = false;
for (const entry of badEntries) {
  console.error(
    `BAD ALLOWLIST: ${entry}: want '<path> <count>', the count being the page's literal token definitions today`,
  );
  failed = true;
}
let fresh = false;
for (const [path, lines] of findings) {
  const recorded = allowed.get(path);
  if (recorded !== undefined && lines.length <= recorded) continue;
  for (const line of lines) console.error(line);
  if (recorded !== undefined) {
    console.error(
      `${path} has ${lines.length} literal token definition(s); the allowlist records ${recorded}. A migrating page may not gain one.`,
    );
  }
  fresh = true;
}
if (fresh) {
  console.error(
    `Take each palette role and type stack from the token layer: drop the definition, or set it to var(--name) of a property ${TOKENS} defines. Consumer branding (ADR 0133) only reaches pages that do.`,
  );
  failed = true;
}
for (const [path, recorded] of allowed) {
  const count = findings.get(path)?.length ?? 0;
  if (count >= recorded) continue;
  console.error(
    `STALE ALLOWLIST: ${path} has ${count} literal token definition(s), the allowlist records ${recorded}; ${count ? `lower its count to ${count}` : "delete its line"} in ${ALLOWLIST}`,
  );
  failed = true;
}
if (baseAllowed) {
  for (const [path, recorded] of allowed) {
    const before = baseAllowed.get(path);
    if (before !== undefined && recorded <= before) continue;
    console.error(
      `ALLOWLIST GROWTH: ${path} ${recorded}: ${before === undefined ? "a new entry" : `up from ${before}`} against the base; take the page's palette and stacks from the token layer instead`,
    );
    failed = true;
  }
}
if (failed) process.exit(1);
process.stdout.write(
  `No new literal palette role or type stack in ${sources.length} page source(s); ${allowed.size} allowlisted page(s) still to migrate.${baseMode === "2" ? " No allowlist at the base revision, so growth was not compared." : ""}\n`,
);
