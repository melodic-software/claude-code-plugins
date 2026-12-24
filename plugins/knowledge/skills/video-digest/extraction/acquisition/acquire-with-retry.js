import {
  computeAcquireBackoffMs,
  DEFAULT_MAX_ACQUIRE_ATTEMPTS,
  isRetryableAcquireError,
  sleepMs,
} from "./acquire-retry-policy.js";

/**
 * @typedef {Object} SpawnResult
 * @property {boolean} success
 * @property {number|null} code
 * @property {string|null} signal
 * @property {string} stdout
 * @property {string} stderr
 * @property {boolean} timedOut
 * @property {string} [error]
 */

/**
 * @param {SpawnResult} result
 * @returns {string}
 */
export function spawnFailureDetail(result) {
  return (result.stderr ?? "").trim() || (result.error ?? "") || "spawn failed";
}

/**
 * @param {(command: string, args: string[], options?: object) => Promise<SpawnResult>} spawn
 * @param {string} command
 * @param {string[]} args
 * @param {object} [options]
 * @param {number} [options.maxAttempts]
 * @param {(ms: number) => Promise<void>} [options.sleep]
 * @param {string} [options.cwd]
 * @returns {Promise<SpawnResult>}
 */
export async function spawnWithAcquireRetry(spawn, command, args, options = {}) {
  const { maxAttempts = DEFAULT_MAX_ACQUIRE_ATTEMPTS, sleep = sleepMs, ...spawnOptions } = options;
  let lastResult = /** @type {SpawnResult | null} */ (null);

  for (let attempt = 0; attempt < maxAttempts; attempt++) {
    lastResult = await spawn(command, args, spawnOptions);
    if (lastResult.success) {
      return lastResult;
    }

    const detail = spawnFailureDetail(lastResult);
    if (attempt >= maxAttempts - 1 || !isRetryableAcquireError(detail)) {
      return lastResult;
    }

    await sleep(computeAcquireBackoffMs(attempt));
  }

  return (
    lastResult ?? { success: false, code: 1, signal: null, stdout: "", stderr: "", timedOut: false }
  );
}
