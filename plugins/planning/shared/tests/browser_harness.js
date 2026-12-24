"use strict";
const { execFileSync, spawnSync } = require("node:child_process");
const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const zlib = require("node:zlib");

const here = __dirname, shared = path.resolve(here, "..");

/** playwright-core from node_modules, else from the playwright-cli install (it bundles one). */
function loadPlaywright() {
  for (const name of ["playwright-core", "playwright"]) { try { return require(name); } catch {} }
  const find = 'p=$(command -v playwright-cli) && { cygpath -w "$p" 2>/dev/null || printf %s "$p"; }';
  const cli = spawnSync("bash", ["-c", find], { encoding: "utf8" }).stdout.trim();
  if (!cli) return null;
  let dir = path.dirname(fs.realpathSync(cli));
  for (let i = 0; i < 6 && dir !== path.dirname(dir); i++, dir = path.dirname(dir)) {
    const nm = path.join(dir, "node_modules");
    const tries = [path.join(nm, "playwright-core"), path.join(dir, "install", "global", "node_modules", "playwright-core")];
    for (const sub of [".mise", ".pnpm"]) {
      try { for (const e of fs.readdirSync(path.join(nm, sub))) if (/^playwright-core@/.test(e)) tries.push(path.join(nm, sub, e, "node_modules", "playwright-core")); } catch {}
    }
    for (const t of tries) { try { return require(t); } catch {} }
  }
  return null;
}

const freePort = () => new Promise((res, rej) => { const s = net.createServer(); s.unref(); s.on("error", rej); s.listen(0, "127.0.0.1", () => { const { port } = s.address(); s.close(() => res(port)); }); });
/** run(port) on a spare port. A port is spare when asked for and can be taken (by another suite, or a browser's own
 *  connection) before the server binds it, so a clash tries a new one, three times at most. */
async function upOnSparePort(run) {
  for (let tries = 1; ; tries++) {
    try { return run(await freePort()); } catch (e) { if (tries === 3 || !/Address already in use|is busy/.test(String(e.message))) throw e; }
  }
}
/** The guest key of the session in `dir`: a new session has one, and its guest link carries it as #join=. */
const guestKey = dir => JSON.parse(fs.readFileSync(path.join(dir, "state.json"), "utf8")).session.guestKey;
const joinKeys = new Map();

const fake = path.join(here, "fixtures", process.platform === "win32" ? "fake_cloudflared.py" : "fake-cloudflared.sh");

/** A suite's run: a temp folder, sessions it starts (stopped at the end), and PASS/FAIL lines. */
function suite(name) {
  const env = { ...process.env, SHARED_CLOUDFLARED: process.env.SHARED_CLOUDFLARED || fake, WATCH_ID: name };
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), `shared-${name}-`));
  const dirs = [], results = [];
  const share = (dir, ...args) => {
    const out = execFileSync("bash", [path.join(shared, "share.sh"), "--dir", dir, ...args], { env, encoding: "utf8", timeout: 90000 });
    return JSON.parse(out.trim().split("\n").filter(l => l.startsWith("{")).pop());
  };
  const apply = (dir, ops) => { const f = path.join(dir, "ops.json"); fs.writeFileSync(f, JSON.stringify({ ops })); return share(dir, "apply", "--file", f); };
  /** A fresh session on a spare port: {dir, localUrl, ownerUrl, guestKey}. */
  async function start(slug) {
    const dir = path.join(tmp, "topic", "shared", slug); dirs.push(dir);
    const up = await upOnSparePort(port => share(dir, "ensure-running", "--guest-port", String(port)));
    const key = guestKey(dir);
    joinKeys.set(new URL(up.localUrl).origin, key);
    return { dir, localUrl: up.localUrl, ownerUrl: fs.readFileSync(up.ownerLinkFile, "utf8").trim(), guestKey: key };
  }
  /** Save bytes in the session's staging folder and add them as an asset; returns its id. */
  function asset(dir, file, bytes) {
    const p = path.join(dir, "staging", file);
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, bytes);
    return apply(dir, [{ op: "add-asset", path: p }]).results[0].id;
  }
  const ok = (what, pass, detail) => results.push(`${pass ? "PASS" : "FAIL"} ${what}${detail !== undefined && !pass ? `  [${detail}]` : ""}`);
  function finish() {
    for (const d of dirs) { try { share(d, "stop"); } catch {} }
    fs.rmSync(tmp, { recursive: true, force: true });
    for (const line of results) console.log(line);
    const failed = results.filter(l => !l.startsWith("PASS")).length;
    console.log(`${name}: ${results.length - failed} passed, ${failed} failed`);
    return failed ? 1 : 0;
  }
  return { share, apply, start, asset, ok, results, finish };
}

