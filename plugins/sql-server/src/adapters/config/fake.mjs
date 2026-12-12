const toBytes = (value) => Buffer.from(typeof value === 'string' ? value : JSON.stringify(value), 'utf8');

/**
 * An in-memory config file. set() replaces its text and moves its markers on, unless the call
 * gives markers, so a test can rewrite it inside one mtime tick; fail() makes read and stat throw
 * until cleared; fire() runs every watch callback; counts tallies each operation.
 *
 * @param {object | string} initial The config, or its text.
 * @param {{ path?: string, mtimeMs?: number }} [options]
 * @returns {import('../../kernel/ports/ports.mjs').ConfigSource & {
 *   set: (value: object | string, markers?: { mtimeMs: number, ctimeMs: number, size?: number }) => void,
 *   text: () => string, fail: (error?: Error) => void, fire: () => void, watchers: () => number,
 *   counts: { reads: number, stats: number, replaces: number } }}
 */
export function createFakeConfigSource(initial, { path = 'fake-config.json', mtimeMs = 1_000 } = {}) {
  let bytes = toBytes(initial);
  let markers = { mtimeMs, ctimeMs: mtimeMs, size: bytes.length };
  let failure;
  const listeners = new Set();
  const counts = { reads: 0, stats: 0, replaces: 0 };
  const store = (next, given) => {
    bytes = Buffer.from(next);
    markers =
      given === undefined ? { mtimeMs: markers.mtimeMs + 1_000, ctimeMs: markers.ctimeMs + 1_000, size: bytes.length } : { size: bytes.length, ...given };
  };
  return {
    path,
    counts,
    read() {
      counts.reads += 1;
      if (failure) throw failure;
      return Uint8Array.from(bytes);
    },
    stat() {
      counts.stats += 1;
      if (failure) throw failure;
      return { ...markers };
    },
    watch(onChange) {
      listeners.add(onChange);
      return () => listeners.delete(onChange);
    },
    replace(next) {
      counts.replaces += 1;
      store(next);
    },
    set: (value, given) => store(toBytes(value), given),
    text: () => bytes.toString('utf8'),
    fail(error) {
      failure = error;
    },
    fire() {
      for (const listener of [...listeners]) listener();
    },
    watchers: () => listeners.size,
  };
}
