import { findDensificationWindows } from "./densification.js";

/** @typedef {import('./models.js').TranscriptCue} TranscriptCue */
/** @typedef {import('./models.js').DensificationWindow} DensificationWindow */

export const SHORT_VIDEO_MAX_SEC = 90;
export const SHORT_STRATIFIED_INTERVAL_SEC = 5;
export const LONG_STRATIFIED_INTERVAL_SEC = 60;
export const MEDIUM_STRATIFIED_INTERVAL_SEC = 45;
export const MEDIUM_DURATION_THRESHOLD_SEC = 300;
export const SCENE_SPARSE_RATIO = 120;
export const SHORT_MAX_FRAME_GAP_SEC = SHORT_STRATIFIED_INTERVAL_SEC;
export const MEDIUM_MAX_FRAME_GAP_SEC = 6;
export const LONG_MAX_FRAME_GAP_SEC = LONG_STRATIFIED_INTERVAL_SEC;
export const LONG_GAP_FILL_FRAME_BUDGET = 80;

const CUE_ANCHOR_PATTERNS = [
  /\blook at\b/i,
  /\bon screen\b/i,
  /\bshow you\b/i,
  /\bhere('s| is)\b/i,
  /\bcode\b/i,
  /\bterminal\b/i,
  /\bslide\b/i,
];

/**
 * @param {number} sec
 * @returns {number}
 */
function roundSec(sec) {
  return Number(sec.toFixed(3));
}

/**
 * @param {{ startSec: number, endSec: number }} span
 * @returns {number}
 */
function midpointSec({ startSec, endSec }) {
  return roundSec((startSec + endSec) / 2);
}

/**
 * @typedef {Object} CoveragePlan
 * @property {number} durationSec
 * @property {number} stratifiedIntervalSec
 * @property {number} densificationWindowCount
 * @property {number} targetMinFrames
 * @property {number|null} targetMaxFrames
 * @property {boolean} forceStratifiedPass
 * @property {number} maxFrameGapSec
 * @property {string} rationale
 */

/**
 * @param {number} durationSec
 * @returns {number}
 */
export function stratifiedIntervalForDuration(durationSec) {
  if (durationSec <= SHORT_VIDEO_MAX_SEC) return SHORT_STRATIFIED_INTERVAL_SEC;
  if (durationSec <= MEDIUM_DURATION_THRESHOLD_SEC) return MEDIUM_STRATIFIED_INTERVAL_SEC;
  return LONG_STRATIFIED_INTERVAL_SEC;
}

/**
 * @param {number} durationSec
 * @returns {number}
 */
export function maxFrameGapForDuration(durationSec) {
  if (durationSec <= SHORT_VIDEO_MAX_SEC) return SHORT_MAX_FRAME_GAP_SEC;
  if (durationSec <= MEDIUM_DURATION_THRESHOLD_SEC) return MEDIUM_MAX_FRAME_GAP_SEC;
  const budgetGap = Math.ceil(durationSec / LONG_GAP_FILL_FRAME_BUDGET);
  return Math.min(LONG_MAX_FRAME_GAP_SEC, Math.max(MEDIUM_MAX_FRAME_GAP_SEC, budgetGap));
}

/**
 * @param {number} durationSec
 * @param {number} intervalSec
 * @returns {number}
 */
export function estimateStratifiedFrameCount(durationSec, intervalSec) {
  if (durationSec <= 0 || intervalSec <= 0) return 0;
  return Math.max(1, Math.ceil(durationSec / intervalSec));
}

/**
 * @param {object} input
 * @param {number} input.durationSec
 * @param {DensificationWindow[]} input.densificationWindows
 * @param {number} [input.sceneCandidateCount=0]
 * @param {number} [input.maxFrameGapSec]
 * @returns {CoveragePlan}
 */
export function computeCoveragePlan({
  durationSec,
  densificationWindows,
  sceneCandidateCount = 0,
  maxFrameGapSec: maxFrameGapOverride,
}) {
  const safeDuration = Math.max(0, durationSec);
  const maxFrameGapSec = maxFrameGapOverride ?? maxFrameGapForDuration(safeDuration);
  const stratifiedIntervalSec = stratifiedIntervalForDuration(safeDuration);
  const baselineStratified = estimateStratifiedFrameCount(safeDuration, stratifiedIntervalSec);
  const densificationWindowCount = densificationWindows.length;
  const anchorBonus = densificationWindowCount * 2;
  const targetMinFrames = baselineStratified + anchorBonus;
  const forceStratifiedPass =
    sceneCandidateCount === 0 ||
    (safeDuration > 0 && sceneCandidateCount < safeDuration / SCENE_SPARSE_RATIO);

  let content;
  if (safeDuration <= SHORT_VIDEO_MAX_SEC) {
    content = `short video (${Math.round(safeDuration)}s)`;
  } else if (forceStratifiedPass) {
    content = `sparse scene yield (${sceneCandidateCount} vs ${Math.round(safeDuration / SCENE_SPARSE_RATIO)} expected)`;
  } else {
    content = `${Math.round(safeDuration / 60)}m content`;
  }
  const sampling = [
    "scene cuts",
    ...(forceStratifiedPass ? [`stratified every ${stratifiedIntervalSec}s`] : []),
    `gap fill above ${maxFrameGapSec}s`,
    `${densificationWindowCount} densification windows`,
  ];

  return {
    durationSec: safeDuration,
    stratifiedIntervalSec,
    densificationWindowCount,
    targetMinFrames,
    targetMaxFrames: null,
    forceStratifiedPass,
    maxFrameGapSec,
    rationale: `${content}: ${sampling.join(" + ")}`,
  };
}

/**
 * @param {string[]} argv
 * @returns {{ ok: true, override: number|null } | { ok: false, error: string }}
 */
export function parseMaxFrameGapSecOverride(argv) {
  const flagIndex = argv.indexOf("--max-frame-gap-sec");
  if (flagIndex === -1) {
    return { ok: true, override: null };
  }
  const value = Number(argv[flagIndex + 1]);
  if (!Number.isFinite(value) || value <= 0) {
    return { ok: false, error: "--max-frame-gap-sec requires a positive number of seconds" };
  }
  return { ok: true, override: value };
}

/**
 * @param {TranscriptCue[]} cues
 * @param {object} input
 * @param {number} input.durationSec
 * @param {number} [input.sceneCandidateCount=0]
 * @param {number} [input.maxFrameGapSec]
 * @returns {{ windows: DensificationWindow[], coveragePlan: CoveragePlan }}
 */
export function planFrameCoverage(cues, { durationSec, sceneCandidateCount = 0, maxFrameGapSec }) {
  const windows = findDensificationWindows(cues);
  return {
    windows,
    coveragePlan: computeCoveragePlan({
      durationSec,
      densificationWindows: windows,
      sceneCandidateCount,
      maxFrameGapSec,
    }),
  };
}

/**
 * @param {number[]} timestampsSec
 * @param {number} durationSec
 * @param {number} maxGapSec
 * @returns {number[]}
 */
export function gapFillTimestamps(timestampsSec, durationSec, maxGapSec) {
  if (durationSec <= 0 || maxGapSec <= 0) return [];
  const bounds = [0, ...[...timestampsSec].sort((a, b) => a - b), durationSec];
  /** @type {number[]} */
  const fill = [];
  for (let i = 1; i < bounds.length; i++) {
    const start = bounds[i - 1];
    const gap = bounds[i] - start;
    if (gap <= maxGapSec) continue;
    const parts = Math.ceil(gap / maxGapSec);
    for (let k = 1; k < parts; k++) {
      fill.push(roundSec(start + (gap * k) / parts));
    }
  }
  return fill;
}

/**
 * @param {number} durationSec
 * @param {number} intervalSec
 * @returns {number[]}
 */
export function stratifiedSampleTimestamps(durationSec, intervalSec) {
  if (durationSec <= 0 || intervalSec <= 0) return [];
  /** @type {number[]} */
  const timestamps = [];
  for (let t = intervalSec / 2; t < durationSec; t += intervalSec) {
    timestamps.push(roundSec(t));
  }
  return timestamps;
}

/**
 * @param {DensificationWindow[]} windows
 * @returns {number[]}
 */
export function densificationAnchorTimestamps(windows) {
  return windows.map(midpointSec);
}

/**
 * @param {TranscriptCue[]} cues
 * @returns {number[]}
 */
export function cueAnchorTimestamps(cues) {
  return cues
    .filter((cue) => CUE_ANCHOR_PATTERNS.some((pattern) => pattern.test(cue.text)))
    .map(midpointSec);
}
