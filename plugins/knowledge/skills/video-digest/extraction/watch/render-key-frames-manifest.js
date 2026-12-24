#!/usr/bin/env node
/**
 * Render key-frames-manifest.md from promotion-decisions + selection timestamps.
 *
 * Usage: node watch/render-key-frames-manifest.js <slice-dir>
 */

import fs from "node:fs";
import path from "node:path";

import { isMainModule } from "@melodic/video-digestion/shared/main-module";
import { writeStderr, writeStdout } from "@melodic/video-digestion/shared/terminal";

import { escapeGfmTableCell } from "../lib/gfm-table.js";
import { LANES, lanePath } from "../lib/slice-lanes.js";
import { normalizeSynthesisDestName } from "../lib/synthesis-filename.js";
import { indexSelectedFrames, readLaneJson } from "../lib/watch-frame-index.js";
import { listSynthesisPngs } from "../lib/watch-vision-validation.js";
import { frameMinuteLabel } from "../watching/timestamp-interleave.js";

/**
 * Promote rows whose image survived in key-frames/frames/, or every promote row while no image is
 * there yet. Promotion deletes duplicate images but leaves their rows in the decisions file.
 *
 * @typedef {{ verdict: string, destName: string, sourceFile: string, gapNote?: string, session?: string }} PromotionRow
 * @param {string} sliceDir
 * @param {PromotionRow[]} decisions
 * @returns {PromotionRow[]}
 */
export function survivingPromotions(sliceDir, decisions) {
  const promotes = decisions.filter((row) => row.verdict === "promote");
  const images = new Set(listSynthesisPngs(sliceDir));
  if (images.size === 0) return promotes;
  return promotes.filter((row) => images.has(normalizeSynthesisDestName(row.destName)));
}

/**
 * @param {string} sliceDir
 * @returns {string}
 */
export function renderKeyFramesManifest(sliceDir) {
  const absSlice = path.resolve(sliceDir);
  const doc = readLaneJson(absSlice, LANES.keyFrames, "promotion-decisions.json");
  const selection = readLaneJson(absSlice, LANES.keyFrames, "selection.json");
  const byFile = indexSelectedFrames(selection);

  const promotes = survivingPromotions(absSlice, doc.decisions);

  const lines = [
    "# Key frames manifest",
    "",
    `Vision-gated promotions (${promotes.length} frames).`,
    "",
    "| Filename | Session | ~Timestamp | Gap note |",
    "| --- | --- | --- | --- |",
  ];

  for (const row of promotes) {
    const destName = row.destName.endsWith(".png") ? row.destName : `${row.destName}.png`;
    const frame = byFile[row.sourceFile];
    const tsLabel = frameMinuteLabel(frame?.timestampSec, frame?.timestampSource);
    lines.push(
      `| ${escapeGfmTableCell(destName)} | ${escapeGfmTableCell(row.session ?? "—")} | ${escapeGfmTableCell(tsLabel)} | ${escapeGfmTableCell(row.gapNote)} |`,
    );
  }

  lines.push("");
  const outPath = lanePath(absSlice, LANES.keyFrames, "key-frames-manifest.md");
  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, `${lines.join("\n")}\n`, "utf8");
  return outPath;
}

if (isMainModule(import.meta.url)) {
  const sliceDir = process.argv[2];
  if (!sliceDir) {
    writeStderr("Usage: node watch/render-key-frames-manifest.js <slice-dir>");
    process.exit(2);
  }
  writeStdout(renderKeyFramesManifest(sliceDir));
}
