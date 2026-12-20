#!/usr/bin/env bash
# test-scope: plugins/machine-health/.claude-plugin/plugin.json
# Exit 0 clean, 1 findings, 2 environment (node or a Chrome or Chromium binary missing).
set -euo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 2

if ! command -v node >/dev/null 2>&1; then
  echo "checkup-view: node not found on PATH" >&2
  exit 2
fi

native() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }
unix() { if command -v cygpath >/dev/null 2>&1; then cygpath -u "$1"; else printf '%s\n' "$1"; fi; }

chrome="${CHROME:-}"
if [[ -z "$chrome" ]]; then
  candidates=(google-chrome google-chrome-stable chromium chromium-browser
    "$HOME"/.cache/ms-playwright/chromium_headless_shell-*/chrome-*/chrome-headless-shell)
  [[ -z "${PROGRAMFILES:-}" ]] || candidates+=("$(unix "$PROGRAMFILES")/Google/Chrome/Application/chrome.exe")
  [[ -z "${LOCALAPPDATA:-}" ]] || candidates+=("$(unix "$LOCALAPPDATA")"/ms-playwright/chromium_headless_shell-*/chrome-*/chrome-headless-shell.exe)
  for candidate in "${candidates[@]}"; do
    if [[ -x "$candidate" ]]; then
      chrome="$candidate"
      break
    elif command -v "$candidate" >/dev/null 2>&1; then
      chrome="$(command -v "$candidate")"
      break
    fi
  done
fi
if [[ -z "$chrome" ]]; then
  echo "checkup-view: no Chrome or Chromium found (set CHROME); the row-id parity check cannot run" >&2
  exit 2
fi

work="$(mktemp -d)" || exit 2
trap 'rm -rf "$work"' EXIT

node --input-type=module - "$(native "$PLUGIN_DIR")" "$(native "$work")" "$(native "$chrome")" "${CHECKUP_SCREENSHOTS:-}" <<'NODE'
import { mkdirSync, readFileSync, writeFileSync, existsSync, readdirSync } from "node:fs";
import { spawn, spawnSync } from "node:child_process";
import { pathToFileURL } from "node:url";

const [plugin, work, chrome, shots] = process.argv.slice(2);
const builder = `${plugin}/skills/audit/scripts/build-checkup-view.mjs`;
const { validateView, buildView, ViewBuildError } = await import(pathToFileURL(`${plugin}/lib/view-builder.mjs`).href);
const { toCheckupData, withRunChoice } = await import(pathToFileURL(builder).href);
const template = readFileSync(`${plugin}/skills/audit/templates/checkup.html`, "utf8");

let failed = 0;
const check = (name, cond, detail) => {
  if (cond) {
    console.log(`ok: ${name}`);
  } else {
    console.error(`FAIL: ${name}${detail === undefined ? "" : ` - ${detail}`}`);
    failed += 1;
  }
};

