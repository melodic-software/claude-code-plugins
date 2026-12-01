/**
 * A clock that runs a timer only when advance() passes its deadline.
 *
 * @returns {import('../../kernel/ports/ports.mjs').Clock & { advance: (ms: number) => void, pending: () => number }}
 */
export function createFakeClock() {
  let now = 0;
  const timers = new Set();
  return {
    setTimeout(callback, ms) {
      const timer = { at: now + ms, callback };
      timers.add(timer);
      return timer;
    },
    clearTimeout(timer) {
      timers.delete(timer);
    },
    advance(ms) {
      now += ms;
      for (const timer of [...timers].sort((a, b) => a.at - b.at)) {
        if (timer.at > now) break;
        timers.delete(timer);
        timer.callback();
      }
    },
    pending: () => timers.size,
  };
}
