import {
  computeAcquireBackoffMs,
  DEFAULT_MAX_ACQUIRE_ATTEMPTS,
  isRetryableAcquireError,
  sleepMs,
} from "./acquire-retry-policy.js";

/**
 * @typedef {import('@melodic/video-digestion/shared/process').SpawnResult} SpawnResult
 */

/**
 * @param {SpawnResult} result
 * @returns {string}
 */
export function spawnFailureDetail(result) {
  return (result.stderr ?? "").trim() || (result.error ?? "") || "spawn failed";
}

/**
 * Invoke spawn with retries on transient / rate-limit failures.
 *
 * @param {(command: string, args: string[], options?: object) => Promise<SpawnResult>} spawn
 * @param {string} command
 * @param {string[]} args
 * @param {object} [options]
 * @param {number} [options.maxAttempts]
 * @param {(ms: number) => Promise<void>} [options.sleep]
 * @param {string} [options.cwd] - forwarded to spawn along with any other extra option
 * @returns {Promise<SpawnResult>}
 */
export async function spawnWithAcquireRetry(spawn, command, args, options = {}) {
  const { maxAttempts = DEFAULT_MAX_ACQUIRE_ATTEMPTS, sleep = sleepMs, ...spawnOptions } = options;

  for (let attempt = 0; ; attempt++) {
    const result = await spawn(command, args, spawnOptions);
    if (
      result.success ||
      attempt >= maxAttempts - 1 ||
      !isRetryableAcquireError(spawnFailureDetail(result))
    ) {
      return result;
    }
    await sleep(computeAcquireBackoffMs(attempt));
  }
}
