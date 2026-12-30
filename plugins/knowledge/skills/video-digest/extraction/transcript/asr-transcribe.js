import { spawnAsync } from "@melodic-software/video-digestion/shared/process";

import { PYTHON_CANDIDATES, SPEECH_ENGINE_LABELS, SPEECH_ENGINES } from "./speech-engines.js";

/** @import { SpawnResult } from '../acquisition/acquire-with-retry.js' */
/** @import { TranscriptCue } from '../watching/models.js' */
/** @import { SpeechEngine } from './speech-engines.js' */

const ASR_PYTHON_ENV = "VIDEO_DIGEST_ASR_PYTHON";

const PROBE_TIMEOUT_MS = 60_000;

/**
 * @typedef {Object} AsrDetection
 * @property {boolean} available
 * @property {string|null} python
 * @property {SpeechEngine|null} engine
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
 * @param {SpawnFn} spawn
 * @param {string} python
 * @returns {Promise<{ detection: AsrDetection|null, attempts: string[] }>}
 */
async function probeInterpreter(spawn, python) {
  /** @type {string[]} */
  const attempts = [];
  for (const engine of SPEECH_ENGINES) {
    const result = await spawn(python, [...engine.probeArgs], { timeout: PROBE_TIMEOUT_MS });
    if (result.success) {
      const version = (result.stdout ?? "").trim() || null;
      const detail = `${engine.label} ${version ?? "(unknown version)"} via ${python}`;
      return { detection: { available: true, python, engine, version, detail }, attempts };
    }
    const reason = (result.stderr ?? "").trim() || result.error || "not importable";
    attempts.push(`${python}, ${engine.label}: ${reason}`);
    if (result.error) break;
  }
  return { detection: null, attempts };
}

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
    const probed = await probeInterpreter(spawn, candidate);
    if (probed.detection) {
      cachedDetection = probed.detection;
      return cachedDetection;
    }
    attempts.push(...probed.attempts);
  }
  cachedDetection = {
    available: false,
    python: null,
    engine: null,
    version: null,
    detail: `${SPEECH_ENGINE_LABELS} not detected (${attempts.join("; ")})`,
  };
  return cachedDetection;
}

/**
 * @typedef {Object} AsrTranscription
 * @property {boolean} success
 * @property {TranscriptCue[]} [cues]
 * @property {{ startSec: number, endSec: number, word: string }[]} [words]
 * @property {string} [language]
 * @property {string} [model]
 * @property {string} [error]
 */

/**
 * @param {Object} options
 * @param {string} options.mediaPath
 * @param {string} options.python
 * @param {SpeechEngine} options.engine
 * @param {readonly string[]} [options.termHints]
 * @param {SpawnFn} [options.spawn]
 * @returns {Promise<AsrTranscription>}
 */
export async function runAsrTranscription({
  mediaPath,
  python,
  engine,
  termHints = [],
  spawn = spawnAsync,
}) {
  const result = await spawn(python, engine.transcribeArgs({ mediaPath, termHints }), {});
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
  const record = /** @type {{ segments: unknown[], language?: unknown, model?: unknown }} */ (
    parsed
  );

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
      cues.push({
        startSec: seg.start,
        endSec: seg.end,
        text,
        ...(typeof seg.speaker === "number" ? { speaker: seg.speaker } : {}),
      });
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
    ...(typeof record.model === "string" ? { model: record.model } : {}),
  };
}