/** Pages that record page errors, console errors, CSP violations and every 429 answer they get. */
function recorder(browser) {
  const errors = [], too = [];
  const pages = [];
  async function open(url, { context = {}, init } = {}) {
    const ctx = await browser.newContext({ viewport: { width: 1400, height: 900 }, ...context });
    await ctx.addInitScript(() => document.addEventListener("securitypolicyviolation", e => { (window.__csp ||= []).push(`${e.violatedDirective} ${e.blockedURI}`); }));
    if (init) await ctx.addInitScript(init.fn, init.arg);
    return openIn(ctx, url);
  }
  /** Another tab in the same browser context: it shares the first tab's localStorage, as a second tab does. A started
   *  session's page with no fragment gets #join=<its guest key>, as the guest link the host shares has. */
  async function openIn(ctx, url) {
    const u = new URL(url), key = joinKeys.get(u.origin);
    if (key && !u.hash) u.hash = `join=${key}`;
    url = u.href;
    const page = await ctx.newPage();
    page.on("pageerror", e => errors.push(String(e)));
    page.on("console", m => { if (m.type() === "error") errors.push(m.text()); });
    page.on("response", r => { if (r.status() === 429) too.push(`${r.request().method()} ${new URL(r.url()).pathname}`); });
    await page.goto(url);
    pages.push(page);
    return page;
  }
  async function cspViolations() {
    const out = [];
    for (const p of pages) if (!p.isClosed()) out.push(...(await p.evaluate(() => window.__csp || []).catch(() => [])));
    return out;
  }
  return { open, openIn, errors, too, cspViolations };
}

/** True once fn(arg) is truthy in the page, false on timeout. A predicate that throws ends the wait at once and lands in
 *  the page errors, so one that can run while the page reloads reads window.Core with ?. (it is unset until core.js runs). */
const until = (page, fn, arg, timeout = 8000) => page.waitForFunction(fn, arg, { timeout }).then(() => true).catch(() => false);
const snap = page => page.evaluate(() => window.Core.snapshot());

/** In the page (through settled): true once #app's theme is `theme`, no finite animation or transition on the read set
 *  runs, and the read set's styles (and boxes, with rects) read the same two frames apart; false once `ms` pass first.
 *  An infinite animation (a shimmer, the typing dots) never ends, so it is not waited for and the element it moves is
 *  left out of the read. */
