import path from "node:path";

import { spawnAsync } from "@melodic/video-digestion/shared/process";

/** @import { SpawnResult } from '../acquisition/acquire-with-retry.js' */
/** @import { TranscriptCue } from '../watching/models.js' */

export const ASR_MODEL = "large-v3";
export const ASR_BATCH_SIZE = 8;

const ASR_PYTHON_ENV = "VIDEO_DIGEST_ASR_PYTHON";

const PYTHON_CANDIDATES = Object.freeze(["python", "python3", "py"]);

const DETECT_ARGS = Object.freeze([
  "-c",
  "import faster_whisper; print(faster_whisper.__version__)",
]);

const ASR_SCRIPT_PATH = path.join(import.meta.dirname, "asr_transcribe.py");

/**
 * @typedef {Object} AsrDetection
 * @property {boolean} available
 * @property {string|null} python
 * @property {string|null} version
 * @property {string} detail
 */

/** @type {AsrDetection|null} */
let cachedDetection = null;

export function resetAsrDetectionCache() {
  cachedDetection = null;
}

/**
 * @typedef {(command: string, args: string[], options?: object) => Promise<SpawnResult>} SpawnFn
 */

/**
 * @param {{ spawn?: SpawnFn, env?: NodeJS.ProcessEnv }} [deps]
 * @returns {Promise<AsrDetection>}
 */
export async function detectAsrCapability({ spawn = spawnAsync, env = process.env } = {}) {
  if (cachedDetection) {
    return cachedDetection;
  }
  const configured = env[ASR_PYTHON_ENV]?.trim();
  const candidates = configured ? [configured, ...PYTHON_CANDIDATES] : PYTHON_CANDIDATES;
  /** @type {string[]} */
  const attempts = [];
  for (const candidate of candidates) {
    const result = await spawn(candidate, [...DETECT_ARGS], { timeout: 30_000 });
    if (result.success) {
      const version = (result.stdout ?? "").trim() || null;
      cachedDetection = {
        available: true,
        python: candidate,
        version,
        detail: `faster-whisper ${version ?? "(unknown version)"} via ${candidate}`,
      };
      return cachedDetection;
    }
    attempts.push(
      `${candidate}: ${(result.stderr ?? "").trim() || result.error || "not importable"}`,
    );
  }
  cachedDetection = {
    available: false,
    python: null,
    version: null,
    detail: `faster-whisper not detected (${attempts.join("; ")})`,
  };
  return cachedDetection;
}

/**
 * @typedef {Object} AsrTranscription
 * @property {boolean} success
 * @property {TranscriptCue[]} [cues]
 * @property {{ startSec: number, endSec: number, word: string }[]} [words]
 * @property {string} [language]
 * @property {string} [error]
 */

/**
 * @param {Object} options
 * @param {string} options.mediaPath
 * @param {string} options.python
 * @param {string|null} [options.initialPrompt]
 * @param {SpawnFn} [options.spawn]
 * @returns {Promise<AsrTranscription>}
 */
export async function runAsrTranscription({
  mediaPath,
  python,
  initialPrompt = null,
  spawn = spawnAsync,
}) {
  const args = [
    ASR_SCRIPT_PATH,
    "--media",
    mediaPath,
    "--model",
    ASR_MODEL,
    "--batch-size",
    String(ASR_BATCH_SIZE),
    ...(initialPrompt ? ["--initial-prompt", initialPrompt] : []),
  ];
  const result = await spawn(python, args, {});
  if (!result.success) {
    return {
      success: false,
      error: `ASR transcription failed: ${(result.stderr ?? "").trim() || result.error || `exit ${String(result.code ?? "unknown")}`}`,
    };
  }

  /** @type {unknown} */
  let parsed;
  try {
    parsed = JSON.parse(result.stdout ?? "");
  } catch (error) {
    return {
      success: false,
      error: `ASR output was not valid JSON: ${error instanceof Error ? error.message : String(error)}`,
    };
  }
  if (
    !parsed ||
    typeof parsed !== "object" ||
    !Array.isArray(/** @type {{segments?: unknown}} */ (parsed).segments)
  ) {
    return { success: false, error: "ASR output JSON has no segments array" };
  }
  const record = /** @type {{ segments: unknown[], language?: unknown }} */ (parsed);

  /** @type {TranscriptCue[]} */
  const cues = [];
  /** @type {{ startSec: number, endSec: number, word: string }[]} */
  const words = [];
  for (const segment of record.segments) {
    if (!segment || typeof segment !== "object") continue;
    const seg = /** @type {Record<string, unknown>} */ (segment);
    if (
      typeof seg.start !== "number" ||
      typeof seg.end !== "number" ||
      typeof seg.text !== "string"
    ) {
      return { success: false, error: "ASR segment missing start/end/text" };
    }
    const text = seg.text.trim();
    if (text) {
      cues.push({ startSec: seg.start, endSec: seg.end, text });
    }
    if (Array.isArray(seg.words)) {
      for (const wordEntry of seg.words) {
        if (!wordEntry || typeof wordEntry !== "object") continue;
        const word = /** @type {Record<string, unknown>} */ (wordEntry);
        if (
          typeof word.start === "number" &&
          typeof word.end === "number" &&
          typeof word.word === "string"
        ) {
          words.push({ startSec: word.start, endSec: word.end, word: word.word });
        }
      }
    }
  }

  return {
    success: true,
    cues,
    words,
    ...(typeof record.language === "string" ? { language: record.language } : {}),
  };
}
