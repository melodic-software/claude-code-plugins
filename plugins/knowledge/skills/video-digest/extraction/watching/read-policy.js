/** @typedef {import('./models.js').SelectedFrame} SelectedFrame */
/** @typedef {import('./models.js').DensificationWindow} DensificationWindow */

export const DEFAULT_DETAIL_RESOLUTION = "1280x720";
export const NATIVE_ESCALATION_RESOLUTION = "1920x1080";

export const TEXT_DENSE_REASONS = new Set(["code", "terminal", "slides", "demo", "screen-share"]);

/**
 * @param {string} reason
 * @returns {boolean}
 */
export function isTextDenseReason(reason) {
  return reason.split("+").some((part) => TEXT_DENSE_REASONS.has(part));
}

/**
 * @param {number|null|undefined} timestampSec
 * @param {DensificationWindow[]} windows
 * @returns {boolean}
 */
export function isInTextDenseWindow(timestampSec, windows) {
  if (timestampSec == null) return false;
  return windows.some(
    (window) =>
      timestampSec >= window.startSec &&
      timestampSec <= window.endSec &&
      isTextDenseReason(window.reason),
  );
}

/**
 * @param {number|null|undefined} timestampSec
 * @param {DensificationWindow[]} windows
 * @returns {'1280x720'|'1920x1080'}
 */
export function resolveReadResolution(timestampSec, windows) {
  if (isInTextDenseWindow(timestampSec, windows)) {
    return NATIVE_ESCALATION_RESOLUTION;
  }
  return DEFAULT_DETAIL_RESOLUTION;
}

/**
 * @param {import('@melodic/video-digestion/frames/models').FrameCandidate} frame
 * @param {number} priorityScore
 * @param {DensificationWindow[]} windows
 * @returns {SelectedFrame}
 */
export function toSelectedFrame(frame, priorityScore, windows) {
  return {
    path: frame.path,
    file: frame.file,
    timestampSec: frame.timestampSec ?? null,
    timestampSource: frame.timestampSource,
    timestampMethod: frame.timestampMethod,
    timestampErrorSec: frame.timestampErrorSec,
    priorityScore,
    textDense: isInTextDenseWindow(frame.timestampSec, windows),
    readResolution: resolveReadResolution(frame.timestampSec, windows),
    likelyDuplicate: frame.likelyDuplicate,
    isInterval: frame.isInterval,
  };
}
