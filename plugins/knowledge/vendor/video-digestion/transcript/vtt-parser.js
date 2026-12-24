const VTT_TIMESTAMP_RANGE =
  /(\d{2}:\d{2}:\d{2}\.\d{3})\s*-->\s*(\d{2}:\d{2}:\d{2}\.\d{3})/;
const WHITESPACE_RUN = /\s+/g;
const SENTENCE_ENDING = /[.?!]$/;
const MIN_CUE_JOIN_OVERLAP_WORDS = 3;
const MAX_CUE_JOIN_OVERLAP_WORDS = 24;

export function vttTimestampToSeconds(ts) {
  const parts = ts.split(":");
  if (parts.length === 3) {
    return (
      Number.parseInt(parts[0], 10) * 3600 +
      Number.parseInt(parts[1], 10) * 60 +
      Number.parseFloat(parts[2])
    );
  }
  return Number.parseInt(parts[0], 10) * 60 + Number.parseFloat(parts[1]);
}

export function formatTimestamp(seconds) {
  const mins = Math.floor(seconds / 60);
  const secs = Math.floor(seconds % 60);
  return `${mins}:${String(secs).padStart(2, "0")}`;
}

export function stripVttInlineTags(text) {
  const result = [];
  let copyStart = 0;
  let tagStart = -1;

  for (let index = 0; index < text.length; index++) {
    const character = text[index];
    if (tagStart === -1) {
      if (character === "<") {
        if (copyStart < index) {
          result.push(text.slice(copyStart, index));
        }
        tagStart = index;
      }
    } else if (character === ">") {
      tagStart = -1;
      copyStart = index + 1;
    }
  }

  const tailStart = tagStart === -1 ? copyStart : tagStart;
  if (tailStart < text.length) {
    result.push(text.slice(tailStart));
  }
  return result.join("");
}

export function parseVttSegment(vttText, { keepLines = false } = {}) {
  const cues = [];
  const lines = vttText.split("\n");
  let i = 0;

  while (i < lines.length) {
    const line = lines[i].trim();

    const match = line.match(VTT_TIMESTAMP_RANGE);
    if (match?.[1] && match[2]) {
      const startSec = vttTimestampToSeconds(match[1]);
      const endSec = vttTimestampToSeconds(match[2]);
      const textLines = [];
      i++;
      while (
        i < lines.length &&
        lines[i].trim() !== "" &&
        !lines[i].includes("-->")
      ) {
        const cleaned = stripVttInlineTags(lines[i].trim());
        if (cleaned && cleaned !== textLines[textLines.length - 1]) {
          textLines.push(cleaned);
        }
        i++;
      }
      if (textLines.length > 0) {
        const cue = { startSec, endSec, text: textLines.join(" ") };
        cues.push(keepLines ? { ...cue, lines: textLines } : cue);
      }
    } else {
      i++;
    }
  }
  return cues;
}

export function deduplicateCues(cues) {
  const seen = new Set();
  const unique = [];

  for (const cue of cues) {
    const roundedStart = Math.round(cue.startSec * 10) / 10;
    const normalizedText = cue.text
      .toLowerCase()
      .replace(WHITESPACE_RUN, " ")
      .trim();
    const key = `${roundedStart}|${normalizedText}`;

    if (!seen.has(key)) {
      seen.add(key);
      unique.push(cue);
    }
  }

  return unique.sort((a, b) => a.startSec - b.startSec);
}

function splitWords(text) {
  return text.split(WHITESPACE_RUN).filter(Boolean);
}

export function overlapWordCount(previous, next) {
  const prevWords = splitWords(previous);
  const nextWords = splitWords(next);
  const maxOverlap = Math.min(
    prevWords.length,
    nextWords.length,
    MAX_CUE_JOIN_OVERLAP_WORDS,
  );

  for (let len = maxOverlap; len >= MIN_CUE_JOIN_OVERLAP_WORDS; len--) {
    const suffix = prevWords.slice(-len).join(" ").toLowerCase();
    const prefix = nextWords.slice(0, len).join(" ").toLowerCase();
    if (suffix === prefix) return len;
  }
  return 0;
}

function dropLeadingWords(text, count) {
  return count > 0 ? splitWords(text).slice(count).join(" ") : text;
}

export function mergeAdjacentCueText(previous, next) {
  if (!previous) return next;
  if (!next) return previous;

  const overlap = overlapWordCount(previous, next);
  if (overlap > 0) {
    return [...splitWords(previous), ...splitWords(next).slice(overlap)].join(" ");
  }
  return `${previous} ${next}`;
}

export function formatTranscript(cues) {
  if (cues.length === 0) return "";

  const paragraphs = [];
  let currentParagraphText = "";
  let paragraphStart = cues[0].startSec;
  let cuesInParagraph = 0;
  let previousCueText = "";

  const closeParagraph = () => {
    paragraphs.push(
      `[${formatTimestamp(paragraphStart)}] ${currentParagraphText}`,
    );
    currentParagraphText = "";
    cuesInParagraph = 0;
  };

  for (const cue of cues) {
    if (currentParagraphText && cue.startSec - paragraphStart > 30) {
      closeParagraph();
    }

    const previousText = previousCueText;
    previousCueText = cue.text;

    if (!currentParagraphText) {
      const openingText = cue.carriedLineDropped
        ? cue.text
        : dropLeadingWords(cue.text, overlapWordCount(previousText, cue.text));
      if (!openingText) continue;
      paragraphStart = cue.startSec;
      currentParagraphText = openingText;
      cuesInParagraph = 1;
    } else {
      currentParagraphText = cue.carriedLineDropped
        ? `${currentParagraphText} ${cue.text}`
        : mergeAdjacentCueText(currentParagraphText, cue.text);
      cuesInParagraph++;
    }

    if (SENTENCE_ENDING.test(cue.text) && cuesInParagraph >= 2) {
      closeParagraph();
    }
  }

  if (currentParagraphText) {
    closeParagraph();
  }

  return paragraphs.join("\n\n");
}

export function parseSubtitleManifest(manifestBody) {
  return manifestBody
    .split("\n")
    .filter((line) => {
      const trimmed = line.trim();
      return trimmed && !trimmed.startsWith("#") && trimmed.includes(".webvtt");
    })
    .map((line) => line.trim());
}

export function processSubtitleSegments(segmentBodies) {
  const allCues = segmentBodies.flatMap((body) => parseVttSegment(body));
  const unique = deduplicateCues(allCues);
  const transcript = formatTranscript(unique);
  const paragraphCount = transcript ? transcript.split("\n\n").length : 0;

  return { transcript, cueCount: unique.length, paragraphCount };
}
