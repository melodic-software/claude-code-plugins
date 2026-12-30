#!/usr/bin/env node

import { isMainModule } from "@melodic-software/video-digestion/shared/main-module";
import { writeStderr } from "@melodic-software/video-digestion/shared/terminal";

import {
  reportSliceValidation,
  validateTriageManifestForSlice,
} from "../lib/watch-vision-validation.js";

/**
 * @param {string} sliceDir
 * @returns {number}
 */
export function runValidateTriageJson(sliceDir) {
  return reportSliceValidation(
    validateTriageManifestForSlice(sliceDir, { requireIndexMatch: true }),
    "triage manifest",
  );
}

if (isMainModule(import.meta.url)) {
  const sliceDir = process.argv[2];
  if (!sliceDir) {
    writeStderr("Usage: node watch/validate-triage-json.js <slice-dir>");
    process.exit(2);
  }
  process.exitCode = runValidateTriageJson(sliceDir);
}
