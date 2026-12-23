#!/usr/bin/env node
/**
 * Render key-frame-quality-audit.md from key-frame-quality-audit.json
 *
 * Usage: node watch/render-quality-audit.js <slice-dir>
 */

import fs from "node:fs";
import path from "node:path";

import { isMainModule } from "@melodic/video-digestion/shared/main-module";
import { writeStderr, writeStdout } from "@melodic/video-digestion/shared/terminal";

import { escapeGfmTableCell } from "../lib/gfm-table.js";
import { LANES, lanePath } from "../lib/slice-lanes.js";
import { readLaneJson } from "../lib/watch-frame-index.js";

/**
 * @param {string} sliceDir
 * @returns {string}
 */
export function renderQualityAudit(sliceDir) {
  const absSlice = path.resolve(sliceDir);
  const doc = readLaneJson(absSlice, LANES.keyFrames, "key-frame-quality-audit.json");

  const rejected = doc.files.filter((f) => !f.pass).map((f) => f.name);
  const lines = [
    "# Key frame quality audit",
    "",
    `Reviewed: ${doc.reviewedAt}`,
    "",
    "| File | Pass | Notes |",
    "| --- | --- | --- |",
  ];

  for (const file of doc.files) {
    lines.push(
      `| ${escapeGfmTableCell(file.name)} | ${file.pass ? "yes" : "no"} | ${escapeGfmTableCell(file.note)} |`,
    );
  }

  lines.push(
    "",
    rejected.length > 0
      ? `**Rejected / pending delete:** ${rejected.join(", ")}`
      : "**Rejected / deleted:** none",
    "",
  );

  const outPath = lanePath(absSlice, LANES.keyFrames, "key-frame-quality-audit.md");
  fs.writeFileSync(outPath, `${lines.join("\n")}\n`, "utf8");
  return outPath;
}

if (isMainModule(import.meta.url)) {
  const sliceDir = process.argv[2];
  if (!sliceDir) {
    writeStderr("Usage: node watch/render-quality-audit.js <slice-dir>");
    process.exit(2);
  }
  writeStdout(renderQualityAudit(sliceDir));
}