const hostile = [
  "<script>globalThis.pwned = 1</script>",
  '<img src=x onerror="document.title=\'pwned\'">',
  "javascript:document.title='pwned'",
  "<svg onload=\"document.title='pwned'\"><script>1</script></svg>",
  '</script><script>document.title="pwned"</script>',
  '"><b>pwned</b>',
  "<!-- pwned",
];
const stamp = "2026-10-21T120000000Z";
const key = (n) => `ext:${String(n).padStart(16, "0")}`;
// A Defender exclusion value is withheld from the page, its data and the id map (check catalog).
const canary = "exclusion-canary-7f3a";
const canaryPath = "D:\\Hidden\\" + canary;
const exclusionKey = "exclusion:0011223344556677";
// Expected ids, worked out by hand from this fixture: checks sort worst first (CRIT, WARN,
// UNKNOWN, INFO, OK), then in input order, so disk is area 1, ext area 2, svc area 3,
// defender-exclusions area 4, ok area 5.
const latest = {
  run_id: "2026-10-21T07:00:00.0000000-05:00",
  hostname: hostile[0],
  elevated: false,
  checks: [
    {
      id: "browser-extensions", severity: "WARN", summary: hostile[1],
      detail: { items: [
        { key: key(1), severity: "WARN", muted: false, title: hostile[2], path: hostile[3] },
        { key: null, severity: "INFO", muted: false, title: hostile[4], unkeyed_reason: "id unread" },
        { key: key(3), severity: "INFO", muted: true, title: "already muted" },
        { key: "not a key", severity: "INFO", muted: false, title: hostile[5] },
        { key: key(5), severity: "INFO", muted: false, title: hostile[6] },
      ] },
    },
    { id: "services", severity: "INFO", summary: "fine", detail: { items: [{ key: key(6), severity: "INFO", muted: false, title: "svc" }] } },
    { id: "disk-space", severity: "CRIT", summary: hostile[3], detail: { free_pct: 3 } },
    {
      id: "defender-exclusions", severity: "INFO", summary: "1 exclusion",
      detail: { items: [
        { key: exclusionKey, severity: "INFO", muted: false, title: `path exclusion: ${canaryPath}`, exclusion_type: "path", value: canaryPath, expected: false },
      ] },
    },
    { id: "<bad id>", severity: "OK", summary: "ok", detail: { items: [{ key: key(7), severity: "OK", muted: false, title: "t" }] } },
  ],
};
const expectedRows = {
  "areas-2-items-1-mute-1": { action: "mute", check_id: "browser-extensions", finding_key: key(1), label: hostile[2] },
  "areas-2-items-5-mute-1": { action: "mute", check_id: "browser-extensions", finding_key: key(5), label: hostile[6] },
  "areas-3-items-1-mute-1": { action: "mute", check_id: "services", finding_key: key(6), label: "svc" },
  "areas-4-items-1-mute-1": { action: "mute", check_id: "defender-exclusions", finding_key: exclusionKey, label: "(exclusion value withheld) path" },
  "remediations-1": { action: "approve", remediation_id: "restart-stopped-service" },
  "remediations-2": { action: "approve", remediation_id: "clear-temp-files" },
};

// Pure data step.
const { data, rows } = toCheckupData(latest, ["restart-stopped-service", "clear-temp-files"], "health-x.md");
check("areas sort worst first", data.areas.map((a) => a.title).join(",") === "disk-space,browser-extensions,services,defender-exclusions,<bad id>", data.areas.map((a) => a.title));
check("the run row names the report it was given", data.run[0].report === "health-x.md", data.run[0].report);
check("a run without discovery_path has no notes", !Object.hasOwn(data.run[0], "notes"), JSON.stringify(data.run[0]));
for (const [name, path] of [["a Windows path", "D:\\Reports\\reports\\discovery-2026-10-21T120000000Z.md"], ["a forward-slash path", "D:/Reports/reports/discovery-2026-10-21T120000000Z.md"]]) {
  const scheduled = toCheckupData({ ...latest, discovery_path: path }, [], "health-x.md").data.run[0];
  check(`the notes name the discovery file alone, from ${name}`, scheduled.notes === "discovery-2026-10-21T120000000Z.md", scheduled.notes);
}
check("an item whose key is not a FindingKey says it cannot be muted", data.areas[1].items[3].detail === "cannot be muted", data.areas[1].items[3].detail);
check("an exclusion item shows the withheld placeholder and no value",
  data.areas[3].items[0].title === "(exclusion value withheld) path" && !JSON.stringify(data.areas[3]).includes(canary), JSON.stringify(data.areas[3]));
check("a remediation shows its id and nothing else",
  JSON.stringify(data.remediations) === JSON.stringify([{ title: "restart-stopped-service" }, { title: "clear-temp-files" }]), JSON.stringify(data.remediations));
check("the id map offers a mute only for keyed, unmuted items of an id-shaped check", JSON.stringify(rows) === JSON.stringify(expectedRows), JSON.stringify(rows));
check("an item with no key carries no mute pick", data.areas[1].items[1].mute.length === 0 && data.areas[1].items[1].detail === "cannot be muted");
let threw = false;
try { toCheckupData({}, []); } catch { threw = true; }
check("latest.json with no checks array is refused", threw);

