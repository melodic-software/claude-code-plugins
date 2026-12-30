"use strict";
const { execFileSync, spawnSync } = require("node:child_process");
const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const zlib = require("node:zlib");

const here = __dirname;
const shared = path.resolve(here, "..");

function loadPlaywright() {
  for (const name of ["playwright-core", "playwright"]) {
    try {
      return require(name);
    } catch {}
  }
  const find =
    'p=$(command -v playwright-cli) && { cygpath -w "$p" 2>/dev/null || printf %s "$p"; }';
  const cli = spawnSync("bash", ["-c", find], { encoding: "utf8" }).stdout.trim();
  if (!cli) return null;
  let dir = path.dirname(fs.realpathSync(cli));
  for (let i = 0; i < 6 && dir !== path.dirname(dir); i++, dir = path.dirname(dir)) {
    const nm = path.join(dir, "node_modules");
    const tries = [
      path.join(nm, "playwright-core"),
      path.join(dir, "install", "global", "node_modules", "playwright-core"),
    ];
    for (const sub of [".mise", ".pnpm"]) {
      try {
        for (const e of fs.readdirSync(path.join(nm, sub)))
          if (/^playwright-core@/.test(e))
            tries.push(path.join(nm, sub, e, "node_modules", "playwright-core"));
      } catch {}
    }
    for (const t of tries) {
      try {
        return require(t);
      } catch {}
    }
  }
  return null;
}

async function launchBrowser(part) {
  const skip = (why) => {
    process.stdout.write(`SKIP: ${why}\n`);
    return null;
  };
  const pw = loadPlaywright();
  if (!pw) return skip(`${part} needs playwright-core (npm ci, or playwright-cli on PATH)`);
  try {
    return await pw.chromium.launch();
  } catch (e) {
    return skip(`no Chromium to launch (${String(e.message).split("\n")[0]})`);
  }
}

const freePort = () =>
  new Promise((res, rej) => {
    const s = net.createServer();
    s.unref();
    s.on("error", rej);
    s.listen(0, "127.0.0.1", () => {
      const { port } = s.address();
      s.close(() => res(port));
    });
  });
async function upOnSparePort(run) {
  for (let tries = 1; ; tries++) {
    try {
      return await run(await freePort());
    } catch (e) {
      if (tries === 3 || !/Address already in use|is busy/.test(String(e.message))) throw e;
    }
  }
}
const STOP_SIGNALS = ["SIGHUP", "SIGINT", "SIGTERM"];
const SIGNAL_EXIT_BASE = 128;

function onceBeforeExit(cleanup) {
  let ran = false;
  const run = () => {
    if (ran) return;
    ran = true;
    cleanup();
  };
  process.on("exit", run);
  for (const signal of STOP_SIGNALS)
    process.once(signal, () => process.exit(SIGNAL_EXIT_BASE + os.constants.signals[signal]));
  return run;
}
const guestKey = (dir) =>
  JSON.parse(fs.readFileSync(path.join(dir, "state.json"), "utf8")).session.guestKey;
const joinKeys = new Map();

const fake = path.join(
  here,
  "fixtures",
  process.platform === "win32" ? "fake_cloudflared.py" : "fake-cloudflared.sh",
);

function suite(name) {
  const env = {
    ...process.env,
    SHARED_CLOUDFLARED: process.env.SHARED_CLOUDFLARED || fake,
    WATCH_ID: name,
  };
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), `shared-${name}-`));
  const dirs = [];
  const results = [];
  const share = (dir, ...args) => {
    const out = execFileSync("bash", [path.join(shared, "share.sh"), "--dir", dir, ...args], {
      env,
      encoding: "utf8",
      timeout: 90000,
    });
    return JSON.parse(
      out
        .trim()
        .split("\n")
        .filter((l) => l.startsWith("{"))
        .pop(),
    );
  };
  const apply = (dir, ops) => {
    const f = path.join(dir, "ops.json");
    fs.writeFileSync(f, JSON.stringify({ ops }));
    return share(dir, "apply", "--file", f);
  };
  async function start(slug) {
    const dir = path.join(tmp, "topic", "shared", slug);
    dirs.push(dir);
    const up = await upOnSparePort((port) =>
      share(dir, "ensure-running", "--guest-port", String(port)),
    );
    const key = guestKey(dir);
    joinKeys.set(new URL(up.localUrl).origin, key);
    return {
      dir,
      localUrl: up.localUrl,
      ownerUrl: fs.readFileSync(up.ownerLinkFile, "utf8").trim(),
      guestKey: key,
    };
  }
  function asset(dir, file, bytes) {
    const p = path.join(dir, "staging", file);
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, bytes);
    return apply(dir, [{ op: "add-asset", path: p }]).results[0].id;
  }
  const ok = (what, pass, detail) =>
    results.push(
      `${pass ? "PASS" : "FAIL"} ${what}${detail !== undefined && !pass ? `  [${detail}]` : ""}`,
    );
  const stopServers = onceBeforeExit(() => {
    for (const d of dirs) {
      try {
        share(d, "stop");
      } catch {}
    }
    fs.rmSync(tmp, { recursive: true, force: true });
  });
  function finish() {
    stopServers();
    for (const line of results) process.stdout.write(`${line}\n`);
    const failed = results.filter((l) => !l.startsWith("PASS")).length;
    process.stdout.write(`${name}: ${results.length - failed} passed, ${failed} failed\n`);
    return failed ? 1 : 0;
  }
  return { share, apply, start, asset, ok, results, finish };
}

