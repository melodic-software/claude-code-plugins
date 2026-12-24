export const CAPTION_WAIT_CHECK_INTERVAL_MS = 30 * 60 * 1000;

export const CAPTION_WAIT_MAX_MS = 12 * 60 * 60 * 1000;

export const CAPTIONS_PENDING_EXIT = 3;

const LIVE_DERIVED_STATUSES = new Set(["is_live", "post_live", "was_live"]);

/**
 * @typedef {Object} LiveStreamInfo
 * @property {string|null} liveStatus
 * @property {number|null} endedAtMs
 */

/**
 * @typedef {{ state: 'none' } |
 *   { state: 'wait', liveStatus: string, nextCheckAt: string, deadline: string } |
 *   { state: 'expired', liveStatus: string, deadline: string }} CaptionWaitDecision
 */

/**
 * @param {unknown} value
 * @returns {number|null}
 */
function finiteNumber(value) {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

/**
 * @param {unknown} info
 * @returns {LiveStreamInfo}
 */
export function liveStreamInfo(info) {
  const record =
    info && typeof info === "object" ? /** @type {Record<string, unknown>} */ (info) : {};
  const liveStatus = typeof record.live_status === "string" ? record.live_status : null;
  const startSec = finiteNumber(record.release_timestamp);
  const durationSec = finiteNumber(record.duration);
  const endedAtMs =
    startSec !== null && durationSec !== null ? (startSec + durationSec) * 1000 : null;
  return { liveStatus, endedAtMs };
}

/**
 * @param {LiveStreamInfo} stream
 * @param {{ deadline?: string|null, nowMs?: number }} [options]
 * @returns {CaptionWaitDecision}
 */
export function decideCaptionWait(
  { liveStatus, endedAtMs },
  { deadline = null, nowMs = Date.now() } = {},
) {
  if (liveStatus === null || !LIVE_DERIVED_STATUSES.has(liveStatus)) {
    return { state: "none" };
  }
  const heldDeadlineMs = deadline ? Date.parse(deadline) : Number.NaN;
  const held = Number.isFinite(heldDeadlineMs);
  if (!held && endedAtMs === null && liveStatus === "was_live") {
    return { state: "none" };
  }
  const deadlineMs = held
    ? heldDeadlineMs
    : (endedAtMs === null ? nowMs : endedAtMs) + CAPTION_WAIT_MAX_MS;

  if (nowMs < deadlineMs) {
    return {
      state: "wait",
      liveStatus,
      nextCheckAt: new Date(
        Math.min(nowMs + CAPTION_WAIT_CHECK_INTERVAL_MS, deadlineMs),
      ).toISOString(),
      deadline: new Date(deadlineMs).toISOString(),
    };
  }
  return held
    ? { state: "expired", liveStatus, deadline: new Date(deadlineMs).toISOString() }
    : { state: "none" };
}

/**
 * @param {{ liveStatus: string, nextCheckAt: string, deadline: string }} wait
 * @returns {string}
 */
export function captionsPendingMessage({ liveStatus, nextCheckAt, deadline }) {
  return `captions pending, next check at ${nextCheckAt} (live_status ${liveStatus}; wait ends ${deadline})`;
}

/**
 * @param {{ liveStatus: string, nextCheckAt: string, deadline: string }} wait
 */
export function captionsPendingReport(wait) {
  const { liveStatus, nextCheckAt, deadline } = wait;
  return {
    captionsPending: true,
    liveStatus,
    nextCheckAt,
    deadline,
    message: captionsPendingMessage(wait),
  };
}

/**
 * @param {{ liveStatus: string, deadline: string }} expired
 * @returns {string}
 */
export function captionWaitEndedNote({ liveStatus, deadline }) {
  return `caption wait ended at deadline ${deadline} with no captions (live_status ${liveStatus}); falls through to ASR or transcriptDegradation`;
}

/**
 * @param {{ liveStatus: string, deadline: string }} wait
 * @returns {string}
 */
export function captionWaitSkippedNote({ liveStatus, deadline }) {
  return `caption wait skipped on a ranged run with no captions (live_status ${liveStatus}; the wait would have run to ${deadline}); ASR is available, so it falls through to the asr rung on the ranged media`;
}

/**
 * @param {string[]} argv
 * @returns {{ ok: true, deadline: string|null } | { ok: false, error: string }}
 */
export function parseCaptionWaitDeadline(argv) {
  const index = argv.indexOf("--caption-wait-deadline");
  if (index === -1) return { ok: true, deadline: null };
  const deadline = toIsoTime(argv[index + 1]);
  return deadline
    ? { ok: true, deadline }
    : { ok: false, error: "`--caption-wait-deadline` requires an ISO 8601 time" };
}

/**
 * @param {string|undefined} value
 * @returns {string|null}
 */
export function toIsoTime(value) {
  const ms = value ? Date.parse(value) : Number.NaN;
  return Number.isNaN(ms) ? null : new Date(ms).toISOString();
}
