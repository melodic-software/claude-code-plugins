import fs from "node:fs/promises";

import { LANES, lanePath } from "../lib/slice-lanes.js";
import { writeWatchingManifest } from "../watching/write-watching-manifest.js";
import { recordDurationMismatch } from "./duration-mismatch.js";
import { markPhaseComplete } from "./watch-state.js";

/** @typedef {import('./watch-state.js').WatchState} WatchState */

/**
 * Write the watching artifacts and record the finished watching phase, for a normal run
 * and for a recovered one.
 *
 * @param {WatchState} state
 * @param {string} sliceDir
 * @param {{
 *   watching: Parameters<typeof writeWatchingManifest>[1],
 *   tempSession: Parameters<typeof writeWatchingManifest>[2],
 *   durations: Parameters<typeof recordDurationMismatch>[2],
 *   extraMetrics?: Record<string, unknown>,
 * }} outcome - `durations` are compared only on a whole-video slice
 */
export async function recordWatchingPhase(
  state,
  sliceDir,
  { watching, tempSession, durations, extraMetrics = {} },
) {
  const selectedCount = watching.selectedFrames.length;
  const targetMinFrames = watching.targetMinFrames ?? 0;
  const highVolume = watching.highVolume ?? false;

  /** @type {WatchState} */
  let next = {
    ...state,
    frameSelection: {
      selectedCount,
      targetMinFrames,
      highVolume,
      overCap: false,
      candidateCount: watching.candidateCount,
    },
  };
  if (!next.timeRange) next = await recordDurationMismatch(next, sliceDir, durations);

  const manifest = await writeWatchingManifest(sliceDir, watching, tempSession);
  next.artifactPaths = {
    selectionPath: manifest.selectionPath,
    coveragePlanPath: manifest.coveragePlanPath,
    frameCount: manifest.frameCount,
    contactSheetCount: manifest.contactSheetCount,
  };
  next = markPhaseComplete(next, "watching", {
    selectedCount,
    highVolume,
    densificationWindows: watching.densificationWindows.length,
    frameCount: manifest.frameCount,
    contactSheetCount: manifest.contactSheetCount,
    targetMinFrames,
    ...extraMetrics,
  });
  return { state: next, manifest, selectedCount, targetMinFrames, highVolume };
}

/**
 * Write `source/harvested-links.json` and record the finished harvest phase.
 *
 * @param {WatchState} state
 * @param {string} sliceDir
 * @param {readonly unknown[]} links
 * @param {Record<string, unknown>} [extraMetrics]
 */
export async function recordHarvestPhase(state, sliceDir, links, extraMetrics = {}) {
  await fs.mkdir(lanePath(sliceDir, LANES.source), { recursive: true });
  const harvestPath = lanePath(sliceDir, LANES.source, "harvested-links.json");
  await fs.writeFile(harvestPath, `${JSON.stringify(links, null, 2)}\n`, "utf8");
  return {
    state: markPhaseComplete(state, "harvest", { linkCount: links.length, ...extraMetrics }),
    harvestPath,
  };
}