// The CLI build.
const latestPath = `${work}/latest.json`;
const views = `${work}/views`;
mkdirSync(views);
const notesFile = `discovery-${stamp}.md`;
writeFileSync(latestPath, `\ufeff${JSON.stringify({ ...latest, discovery_path: `D:\\Reports\\reports\\${notesFile}` })}`);
const args = ["--latest", latestPath, "--views-dir", views, "--run-stamp", stamp, "--remediations", "restart-stopped-service,clear-temp-files", "--report", "decision-report.md"];
const runBuilder = (argv) => spawnSync("node", [builder, ...argv], { encoding: "utf8", timeout: 60000 });
const run = runBuilder(args);
check("a page builds", run.status === 0, run.stderr);
check("the builder writes exactly the run's three files",
  readdirSync(views).sort().join(",") === [`checkup-${stamp}.html`, `checkup-${stamp}.ids.json`, `checkup-${stamp}.json`].join(","), readdirSync(views));
const page = readFileSync(`${views}/checkup-${stamp}.html`, "utf8");
const ids = JSON.parse(readFileSync(`${views}/checkup-${stamp}.ids.json`, "utf8"));
check("the id map names its format and run", ids.format === "checkup-ids/1" && ids.run_id === latest.run_id && /^[0-9a-f]{64}$/.test(ids.page_sha256));
check("the id map rows match the data step", JSON.stringify(ids.rows) === JSON.stringify(expectedRows));
check("the run row names the run's report", JSON.parse(readFileSync(`${views}/checkup-${stamp}.json`, "utf8")).run[0].report === "decision-report.md");
for (const suffix of [".html", ".json", ".ids.json"]) {
  check(`no exclusion value reaches checkup-${stamp}${suffix}`, !readFileSync(`${views}/checkup-${stamp}${suffix}`, "utf8").includes(canary));
}

// Interactive profile.
const result = validateView(page);
check("the built page passes the interactive profile", result.ok, result.failures);
check("a page with an extra script fails the profile", !validateView(page.replace("</main>", "<script>1</script></main>")).ok);
check("a page with an inline handler fails the profile", !validateView(page.replace("<main ", '<main onclick="x" ')).ok);

// Hostile text stays data.
const block = /<script type="application\/json" id="rv-data">[^]*?<\/script>/.exec(page)[0];
const outside = page.replace(block, "");
check("no hostile string reaches the markup outside the data block", !/pwned|onerror|javascript:|onload/.test(outside));
check("the page carries exactly two scripts", (page.match(/<script/g) ?? []).length === 2);
check("the data block holds no raw <", !block.slice(block.indexOf(">") + 1, -"</script>".length).includes("<"));

// The hidden run choice.
const lower = stamp.toLowerCase();
check("the builder accepts the inserted run select", page.includes(`<select data-rv-choice="run" hidden><option value="${lower}">`));
let refused = null;
try {
  buildView({ profile: "interactive", template: template.replace('value="run-stamp"', `value="${stamp}"`), data });
} catch (err) {
  refused = err;
}
check("the builder refuses a run value that is not an opaque token", refused instanceof ViewBuildError && refused.failures.includes("opaque:value"), refused?.message);
threw = false;
try { withRunChoice(template.replace('value="run-stamp"', ""), stamp); } catch { threw = true; }
check("a template without the run placeholder is refused", threw);
const badStamp = runBuilder([...args.slice(0, 5), "../x", ...args.slice(6)]);
check("a malformed run stamp exits 2", badStamp.status === 2, badStamp.status);
check("an unknown flag exits 2", runBuilder([...args, "--out", "x"]).status === 2);
writeFileSync(`${work}/bad.json`, "not json");
check("latest.json that is not JSON exits 1", runBuilder(["--latest", `${work}/bad.json`, ...args.slice(2)]).status === 1);

