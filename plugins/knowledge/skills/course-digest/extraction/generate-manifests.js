/**
 * Generate manifest.json per lesson with frame classification and transcript pairing.
 *
 * Reads dedup-report.json and course.json, classifies each frame, pairs with
 * nearest transcript segment by timestamp, and writes manifest.json per lesson.
 *
 * Usage:
 *   node generate-manifests.js --course-dir <path>
 *
 * Manifest schema (course-agnostic):
 *   - file: frame filename
 *   - timestamp: estimated video timestamp in seconds
 *   - timestampEstimated: true if linearly interpolated
 *   - type: classification (code/slide/talking-head)
 *   - description: one-line description (null until visual analysis)
 *   - transcriptContext: nearest transcript segment text
 *   - keep: boolean — true for unique valuable content
 *
 * Classification rules:
 *   - Scene-detected frames → "code" (all keep)
 *   - Interval frames flagged as duplicate → keep only LAST in each consecutive run
 *     (progressive bullet build-up = later frames have more content)
 *   - Interval frames with high dup rate and all interval → "talking-head" (discard)
 *   - Remaining interval frames → "slide"
 *
 * Output: screenshots/manifest.json per lesson directory
 */

import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";

import { readFrameTimes } from "@melodic/video-digestion/frames/scene-detect";
import { createLogger } from "@melodic/video-digestion/shared/logger";

import {
  formatLessonLabel,
  lessonDirOf,
  loadCourseDir,
  parseCliArgs,
  parseDuration,
  resolveLogLevel,
  writeJson,
} from "./utils.js";

const args = parseCliArgs({
  "dry-run": { type: "boolean", default: false },
});
const log = createLogger(resolveLogLevel(args));

function parseTranscript(transcriptPath) {
  if (!existsSync(transcriptPath)) return [];
  const text = readFileSync(transcriptPath, "utf-8");
  const pattern = /\[(\d+):(\d{2})\]\s*(.*?)(?=\n\n\[|\n\n$|$)/gs;
  return [...text.matchAll(pattern)].map(([, minutes, seconds, segmentText]) => ({
    timestamp: Number.parseInt(minutes, 10) * 60 + Number.parseInt(seconds, 10),
    text: segmentText.trim(),
  }));
}

function nearestSegment(segments, targetTimestamp) {
  if (segments.length === 0) return null;
  const distance = (seg) => Math.abs(seg.timestamp - targetTimestamp);
  return segments.reduce((closest, seg) => (distance(seg) < distance(closest) ? seg : closest));
}

/**
 * @typedef {Object} ClassifiedFrame
 * @property {string} file
 * @property {number} timestamp
 * @property {boolean} timestampEstimated
 * @property {string} type
 * @property {string|null} description
 * @property {boolean} keep
 * @property {string} [transcriptContext] - nearest transcript text, paired in a later pass
 */

/** @returns {ClassifiedFrame[]} */
function classifyLesson(dedupEntry, durationSec, frameTimes) {
  const { frames } = dedupEntry;
  const intervalFrames = frames.filter((f) => f.isInterval);
  const sceneFrames = frames.filter((f) => !f.isInterval);

  const isTalkingHead =
    sceneFrames.length === 0 &&
    intervalFrames.length > 3 &&
    dedupEntry.duplicates / dedupEntry.total > 0.8;

  return frames.map(/** @returns {ClassifiedFrame} */ (frame, i) => {
    const isScene = !frame.isInterval;
    const position = i / Math.max(frames.length - 1, 1);
    const measuredSec = frameTimes[frame.file]?.timestampSec ?? null;

    let type = "slide";
    let keep = true;
    if (isScene) {
      type = "code";
    } else if (isTalkingHead) {
      type = "talking-head";
      keep = false;
    } else if (frame.likelyDuplicate) {
      keep = !frames[i + 1]?.likelyDuplicate;
    }

    return {
      file: frame.file,
      timestamp: Math.round(measuredSec ?? position * durationSec),
      timestampEstimated: measuredSec === null,
      type,
      description: null,
      keep,
    };
  });
}

const { courseDir, course } = loadCourseDir(args, { logger: log });
const dedupPath = join(courseDir, "dedup-report.json");

if (!existsSync(dedupPath)) {
  log.error("  dedup-report.json not found. Run classify-frames.js --phase dedup first.");
  process.exit(1);
}

const dedup = JSON.parse(readFileSync(dedupPath, "utf-8"));

log.info(`\n  ${course.title} — Generating manifests\n`);

let totalManifests = 0;
let totalKept = 0;
let totalDiscarded = 0;

for (const module of course.modules) {
  for (const lesson of module.lessons) {
    if (!lesson.hasScreenshots) continue;

    const key = formatLessonLabel(module, lesson);
    const dedupEntry = dedup[key];
    if (!dedupEntry) continue;

    const durationSec = parseDuration(lesson.duration);
    const lessonDir = lessonDirOf(join(courseDir, "modules"), module, lesson);
    const screenshotsDir = join(lessonDir, "screenshots");
    const transcriptPath = join(lessonDir, "transcript.md");
    const manifestPath = join(screenshotsDir, "manifest.json");

    const classified = classifyLesson(dedupEntry, durationSec, {
      ...readFrameTimes(screenshotsDir),
      ...readFrameTimes(join(screenshotsDir, "scene-01")),
    });

    const segments = parseTranscript(transcriptPath);
    for (const frame of classified) {
      const seg = nearestSegment(segments, frame.timestamp);
      if (seg) {
        frame.transcriptContext = seg.text.substring(0, 200);
      }
    }

    const kept = classified.filter((f) => f.keep).length;
    const discarded = classified.length - kept;
    totalKept += kept;
    totalDiscarded += discarded;

    if (!args["dry-run"]) {
      writeJson(manifestPath, classified);
    }

    totalManifests++;
    const pct = Math.round((kept / classified.length) * 100);
    log.info(
      `  ${key} ${lesson.title.substring(0, 42).padEnd(44)} ${String(classified.length).padStart(3)} frames, ${String(kept).padStart(3)} kept (${pct}%)`,
    );
  }
}

log.info("\n  ────────────────────────────");
log.info(`  Manifests: ${totalManifests}`);
log.info(`  Kept:      ${totalKept} frames`);
log.info(`  Discarded: ${totalDiscarded} frames`);
log.info(
  `  ${args["dry-run"] ? "(dry run — no files written)" : "Written to: */screenshots/manifest.json"}`,
);
