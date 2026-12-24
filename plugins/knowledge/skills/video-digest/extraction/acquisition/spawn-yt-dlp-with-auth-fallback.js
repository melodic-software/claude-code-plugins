import { classifyErrorDetail } from "../adapters/adapter-contract.js";
import { spawnFailureDetail, spawnWithAcquireRetry } from "./acquire-with-retry.js";
import {
  browserCookieFallbackProfiles,
  hasExplicitYtDlpCookieConfig,
  isCookieProfileRetryableError,
} from "./acquire-yt-dlp-auth.js";

/**
 * @typedef {import('@melodic/video-digestion/shared/process').SpawnResult} SpawnResult
 */

/**
 * @typedef {{ cookiesFile?: string, cookiesFromBrowser?: string }} YtDlpAuthOverride
 */

/**
 * @typedef {(authOverride?: YtDlpAuthOverride) => string[]} BuildYtDlpArgs
 */

const NO_ERROR_PATTERNS = Object.freeze({
  retryable: Object.freeze([]),
  fatal: Object.freeze([]),
  loginRequired: Object.freeze([]),
});

/**
 * @typedef {Object} SourceSpawnClassification
 * @property {import('../adapters/adapter-contract.js').SourceErrorPatterns} [errorPatterns]
 * @property {boolean} [allowBrowserCookieProfileFallback]
 */

/**
 * @param {(command: string, args: string[], options?: object) => Promise<SpawnResult>} spawn
 * @param {BuildYtDlpArgs} buildArgs
 * @param {object} [options]
 * @param {string} [options.cwd]
 * @param {NodeJS.ProcessEnv} [options.env]
 * @param {SourceSpawnClassification} [options.source]
 * @returns {Promise<SpawnResult>}
 */
export async function spawnYtDlpWithAuthFallback(spawn, buildArgs, options = {}) {
  const { cwd, env = process.env, source = {} } = options;
  const { errorPatterns = NO_ERROR_PATTERNS, allowBrowserCookieProfileFallback = false } = source;
  const spawnOptions = cwd ? { cwd } : {};

  const mayFallBack = allowBrowserCookieProfileFallback && !hasExplicitYtDlpCookieConfig(env);

  let result = await spawnWithAcquireRetry(spawn, "yt-dlp", buildArgs(), spawnOptions);
  if (!mayFallBack || result.success) {
    return result;
  }

  if (classifyErrorDetail(errorPatterns, spawnFailureDetail(result)) !== "login-required") {
    return result;
  }

  for (const browser of browserCookieFallbackProfiles(env)) {
    result = await spawn("yt-dlp", buildArgs({ cookiesFromBrowser: browser }), spawnOptions);
    if (
      result.success ||
      !isCookieProfileRetryableError(spawnFailureDetail(result), errorPatterns)
    ) {
      return result;
    }
  }

  return result;
}
