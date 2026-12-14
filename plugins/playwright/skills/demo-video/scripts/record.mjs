import { createRequire } from 'node:module';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { bowSide, cursorPoint } from './cursor_path.mjs';
import { animationSlow, loadConfig } from './demo_config.mjs';

const REMEDY = 'pass --playwright-core <dir>, run `npm i playwright-core` in the working directory, or install '
  + '@playwright/cli (/playwright:setup); then `npx playwright install chromium`';

function onPath(name) {
  const exts = process.platform === 'win32' ? ['.cmd', '.exe', ''] : [''];
  for (const d of (process.env.PATH || '').split(path.delimiter).filter(Boolean))
    for (const e of exts) if (fs.existsSync(path.join(d, name + e))) return path.join(d, name + e);
  throw new Error(`${name} not on PATH`);
}

function chromium(dir) {
  if (dir) dir = path.resolve(dir);
  const tries = [
    ...(dir ? [() => createRequire(import.meta.url)(dir), () => createRequire(path.join(dir, 'x.js'))('playwright-core')] : []),
    () => createRequire(path.join(process.cwd(), 'x.js'))('playwright-core'),
    ...[['..'], ['..', 'lib', 'node_modules'], ['node_modules']].map((up) => () =>
      createRequire(fs.realpathSync(path.join(path.dirname(onPath('playwright-cli')), ...up, '@playwright', 'cli', 'package.json')))('playwright-core')),
  ];
  for (const t of tries) { try { const m = t(); if (m?.chromium) return m.chromium; } catch {} }
  console.error(`record.mjs: playwright-core not found; ${REMEDY}.`);
  process.exit(2);
}

const argv = process.argv.slice(2);
const take = (flag, n = 1) => { const i = argv.indexOf(flag); return i < 0 ? null : argv.splice(i, n + 1).slice(1); };
const pwDir = take('--playwright-core')?.[0];
const headed = take('--headed', 0) !== null;
const configPath = take('--config')?.[0];
const [replayPath, outArg] = argv;
if (!replayPath || !outArg) { console.error('usage: node record.mjs [--playwright-core DIR] [--headed] [--config FILE] REPLAY.mjs CAPTURE_DIR'); process.exit(1); }

const W = Number(process.env.DEMO_WIDTH || 1920), H = Number(process.env.DEMO_HEIGHT || 1080);
const DSF = Number(process.env.DEMO_DSF || 2);
const SLOW = Number(process.env.DEMO_SLOW || 3);
let cfg, animSlow;
try {
  cfg = loadConfig(configPath);
  animSlow = animationSlow(cfg);
} catch (e) { console.error(`record.mjs: ${e.message}`); process.exit(1); }
const FPS = cfg.output.fps;
const CLOCK_STEP = 16;
const out = path.resolve(outArg);
const existing = fs.existsSync(out) ? fs.readdirSync(out) : [];
const stat = (name) => fs.statSync(path.join(out, name), { throwIfNoEntry: false });
const earlierCapture = existing.length === 2 && stat('frames')?.isDirectory() && stat('timeline.json')?.isFile();
if (existing.length && !earlierCapture) {
  console.error(`record.mjs: ${out} is not empty and is not an earlier capture (exactly timeline.json and frames/); pass a new or empty CAPTURE_DIR.`);
  process.exit(1);
}
const launcher = chromium(pwDir);
fs.mkdirSync(path.dirname(out), { recursive: true });
const stage = fs.mkdtempSync(path.join(path.dirname(out), `.${path.basename(out)}.recording-`));
let committed = false;
process.on('exit', () => { if (!committed) fs.rmSync(stage, { recursive: true, force: true }); });
fs.mkdirSync(path.join(stage, 'frames'));