const rawStyle = /<style>([^]*?)<\/style>/i.exec(template)?.[1] ?? "";
check("the template defines no literal palette color", !/#[0-9a-fA-F]{3,8}(?![0-9a-fA-F])|rgb\(|hsl\(/i.test(rawStyle));
check("default page embeds shipped token layer, toggle, comment box and focus floor",
  page.includes("--ivory: #FAF9F5;") &&
  !page.includes('class="rv-brand"') &&
  page.includes('data-rv-theme="system" aria-pressed="true"') &&
  page.includes('data-rv-theme="light"') &&
  page.includes('data-rv-theme="dark"') &&
  page.includes('data-rv-note="notes"') &&
  page.includes("outline: 3px solid var(--focus)"));

const brandRepo = `${work}/brand-repo`;
const brandViews = `${work}/brand-views`;
const emptyHome = `${work}/empty-home`;
mkdirSync(`${brandRepo}/docs/conventions`, { recursive: true });
mkdirSync(brandViews, { recursive: true });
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
  '    label: "Acme Health"',
].join("\n") + "\n");
const brandEnv = { ...process.env, CLAUDE_PROJECT_DIR: brandRepo, HOME: emptyHome, USERPROFILE: emptyHome };
delete brandEnv.CLAUDE_PLUGIN_OPTION_BRANDING;
const brandedRun = spawnSync("node", [builder, "--latest", latestPath, "--views-dir", brandViews, "--run-stamp", stamp, "--remediations", "restart-stopped-service", "--report", "decision-report.md"], { encoding: "utf8", timeout: 60000, env: brandEnv });
const brandedPage = brandedRun.status === 0 ? readFileSync(`${brandViews}/checkup-${stamp}.html`, "utf8") : "";
check("branded checkup page builds and passes interactive profile", brandedRun.status === 0 && validateView(brandedPage).ok, brandedRun.stderr || validateView(brandedPage).failures);
check("branded checkup emits contrast-floor notice on stderr", brandedRun.stderr.includes("notice:") && brandedRun.stderr.includes("fg"));
const brandedStyle = /<style>([^]*?)<\/style>/i.exec(brandedPage)?.[1] ?? "";
check("branded checkup strips all leading token header comments", !brandedStyle.includes("GENERATED") && !brandedStyle.includes("Provenance:"));
check("branded checkup applies palette, type, logo slot and enforces contrast floor",
  brandedPage.includes("--bg: #F8F4EC;") &&
  brandedPage.includes("--link: #1A4D8F;") &&
  !brandedPage.includes("--fg: #CCCCCC;") &&
  brandedPage.includes("--sans: IBM Plex Sans, sans-serif;") &&
  brandedPage.includes('<div class="rv-bar"><div class="rv-brand"><svg viewBox="0 0 16 16"') &&
  brandedPage.includes('<span class="rv-brand-label">Acme Health</span>') &&
  brandedPage.includes('data-rv-theme="dark"') &&
  brandedPage.includes('data-rv-note="notes"') &&
  brandedPage.includes("outline: 3px solid var(--focus)"));
const optViews = `${work}/opt-views`;
mkdirSync(optViews, { recursive: true });
const optEnv = { ...process.env, CLAUDE_PROJECT_DIR: emptyHome, HOME: emptyHome, USERPROFILE: emptyHome };
delete optEnv.CLAUDE_PLUGIN_OPTION_BRANDING;
const optRun = spawnSync("node", [builder, "--latest", latestPath, "--views-dir", optViews, "--run-stamp", stamp, "--remediations", "restart-stopped-service", "--report", "decision-report.md", "--branding-option", '{"logo":{"label":"CLI Health"}}'], { encoding: "utf8", timeout: 60000, env: optEnv });
const optPage = optRun.status === 0 ? readFileSync(`${optViews}/checkup-${stamp}.html`, "utf8") : "";
check("--branding-option passes userConfig branding into checkup page", optRun.status === 0 && optPage.includes('<span class="rv-brand-label">CLI Health</span>'), optRun.stderr);

// Headless browser over the DevTools protocol.
const profile = `${work}/profile`;
const browser = spawn(chrome, ["--headless=new", "--no-sandbox", "--disable-gpu", "--no-first-run", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "about:blank"], { stdio: "ignore" });
const exited = new Promise((resolve) => browser.once("exit", resolve));
const deadline = Date.now() + 60000;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const portFile = `${profile}/DevToolsActivePort`;
while (!existsSync(portFile) || readFileSync(portFile, "utf8").split("\n").length < 2) {
  if (Date.now() > deadline) {
    console.error("FAIL: the browser opened no DevTools port within 60 s");
    browser.kill();
    process.exit(1);
  }
  await sleep(200);
}
const port = readFileSync(portFile, "utf8").split("\n")[0].trim();
let targets = [];
while (!targets.some((t) => t.type === "page") && Date.now() < deadline) {
  targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
  if (!targets.some((t) => t.type === "page")) await sleep(200);
}
const socket = new WebSocket(targets.find((t) => t.type === "page").webSocketDebuggerUrl);
await new Promise((resolve, reject) => { socket.onopen = resolve; socket.onerror = reject; });
let seq = 0;
const pending = new Map();
socket.onmessage = (event) => {
  const msg = JSON.parse(event.data);
  if (pending.has(msg.id)) {
    pending.get(msg.id)(msg);
    pending.delete(msg.id);
  }
};
const send = (method, params = {}) => new Promise((resolve) => {
  seq += 1;
  pending.set(seq, resolve);
  socket.send(JSON.stringify({ id: seq, method, params }));
});
const evaluate = async (expression) => (await send("Runtime.evaluate", { expression, returnByValue: true, awaitPromise: true })).result?.result?.value;

