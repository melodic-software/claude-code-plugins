import fs from "node:fs/promises";
import path from "node:path";

import { cleanAutoCaptions } from "@melodic-software/video-digestion/transcript/auto-caption-clean";
import {
  cleanManualCaptions,
  stripCaptionHtmlEntities,
} from "@melodic-software/video-digestion/transcript/manual-caption-clean";
import {
  formatTimestamp,
  formatTranscript,
} from "@melodic-software/video-digestion/transcript/vtt-parser";

import { primaryEntry } from "../adapters/adapter-contract.js";
import { LANES, lanePath } from "../lib/slice-lanes.js";
import { cuesInRange, cuesInVideoTime, describeTimeRange } from "../lib/time-range.js";
import { normalizeVttCues } from "../watching/cue-normalize.js";
import { detectAsrCapability, runAsrTranscription } from "./asr-transcribe.js";
import { buildRepairLexicon, repairCues } from "./proper-noun-repair.js";
import { resolveTranscriptStrategy } from "./transcript-strategy.js";

/** @import { TranscriptStrategy } from '../adapters/adapter-contract.js' */
/** @import { HarvestedLink } from '../harvesting/models.js' */

function countParagraphs(transcript) {
  return transcript ? transcript.split("\n\n").length : 0;
}

/** @typedef {{ startSec: number, endSec: number, text: string }} WatchCue */

/**
 * Starts a paragraph at every change of speaker and names the speaker once per turn.
 * @param {readonly import('../watching/models.js').TranscriptCue[]} cues
 * @returns {string}
 */
export function formatSpokenTranscript(cues) {
  /** @type {import('../watching/models.js').TranscriptCue[][]} */
  const turns = [];
  for (const cue of cues) {
    const turn = turns.at(-1);
    if (turn && turn[0].speaker === cue.speaker) turn.push(cue);
    else turns.push([cue]);
  }
  return turns
    .map((turn) => {
      const text = formatTranscript(turn);
      const { speaker } = turn[0];
      return speaker === undefined
        ? text
        : text.replace(
            PARAGRAPH_STAMP,
            (_, stamp, body) => `${stamp}Speaker ${speaker + 1}: ${body}`,
          );
    })
    .filter(Boolean)
    .join("\n\n");
}

/**
 * @param {WatchCue} cue
 * @returns {WatchCue}
 */
function toWatchCue(cue) {
  return { startSec: cue.startSec, endSec: cue.endSec, text: cue.text };
}

const BOUNDARY_REPEAT_MIN_WORDS = 2;
const BOUNDARY_REPEAT_MAX_WORDS = 12;
const PARAGRAPH_STAMP = /^(\[[^\]]*\]\s*)([\s\S]*)$/;

/** @param {string} text */
function tokens(text) {
  return text.split(/\s+/).filter(Boolean);
}

