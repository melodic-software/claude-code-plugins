/**
 * A clock that runs a timer only when advance() passes its deadline. now() starts at the
 * given epoch milliseconds and moves with monotonic().
 *
 * @param {{ epochMs?: number }} [options]
 * @returns {import('../../kernel/ports/ports.mjs').Clock & { advance: (ms: number) => void, pending: () => number }}
 */
export function createFakeClock({ epochMs = Date.UTC(2026, 0, 1) } = {}) {
  let now = 0;
  let sequence = 0;
  const timers = new Set();
  return {
    setTimeout(callback, ms) {
      const timer = { at: now + Math.max(0, ms), order: sequence++, callback };
      timers.add(timer);
      return timer;
    },
    clearTimeout(timer) {
      timers.delete(timer);
    },
    now: () => epochMs + now,
    monotonic: () => now,
    advance(ms) {
      const target = now + ms;
      for (;;) {
        const due = [...timers].filter((timer) => timer.at <= target).sort((a, b) => a.at - b.at || a.order - b.order)[0];
        if (due === undefined) break;
        timers.delete(due);
        now = Math.max(now, due.at);
        due.callback();
      }
      now = target;
    },
    pending: () => timers.size,
  };
}