function recorder(browser) {
  const errors = [];
  const too = [];
  const pages = [];
  async function open(url, { context = {}, init } = {}) {
    const ctx = await browser.newContext({ viewport: { width: 1400, height: 900 }, ...context });
    await ctx.addInitScript(() =>
      document.addEventListener("securitypolicyviolation", (e) => {
        window.__csp ||= [];
        window.__csp.push(`${e.violatedDirective} ${e.blockedURI}`);
      }),
    );
    if (init) await ctx.addInitScript(init.fn, init.arg);
    return openIn(ctx, url);
  }
  async function openIn(ctx, url) {
    const u = new URL(url);
    const key = joinKeys.get(u.origin);
    if (key && !u.hash) u.hash = `join=${key}`;
    url = u.href;
    const page = await ctx.newPage();
    page.on("pageerror", (e) => errors.push(String(e)));
    page.on("console", (m) => {
      if (m.type() === "error") errors.push(m.text());
    });
    page.on("response", (r) => {
      if (r.status() === 429) too.push(`${r.request().method()} ${new URL(r.url()).pathname}`);
    });
    await page.goto(url);
    pages.push(page);
    return page;
  }
  async function cspViolations() {
    const out = [];
    for (const p of pages)
      if (!p.isClosed()) out.push(...(await p.evaluate(() => window.__csp || []).catch(() => [])));
    return out;
  }
  return { open, openIn, errors, too, cspViolations };
}

const until = (page, fn, arg, timeout = 8000) =>
  page
    .waitForFunction(fn, arg, { timeout })
    .then(() => true)
    .catch(() => false);
const snap = (page) => page.evaluate(() => window.Core.snapshot());

async function settledIn({ theme, sel, styles, rects, ms }) {
  const end = performance.now() + ms;
  const frame = () => new Promise((r) => requestAnimationFrame(() => r()));
  const want = theme ?? (matchMedia("(prefers-color-scheme: light)").matches ? "light" : "dark");
  const set = () => new Set(document.querySelectorAll(sel));
  const moving = () => {
    const s = set();
    return document
      .getAnimations()
      .filter(
        (a) =>
          a.playState === "running" &&
          a.effect?.getComputedTiming().endTime !== Number.POSITIVE_INFINITY &&
          s.has(a.effect.target),
      );
  };
  const read = () => {
    const loops = new Set(
      document
        .getAnimations()
        .filter((a) => a.effect?.getComputedTiming().endTime === Number.POSITIVE_INFINITY)
        .map((a) => a.effect.target),
    );
    return [...set()]
      .filter((e) => !loops.has(e))
      .map((e) => {
        const c = getComputedStyle(e);
        const r = rects ? e.getBoundingClientRect() : null;
        return (
          styles.map((p) => c[p]).join(" ") + (r ? ` ${r.x},${r.y},${r.width},${r.height}` : "")
        );
      })
      .join("|");
  };
  const themed = () =>
    Object.is(theme, false) || document.getElementById("app")?.dataset.theme === want;
  await Promise.race([document.fonts.ready, new Promise((r) => setTimeout(r, ms))]);
  while (performance.now() < end) {
    const run = moving();
    if (run.length) {
      await Promise.race([
        Promise.all(run.map((a) => a.finished.catch(() => {}))),
        new Promise((r) => setTimeout(r, Math.max(0, end - performance.now()))),
      ]);
      continue;
    }
    if (!themed()) {
      await frame();
      continue;
    }
    const before = read();
    await frame();
    await frame();
    if (themed() && !moving().length && read() === before) return true;
  }
  return false;
}
const settled = (
  page,
  {
    theme,
    sel = "#app, #app *",
    styles = ["color", "backgroundColor", "borderTopColor", "opacity"],
    rects = false,
    timeout = 10000,
  } = {},
) => page.evaluate(settledIn, { theme, sel, styles, rects, ms: timeout });

async function joinAs(page, name) {
  await page.waitForSelector("dialog.core-name[open]");
  await page.fill("#core-n", name);
  await page.click("dialog.core-name button");
  await until(
    page,
    () => !document.querySelector("dialog.core-name") && !!window.Core.snapshot()?.me,
  );
  return (await snap(page)).me.pid;
}

const pngChunk = (type, data) => {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, "ascii"), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(zlib.crc32(td));
  return Buffer.concat([len, td, crc]);
};
function encodePng(w, h, raw) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 2;
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", zlib.deflateSync(raw)),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function png(w, h, [y0, y1] = [-1, -1]) {
  const row = (shade) => Buffer.concat([Buffer.from([0]), Buffer.alloc(w * 3, shade)]);
  const light = row(0xdd);
  const dark = row(0x33);
  return encodePng(
    w,
    h,
    Buffer.concat(Array.from({ length: h }, (_, y) => (y >= y0 && y <= y1 ? dark : light))),
  );
}

async function openClaude(page) {
  const t = page.locator(".vf-cltoggle");
  if ((await t.getAttribute("aria-expanded")) !== "true") await t.click();
  return until(page, () => !document.querySelector(".vf-clbody").hidden);
}
module.exports = {
  launchBrowser,
  loadPlaywright,
  suite,
  recorder,
  until,
  settled,
  snap,
  joinAs,
  encodePng,
  png,
  upOnSparePort,
  openClaude,
  guestKey,
};
