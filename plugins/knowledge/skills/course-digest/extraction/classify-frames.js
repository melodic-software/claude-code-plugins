import { existsSync, mkdirSync, statSync } from "node:fs";
import { basename, join } from "node:path";

import {
  contactSheetPagePaths,
  createContactSheet,
} from "@melodic-software/video-digestion/frames/contact-sheet";
import { deduplicateFrames } from "@melodic-software/video-digestion/frames/dedup";
import { createLogger } from "@melodic-software/video-digestion/shared/logger";

import {
  detectFrameMethod,
  formatLessonLabel,
  lessonDirName,
  lessonDirOf,
  loadCourseDir,
  parseCliArgs,
  resolveLogLevel,
  walkPngs,
  writeJson,
} from "./extraction-io.js";

const args = parseCliArgs({
  phase: { type: "string", default: "contact-sheets" },
});

const log = createLogger(resolveLogLevel(args));

/**
 * @param {string} courseDir
 * @param {import('./lib/types.js').Course} course
 * @returns {Generator<{ module: import('./lib/types.js').CourseModule, lesson: import('./lib/types.js').CourseLesson, pngs: string[] }>}
 */
function* eachLessonWithFrames(courseDir, course) {
  const modulesDir = join(courseDir, "modules");
  for (const module of course.modules) {
    for (const lesson of module.lessons) {
      if (!lesson.hasScreenshots) continue;
      const pngs = walkPngs(join(lessonDirOf(modulesDir, module, lesson), "screenshots"));
      if (pngs.length === 0) continue;
      yield { module, lesson, pngs };
    }
  }
}

async function generateContactSheets(courseDir, course) {
  const outDir = join(courseDir, "contact-sheets");
  mkdirSync(outDir, { recursive: true });

  let generated = 0;

  for (const { module, lesson, pngs } of eachLessonWithFrames(courseDir, course)) {
    const label = formatLessonLabel(module, lesson);
    const outFile = join(outDir, `${label}-${lessonDirName(lesson.position, lesson.title)}.jpg`);

    if (contactSheetPagePaths(outFile, pngs.length).every((page) => existsSync(page))) {
      log.debug(`  SKIP ${label} ${lesson.title.substring(0, 40)} (exists)`);
      continue;
    }

    const sheet = await createContactSheet(pngs, outFile, {}, { log });
    if (sheet) {
      const sizeKB = Math.round(
        sheet.pagePaths.reduce(
          (total, page) => total + (existsSync(page) ? statSync(page).size : 0),
          0,
        ) / 1024,
      );
      log.info(
        `  OK  ${label} ${lesson.title.substring(0, 40).padEnd(42)} ${String(pngs.length).padStart(3)} frames → ${sheet.pagePaths.length} sheet(s), ${sizeKB}KB`,
      );
      generated += sheet.pagePaths.length;
    }
  }

  log.info(`\n  Generated: ${generated} contact sheets → ${outDir}`);
}

async function computeDedup(courseDir, course) {
  let totalFrames = 0;
  let totalDups = 0;
  const results = {};

  for (const { module, lesson, pngs } of eachLessonWithFrames(courseDir, course)) {
    const key = formatLessonLabel(module, lesson);
    const frameSet = await deduplicateFrames(pngs, {}, { log });

    totalFrames += frameSet.total;
    totalDups += frameSet.duplicates;

    results[key] = {
      title: lesson.title,
      duration: lesson.duration,
      total: frameSet.total,
      duplicates: frameSet.duplicates,
      unique: frameSet.unique.length,
      method: detectFrameMethod(frameSet.frames),
      frames: frameSet.frames.map((frame) => ({
        file: frame.file,
        isInterval: frame.isInterval,
        likelyDuplicate: frame.likelyDuplicate,
        phash: frame.phash,
      })),
    };

    if (frameSet.duplicates > 0) {
      const pct = Math.round((frameSet.duplicates / frameSet.total) * 100);
      log.info(
        `  ${key} ${lesson.title.substring(0, 42).padEnd(44)} ${String(frameSet.total).padStart(3)} frames, ${String(frameSet.duplicates).padStart(2)} dups (${pct}%)`,
      );
    }
  }

  const pct = totalFrames > 0 ? Math.round((totalDups / totalFrames) * 100) : 0;
  log.info(`\n  Total: ${totalFrames} frames, ${totalDups} likely duplicates (${pct}%)`);
  log.info(`  Estimated unique: ~${totalFrames - totalDups} frames`);

  const reportPath = join(courseDir, "dedup-report.json");
  writeJson(reportPath, results);
  log.info(`  Report: ${reportPath}`);
}

function printSummary(courseDir, course) {
  log.info("  Mod  Lesson                                       Frames  Method     AvgKB");
  log.info(`  ${"-".repeat(78)}`);

  let grandTotal = 0;

  for (const { module, lesson, pngs } of eachLessonWithFrames(courseDir, course)) {
    const sizes = pngs.map((p) => statSync(p).size);
    const avgKB = Math.round(sizes.reduce((a, b) => a + b, 0) / sizes.length / 1024);
    const method = detectFrameMethod(pngs.map((p) => basename(p)));

    log.info(
      `  M${module.position}L${String(lesson.position).padStart(2)}  ${lesson.title.substring(0, 44).padEnd(46)} ${String(pngs.length).padStart(4)}  ${method.padEnd(10)} ${String(avgKB).padStart(4)}`,
    );
    grandTotal += pngs.length;
  }

  log.info(`  ${"-".repeat(78)}`);
  log.info(`  Grand total: ${grandTotal} frames`);
}

const { courseDir, course } = loadCourseDir(args, { logger: log });

log.info(`\n  ${course.title} — Phase: ${args.phase}\n`);

switch (args.phase) {
  case "contact-sheets":
    await generateContactSheets(courseDir, course);
    break;
  case "dedup":
    await computeDedup(courseDir, course);
    break;
  case "summary":
    printSummary(courseDir, course);
    break;
  default:
    log.error(`  Unknown phase: ${args.phase}`);
    process.exit(1);
}
