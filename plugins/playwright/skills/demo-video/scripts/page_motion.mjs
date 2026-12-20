const QUIET_PAGE_MS = 300;
const QUIET_MAX_S = 10;
const STILL_FRAMES = 4;
const HOLD_RETRIES = 4;
const HOLD_LEAD_MS = 20;

/** Seconds a page whose clock runs `slow` times slower must stay still to count as settled: QUIET_PAGE_MS of page
 *  time, so motion a short timer starts is still waited for, and never more than QUIET_MAX_S. */
export const quietSeconds = (slow) => Math.min((QUIET_PAGE_MS * slow) / 1000, QUIET_MAX_S);

/** The first frame of the unchanged run that ends `frames`, counting only frames taken from `since` on, or null
 *  until that run has STILL_FRAMES frames and spans `quiet` seconds. */
export function stillFrom(frames, since, quiet) {
  let first = frames.length;
  while (first > 0 && frames[first - 1].t0 >= since && frames[first - 1].digest === frames.at(-1).digest) first--;
  const run = frames.slice(first);
  return run.length >= STILL_FRAMES && run.at(-1).t0 - run[0].t0 >= quiet ? run[0] : null;
}

/** Pauses the page clock at the latest time any frame shows. A frame's clock can move on between the read and the
 *  pause, which refuses a time already past, so each retry reads again and aims further ahead. */
export async function holdClock(page) {
  for (let attempt = 0; ; attempt++) {
    const frames = page.context().pages().flatMap((p) => p.frames());
    const times = await Promise.all(frames.map((f) => f.evaluate(() => Date.now()).catch(() => 0)));
    try {
      await page.clock.pauseAt(Math.max(...times) + attempt * HOLD_LEAD_MS);
      return;
    } catch (e) {
      if (attempt === HOLD_RETRIES) throw e;
    }
  }
}

/** Runs the page clock for `ms`. runFor rejects when a page timer throws, after running every due timer: that is
 *  the page's own error, as on a running clock, and a closed page still fails at the recorder's next call. */
export const stepClock = (page, ms) => page.clock.runFor(ms).catch(() => {});

/** In the page: __demoSeek(ms) holds every running animation and puts it where it would be `ms` after this call,
 *  one that starts later from its own start, and returns each one's progress. An animation the page cancelled
 *  (playState idle) is dropped, since pause() or play() would start it again, and one the page started again is
 *  followed from its new start. */
export function installSeek() {
  const seen = new Map();
  const ended = new Set();
  const held = new Set();
  const track = (at) => {
    for (const a of document.getAnimations())
      if (!seen.has(a) && a.timeline instanceof DocumentTimeline && a.playState !== 'paused') seen.set(a, { at, own: a.currentTime ?? 0 });
  };
  track(0);
  window.__demoSeek = (ms) => {
    for (const a of seen.keys())
      if (a.playState === 'idle' || (held.has(a) && a.playState === 'running')) for (const s of [seen, ended, held]) s.delete(a);
    track(ms);
    return [...seen].map(([a, { at, own }]) => {
      const time = own + (ms - at) * a.playbackRate;
      const end = a.effect?.getComputedTiming().endTime ?? 0;
      if (!ended.has(a) && (a.playbackRate < 0 ? time <= 0 : time >= end)) { ended.add(a); a.finish(); }
      if (!ended.has(a)) { a.pause(); a.currentTime = time; }
      held.add(a);
      return ended.has(a) ? 'finished' : a.effect?.getComputedTiming().progress ?? null;
    });
  };
  window.__demoRelease = () => { for (const a of seen.keys()) if (!ended.has(a) && a.playState !== 'idle') a.play(); };
}