await send("Page.enable");
await send("Page.navigate", { url: pathToFileURL(`${views}/checkup-${stamp}.html`).href });
while (!(await evaluate("document.documentElement.classList.contains('rv-ready')")) && Date.now() < deadline) await sleep(200);
check("browser: the runtime runs under the page's policy from file://", await evaluate("document.documentElement.classList.contains('rv-ready')"));
const pickValues = await evaluate("[...document.querySelectorAll('input[data-rv-pick]')].map((p) => p.value)");
check("browser: runtime row ids equal the builder's id map rows",
  JSON.stringify([...pickValues].sort()) === JSON.stringify(Object.keys(ids.rows).sort()), JSON.stringify(pickValues));
check("browser: no hostile script or handler ran", (await evaluate("document.title + String(globalThis.pwned)")) === "Machine health checkupundefined");
check("browser: no remediation row carries an empty line",
  (await evaluate("[...document.querySelectorAll('[data-rv-each=\"remediations\"] > li')].every((li) => li.textContent.trim() !== '' && [...li.querySelectorAll('p, span, strong')].every((e) => e.textContent.trim() !== ''))")) === true);
check("browser: the header shows the research notes file name",
  (await evaluate("document.querySelector('header [data-rv-text=\"notes\"]').textContent")) === notesFile);
check("browser: hostile markup stays text", (await evaluate("document.querySelectorAll('main img, main svg, main b').length")) === 0 &&
  (await evaluate("document.body.textContent.includes('<img src=x')")));

await evaluate(`(() => {
  document.querySelector('input[value="areas-2-items-1-mute-1"]').click();
  document.querySelector('input[value="remediations-2"]').click();
  document.getElementById('notes').value = 'expected on this host';
  document.querySelector('button[data-rv-copy]').click();
})()`);
await sleep(300);
const payload = await evaluate("document.querySelector('[data-rv-out]').textContent");
check("browser: the copied payload carries the picks, the lowercased run stamp and the note",
  payload === `checkup-picks\npicked: areas-2-items-1-mute-1 remediations-2\nrun: ${lower}\nnotes: expected on this host`, JSON.stringify(payload));
await evaluate("document.querySelector('button[data-rv-theme=\"dark\"]').click()");
check("browser: the theme toggle sets data-theme and updates aria-pressed",
  (await evaluate("document.documentElement.getAttribute('data-theme')")) === "dark" &&
  (await evaluate("document.querySelector('button[data-rv-theme=\"dark\"]').getAttribute('aria-pressed')")) === "true");

if (shots) {
  mkdirSync(shots, { recursive: true });
  await evaluate("document.querySelectorAll('details').forEach((d) => { d.open = true; })");
  for (const theme of ["light", "dark"]) {
    await send("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: theme }] });
    const shot = await send("Page.captureScreenshot", { format: "png", captureBeyondViewport: true });
    writeFileSync(`${shots}/checkup-${theme}.png`, Buffer.from(shot.result.data, "base64"));
    console.log(`saved: ${shots}/checkup-${theme}.png`);
  }
}

// Wait for the browser process to exit, not for a reply: Chrome can drop the socket before it
// answers Browser.close, and a browser still shutting down writes into the profile the EXIT
// trap removes.
socket.send(JSON.stringify({ id: ++seq, method: "Browser.close" }));
let timer;
const closed = await Promise.race([exited.then(() => true), new Promise((resolve) => { timer = setTimeout(resolve, 10000, false); })]);
clearTimeout(timer);
if (!closed) {
  browser.kill("SIGKILL");
  await exited;
}
socket.close();
check("browser: the browser exits before its profile is removed", browser.exitCode !== null || browser.signalCode !== null);

if (failed) {
  console.error(`${failed} check(s) failed`);
  process.exit(1);
}
console.log("all checkup-view checks passed");
NODE
