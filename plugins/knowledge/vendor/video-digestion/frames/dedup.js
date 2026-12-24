import { spawn } from "node:child_process";
import { basename } from "node:path";

import { createLogger } from "../shared/logger.js";
import { resolveSpawnInputPath } from "../shared/process.js";

export const DEFAULT_MAX_HAMMING_DISTANCE = 8;

const DHASH_WIDTH = 9;
const DHASH_HEIGHT = 8;
const DHASH_BYTES = DHASH_WIDTH * DHASH_HEIGHT;
const DEFAULT_FFMPEG_TIMEOUT_MS = 15_000;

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

export function isIntervalFrame(fileName) {
  return basename(fileName).startsWith("interval_");
}

const TIME_FIELDS = [
  "timestampSource",
  "timestampMethod",
  "timestampErrorSec",
];

export function toFrameCandidate(input) {
  const source = typeof input === "string" ? { path: input } : input;
  const file = basename(source.path);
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

export async function deduplicateFrames(
  inputs,
  { maxHammingDistance = DEFAULT_MAX_HAMMING_DISTANCE } = {},
  { hashImage = hashImageFile, log = createLogger() } = {},
) {
  log.info(`dedup: starting (${inputs.length} frames, maxHamming=${maxHammingDistance})`);

  const frames = inputs.map((input) => toFrameCandidate(input));

  let duplicateCount = 0;
  let lastKept = null;

  for (const frame of frames) {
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
