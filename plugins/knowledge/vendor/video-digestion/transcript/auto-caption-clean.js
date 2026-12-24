import {
  cuesOverlap,
  deduplicateOverlappingCues,
  isProgressiveExtension,
  mergeProgressiveCaptionCues,
  mergeProgressiveCues,
  normalizeProgressiveText,
  shouldCleanProgressiveCaptions,
} from "./progressive-cue-merge.js";
import { parseVttSegment } from "./vtt-parser.js";

const VTT_TIMESTAMP = /(\d{2}:\d{2}:\d{2}\.\d{3})\s*-->\s*(\d{2}:\d{2}:\d{2}\.\d{3})/;

function formatVttTimestamp(seconds) {
  const totalMs = Math.round(seconds * 1000);
  const hrs = Math.floor(totalMs / 3_600_000);
  const mins = Math.floor((totalMs % 3_600_000) / 60_000);
  const secs = Math.floor((totalMs % 60_000) / 1000);
  const ms = totalMs % 1000;
  return `${String(hrs).padStart(2, "0")}:${String(mins).padStart(2, "0")}:${String(secs).padStart(2, "0")}.${String(ms).padStart(3, "0")}`;
}

export function formatVttCues(cues) {
  if (cues.length === 0) return "WEBVTT\n";

  const body = cues
    .map((cue) => {
      const start = formatVttTimestamp(cue.startSec);
      const end = formatVttTimestamp(cue.endSec);
      return `${start} --> ${end}\n${cue.text}`;
    })
    .join("\n\n");

  return `WEBVTT\n\n${body}\n`;
}

export function dropCarriedCaptionLines(cues) {
  const kept = [];
  let previousLastLine = "";
  let previousLineCount = 0;
  for (const { lines = [], ...cue } of cues) {
    const carried =
      lines.length > 0 &&
      Math.max(lines.length, previousLineCount) > 1 &&
      normalizeProgressiveText(lines[0]) === previousLastLine;
    previousLastLine = lines.length > 0 ? normalizeProgressiveText(lines[lines.length - 1]) : "";
    previousLineCount = lines.length;
    if (!carried) {
      kept.push(cue);
    } else if (lines.length > 1) {
      kept.push({ ...cue, text: lines.slice(1).join(" "), carriedLineDropped: true });
    }
  }
  return kept;
}

export function cleanAutoCaptions(vttText, options = {}) {
  const inputCues = parseVttSegment(vttText, { keepLines: true });
  const merged = dropCarriedCaptionLines(mergeProgressiveCaptionCues(inputCues, options));
  return {
    vtt: formatVttCues(merged),
    cues: merged,
    inputCueCount: inputCues.length,
    outputCueCount: merged.length,
  };
}

export function shouldCleanAutoCaptions(vttText) {
  return shouldCleanProgressiveCaptions(vttText);
}

export function parseCleanedVtt(vttText) {
  return parseVttSegment(vttText);
}

export {
  cuesOverlap,
  deduplicateOverlappingCues,
  isProgressiveExtension,
  mergeProgressiveCues,
  normalizeProgressiveText as normalizeText,
  shouldCleanProgressiveCaptions,
  VTT_TIMESTAMP,
};
