/** @typedef {import('./models.js').TranscriptCue} TranscriptCue */
/** @typedef {import('./models.js').DensificationWindow} DensificationWindow */

export const DEFAULT_WINDOW_PADDING_SEC = 5;
export const DEFAULT_DENSITY_MULTIPLIER = 3;
export const DEFAULT_SPARSE_MULTIPLIER = 1;

/** @type {readonly {pattern: RegExp, reason: string, multiplier?: number}[]} */
export const DENSIFICATION_SIGNALS = [
  { pattern: /\blet me show\b/i, reason: "demo-phrase" },
  { pattern: /\bhere we can see\b/i, reason: "demo-phrase" },
  { pattern: /\bwatch (this|how)\b/i, reason: "demo-phrase" },
  { pattern: /\bdemo(nstrate|stration)?\b/i, reason: "demo" },
  { pattern: /\bscreen\s*share\b/i, reason: "screen-share" },
  { pattern: /\bslide(s)?\b/i, reason: "slides" },
  { pattern: /\bpresentation\b/i, reason: "slides" },
  { pattern: /\bterminal\b/i, reason: "terminal", multiplier: 4 },
  { pattern: /\bconsole\b/i, reason: "terminal", multiplier: 4 },
  { pattern: /\bcode\b/i, reason: "code" },
  { pattern: /\bfunction\b/i, reason: "code" },
  { pattern: /\bclass\b/i, reason: "code" },
  { pattern: /\bimport\b/i, reason: "code" },
  { pattern: /\btypescript\b/i, reason: "code" },
  { pattern: /\bjavascript\b/i, reason: "code" },
  { pattern: /\bpython\b/i, reason: "code" },
  { pattern: /\bC#/i, reason: "code" },
  { pattern: /\.NET\b/i, reason: "code" },
];

/**
 * Find densification windows from transcript cues matching high-signal keywords.
 *
 * @param {TranscriptCue[]} cues
 * @returns {DensificationWindow[]}
 */
export function findDensificationWindows(cues) {
  /** @type {DensificationWindow[]} */
  const windows = [];

  for (const cue of cues) {
    for (const { pattern, reason, multiplier } of DENSIFICATION_SIGNALS) {
      if (!pattern.test(cue.text)) continue;
      windows.push({
        startSec: Math.max(0, cue.startSec - DEFAULT_WINDOW_PADDING_SEC),
        endSec: cue.endSec + DEFAULT_WINDOW_PADDING_SEC,
        densityMultiplier: multiplier ?? DEFAULT_DENSITY_MULTIPLIER,
        reason,
      });
    }
  }

  return mergeOverlappingWindows(windows);
}

/**
 * Merge overlapping densification windows, keeping the highest multiplier.
 *
 * @param {DensificationWindow[]} windows
 * @returns {DensificationWindow[]}
 */
export function mergeOverlappingWindows(windows) {
  const sorted = [...windows].sort((a, b) => a.startSec - b.startSec);
  /** @type {DensificationWindow[]} */
  const merged = [];

  for (const current of sorted) {
    const last = merged.at(-1);

    if (last && current.startSec <= last.endSec) {
      last.endSec = Math.max(last.endSec, current.endSec);
      last.densityMultiplier = Math.max(last.densityMultiplier, current.densityMultiplier);
      if (!last.reason.split("+").includes(current.reason)) {
        last.reason = `${last.reason}+${current.reason}`;
      }
    } else {
      merged.push({ ...current });
    }
  }

  return merged;
}

/**
 * Density multiplier at a given timestamp (1 outside windows).
 *
 * @param {number} timestampSec
 * @param {DensificationWindow[]} windows
 * @returns {number}
 */
export function densityAtTimestamp(timestampSec, windows) {
  let max = DEFAULT_SPARSE_MULTIPLIER;
  for (const window of windows) {
    if (timestampSec >= window.startSec && timestampSec <= window.endSec) {
      max = Math.max(max, window.densityMultiplier);
    }
  }
  return max;
}

/**
 * Score a frame by densification windows and base scene priority. An untimed
 * frame is scored as outside every window.
 *
 * @param {import('@melodic/video-digestion/frames/models').FrameCandidate} frame
 * @param {DensificationWindow[]} windows
 * @returns {number}
 */
export function scoreFramePriority(frame, windows) {
  const timestamp = frame.timestampSec;
  const density =
    timestamp != null && Number.isFinite(timestamp)
      ? densityAtTimestamp(timestamp, windows)
      : DEFAULT_SPARSE_MULTIPLIER;
  const intervalPenalty = frame.isInterval ? 0.5 : 1;
  return density * intervalPenalty + (frame.sceneScore ?? 0);
}
