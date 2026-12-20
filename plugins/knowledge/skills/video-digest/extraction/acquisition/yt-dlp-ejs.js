/**
 * Local yt-dlp EJS challenge-solver readiness and failure classification.
 *
 * Remediation is strictly local (`yt-dlp[default]` / `yt-dlp-ejs`); this pipeline
 * never auto-enables remote component downloads (`--remote-components`).
 */

/** @type {readonly RegExp[]} */
export const YT_DLP_EJS_FAILURE_PATTERNS = Object.freeze([
  /\bn\s+challenge\s+solving\s+failed\b/i,
  /\bsig\s+challenge\s+solving\s+failed\b/i,
  /challenge\s+solver\s+script\b.*?\b(?:skipped|missing|not\s+found)\b/i,
  /remote\s+components?\s+challenge\s+solver/i,
]);

const HTTP_403_PATTERN = /\bHTTP\s+Error\s+403\b|\b403\s+Forbidden\b/i;
const OPTIONAL_LIBRARIES_LINE = /Optional libraries:\s*(.+)$/im;
const EJS_PACKAGE_TOKEN = /\byt[_-]dlp[_-]ejs(?:-[^\s,]+)?\b/i;

export const YT_DLP_EJS_LOCAL_REMEDIATION =
  "install yt-dlp[default] or yt-dlp-ejs locally for YouTube n-challenge solving";

/**
 * Parse `yt-dlp --verbose` output for local `yt-dlp-ejs` package availability.
 *
 * @param {string} output
 * @returns {{ status: 'available' | 'missing' | 'unknown', version?: string, message: string }}
 */
export function parseYtDlpEjsProbe(output) {
  const match = OPTIONAL_LIBRARIES_LINE.exec(output || "");
  if (!match) {
    return {
      status: "unknown",
      message: `UNKNOWN - could not inspect yt-dlp optional libraries (${YT_DLP_EJS_LOCAL_REMEDIATION})`,
    };
  }
  const ejsMatch = EJS_PACKAGE_TOKEN.exec(match[1]);
  if (ejsMatch) {
    return {
      status: "available",
      version: ejsMatch[0],
      message: `available (${ejsMatch[0]})`,
    };
  }
  return {
    status: "missing",
    message: `MISSING - ${YT_DLP_EJS_LOCAL_REMEDIATION}`,
  };
}

/**
 * Whether yt-dlp stderr/stdout indicates YouTube EJS n-challenge or sig-challenge failure.
 *
 * @param {string} detail
 * @returns {boolean}
 */
export function isYtDlpEjsChallengeError(detail) {
  if (!detail) return false;
  return YT_DLP_EJS_FAILURE_PATTERNS.some((pattern) => pattern.test(detail));
}

/**
 * Classify a yt-dlp media acquisition failure so EJS challenge failures are kept
 * distinct from datacenter-IP HTTP 403 refusals even when both appear in stderr.
 *
 * @param {string} detail
 * @returns {'ejs-challenge-failed' | 'http-403' | 'other'}
 */
export function classifyYtDlpMediaFailure(detail) {
  if (isYtDlpEjsChallengeError(detail)) return "ejs-challenge-failed";
  if (detail && HTTP_403_PATTERN.test(detail)) return "http-403";
  return "other";
}

/**
 * Format an acquisition failure message, surfacing local EJS remediation when
 * challenge solving failed instead of leaving it masked behind HTTP 403.
 *
 * @param {string} detail
 * @param {string} fallback
 * @returns {string}
 */
export function formatYtDlpFailureMessage(detail, fallback) {
  if (classifyYtDlpMediaFailure(detail) === "ejs-challenge-failed") {
    return `YouTube EJS n-challenge solving failed (not a datacenter HTTP 403): ${YT_DLP_EJS_LOCAL_REMEDIATION}. yt-dlp: ${detail}`;
  }
  return detail || fallback;
}
