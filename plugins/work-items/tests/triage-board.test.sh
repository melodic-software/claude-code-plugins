#!/usr/bin/env bash
# test-scope: plugins/work-items/.claude-plugin/plugin.json
# Exit 0 clean, 1 findings, 2 environment (node missing).
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2
BUILDER="$PLUGIN_DIR/skills/triage/scripts/build-board.mjs"

if ! command -v node >/dev/null 2>&1; then
  echo "triage-board: node not found on PATH" >&2
  exit 2
fi

chrome="${CHROME:-}"
if [[ -z "$chrome" ]]; then
  for candidate in google-chrome google-chrome-stable chromium chromium-browser \
    "$HOME"/.cache/ms-playwright/chromium_headless_shell-*/chrome-*/chrome-headless-shell; do
    if [[ -x "$candidate" ]] || command -v "$candidate" >/dev/null 2>&1; then
      chrome="$candidate"
      break
    fi
  done
fi

work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT

node --input-type=module - "$BUILDER" "$PLUGIN_DIR" "$work" "$chrome" <<'NODE'
import { existsSync, mkdirSync, readdirSync, readFileSync, symlinkSync, utimesSync, writeFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";

const [builder, plugin, work, chrome] = process.argv.slice(2);
const { validateView } = await import(pathToFileURL(`${plugin}/lib/view-builder.mjs`).href);

let failed = 0;
const check = (name, cond, detail) => {
  if (cond) {
    console.log(`ok: ${name}`);
  } else {
    console.error(`FAIL: ${name}${detail === undefined ? "" : ` - ${detail}`}`);
    failed += 1;
  }
};
const build = (input, out = `${work}/board.html`) =>
  spawnSync("node", [builder, "--out", out], { input: typeof input === "string" ? input : JSON.stringify(input), encoding: "utf8" });

const hostile = [
  "<script>globalThis.pwned = 1</script>",
  '<img src=x onerror="document.title=\'pwned\'">',
  "javascript:document.title='pwned'",
  "<svg onload=\"document.title='pwned'\"><script>1</script></svg>",
  '</script><script>document.title="pwned"</script>',
  '"><b>pwned</b>',
  "{{#each x}}{{.}}{{/each}}",
];
const items = hostile.map((text, i) => ({
  number: i + 1,
  kind: hostile[(i + 1) % hostile.length],
  title: text,
  state: i % 2 ? "raw" : hostile[(i + 2) % hostile.length],
  labels: [hostile[(i + 3) % hostile.length], "needs-triage"],
  blockedBy: i === 0 ? [] : i === 1 ? ["javascript:1", 5] : [3],
}));

// Grouping.
const run = build({ repo: "o/r", generated: "2026-10-03", items: items.slice(0, 3) });
check("a board builds", run.status === 0, run.stderr);
const page = readFileSync(`${work}/board.html`, "utf8");
const data = JSON.parse(/<script type="application\/json" id="rv-data">([^]*?)<\/script>/.exec(page)[1]);
const rows = (groups, key) => groups.flatMap((g) => g[key]);
check("every item appears once per state", rows(data.bystate, "srows").length === 3);
check("an item appears under each of its blockers, or unblocked", rows(data.byblocker, "brows").length === 4 && data.byblocker.some((g) => g.name === "unblocked"));
check("an item appears under each of its labels", rows(data.bylabel, "lrows").length === 6);
check("a non-integer blocker number becomes ?", data.byblocker.some((g) => g.name === "#?"));
check("groups sort by size, then name", data.bylabel[0].name === "needs-triage" && data.bylabel[0].count === 3);
build({ items: [{ number: 1, title: "t" }] });
const bare = JSON.parse(/id="rv-data">([^]*?)<\/script>/.exec(readFileSync(`${work}/board.html`, "utf8"))[1]);
check("an item with no labels and no state groups as no label, untriaged", bare.bylabel[0].name === "no label" && bare.bystate[0].name === "untriaged");
check("an item whose blockers were not read is neither blocked nor unblocked", bare.byblocker[0].name === "blockers not read");
const wontDo = build({ items: [{ number: 62, title: "t", state: "blocked by won't-do", blockedBy: [58] }, { number: 61, title: "u", state: "unlabeled" }] });
const wontDoPage = readFileSync(`${work}/board.html`, "utf8");
const wontDoData = JSON.parse(/id="rv-data">([^]*?)<\/script>/.exec(wontDoPage)[1]);
check("the blocked-by-won't-do bucket groups as its own state", wontDo.status === 0 && wontDoData.bystate.some((g) => g.name === "blocked by won't-do" && g.srows[0].ref === "#62"), wontDo.stderr);
check("a board with the won't-do bucket passes the interactive profile", validateView(wontDoPage).ok, validateView(wontDoPage).failures);
check(
  "the act list holds every item in input order, ref and title only",
  JSON.stringify(data.items) === JSON.stringify(items.slice(0, 3).map((item, i) => ({ ref: `#${i + 1}`, title: item.title }))),
);

// Claude-interactive build.
const connected = spawnSync("node", [builder, "--out", `${work}/bridged.html`, "--connect", "http://127.0.0.1:8765"], { input: JSON.stringify({ items }), encoding: "utf8" });
const bridgedPage = connected.status === 0 ? readFileSync(`${work}/bridged.html`, "utf8") : "";
check("--connect builds a page that passes the interactive profile", connected.status === 0 && validateView(bridgedPage).ok, connected.stderr);
check("--connect names the origin in connect-src", bridgedPage.includes("connect-src http://127.0.0.1:8765\">"));
const offOrigin = spawnSync("node", [builder, "--out", `${work}/x.html`, "--connect", "https://evil.example"], { input: "{}", encoding: "utf8" });
check("--connect to a non-loopback origin exits 1", offOrigin.status === 1, offOrigin.status);
check("an unknown flag exits 2", spawnSync("node", [builder, "--out", `${work}/x.html`, "--open", "x"], { input: "{}", encoding: "utf8" }).status === 2);

// Hostile tracker text.
const evil = build({ repo: hostile[0], generated: hostile[1], title: hostile[3], items });
check("hostile items build", evil.status === 0, evil.stderr);
const evilPage = readFileSync(`${work}/board.html`, "utf8");
const block = /<script type="application\/json" id="rv-data">[^]*?<\/script>/.exec(evilPage)[0];
const outside = evilPage.replace(block, "");
check("the built page passes the interactive profile", validateView(evilPage).ok, validateView(evilPage).failures);
check("no hostile string reaches the markup outside the data block", !/pwned|onerror|javascript:|alert|onload/.test(outside));
check("the page carries exactly two scripts", (evilPage.match(/<script/g) ?? []).length === 2);
check("the data block holds the hostile text as JSON", JSON.parse(/id="rv-data">([^]*?)<\/script>/.exec(evilPage)[1]).bystate.length > 0);

// Failure exits.
check("input that is not JSON exits 1", build("not json").status === 1);
check("a --connect with no value exits 2", spawnSync("node", [builder, "--out", `${work}/x.html`, "--connect"], { input: "{}", encoding: "utf8" }).status === 2);
check("no --out exits 2", spawnSync("node", [builder], { input: "{}", encoding: "utf8" }).status === 2);
check("an empty board still builds", build({}).status === 0);

const rawTemplate = readFileSync(`${plugin}/skills/triage/templates/board.html`, "utf8");
const rawStyle = /<style>([^]*?)<\/style>/i.exec(rawTemplate)?.[1] ?? "";
check("the template defines no literal palette color", !/#[0-9a-fA-F]{3,8}(?![0-9a-fA-F])|rgb\(|hsl\(/i.test(rawStyle));
check("default board embeds shipped token layer, toggle, comment box and focus floor",
  page.includes("--ivory: #FAF9F5;") &&
  !page.includes('class="rv-brand"') &&
  page.includes('data-rv-theme="system" aria-pressed="true"') &&
  page.includes('data-rv-theme="light"') &&
  page.includes('data-rv-theme="dark"') &&
  page.includes('data-rv-note="note"') &&
  page.includes("outline: 3px solid var(--focus)"));

const brandRepo = `${work}/brand-repo`;
const emptyHome = `${work}/empty-home`;
mkdirSync(`${brandRepo}/docs/conventions`, { recursive: true });
mkdirSync(emptyHome, { recursive: true });
spawnSync("git", ["init", "-q", brandRepo], { encoding: "utf8" });
writeFileSync(`${brandRepo}/docs/conventions/rendered-views.yaml`, [
  "branding:",
  "  palette:",
  "    light:",
  '      bg: "#F8F4EC"',
  '      muted: "#595954"',
  '      link: "#1A4D8F"',
  '      fg: "#CCCCCC"',
  "  type:",
  '    sans: "IBM Plex Sans, sans-serif"',
  "  logo:",
  '    svg: \'<svg viewBox="0 0 16 16" xmlns="http://www.w3.org/2000/svg"><circle cx="8" cy="8" r="6" fill="#1A4D8F"/></svg>\'',
  '    label: "Acme Triage"',
].join("\n") + "\n");
const brandEnv = { ...process.env, CLAUDE_PROJECT_DIR: brandRepo, HOME: emptyHome, USERPROFILE: emptyHome };
delete brandEnv.CLAUDE_PLUGIN_OPTION_BRANDING;
const brandedOut = `${work}/branded-board.html`;
const branded = spawnSync("node", [builder, "--out", brandedOut], { input: JSON.stringify({ repo: "o/r", generated: "2026-10-03", items: items.slice(0, 2) }), encoding: "utf8", env: brandEnv });
const brandedPage = branded.status === 0 ? readFileSync(brandedOut, "utf8") : "";
check("branded board builds and passes interactive profile", branded.status === 0 && validateView(brandedPage).ok, branded.stderr || validateView(brandedPage).failures);
check("branded board emits contrast-floor notice on stderr", branded.stderr.includes("notice:") && branded.stderr.includes("fg"));
const brandedStyle = /<style>([^]*?)<\/style>/i.exec(brandedPage)?.[1] ?? "";
check("branded board strips all leading token header comments", !brandedStyle.includes("GENERATED") && !brandedStyle.includes("Provenance:"));
check("branded board applies palette, type, logo slot and enforces contrast floor",
  brandedPage.includes("--bg: #F8F4EC;") &&
  brandedPage.includes("--link: #1A4D8F;") &&
  !brandedPage.includes("--fg: #CCCCCC;") &&
  brandedPage.includes("--sans: IBM Plex Sans, sans-serif;") &&
  brandedPage.includes('<div class="rv-bar"><div class="rv-brand"><svg viewBox="0 0 16 16"') &&
  brandedPage.includes('<span class="rv-brand-label">Acme Triage</span>') &&
  brandedPage.includes('data-rv-theme="dark"') &&
  brandedPage.includes('data-rv-note="note"') &&
  brandedPage.includes("outline: 3px solid var(--focus)"));
const optOut = `${work}/opt-board.html`;
const optEnv = { ...process.env, CLAUDE_PROJECT_DIR: emptyHome, HOME: emptyHome, USERPROFILE: emptyHome };
delete optEnv.CLAUDE_PLUGIN_OPTION_BRANDING;
const optRun = spawnSync("node", [builder, "--out", optOut, "--branding-option", '{"logo":{"label":"CLI Triage"}}'], { input: JSON.stringify({ repo: "o/r", generated: "2026-10-03", items: items.slice(0, 2) }), encoding: "utf8", env: optEnv });
const optPage = optRun.status === 0 ? readFileSync(optOut, "utf8") : "";
check("--branding-option passes userConfig branding into board", optRun.status === 0 && optPage.includes('<span class="rv-brand-label">CLI Triage</span>'), optRun.stderr);

const userViews = `${work}/src/views`;
mkdirSync(`${userViews}/subdir-keep`, { recursive: true });
const baseSec = 1_700_000_000;
for (let i = 1; i <= 12; i += 1) {
  const f = `${userViews}/user-${String(i).padStart(2, "0")}.html`;
  writeFileSync(f, `<html>user ${i}</html>`);
  const t = new Date((baseSec + i * 10) * 1000);
  utimesSync(f, t, t);
}
const noPluginEnv = { ...process.env };
delete noPluginEnv.CLAUDE_PLUGIN_DATA;
const userOut = `${userViews}/board.html`;
const userRunUnset = spawnSync("node", [builder, "--out", userOut], {
  input: JSON.stringify({ items: [{ number: 1, title: "t" }] }),
  encoding: "utf8",
  env: noPluginEnv,
});
check(
  "arbitrary --out .../src/views/board.html does not prune siblings when CLAUDE_PLUGIN_DATA is unset",
  userRunUnset.status === 0 && existsSync(`${userViews}/user-01.html`) && existsSync(`${userViews}/subdir-keep`) && readdirSync(userViews).length === 14,
  `status=${userRunUnset.status} entries=${readdirSync(userViews).length}`,
);

const pdata = `${work}/plugin-data`;
mkdirSync(`${pdata}/views`, { recursive: true });
for (let i = 1; i <= 12; i += 1) {
  const f = `${pdata}/views/old-${String(i).padStart(2, "0")}.html`;
  writeFileSync(f, `<html>old ${i}</html>`);
  const t = new Date((baseSec + i * 10) * 1000);
  utimesSync(f, t, t);
}
const pluginEnv = { ...process.env, CLAUDE_PLUGIN_DATA: pdata };
const userRunOther = spawnSync("node", [builder, "--out", userOut], {
  input: JSON.stringify({ items: [{ number: 1, title: "t" }] }),
  encoding: "utf8",
  env: pluginEnv,
});
check(
  "arbitrary --out .../src/views/board.html does not prune siblings even when CLAUDE_PLUGIN_DATA is set elsewhere",
  userRunOther.status === 0 && existsSync(`${userViews}/user-01.html`) && existsSync(`${userViews}/subdir-keep`) && readdirSync(userViews).length === 14,
  `status=${userRunOther.status} entries=${readdirSync(userViews).length}`,
);

const managedOut = `${pdata}/views/board-latest.html`;
const managedRun = spawnSync("node", [builder, "--out", managedOut], {
  input: JSON.stringify({ items: [{ number: 1, title: "t" }] }),
  encoding: "utf8",
  env: pluginEnv,
});
check(
  "managed CLAUDE_PLUGIN_DATA/views prunes to keep 10 including current board",
  managedRun.status === 0 && existsSync(managedOut) && readdirSync(`${pdata}/views`).length === 10 && !existsSync(`${pdata}/views/old-01.html`),
  `status=${managedRun.status} entries=${readdirSync(`${pdata}/views`).length}`,
);

const linkTarget = `${work}/link-target.txt`;
writeFileSync(linkTarget, "untouched");
const fileLink = `${work}/board-link.html`;
symlinkSync(linkTarget, fileLink);
const fileLinkRun = spawnSync("node", [builder, "--out", fileLink], {
  input: JSON.stringify({ items: [{ number: 1, title: "t" }] }),
  encoding: "utf8",
  env: noPluginEnv,
});
check(
  "symlinked --out file is refused without modifying target",
  fileLinkRun.status === 2 && readFileSync(linkTarget, "utf8") === "untouched",
  `status=${fileLinkRun.status}`,
);

const realDir = `${work}/real-dir`;
mkdirSync(realDir, { recursive: true });
const dirLink = `${work}/dir-link`;
symlinkSync(realDir, dirLink);
const dirLinkRun = spawnSync("node", [builder, "--out", `${dirLink}/board.html`], {
  input: JSON.stringify({ items: [{ number: 1, title: "t" }] }),
  encoding: "utf8",
  env: noPluginEnv,
});
check(
  "symlinked parent directory is refused without writing inside target",
  dirLinkRun.status === 2 && !existsSync(`${realDir}/board.html`),
  `status=${dirLinkRun.status}`,
);

// Browser.
if (!chrome) {
  console.log("SKIP: browser check, no Chrome or Chromium found (set CHROME to run it)");
} else {
  build({ repo: hostile[0], generated: hostile[1], title: hostile[3], items });
  const file = `${work}/board.html`;
  const dom = spawnSync(chrome, ["--headless", "--no-sandbox", "--disable-gpu", "--dump-dom", pathToFileURL(file).href], {
    encoding: "utf8",
    timeout: 60000,
  }).stdout ?? "";
  check("browser: the runtime runs under the page's policy from file://", dom.includes('class="rv-ready"'), dom.slice(0, 200));
  check("browser: rows render with builder ids", dom.includes('id="bystate-1-srows-1"') && dom.includes('id="bylabel-1-lrows-1"'));
  check("browser: no hostile script or handler ran", !/<title>pwned|<html[^>]*pwned/.test(dom));
  check("browser: hostile markup stays text", !/<img|<svg onload|<b>pwned/i.test(dom) && dom.includes("&lt;img src=x"));
  check("browser: act rows carry builder ids as their pick values", dom.includes('id="items-1"') && dom.includes('value="items-7"'));
  check("browser: with no session the board says so and stays usable", dom.includes("No session is connected."));
}

if (failed) {
  console.error(`${failed} check(s) failed`);
  process.exit(1);
}
console.log("all triage-board checks passed");
NODE
