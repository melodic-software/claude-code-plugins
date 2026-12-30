#!/usr/bin/env node

import fs from "node:fs";

import { isMainModule } from "@melodic-software/video-digestion/shared/main-module";
import { writeStderr, writeStdout } from "@melodic-software/video-digestion/shared/terminal";

import { LANES, lanePath } from "../lib/slice-lanes.js";
import { mergeTriageJson } from "./merge-triage-json.js";
import { renderKeyFramesManifest } from "./render-key-frames-manifest.js";
import { renderQualityAudit } from "./render-quality-audit.js";
import { renderTriageLog } from "./render-triage-log.js";
import { runValidateTriageJson } from "./validate-triage-json.js";

/**
 * @param {string} sliceDir
 * @returns {{ name: string, run: () => void }[]}
 */
export function finalizeVisionSteps(sliceDir) {
  return [
    { name: "merge-triage-json", run: () => mergeTriageJson(sliceDir) },
    {
      name: "validate-triage-json",
      run: () => {
        if (runValidateTriageJson(sliceDir) !== 0) {
          throw new Error("triage manifest validation failed");
        }
      },
    },
    { name: "render-triage-log", run: () => renderTriageLog(sliceDir) },
    ...(fs.existsSync(lanePath(sliceDir, LANES.keyFrames, "key-frame-quality-audit.json"))
      ? [{ name: "render-quality-audit", run: () => renderQualityAudit(sliceDir) }]
      : []),
    { name: "render-key-frames-manifest", run: () => renderKeyFramesManifest(sliceDir) },
  ];
}

/**
 * @param {string} sliceDir
 * @param {object} [options]
 * @param {boolean} [options.dryRun]
 * @param {{ name: string, run: () => void }[]} [options.steps]
 * @returns {number}
 */
export function finalizeVision(
  sliceDir,
  { dryRun = false, steps = finalizeVisionSteps(sliceDir) } = {},
) {
  if (dryRun) {
    writeStdout(`finalize-vision sub-chains (dry-run, no writes) for ${sliceDir}:`);
    for (const step of steps) {
      writeStdout(`- ${step.name}`);
    }
    return 0;
  }

  for (const step of steps) {
    try {
      step.run();
      writeStdout(`finalize-vision: ${step.name} ok`);
    } catch (error) {
      writeStderr(
        `finalize-vision: ${step.name} failed: ${error instanceof Error ? error.message : String(error)}`,
      );
      return 1;
    }
  }
  return 0;
}

if (isMainModule(import.meta.url)) {
  const args = process.argv.slice(2);
  const dryRun = args.includes("--dry-run");
  const sliceDir = args.find((a) => !a.startsWith("--"));
  if (sliceDir) {
    process.exitCode = finalizeVision(sliceDir, { dryRun });
  } else {
    writeStderr("Usage: node watch/finalize-vision.js [--dry-run] <slice-dir>");
    process.exitCode = 2;
  }
}