let browser;
try { browser = await launcher.launch({ headless: !headed }); } catch (e) {
  console.error(`record.mjs: Chromium did not launch (${e.message.split('\n')[0]}); ${REMEDY}.`);
  process.exit(2);
}
const context = await browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: DSF });
await context.addInitScript(() => {
  document.addEventListener('DOMContentLoaded', () => {
    const s = document.createElement('style');
    s.textContent = '*{backdrop-filter:none!important;-webkit-backdrop-filter:none!important;caret-color:transparent!important}';
    document.head.appendChild(s);
  });
});
await context.exposeBinding('__demoCursor', (_, kind) => {
  if (kind === cursorKind || typeof kind !== 'string') return;
  cursorKind = kind;
  events.push({ name: 'cursor', t: now(), kind });
});
await context.addInitScript(() => {
  const overText = (x, y) => {
    const node = document.caretRangeFromPoint?.(x, y)?.startContainer;
    if (node?.nodeType !== Node.TEXT_NODE) return false;
    const range = document.createRange();
    range.selectNodeContents(node);
    return [...range.getClientRects()].some((r) => x >= r.left && x <= r.right && y >= r.top && y <= r.bottom);
  };
  let last = null;
  const look = (e) => {
    const el = e.composedPath()[0];
    if (!(el instanceof Element)) return;
    const style = getComputedStyle(el);
    let kind = style.cursor.split(',').at(-1).trim();
    if (kind === 'auto') kind = style.userSelect !== 'none' && overText(e.clientX, e.clientY) ? 'text' : 'default';
    if (e.type === 'mousemove' && kind === last) return;
    last = kind;
    window.__demoCursor(kind);
  };
  for (const type of ['mouseover', 'mousemove']) addEventListener(type, look, { capture: true, passive: true });
});
const page = await context.newPage();
const cdp = await context.newCDPSession(page);
await cdp.send('Animation.enable');
const setPlaybackRate = (playbackRate) => cdp.send('Animation.setPlaybackRate', { playbackRate });

const frames = [];
const events = [];
const now = () => Date.now() / 1000;
const mark = (name, extra = {}) => events.push({ name, t: now(), ...extra });
let n = 0;
let capturing = false;
let grabber = null;
let cursorKind = null;
let clocked = false;
let span = null;

function addFrame(buf, t, t0, extra = {}) {
  const file = `frames/${String(n++).padStart(5, '0')}.png`;
  fs.writeFileSync(path.join(stage, file), buf);
  frames.push({ file, t, t0, digest: crypto.createHash('md5').update(buf).digest('hex'), ...extra });
}

const shoot = () => page.screenshot({ type: 'png', scale: 'device', animations: 'allow', caret: 'initial', timeout: 3000 });

async function stopCapture() {
  capturing = false;
  await grabber;
}

const holdClock = async () => page.clock.pauseAt(await page.evaluate(() => Date.now()));

/** Slows the page's animations by animSlow from here to the step's settle: declarative ones by playback rate,
 *  script-driven ones by stepping the page clock, when the first goto installed it. */
async function openSpan(step) {
  span = { step, t: now(), stepping: null, live: true };
  await setPlaybackRate(1 / animSlow);
  if (!clocked) return;
  await holdClock();
  span.stepping = (async (s) => {
    while (s.live) {
      const due = now() + (CLOCK_STEP * animSlow) / 1000;
      await page.clock.runFor(CLOCK_STEP);
      while (s.live && now() < due) await new Promise((res) => setTimeout(res, Math.min(20, Math.max(0, (due - now()) * 1000))));
    }
  })(span);
}

async function closeSpan() {
  const s = span;
  s.live = false;
  await s.stepping;
  if (clocked) await page.clock.resume();
  await setPlaybackRate(1);
  span = null;
  events.push({ name: 'animation', step: s.step, t: s.t, t1: now() });
}

const unclosed = () => new Error(`step ${span.step}: animate span not closed by demo.settle('${span.step}')`);

const moving = () => page.evaluate(() => document.getAnimations().some((a) =>
  a.playState === 'running' && a.timeline instanceof DocumentTimeline && Number.isFinite(a.effect?.getComputedTiming().endTime)));

/** In the page: __demoSeek(ms) holds every running animation and puts it where it would be `ms` after this call,
 *  one that starts later from its own start, and returns each one's progress. */
function installSeek() {
  const seen = new Map();
  const ended = new Set();
  const track = (at) => {
    for (const a of document.getAnimations())
      if (!seen.has(a) && a.timeline instanceof DocumentTimeline && a.playState !== 'paused') seen.set(a, { at, own: a.currentTime ?? 0 });
  };
  track(0);
  window.__demoSeek = (ms) => {
    track(ms);
    return [...seen].map(([a, { at, own }]) => {
      const time = own + (ms - at) * a.playbackRate;
      const end = a.effect?.getComputedTiming().endTime ?? 0;
      if (!ended.has(a) && (a.playbackRate < 0 ? time <= 0 : time >= end)) { ended.add(a); a.finish(); }
      if (!ended.has(a)) { a.pause(); a.currentTime = time; }
      return ended.has(a) ? 'finished' : a.effect?.getComputedTiming().progress ?? null;
    });
  };
  window.__demoRelease = () => { for (const a of seen.keys()) if (!ended.has(a)) a.play(); };
}

