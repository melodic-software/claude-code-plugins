import fs from "node:fs/promises";
import path from "node:path";

export const DURATION_MISMATCH_FLOOR_SEC = 5;

export const DURATION_MISMATCH_RELATIVE = 0.01;

/**
 * @typedef {Object} DurationMismatch
 * @property {number} metadataDurationSec
 * @property {number} probedDurationSec
 * @property {number} deltaSec
 * @property {number} thresholdSec
 */

/**
 * @param {unknown} value
 * @returns {value is number}
 */
function isPositiveFinite(value) {
  return typeof value === "number" && Number.isFinite(value) && value > 0;
}

/**
 * @param {unknown} metadataDurationSec
 * @param {unknown} probedDurationSec
 * @returns {DurationMismatch|null}
 */
export function detectDurationMismatch(metadataDurationSec, probedDurationSec) {
  if (!(isPositiveFinite(metadataDurationSec) && isPositiveFinite(probedDurationSec))) {
    return null;
  }
  const deltaSec = Math.abs(metadataDurationSec - probedDurationSec);
  const thresholdSec = Math.max(
    DURATION_MISMATCH_FLOOR_SEC,
    DURATION_MISMATCH_RELATIVE * Math.max(metadataDurationSec, probedDurationSec),
  );
  if (deltaSec <= thresholdSec) return null;
  return { metadataDurationSec, probedDurationSec, deltaSec, thresholdSec };
}

/**
 * @param {number} totalSec
 * @returns {string}
 */
export function formatClock(totalSec) {
  const whole = Math.round(totalSec);
  const hours = Math.floor(whole / 3600);
  const minutes = Math.floor((whole % 3600) / 60);
  const seconds = whole % 60;
  return `${hours}:${String(minutes).padStart(2, "0")}:${String(seconds).padStart(2, "0")}`;
}

/**
 * @param {import('./watch-state.js').WatchState} state
 * @param {string} sliceDir
 * @param {{ metadataDurationSec: unknown, probedDurationSec: unknown }} durations
 * @returns {Promise<import('./watch-state.js').WatchState>}
 */
export async function recordDurationMismatch(state, sliceDir, durations) {
  const mismatch = detectDurationMismatch(
    durations.metadataDurationSec,
    durations.probedDurationSec,
  );
  if (!mismatch) return state;
  await appendDurationMismatchToReadme(sliceDir, mismatch);
  return { ...state, durationMismatch: mismatch };
}

export const DURATION_MISMATCH_HEADING = "## Duration mismatch";

/**
 * @param {DurationMismatch} mismatch
 * @returns {string}
 */
export function renderDurationMismatchSection(mismatch) {
  const { metadataDurationSec, probedDurationSec } = mismatch;
  return `${DURATION_MISMATCH_HEADING}

The source metadata reports ${formatClock(metadataDurationSec)} (${Math.round(metadataDurationSec)} s), but the media file this watch used is ${formatClock(probedDurationSec)} (${Math.round(probedDurationSec)} s). The transcript and frames cover the media file, so they can be shorter than the metadata duration suggests.
`;
}

/**
 * @param {string} sliceDir
 * @param {DurationMismatch} mismatch
 * @returns {Promise<boolean>}
 */
export async function appendDurationMismatchToReadme(sliceDir, mismatch) {
  const readmePath = path.join(sliceDir, "README.md");
  const existing = await fs.readFile(readmePath, "utf8");
  if (existing.includes(DURATION_MISMATCH_HEADING)) return false;
  const separator = existing.endsWith("\n") ? "\n" : "\n\n";
  await fs.writeFile(
    readmePath,
    `${existing}${separator}${renderDurationMismatchSection(mismatch)}`,
    "utf8",
  );
  return true;
}
