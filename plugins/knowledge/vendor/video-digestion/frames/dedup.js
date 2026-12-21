import { spawn } from "node:child_process";
import { basename } from "node:path";

import { createLogger } from "../shared/logger.js";
import { resolveSpawnInputPath } from "../shared/process.js";

/** @typedef {import('./models.js').FrameCandidate} FrameCandidate */
/** @typedef {import('./models.js').FrameSet} FrameSet */

export const DEFAULT_MAX_HAMMING_DISTANCE = 8;

const DHASH_WIDTH = 9;
const DHASH_HEIGHT = 8;
const DHASH_BYTES = DHASH_WIDTH * DHASH_HEIGHT;
const DEFAULT_FFMPEG_TIMEOUT_MS = 15_000;

/**
 * Compute a 64-bit horizontal difference hash (16 lowercase hex chars) from a 9x8 grayscale buffer.
 * @param {Buffer|Uint8Array} buffer
 * @returns {string}
 */
export function computeDHashFromGray9x8(buffer) {
  if (!buffer || buffer.length !== DHASH_BYTES) {
    throw new Error(
      `dHash requires exactly ${DHASH_BYTES} grayscale bytes (9x8), got ${buffer ? buffer.length : 0}`,
    );
  }
  let hex = "";
  for (let row = 0; row < DHASH_HEIGHT; row++) {
    const offset = row * DHASH_WIDTH;
    let byte = 0;
    for (let col = 0; col < 8; col++) {
      byte = (byte << 1) | (buffer[offset + col] > buffer[offset + col + 1] ? 1 : 0);
    }
    hex += byte.toString(16).padStart(2, "0");
  }
  return hex;
}

function readFfmpegGray9x8(filePath, { ffmpegBin = "ffmpeg", timeoutMs = DEFAULT_FFMPEG_TIMEOUT_MS } = {}) {
  const input = resolveSpawnInputPath(filePath);
  const args = [
    "-v",
    "error",
    "-i",
    input,
    "-vf",
    `scale=${DHASH_WIDTH}:${DHASH_HEIGHT}:flags=area,format=gray`,
    "-frames:v",
    "1",
    "-f",
    "rawvideo",
    "pipe:1",
  ];
  return new Promise((resolve, reject) => {
    const child = spawn(ffmpegBin, args, { stdio: ["ignore", "pipe", "pipe"] });
    const chunks = [];
    let stderr = "";
    let timedOut = false;
    const timer =
      timeoutMs > 0
        ? setTimeout(() => {
            timedOut = true;
            child.kill("SIGTERM");
          }, timeoutMs)
        : null;

    child.stdout.on("data", (chunk) => chunks.push(chunk));
    child.stderr.on("data", (chunk) => {
      stderr += chunk.toString();
    });
    child.on("error", (err) => {
      if (timer) clearTimeout(timer);
      reject(new Error(`ffmpeg dHash spawn failed: ${err.message}`));
    });
    child.on("close", (code, signal) => {
      if (timer) clearTimeout(timer);
      if (timedOut) {
        reject(new Error(`ffmpeg dHash timed out after ${timeoutMs}ms for ${filePath}`));
        return;
      }
      if (code !== 0 || signal) {
        const detail = stderr.trim() || `exit=${code ?? signal}`;
        reject(new Error(`ffmpeg dHash failed for ${filePath}: ${detail}`));
        return;
      }
      resolve(Buffer.concat(chunks));
    });
  });
}

/**
 * Compute a 64-bit perceptual dHash for an image file using ffmpeg 9x8 grayscale scaling.
 * @param {string} filePath
 * @param {object} [options]
 * @param {string} [options.ffmpegBin='ffmpeg']
 * @param {number} [options.timeoutMs=15000]
 * @returns {Promise<string>}
 */
export async function hashImageFile(filePath, options = {}) {
  const raw = await readFfmpegGray9x8(filePath, options);
  return computeDHashFromGray9x8(raw);
}