function startCapture() {
  capturing = true;
  grabber = (async () => {
    while (capturing) {
      const t0 = now();
      let buf;
      try {
        buf = await shoot();
      } catch {
        await new Promise((res) => setTimeout(res, 10));
        continue;
      }
      addFrame(buf, (t0 + now()) / 2, t0);
    }
  })();
}

const boxOf = async (target) => {
  if (Array.isArray(target)) return target;
  const loc = typeof target === 'string' ? page.locator(target).first() : target;
  const b = await loc.boundingBox();
  if (!b) throw new Error('target has no bounding box (not visible)');
  return [b.x, b.y, b.width, b.height];
};
const centerOf = (b) => ({ x: b[0] + b[2] / 2, y: b[1] + b[3] / 2 });
const union = (a, b) => {
  const x0 = Math.min(a[0], b[0]), y0 = Math.min(a[1], b[1]);
  return [x0, y0, Math.max(a[0] + a[2], b[0] + b[2]) - x0, Math.max(a[1] + a[3], b[1] + b[3]) - y0];
};
let mouse = { x: W * 0.62, y: H * 0.55 };

const STILL = 4;
async function settle(step, extra = {}) {
  await page.waitForLoadState('networkidle').catch(() => {});
  const slowed = span?.step === step;
  const opened = now();
  let tStart = opened;
  for (;;) {
    if (slowed && await moving()) tStart = now();
    const tail = frames.filter((f) => f.t0 >= tStart).slice(-STILL);
    const spread = slowed && clocked ? (3 * CLOCK_STEP * animSlow) / 1000 : 0;
    if (tail.length === STILL && tail.every((f) => f.digest === tail[0].digest) && now() - tail[0].t0 >= spread) {
      let j = frames.lastIndexOf(tail[0]);
      while (j > 0 && frames[j - 1].digest === tail[0].digest && frames[j - 1].t0 >= tStart) j--;
      events.push({ name: 'settled', step, t: frames[j].t, url: page.url(), ...extra });
      return;
    }
    if (now() - opened > 20)
      throw new Error(`step ${step}: page never went still`
        + (slowed ? `; at animation_slow ${animSlow}, a transition longer than ${20 / animSlow} s needs a lower DEMO_ANIMATION_SLOW` : ''));
    await page.waitForTimeout(50);
  }
}

