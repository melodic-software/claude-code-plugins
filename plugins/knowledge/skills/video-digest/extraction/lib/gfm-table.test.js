import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { afterEach, describe, expect, it } from "vitest";

import { renderKeyFramesManifest } from "../watch/render-key-frames-manifest.js";
import { renderQualityAudit } from "../watch/render-quality-audit.js";
import { renderTriageLog } from "../watch/render-triage-log.js";
import { escapeGfmTableCell } from "./gfm-table.js";

/** @type {string[]} */
const scratch = [];

function makeSlice() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "gfm-table-"));
  scratch.push(dir);
  fs.mkdirSync(path.join(dir, "key-frames", "triage"), { recursive: true });
  return dir;
}

/** Count unescaped pipe separators inside a markdown table row (excluding outer delimiters). */
function cellCount(row) {
  const inner = row.trim().replace(/^\|/, "").replace(/\|$/, "");
  return inner.split(/(?<!\\)\|/).length;
}

afterEach(() => {
  for (const dir of scratch.splice(0)) fs.rmSync(dir, { recursive: true, force: true });
});

const SAMPLE_RAW = `Sonar | ${"git" + "ar"}`;
const SAMPLE_ESCAPED = `Sonar \\| ${"git" + "ar"}`;

describe("escapeGfmTableCell", () => {
  it("escapes pipes and collapses newlines without double-escaping", () => {
    expect(escapeGfmTableCell(SAMPLE_RAW)).toBe(SAMPLE_ESCAPED);
    expect(escapeGfmTableCell(`line 1\n${SAMPLE_RAW}\r\nline 3`)).toBe(
      `line 1 ${SAMPLE_ESCAPED} line 3`,
    );
    expect(escapeGfmTableCell(SAMPLE_ESCAPED)).toBe(SAMPLE_ESCAPED);
    expect(escapeGfmTableCell(null)).toBe("");
    expect(escapeGfmTableCell(undefined)).toBe("");
  });
});

describe("watch markdown table renderers escape pipe and newline characters", () => {
  it("renderTriageLog preserves 4-column GFM rows for notes containing pipes and newlines", () => {
    const slice = makeSlice();
    fs.writeFileSync(
      path.join(slice, "key-frames", "triage", "manifest.json"),
      JSON.stringify({
        sheetCount: 1,
        sheets: [
          {
            sheetId: "sheet_001",
            cells: [
              {
                cell: "R1C1",
                frame: "frame_001.jpg",
                verdict: "keep-detail",
                timestampSec: 60,
                timestampSource: "scene",
                note: `On-screen tool comparison:\n${SAMPLE_RAW} | CodeRabbit`,
              },
            ],
          },
        ],
      }),
    );

    const outPath = renderTriageLog(slice);
    const body = fs.readFileSync(outPath, "utf8");
    const dataRows = body.split("\n").filter((l) => l.startsWith("| R1C1 "));
    expect(dataRows).toHaveLength(1);
    expect(cellCount(dataRows[0])).toBe(4);
    expect(dataRows[0]).toContain(`${SAMPLE_ESCAPED} \\| CodeRabbit`);
  });

  it("renderQualityAudit preserves 3-column GFM rows for notes containing pipes and newlines", () => {
    const slice = makeSlice();
    fs.writeFileSync(
      path.join(slice, "key-frames", "key-frame-quality-audit.json"),
      JSON.stringify({
        reviewedAt: "2026-12-19T00:00:00Z",
        files: [
          {
            name: "comparison.png",
            pass: true,
            note: `Sharp slide\n${SAMPLE_RAW} matrix`,
          },
        ],
      }),
    );

    const outPath = renderQualityAudit(slice);
    const body = fs.readFileSync(outPath, "utf8");
    const dataRows = body.split("\n").filter((l) => l.startsWith("| comparison.png "));
    expect(dataRows).toHaveLength(1);
    expect(cellCount(dataRows[0])).toBe(3);
    expect(dataRows[0]).toContain(`Sharp slide ${SAMPLE_ESCAPED} matrix`);
  });

  it("renderKeyFramesManifest preserves 4-column GFM rows for gapNote containing pipes and newlines", () => {
    const slice = makeSlice();
    fs.writeFileSync(
      path.join(slice, "key-frames", "selection.json"),
      JSON.stringify({
        selectedFrames: [{ file: "frame_001.jpg", timestampSec: 120, timestampSource: "scene" }],
      }),
    );
    fs.writeFileSync(
      path.join(slice, "key-frames", "promotion-decisions.json"),
      JSON.stringify({
        decisions: [
          {
            verdict: "promote",
            sourceFile: "frame_001.jpg",
            destName: "comparison.png",
            session: "Tools | Review",
            gapNote: `Table shows\n${SAMPLE_RAW}`,
          },
        ],
      }),
    );

    const outPath = renderKeyFramesManifest(slice);
    const body = fs.readFileSync(outPath, "utf8");
    const dataRows = body.split("\n").filter((l) => l.startsWith("| comparison.png "));
    expect(dataRows).toHaveLength(1);
    expect(cellCount(dataRows[0])).toBe(4);
    expect(dataRows[0]).toContain("Tools \\| Review");
    expect(dataRows[0]).toContain(`Table shows ${SAMPLE_ESCAPED}`);
  });
});