function hexToBinary(hex) {
  return [...hex]
    .filter((digit) => /[0-9a-f]/i.test(digit))
    .map((digit) => Number.parseInt(digit, 16).toString(2).padStart(4, "0"))
    .join("");
}

/**
 * Hamming distance between two hex perceptual hashes.
 * @param {string} hashA
 * @param {string} hashB
 * @returns {number}
 */
export function hammingDistanceHex(hashA, hashB) {
  const binA = hexToBinary(hashA);
  const binB = hexToBinary(hashB);
  const length = Math.min(binA.length, binB.length);
  let distance = 0;
  for (let i = 0; i < length; i++) {
    if (binA[i] !== binB[i]) {
      distance++;
    }
  }
  return distance + Math.abs(binA.length - binB.length);
}

/**
 * Whether a frame basename is from interval fallback capture.
 * @param {string} fileName
 * @returns {boolean}
 */
export function isIntervalFrame(fileName) {
  return basename(fileName).startsWith("interval_");
}

const TIME_FIELDS = /** @type {const} */ ([
  "timestampSource",
  "timestampMethod",
  "timestampErrorSec",
]);

/**
 * Build a FrameCandidate from a file path, or from a frame whose time fields it keeps.
 * @param {string|FrameCandidate} input
 * @returns {FrameCandidate}
 */
export function toFrameCandidate(input) {
  const source = typeof input === "string" ? { path: input } : input;
  const file = basename(source.path);
  /** @type {FrameCandidate} */
  const frame = {
    path: source.path,
    file,
    timestampSec: source.timestampSec ?? null,
    sceneScore: null,
    isInterval: isIntervalFrame(file),
    phash: null,
    likelyDuplicate: false,
  };
  for (const field of TIME_FIELDS) {
    if (source[field] !== undefined) frame[field] = source[field];
  }
  return frame;
}

/**
 * Deduplicate near-identical frames using perceptual hashing.
 *
 * Compares each frame to the most recent kept frame of the same capture type
 * (interval vs scene). When Hamming distance ≤ threshold, marks duplicate.
 *
 * @param {(string|FrameCandidate)[]} inputs - Ordered frame file paths, or frames whose
 *   time fields are carried into the result
 * @param {object} [options]
 * @param {number} [options.maxHammingDistance=8]
 * @param {object} [deps]
 * @param {(path: string) => Promise<string>} [deps.hashImage]
 * @param {import('../shared/logger.js').PipelineLogger} [deps.log]
 * @returns {Promise<FrameSet>}
 */
export async function deduplicateFrames(
  inputs,
  { maxHammingDistance = DEFAULT_MAX_HAMMING_DISTANCE } = {},
  { hashImage = hashImageFile, log = createLogger() } = {},
) {
  log.info(`dedup: starting (${inputs.length} frames, maxHamming=${maxHammingDistance})`);

  /** @type {FrameCandidate[]} */
  const frames = inputs.map((input) => toFrameCandidate(input));

  let duplicateCount = 0;
  /** @type {FrameCandidate|null} */
  let lastKept = null;

  for (const frame of frames) {
    // biome-ignore lint/performance/noAwaitInLoops: perceptual hashes are computed sequentially to bound memory
    frame.phash = await hashImage(frame.path);

    if (!lastKept) {
      lastKept = frame;
      continue;
    }

    const sameCaptureType = frame.isInterval === lastKept.isInterval;
    if (!sameCaptureType) {
      lastKept = frame;
      continue;
    }

    if (!frame.phash || !lastKept.phash) {
      continue;
    }
    const distance = hammingDistanceHex(frame.phash, lastKept.phash);
    if (distance <= maxHammingDistance) {
      frame.likelyDuplicate = true;
      duplicateCount++;
    } else {
      lastKept = frame;
    }
  }

  const unique = frames.filter((frame) => !frame.likelyDuplicate);

  log.info(
    `dedup: complete total=${frames.length} duplicates=${duplicateCount} unique=${unique.length}`,
  );

  return {
    frames,
    unique,
    total: frames.length,
    duplicates: duplicateCount,
  };
}