const demo = {
  page, width: W, height: H, union, boxOf,
  async goto(url, { clock = false, ...opts } = {}) {
    if (clock) {
      if (capturing) throw new Error('demo.goto: { clock: true } belongs on the first demo.goto, before the page has any script running');
      await page.clock.install();
      clocked = true;
    }
    await page.goto(url, { waitUntil: 'networkidle', ...opts });
    await page.mouse.move(mouse.x, mouse.y);
    if (!capturing) {
      startCapture();
      await page.waitForTimeout(600);
      mark('start');
      await page.waitForTimeout(1200);
    }
  },
  async crop(target) {
    mark('crop', { box: await boxOf(target) });
  },
  async moveTo(step, target, ms = 700 * SLOW) {
    if (span) throw unclosed();
    const p = Array.isArray(target) || typeof target !== 'object' || target.x === undefined ? centerOf(await boxOf(target)) : target;
    const from = { ...mouse }, t0 = now(), steps = Math.max(1, Math.round(ms / 25));
    const side = bowSide(from, p), bow = [side * cfg.cursor.bow_start, side * cfg.cursor.bow_end];
    for (let i = 1; i <= steps; i++) {
      const at = cursorPoint(from, p, bow, i / steps);
      await page.mouse.move(at.x, at.y);
      await page.waitForTimeout(25);
    }
    events.push({ name: 'move', step, t: t0, t1: now(), from, to: p, bow });
    mouse = { ...p };
  },
  async click(step, target, { block = null, animate = false } = {}) {
    const box = await boxOf(target);
    const at = centerOf(box);
    const blk = block ? await boxOf(block) : null;
    const url = page.url();
    await demo.moveTo(step, at);
    await page.waitForTimeout(250);
    if (animate) await openSpan(step);
    mark('click', { step, ...at, box, block: blk, url });
    await page.mouse.down();
    await page.waitForTimeout(60);
    await page.mouse.up();
  },
  async hover(step, target, { block = null, hold = null } = {}) {
    const box = await boxOf(target);
    const at = centerOf(box);
    const blk = block ? await boxOf(block) : null;
    await demo.moveTo(step, at);
    await page.waitForTimeout(250);
    mark('hover', { step, ...at, box, block: blk, hold });
    const t = now();
    await page.waitForTimeout(1000 * (hold ?? cfg.pacing.hold));
    while (frames.filter((f) => f.t0 > t).length < 2) await page.waitForTimeout(15);
  },
  async animate(step, { target, ms, block = null } = {}) {
    if (!(ms > 0)) throw new Error(`step ${step}: demo.animate needs ms, the length of the motion to record`);
    if (!clocked) throw new Error(`step ${step}: demo.animate needs the page clock; pass { clock: true } to the first demo.goto`);
    const box = await boxOf(target);
    const at = centerOf(box);
    const blk = block ? await boxOf(block) : null;
    const url = page.url();
    await demo.moveTo(step, at);
    await page.waitForTimeout(250);
    await stopCapture();
    await setPlaybackRate(0);
    await holdClock();
    await page.evaluate(installSeek);
    const t = now(), count = Math.round((ms * FPS) / 1000) + 1;
    events.push({ name: 'click', t, step, ...at, box, block: blk, url });
    await page.mouse.down();
    await page.waitForTimeout(60);
    await page.mouse.up();
    await page.waitForTimeout(60);
    const msAt = (k) => Math.round((k * 1000) / FPS);
    for (let k = 0; k < count; k++) {
      if (k) await page.clock.runFor(msAt(k) - msAt(k - 1));
      const progress = await page.evaluate((v) => window.__demoSeek(v), (k * 1000) / FPS);
      addFrame(await shoot(), t + k / FPS, t + k / FPS, { progress });
    }
    await page.evaluate(() => window.__demoRelease());
    await setPlaybackRate(1);
    await page.clock.resume();
    events.push({ name: 'stepped', step, t, fps: FPS, frames: count });
    while (now() < t + (count + 1) / FPS) await page.waitForTimeout(15);
    startCapture();
  },
  async type(step, target, text, { modal = null } = {}) {
    const box = await boxOf(target);
    mark('type', { step, box, modal: modal ? await boxOf(modal) : null, text });
    for (const ch of text) {
      await page.keyboard.type(ch);
      mark('key', { step, ch });
      const tk = now();
      while (frames.filter((f) => f.t0 > tk).length < 2) await page.waitForTimeout(15);
    }
    mark('typed', { step });
  },
  async settle(step, extra = {}) {
    const resolved = {};
    for (const [k, v] of Object.entries(extra)) resolved[k] = v && (typeof v === 'string' || Array.isArray(v) || v.boundingBox) ? await boxOf(v) : v;
    await settle(step, resolved);
    if (span?.step === step) await closeSpan();
  },
  async style(css) {
    const h = await page.addStyleTag({ content: css });
    return async () => h.evaluate((el) => el.remove());
  },
  mark,
  wait: (ms) => page.waitForTimeout(ms),
};

let failed = null;
try {
  const replay = (await import(pathToFileURL(path.resolve(replayPath)).href)).default;
  if (typeof replay !== 'function') throw new Error(`${replayPath} must default-export an async function (demo) => {}`);
  await replay(demo);
  if (span) throw unclosed();
  await page.waitForTimeout(1500);
  mark('end');
} catch (e) {
  failed = e;
}
if (span) span.live = false;
await span?.stepping?.catch(() => {});
await stopCapture();
await browser.close();
if (failed) {
  console.error(`record.mjs: replay failed, no capture written (${out} ${earlierCapture ? 'keeps the earlier capture' : 'was not created'}): ${failed.message}`);
  process.exit(1);
}
if (!frames.length) { console.error('record.mjs: no frames captured (did the replay call demo.goto?)'); process.exit(1); }
fs.writeFileSync(path.join(stage, 'timeline.json'), JSON.stringify({ width: W, height: H, dsf: DSF, slow: SLOW, animation_slow: animSlow, frames, events }, null, 1));
fs.rmSync(out, { recursive: true, force: true });
fs.renameSync(stage, out);
committed = true;
const seconds = frames.at(-1).t - frames[0].t;
console.log(`frames=${frames.length} (${(frames.length / Math.max(seconds, 1e-9)).toFixed(1)} fps) events=${events.length} span=${seconds.toFixed(2)}s -> ${out}`);
