import { classifyErrorDetail } from "../adapters/adapter-contract.js";
import { resolveEnvWithLegacy } from "../lib/env-compat.js";
import {
  LEGACY_YT_DLP_COOKIES_FILE_ENV,
  LEGACY_YT_DLP_COOKIES_FROM_BROWSER_ENV,
  YT_DLP_COOKIES_FILE_ENV,
  YT_DLP_COOKIES_FROM_BROWSER_ENV,
} from "./build-yt-dlp-args.js";

/** @type {readonly RegExp[]} */
export const YOUTUBE_BOT_CHALLENGE_PATTERNS = [
  /confirm you(?:'|')re not a bot/i,
  /Sign in to confirm/i,
  /use --cookies-from-browser/i,
];

/** @type {readonly RegExp[]} */
export const COOKIE_PROFILE_RETRY_HINT_PATTERNS = [
  /unsupported browser/i,
  /could not find .* cookies/i,
  /Failed to decrypt with DPAPI/i,
  /Could not copy .* cookie database/i,
  /no such browser/i,
];

/**
 * @param {string} detail
 * @param {import('../adapters/adapter-contract.js').SourceErrorPatterns} errorPatterns
 * @returns {boolean}
 */
export function isCookieProfileRetryableError(detail, errorPatterns) {
  if (!detail) return false;
  return (
    classifyErrorDetail(errorPatterns, detail) === "login-required" ||
    COOKIE_PROFILE_RETRY_HINT_PATTERNS.some((pattern) => pattern.test(detail))
  );
}

/**
 * @param {NodeJS.ProcessEnv} env
 * @returns {string|undefined}
 */
function envCookiesFromBrowser(env) {
  return resolveEnvWithLegacy(
    YT_DLP_COOKIES_FROM_BROWSER_ENV,
    LEGACY_YT_DLP_COOKIES_FROM_BROWSER_ENV,
    env,
  )?.trim();
}

/**
 * @param {NodeJS.ProcessEnv} [env]
 * @returns {boolean}
 */
export function hasExplicitYtDlpCookieConfig(env = process.env) {
  return Boolean(
    resolveEnvWithLegacy(YT_DLP_COOKIES_FILE_ENV, LEGACY_YT_DLP_COOKIES_FILE_ENV, env)?.trim() ||
      envCookiesFromBrowser(env),
  );
}

/**
 * @param {NodeJS.ProcessEnv} [env]
 * @returns {readonly string[]}
 */
export function browserCookieFallbackProfiles(env = process.env) {
  const explicit = envCookiesFromBrowser(env);
  return explicit ? [explicit] : platformBrowserCookieOrder();
}

/**
 * @returns {readonly string[]}
 */
export function platformBrowserCookieOrder() {
  if (process.platform === "win32") {
    return ["edge", "chrome", "firefox", "brave", "chromium"];
  }
  if (process.platform === "darwin") {
    return ["chrome", "safari", "firefox", "brave", "chromium", "edge"];
  }
  return ["chrome", "chromium", "firefox", "brave", "edge"];
}
