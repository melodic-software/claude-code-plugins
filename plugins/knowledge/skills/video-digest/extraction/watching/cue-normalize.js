import { parseVttSegment } from "@melodic-software/video-digestion/transcript/vtt-parser";

/** @typedef {import('./models.js').TranscriptCue} TranscriptCue */

/**
 * @param {string} vttText
 * @returns {TranscriptCue[]}
 */
export function normalizeVttCues(vttText) {
  return parseVttSegment(vttText).map(({ startSec, endSec, text }) => ({ startSec, endSec, text }));
}
