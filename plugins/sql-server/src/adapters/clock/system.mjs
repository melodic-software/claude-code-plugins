/** @type {import('../../kernel/ports/ports.mjs').Clock} */
export const systemClock = Object.freeze({
  setTimeout: (callback, ms) => setTimeout(callback, ms),
  clearTimeout: (handle) => clearTimeout(handle),
  now: () => Date.now(),
  monotonic: () => performance.now(),
});
