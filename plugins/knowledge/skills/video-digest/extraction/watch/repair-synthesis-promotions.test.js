import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { afterEach, describe, expect, it } from "vitest";

import { repairSynthesisPromotions } from "./repair-synthesis-promotions.js";

const tempDirs = [];

afterEach(() => {
  for (const dir of tempDirs.splice(0)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

describe("repairSynthesisPromotions", () => {
  it("rejects forbidden names with pipeline placeholder gap notes", () => {
    const sliceDir = fs.mkdtempSync(path.join(os.tmpdir(), "repair-promo-"));
    tempDirs.push(sliceDir);
    fs.mkdirSync(path.join(sliceDir, "key-frames", "frames"), { recursive: true });
    fs.mkdirSync(path.join(sliceDir, "run-state"), { recursive: true });
    fs.writeFileSync(
      path.join(sliceDir, "key-frames", "promotion-decisions.json"),
      `${JSON.stringify({
        decisions: [
          {
            sourceFile: "anchor_0001.png",
            verdict: "promote",
            destName: "code-code-99.png",
            gapNote: "Frame in code densification window.",
            session: "densification-topup",
          },
        ],
      })}\n`,
    );
    fs.writeFileSync(
      path.join(sliceDir, "run-state", "watch.json"),
      JSON.stringify({ tempSession: {}, artifactPaths: {} }),
    );
    fs.writeFileSync(
      path.join(sliceDir, "key-frames", "selection.json"),
      JSON.stringify({ selectedFrames: [], tempSession: {} }),
    );

    const audit = path.join(sliceDir, "key-frames", "key-frame-quality-audit.json");
    fs.writeFileSync(audit, "{}");

    const result = repairSynthesisPromotions(sliceDir);
    expect(result.rejected).toBe(1);
    expect(fs.existsSync(audit)).toBe(false);
    const doc = JSON.parse(
      fs.readFileSync(path.join(sliceDir, "key-frames", "promotion-decisions.json"), "utf8"),
    );
    expect(doc.decisions[0].verdict).toBe("reject");
  });

  function repairWithoutFramesDir(decisions, { selectedFrames = [], claims = "" } = {}) {
    const sliceDir = fs.mkdtempSync(path.join(os.tmpdir(), "repair-promo-"));
    tempDirs.push(sliceDir);
    for (const [file, content] of Object.entries({
      "key-frames/promotion-decisions.json": JSON.stringify({ decisions }),
      "key-frames/selection.json": JSON.stringify({ selectedFrames, tempSession: {} }),
      "run-state/watch.json": JSON.stringify({ tempSession: {}, artifactPaths: {} }),
      "research/claim-inventory.md": claims,
    })) {
      fs.mkdirSync(path.dirname(path.join(sliceDir, file)), { recursive: true });
      fs.writeFileSync(path.join(sliceDir, file), content);
    }
    repairSynthesisPromotions(sliceDir);
    const read = (name) =>
      JSON.parse(fs.readFileSync(path.join(sliceDir, "key-frames", name), "utf8"));
    return {
      decisions: read("promotion-decisions.json").decisions,
      map: read("promotion-map.json"),
    };
  }

  it("writes the promotion map when key-frames/frames does not exist", () => {
    const row = { sourceFile: "anchor_0001.png", verdict: "promote", destName: "demo-slide.png" };

    expect(Object.keys(repairWithoutFramesDir([row]).map)).toEqual(["demo-slide.png"]);
  });

  it("keeps a colliding derived name valid when the length cut lands on a hyphen", () => {
    const gapNote = `${"a".repeat(43)} bcd`;
    const rows = ["at-1.png", "at-2.png"].map((destName) => ({
      sourceFile: destName,
      verdict: "promote",
      destName,
      gapNote,
    }));

    expect(repairWithoutFramesDir(rows).decisions.map((d) => d.destName)).toEqual([
      `${"a".repeat(43)}-bcd.png`,
      `${"a".repeat(43)}-2.png`,
    ]);
  });

  it("puts a frame on a session boundary in the earlier session, with a trimmed slug", () => {
    const { decisions } = repairWithoutFramesDir(
      [
        {
          sourceFile: "anchor_0001.png",
          verdict: "promote",
          destName: "demo-slide.png",
          session: "densification-topup",
        },
      ],
      {
        selectedFrames: [{ file: "anchor_0001.png", timestampSec: 60 }],
        claims:
          `## 1. ${"s".repeat(31)} one\n\n**Boundary:** [0:00] a → [1:00] b\n\n` +
          "## 2. Second\n\n**Boundary:** [1:00] b → [2:00] c\n",
      },
    );

    expect(decisions[0].session).toBe("s".repeat(31));
  });
});
