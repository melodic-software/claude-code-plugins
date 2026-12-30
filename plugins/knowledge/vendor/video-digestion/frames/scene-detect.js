import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

import { createLogger } from "../shared/logger.js";
import { normalizeSpawnPath, resolveSpawnInputPath, spawnAsync } from "../shared/process.js";

const FFMPEG_ERROR_PATTERN = /error|403|401|invalid|denied/i;
const REMOTE_VIDEO_INPUT = /^https?:\/\//i;
const SHOWINFO_MARK = "Parsed_showinfo";
const SHOWINFO_FRAME_NUMBER = /\bn:\s*\d+/g;
const SHOWINFO_PTS_TIME = /\bpts_time:\s*(\S+)/g;

export const DEFAULT_SCENE_THRESHOLD = 0.15;
export const DEFAULT_INTERVAL_FPS = "1/30";
export const DEFAULT_MIN_FRAMES_FOR_SCENE = 5;
export const DEFAULT_SCALE_FILTER = "1280:-1";
export const DEFAULT_FFMPEG_USER_AGENT =
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36";

export const FRAME_TIMES_FILE = "frame-times.json";

function frameFileName(prefix, index) {
  return `${prefix}_${String(index).padStart(4, "0")}.png`;
}

export function countFrameFiles(dir, prefix) {
  let count = 0;
  while (existsSync(join(dir, frameFileName(prefix, count + 1)))) {
    count++;
  }
  return count;
}

function showinfoPtsTime(line) {
  const start = line.indexOf(SHOWINFO_MARK);
  if (start === -1) return undefined;
  SHOWINFO_FRAME_NUMBER.lastIndex = start + SHOWINFO_MARK.length;
  if (!SHOWINFO_FRAME_NUMBER.exec(line)) return undefined;
  SHOWINFO_PTS_TIME.lastIndex = SHOWINFO_FRAME_NUMBER.lastIndex;
  let last;
  let match = SHOWINFO_PTS_TIME.exec(line);
  while (match) {
    last = match[1];
    match = SHOWINFO_PTS_TIME.exec(line);
  }
  return last;
}

export function parseShowinfoPtsTimes(stderr) {
  const times = [];
  for (const line of (stderr || "").split(/[\r\n]/)) {
    const ptsTime = showinfoPtsTime(line);
    if (ptsTime === undefined) continue;
    const value = Number(ptsTime);
    times.push(Number.isFinite(value) ? value : null);
  }
  return times;
}

export function intervalSecondsFromFps(intervalFps) {
  const [num, den = 1] = String(intervalFps).split("/").map(Number);
  const seconds = den / num;
  return Number.isFinite(seconds) && seconds > 0 ? seconds : null;
}

function frameTimeFields(ptsTime, position, isInterval, intervalSec) {
  if (ptsTime != null) {
    return { timestampSec: ptsTime, timestampSource: isInterval ? "interval" : "scene-detection" };
  }
  if (isInterval && intervalSec != null) {
    return {
      timestampSec: position * intervalSec,
      timestampSource: "estimated",
      timestampMethod: "interval-index",
      timestampErrorSec: intervalSec / 2,
    };
  }
  return { timestampSec: null, timestampSource: null };
}

export function listFrameCandidates(
  outputDir,
  prefix,
  isInterval = false,
  { ptsTimes = [], intervalSec = null } = {},
) {
  const count = countFrameFiles(outputDir, prefix);
  const frames = [];
  for (let i = 1; i <= count; i++) {
    const file = frameFileName(prefix, i);
    frames.push({
      path: join(outputDir, file),
      file,
      ...frameTimeFields(ptsTimes[i - 1], i - 1, isInterval, intervalSec),
      sceneScore: null,
      isInterval,
    });
  }
  return frames;
}

export function writeFrameTimes(outputDir, frames) {
  const entries = frames.map(
    ({ file, timestampSec, timestampSource, timestampMethod, timestampErrorSec }) => [
      file,
      { timestampSec, timestampSource, timestampMethod, timestampErrorSec },
    ],
  );
  writeFileSync(
    join(outputDir, FRAME_TIMES_FILE),
    `${JSON.stringify(Object.fromEntries(entries), null, 2)}\n`,
    "utf8",
  );
}

export function readFrameTimes(outputDir) {
  try {
    return JSON.parse(readFileSync(join(outputDir, FRAME_TIMES_FILE), "utf8"));
  } catch {
    return {};
  }
}

export function normalizeFfmpegPath(pattern) {
  return normalizeSpawnPath(pattern);
}