/** @param {string} word */
function comparableWord(word) {
  const plain = word.toLowerCase().replace(/['\u2019\u02BC]/g, "");
  let start = 0;
  let end = plain.length;
  while (start < end && EDGE_PUNCTUATION.has(plain[start])) start++;
  while (end > start && EDGE_PUNCTUATION.has(plain[end - 1])) end--;
  return plain.slice(start, end);
}

const EDGE_PUNCTUATION = new Set(
  '.,;:!?"\u2018\u201a\u201c\u201d\u201e\u2039\u203a\u00ab\u00bb()[]{}\u2026',
);

function words(text) {
  return tokens(text).filter(isWord);
}

function isWord(token) {
  return /[\p{L}\p{N}]/u.test(token);
}

/** @param {string[]} run */
function comparableRun(run) {
  return run.map(comparableWord).join(" ");
}

/**
 * @param {string} stamp
 * @param {string[]} run
 * @param {readonly { startSec: number, endSec: number, text: string, carriedLineDropped?: boolean }[]} cues
 */
function carriesOverFromPreviousCue(stamp, run, cues) {
  const openers = cues.flatMap((cue, at) =>
    `[${formatTimestamp(cue.startSec)}]` === stamp ? [at] : [],
  );
  if (openers.length !== 1 || openers[0] === 0) return false;
  const cue = cues[openers[0]];
  if (cue.carriedLineDropped) return false;
  const previous = cues[openers[0] - 1];
  const head = run.join(" ");
  if (words(cue.text).slice(0, run.length).join(" ") !== head) return false;
  return (
    previous.endSec > cue.startSec || words(previous.text).slice(-run.length).join(" ") === head
  );
}

/**
 * @param {string} transcript
 * @param {readonly { startSec: number, endSec: number, text: string, carriedLineDropped?: boolean }[]} cues
 * @returns {string}
 */
export function dropParagraphBoundaryRepeats(transcript, cues) {
  const paragraphs = transcript.split("\n\n");
  for (let index = 1; index < paragraphs.length; index++) {
    const current = PARAGRAPH_STAMP.exec(paragraphs[index]);
    const previous = PARAGRAPH_STAMP.exec(paragraphs[index - 1]);
    if (!current || !previous) continue;
    const previousWords = words(previous[2]);
    const currentTokens = tokens(current[2]);
    const wordAt = currentTokens.flatMap((token, at) => (isWord(token) ? [at] : []));
    const currentWords = wordAt.map((at) => currentTokens[at]);
    const longest = Math.min(
      BOUNDARY_REPEAT_MAX_WORDS,
      previousWords.length,
      currentWords.length - 1,
    );
    for (let length = longest; length >= BOUNDARY_REPEAT_MIN_WORDS; length--) {
      const run = currentWords.slice(0, length);
      if (comparableRun(previousWords.slice(-length)) !== comparableRun(run)) continue;
      if (!carriesOverFromPreviousCue(current[1].trim(), run, cues)) continue;
      const kept = [
        ...currentTokens.slice(0, wordAt[0]),
        ...currentTokens.slice(wordAt[length - 1] + 1),
      ];
      paragraphs[index] = current[1] + kept.join(" ");
      break;
    }
  }
  return paragraphs.join("\n\n");
}

/**
 * @param {string} vttText
 * @param {boolean} isAutoCaption
 * @param {{ repairLexicon?: readonly string[] | null, timeRange?: import('../lib/time-range.js').TimeRange|null }} [options]
 * @returns {{ transcript: string, cueCount: number, paragraphCount: number, cleanedAutoCaptions: boolean, cleanedManualCaptions: boolean, repairedTermCount: number }}
 */
export function buildTranscriptText(
  vttText,
  isAutoCaption,
  { repairLexicon = null, timeRange = null } = {},
) {
  let cleanedManualCaptions = false;
  let cues;

  if (isAutoCaption) {
    cues = cleanAutoCaptions(vttText)
      .cues.map((cue) => ({ ...cue, text: stripCaptionHtmlEntities(cue.text) }))
      .filter((cue) => cue.text.length > 0);
  } else {
    const cleaned = cleanManualCaptions(vttText);
    cues = cleaned.cues;
    cleanedManualCaptions = cleaned.cleanedManualCaptions;
  }
  if (timeRange) {
    cues = cuesInRange(cues, timeRange);
  }

  let repairedTermCount = 0;
  if (repairLexicon && repairLexicon.length > 0) {
    const repaired = repairCues(cues, repairLexicon);
    cues = repaired.cues;
    repairedTermCount = repaired.replacementCount;
  }

  const formatted = formatTranscript(cues);
  const transcript = isAutoCaption ? dropParagraphBoundaryRepeats(formatted, cues) : formatted;

  return {
    transcript,
    cueCount: cues.length,
    paragraphCount: countParagraphs(transcript),
    cleanedAutoCaptions: isAutoCaption,
    cleanedManualCaptions,
    repairedTermCount,
  };
}

/**
 * @param {object} options
 * @param {string} options.sliceDir
 * @param {string} options.videoTitle
 * @param {string} options.videoId
 * @param {string} options.sourceUrl
 * @param {readonly string[]} [options.transcriptFiles]
 * @param {boolean} [options.noVideoEntries]
 * @param {import('../lib/time-range.js').TimeRange|null} [options.timeRange]
 * @param {{ writeFile?: typeof fs.writeFile }} [io]
 * @returns {Promise<string>}
 */
export async function writeSliceReadme(
  {
    sliceDir,
    videoTitle,
    videoId,
    sourceUrl,
    transcriptFiles = ["source/transcript.txt"],
    noVideoEntries = false,
    timeRange = null,
  },
  { writeFile = fs.writeFile } = {},
) {
  let transcriptLines;
  if (noVideoEntries) {
    transcriptLines = "- No video entries were found in this post, so no transcript was written\n";
  } else if (transcriptFiles.length === 0) {
    transcriptLines = "- No transcript was written (see the run's transcript degradation)\n";
  } else {
    transcriptLines = transcriptFiles
      .map((file) => `- \`${file}\` — cleaned timestamped transcript (\`[M:SS]\` paragraphs)\n`)
      .join("");
  }
  const rangeLine = timeRange
    ? `Range: ${describeTimeRange(timeRange)} (every timestamp in this slice is full-video time)\n`
    : "";
  const readmePath = path.join(sliceDir, "README.md");
  const readme = `# ${videoTitle}

Video id: \`${videoId}\`
Source: ${sourceUrl}
${rangeLine}
## Artifacts

${transcriptLines}- \`key-frames/\` — curated visual frames (Phase 5+)
- \`recommendations/\` — synthesis notes (Phase 5+)

Bulk frames and source video stay in OS temp during the watch session; only curated \`key-frames/\` persist in the slice.
`;

  await writeFile(readmePath, readme, "utf8");
  return readmePath;
}

/**
 * @param {number} entryIndex
 * @param {number} primaryEntryIndex
 * @returns {string}
 */
export function transcriptFilename(entryIndex, primaryEntryIndex) {
  return entryIndex === primaryEntryIndex ? "transcript.txt" : `transcript-${entryIndex + 1}.txt`;
}

/**
 * @typedef {Object} EnvelopeTranscriptEntry
 * @property {number} entryIndex
 * @property {string} transcriptPath
 * @property {WatchCue[]} cues
 * @property {number} cueCount
 * @property {number} paragraphCount
 * @property {boolean} cleanedAutoCaptions
 * @property {TranscriptStrategy} strategy
 * @property {number} repairedTermCount
 * @property {string} [asrModel]
 */

/**
 * @typedef {Object} EnvelopeEntryDegradation
 * @property {number} entryIndex
 * @property {string} reason
 */

/**
 * @typedef {Object} EnvelopeTranscriptsResult
 * @property {number} entryCount
 * @property {number} primaryEntryIndex
 * @property {EnvelopeTranscriptEntry[]} transcripts
 * @property {number} captionlessEntryCount
 * @property {string|null} transcriptDegradation
 * @property {EnvelopeEntryDegradation[]} entryDegradations
 */

/**
 * @param {object} options
 * @param {string} options.sliceDir
 * @param {import('../adapters/adapter-contract.js').AcquisitionEnvelope} options.envelope
 * @param {string} options.sourceUrl
 * @param {string} options.sliceKey
 * @param {TranscriptStrategy} [options.transcriptStrategy]
 * @param {TranscriptStrategy|null} [options.strategyOverride]
 * @param {readonly HarvestedLink[]} [options.harvestedLinks]
 * @param {readonly string[]} [options.speechTerms]
 * @param {import('../lib/time-range.js').TimeRange|null} [options.timeRange]
 * @param {object} [io]
 * @param {typeof fs.readFile} [io.readFile]
 * @param {typeof fs.writeFile} [io.writeFile]
 * @param {typeof fs.mkdir} [io.mkdir]
 * @param {typeof detectAsrCapability} [io.detectAsr]
 * @param {typeof runAsrTranscription} [io.runAsr]
 * @returns {Promise<EnvelopeTranscriptsResult>}
 */
export async function writeEnvelopeTranscriptArtifacts(
  {
    sliceDir,
    envelope,
    sourceUrl,
    sliceKey,
    transcriptStrategy = "captions",
    strategyOverride = null,
    harvestedLinks = [],
    speechTerms = [],
    timeRange = null,
  },
  {
    readFile = fs.readFile,
    writeFile = fs.writeFile,
    mkdir = fs.mkdir,
    detectAsr = detectAsrCapability,
    runAsr = runAsrTranscription,
  } = {},
) {
  const { metadata, entries } = envelope;
  const primary = primaryEntry(envelope);
  const primaryEntryIndex = primary ? entries.indexOf(primary) : -1;

  await mkdir(sliceDir, { recursive: true });

  const requested = strategyOverride ?? transcriptStrategy;
  const needAsrProbe =
    requested === "asr" || entries.some((entry) => !entry.caption && entry.mediaPath);
  const asrDetection = needAsrProbe ? await detectAsr() : null;

  const repairLexicon = buildRepairLexicon(metadata.description, harvestedLinks, metadata.title);

  /** @type {EnvelopeTranscriptEntry[]} */
  const transcripts = [];
  /** @type {EnvelopeEntryDegradation[]} */
  const entryDegradations = [];

  for (const [entryIndex, entry] of entries.entries()) {
    const plan = resolveTranscriptStrategy({
      adapterDefault: transcriptStrategy,
      override: strategyOverride,
      captionPresent: Boolean(entry.caption),
      mediaAvailable: Boolean(entry.mediaPath),
      asrAvailable: Boolean(asrDetection?.available),
    });
    if (plan.degradation) {
      entryDegradations.push({ entryIndex, reason: plan.degradation });
    }
    if (!plan.strategy) {
      continue;
    }

    /** @type {{ transcript: string, sourceCues: WatchCue[], cueCount: number, paragraphCount: number, cleanedAutoCaptions: boolean, repairedTermCount: number, asrModel?: string }} */
    let built;
    if (plan.strategy === "asr") {
      const asr = await runAsr({
        mediaPath: entry.mediaPath,
        python: /** @type {string} */ (asrDetection?.python),
        engine: /** @type {import('./speech-engines.js').SpeechEngine} */ (asrDetection?.engine),
        termHints: speechTerms,
      });
      if (!asr.success || !asr.cues) {
        entryDegradations.push({
          entryIndex,
          reason: asr.error ?? "ASR transcription failed",
        });
        continue;
      }
      const asrCues = timeRange ? cuesInVideoTime(asr.cues, timeRange.fromSec) : asr.cues;
      const repaired = repairCues(
        asrCues,
        asrDetection?.engine?.takesTermHints ? [] : repairLexicon,
      );
      const transcript = formatSpokenTranscript(repaired.cues);
      built = {
        transcript,
        sourceCues: asrCues.map(toWatchCue),
        cueCount: repaired.cues.length,
        paragraphCount: countParagraphs(transcript),
        cleanedAutoCaptions: false,
        repairedTermCount: repaired.replacementCount,
        ...(asr.model ? { asrModel: asr.model } : {}),
      };
    } else {
      const caption = /** @type {NonNullable<typeof entry.caption>} */ (entry.caption);
      const vttText = String(await readFile(caption.path, "utf8"));
      const parsedCues = normalizeVttCues(vttText);
      built = {
        ...buildTranscriptText(vttText, caption.isAutoCaption, {
          repairLexicon: plan.strategy === "captions+repair" ? repairLexicon : null,
          timeRange,
        }),
        sourceCues: timeRange ? cuesInRange(parsedCues, timeRange) : parsedCues,
      };
    }

    await mkdir(lanePath(sliceDir, LANES.source), { recursive: true });
    const transcriptPath = lanePath(
      sliceDir,
      LANES.source,
      transcriptFilename(entryIndex, primaryEntryIndex),
    );
    await writeFile(transcriptPath, `${built.transcript}\n`, "utf8");
    transcripts.push({
      entryIndex,
      transcriptPath,
      cues: built.sourceCues,
      cueCount: built.cueCount,
      paragraphCount: built.paragraphCount,
      cleanedAutoCaptions: built.cleanedAutoCaptions,
      strategy: plan.strategy,
      repairedTermCount: built.repairedTermCount,
      ...(built.asrModel ? { asrModel: built.asrModel } : {}),
    });
  }

  await writeSliceReadme(
    {
      sliceDir,
      videoTitle: metadata.title,
      videoId: sliceKey,
      sourceUrl,
      transcriptFiles: transcripts.map((entry) =>
        path.relative(sliceDir, entry.transcriptPath).split(path.sep).join("/"),
      ),
      noVideoEntries: entries.length === 0,
      timeRange,
    },
    { writeFile },
  );

  const primaryDegradation =
    entryDegradations.find((entry) => entry.entryIndex === primaryEntryIndex) ??
    entryDegradations[0] ??
    null;

  return {
    entryCount: entries.length,
    primaryEntryIndex,
    transcripts,
    captionlessEntryCount: entries.filter((entry) => !entry.caption).length,
    transcriptDegradation: primaryDegradation?.reason ?? primary?.caption?.provenanceNote ?? null,
    entryDegradations,
  };
}