async function settledIn({ theme, sel, styles, rects, ms }) {
  const end = performance.now() + ms, frame = () => new Promise(r => requestAnimationFrame(() => r()));
  const want = theme ?? (matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark");
  const set = () => new Set(document.querySelectorAll(sel));
  const moving = () => { const s = set(); return document.getAnimations().filter(a => a.playState === "running" && a.effect?.getComputedTiming().endTime !== Infinity && s.has(a.effect.target)); };
  const read = () => {
    const loops = new Set(document.getAnimations().filter(a => a.effect?.getComputedTiming().endTime === Infinity).map(a => a.effect.target));
    return [...set()].filter(e => !loops.has(e)).map(e => {
      const c = getComputedStyle(e), r = rects ? e.getBoundingClientRect() : null;
      return styles.map(p => c[p]).join(" ") + (r ? ` ${r.x},${r.y},${r.width},${r.height}` : "");
    }).join("|");
  };
  const themed = () => Object.is(theme, false) || document.getElementById("app")?.dataset.theme === want;
  await Promise.race([document.fonts.ready, new Promise(r => setTimeout(r, ms))]);
  while (performance.now() < end) {
    const run = moving();
    if (run.length) { await Promise.race([Promise.all(run.map(a => a.finished.catch(() => {}))), new Promise(r => setTimeout(r, Math.max(0, end - performance.now())))]); continue; }
    if (!themed()) { await frame(); continue; }
    const before = read();
    await frame(); await frame();
    if (themed() && !moving().length && read() === before) return true;
  }
  return false;
}
/** True once the page holds still (settledIn), false if it has not within `timeout` ms: fold it into the check that reads
 *  colors or boxes next, so a page that never settles fails that check. A transition's computed value is its start value
 *  until a frame ticks it, and a sheet or pop-up measures short of its place while it slides or scales in. The theme to
 *  wait for is the emulated scheme's unless `theme` names one; `theme: false` skips it (a page with no #app). Run it
 *  after any navigation has been awaited: it is one evaluate, and a reload under it throws. */
const settled = (page, { theme, sel = "#app, #app *", styles = ["color", "backgroundColor", "borderTopColor", "opacity"], rects = false, timeout = 10000 } = {}) =>
  page.evaluate(settledIn, { theme, sel, styles, rects, ms: timeout });

/** Join a fresh guest page with a name; resolves to its pid. */
async function joinAs(page, name) {
  await page.waitForSelector("dialog.core-name[open]");
  await page.fill("#core-n", name);
  await page.click("dialog.core-name button");
  await until(page, () => !document.querySelector("dialog.core-name") && !!window.Core.snapshot()?.me);
  return (await snap(page)).me.pid;
}

const pngChunk = (type, data) => {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, "ascii"), data]), crc = Buffer.alloc(4); crc.writeUInt32BE(zlib.crc32(td));
  return Buffer.concat([len, td, crc]);
};
function encodePng(w, h, raw) {
  const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 2;
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), pngChunk("IHDR", ihdr), pngChunk("IDAT", zlib.deflateSync(raw)), pngChunk("IEND", Buffer.alloc(0))]);
}

/** A w x h PNG, light gray with a dark band over rows y0..y1 (a stand-in screenshot with a "button" to mark). */
function png(w, h, [y0, y1] = [-1, -1]) {
  const row = shade => Buffer.concat([Buffer.from([0]), Buffer.alloc(w * 3, shade)]);
  const light = row(0xdd), dark = row(0x33);
  return encodePng(w, h, Buffer.concat(Array.from({ length: h }, (_, y) => (y >= y0 && y <= y1 ? dark : light))));
}

/** Open the question's "Claude on this question" section when it is folded; true once its body shows. */
async function openClaude(page) {
  const t = page.locator(".vf-cltoggle");
  if ((await t.getAttribute("aria-expanded")) !== "true") await t.click();
  return until(page, () => !document.querySelector(".vf-clbody").hidden);
}
async function openInbox(page) {
  if (await page.evaluate(() => document.querySelector(".vf-inboxpage").hidden)) await page.click(".vf-bell");
  return until(page, () => !document.querySelector(".vf-inboxpage").hidden);
}
async function openQuestion(page, text) {
  await page.locator(".vf-q", { hasText: text }).first().click();
  return until(page, t => document.querySelector(".vf-qtext")?.textContent === t, text);
}
async function showView(page, label) {
  const view = page.locator(".vf-bar .vf-seg-btn", { hasText: label }), more = page.locator(".vf-viewopts");
  if (!(await view.isVisible()) && (await more.isVisible())) await more.click();
  await view.click({ timeout: 5000 });
}
module.exports = { loadPlaywright, suite, recorder, until, settled, snap, joinAs, encodePng, png, upOnSparePort, openClaude, openInbox, openQuestion, showView, guestKey };