export function isRemoteVideoInput(videoInput) {
  return REMOTE_VIDEO_INPUT.test(videoInput);
}

export async function runSceneFfmpeg(
  { spawn, log },
  videoUrl,
  outputPattern,
  vfFilter,
  { referer = "", userAgent = DEFAULT_FFMPEG_USER_AGENT } = {},
) {
  const resolvedInput = resolveSpawnInputPath(videoUrl);
  const ffmpegArgs = ["-y"];
  if (isRemoteVideoInput(videoUrl)) {
    ffmpegArgs.push("-user_agent", userAgent, "-headers", `Referer: ${referer}\r\n`);
  }
  ffmpegArgs.push(
    "-i",
    resolvedInput,
    "-vf",
    vfFilter,
    "-fps_mode",
    "vfr",
    normalizeFfmpegPath(outputPattern),
  );

  const result = await spawn("ffmpeg", ffmpegArgs);
  const stderr = result.stderr || "";
  if (!result.success) {
    const errorLines = stderr.split("\n").filter((line) => FFMPEG_ERROR_PATTERN.test(line));
    if (errorLines.length > 0) {
      log.warn(`ffmpeg error: ${errorLines[0].trim().substring(0, 120)}`);
    }
  }
  return { success: result.success, stderr };
}

function timedFrameCandidates(
  log,
  outputDir,
  prefix,
  stderr,
  { isInterval = false, intervalSec = null } = {},
) {
  const ptsTimes = parseShowinfoPtsTimes(stderr);
  const frames = listFrameCandidates(outputDir, prefix, isInterval, { ptsTimes, intervalSec });
  if (ptsTimes.length !== frames.length) {
    log.warn(
      `scene-detect: ${ptsTimes.length} showinfo times for ${frames.length} ${prefix} frames`,
    );
  }
  return frames;
}

export async function extractSceneFrames(
  videoUrl,
  outputDir,
  {
    sceneThreshold = DEFAULT_SCENE_THRESHOLD,
    intervalFps = DEFAULT_INTERVAL_FPS,
    minFramesForScene = DEFAULT_MIN_FRAMES_FOR_SCENE,
    referer = "",
    userAgent = DEFAULT_FFMPEG_USER_AGENT,
    scale = DEFAULT_SCALE_FILTER,
  } = {},
  { spawn = spawnAsync, log = createLogger() } = {},
) {
  mkdirSync(outputDir, { recursive: true });

  log.info(`scene-detect: starting (threshold=${sceneThreshold}, min=${minFramesForScene})`);

  const scenePattern = join(outputDir, "scene_%04d.png");
  const sceneFilter = [`select='gt(scene,${sceneThreshold})'`, "showinfo", `scale=${scale}`].join(
    ",",
  );

  const sceneRun = await runSceneFfmpeg({ spawn, log }, videoUrl, scenePattern, sceneFilter, {
    referer,
    userAgent,
  });
  const sceneFrames = timedFrameCandidates(log, outputDir, "scene", sceneRun.stderr);
  const sceneCount = sceneRun.success ? sceneFrames.length : 0;

  if (!sceneRun.success) {
    log.warn("scene-detect: scene filter failed — falling back to interval capture");
  }

  if (sceneCount < minFramesForScene) {
    log.info(
      `scene-detect: ${sceneCount} frames (below ${minFramesForScene}) — adding interval capture`,
    );
    const intervalPattern = join(outputDir, "interval_%04d.png");
    const intervalFilter = [`fps=${intervalFps}`, "showinfo", `scale=${scale}`].join(",");
    const intervalRun = await runSceneFfmpeg(
      { spawn, log },
      videoUrl,
      intervalPattern,
      intervalFilter,
      { referer, userAgent },
    );

    const intervalFrames = timedFrameCandidates(log, outputDir, "interval", intervalRun.stderr, {
      isInterval: true,
      intervalSec: intervalSecondsFromFps(intervalFps),
    });
    const intervalCount = intervalFrames.length;
    const frames = [...sceneFrames, ...intervalFrames];
    writeFrameTimes(outputDir, frames);

    log.info(
      `scene-detect: complete method=hybrid scene=${sceneCount} interval=${intervalCount} total=${frames.length}`,
    );

    return {
      method: "hybrid",
      sceneCount,
      intervalCount,
      count: frames.length,
      frames,
    };
  }

  const frames = sceneFrames;
  writeFrameTimes(outputDir, frames);
  log.info(`scene-detect: complete method=scene-detection count=${frames.length}`);

  return {
    method: "scene-detection",
    sceneCount,
    count: frames.length,
    frames,
  };
}
