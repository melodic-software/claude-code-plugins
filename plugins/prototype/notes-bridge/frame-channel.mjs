// GENERATED from lib/ui-feedback/frame-channel.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
export const READY_MS = 10000;

export function fromFrame(e, frameWindow, origin) {
  if (!e || e.source !== frameWindow) return false;
  return origin === null || e.origin === origin;
}

export function frameTarget(origin, mockupTarget = null) {
  return origin || mockupTarget || null;
}

const TEXT_MAX = 60;
const VIEWS_MAX = 26;
const plain = (s) =>
  typeof s === "string" ? [...s.replace(/\s+/g, " ").trim()].slice(0, TEXT_MAX).join("") : "";

export function viewFrom(m, keyPattern) {
  const key = new RegExp(keyPattern);
  const list = (xs) =>
    (Array.isArray(xs) ? xs : [])
      .filter((x) => x && typeof x === "object" && typeof x.key === "string" && key.test(x.key))
      .slice(0, VIEWS_MAX)
      .map((x) => ({ key: x.key, label: plain(x.label) }));
  const variants = list(m?.variants),
    states = list(m?.states);
  const current = (xs, k) => (xs.some((x) => x.key === k) ? k : null);
  return {
    variants,
    variant: current(variants, m?.variant),
    states,
    state: current(states, m?.state),
  };
}

export function namesFrom(m) {
  const out = new Map();
  for (const x of Array.isArray(m?.names) ? m.names.slice(0, 500) : []) {
    if (!x || typeof x !== "object" || !Number.isInteger(x.k) || x.k < 1) continue;
    out.set(x.k, {
      text: plain(x.text),
      card: plain(x.card),
      toText: plain(x.toText),
      toCard: plain(x.toCard),
    });
  }
  return out;
}

const CHOSEN_MAX = 8000;
const MARKUP = /<[A-Za-z!/?]/;
const CONTROL = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/;

export function chosenFrom(m) {
  const t = m?.type === "chosen" && typeof m.text === "string" ? m.text : "";
  return t.trim() && [...t].length <= CHOSEN_MAX && !MARKUP.test(t) && !CONTROL.test(t) ? t : null;
}

// Chrome fires load for a frame that a CSP blocks and Firefox does not:
// https://bugzilla.mozilla.org/show_bug.cgi?id=1552504
export function awaitReady(onBlocked, ms = READY_MS, timers = globalThis) {
  let waiting = true;
  const id = timers.setTimeout(() => {
    if (waiting) onBlocked();
    waiting = false;
  }, ms);
  return () => {
    if (waiting) timers.clearTimeout(id);
    waiting = false;
  };
}
