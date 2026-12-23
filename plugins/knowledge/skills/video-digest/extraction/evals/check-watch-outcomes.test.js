import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { describe, expect, it, onTestFinished } from "vitest";

import { parseBoundaryLine } from "../lib/watch-slice-sessions.js";
import {
  checkWatchOutcomes,
  countTriageSheetsLogged,
  densificationCoverage,
  outcomeFloors,
  parseMinuteTimestamp,
  parsePromotedTimestampsSec,
} from "./check-watch-outcomes.js";

describe("parseMinuteTimestamp", () => {
  it("parses minute markers", () => {
    expect(parseMinuteTimestamp("~35m")).toBe(2100);
    expect(parseMinuteTimestamp("452m")).toBe(27120);
  });
});

describe("parseBoundaryLine", () => {
  it("parses transcript boundary stamps", () => {
    expect(parseBoundaryLine("[0:57] welcome → [7:58] Diane welcome")).toEqual({
      startSec: 57,
      endSec: 478,
    });
  });
});

describe("outcomeFloors", () => {
  it("requires higher floors for long conferences", () => {
    const floors = outcomeFloors("conference-multi-session", 8 * 3600, 11);
    expect(floors.minSynthesisFrames).toBeGreaterThanOrEqual(44);
    expect(floors.minPerHour).toBe(5);
    expect(floors.minPerSession).toBe(3);
    expect(floors.minSheetTriageRatio).toBe(0.75);
  });
});

describe("countTriageSheetsLogged", () => {
  it("counts sheet sections", () => {
    const body = "## sheet_001\n\n## sheet_002\n";
    expect(countTriageSheetsLogged(body)).toBe(2);
  });
});

describe("densificationCoverage", () => {
  it("counts promoted frames inside windows", () => {
    const result = densificationCoverage({
      windows: [{ startSec: 100, endSec: 200 }],
      promotedTimestampsSec: [150],
      visualGapsBody: "",
    });
    expect(result).toEqual({ covered: 1, total: 1 });
  });

  it("credits a gap row only for its own region, so ~15m never covers region 5", () => {
    const result = densificationCoverage({
      windows: [{ startSec: 300, endSec: 312 }],
      promotedTimestampsSec: [],
      visualGapsBody: "| ~15m (900.0-912.0s) | slide | No synthesis frame in window; transcript-only |",
    });
    expect(result).toEqual({ covered: 0, total: 1 });
  });

  it("credits a gap row with exact bounds for its region", () => {
    const result = densificationCoverage({
      windows: [{ startSec: 300, endSec: 312.4 }],
      promotedTimestampsSec: [],
      visualGapsBody: "| ~5m (300.0-312.4s) | slide | No synthesis frame in window; transcript-only |",
    });
    expect(result).toEqual({ covered: 1, total: 1 });
  });
});

describe("parsePromotedTimestampsSec", () => {
  it("extracts timestamps from visual-frames table", () => {
    const body = "| ~35m | `frames/foo.png` | x |\n| ~82m | bar | y |";
    expect(parsePromotedTimestampsSec(body)).toEqual([2100, 4920]);
  });
});

describe("checkWatchOutcomes warn-only count floors", () => {
  it("assigns warn severity to synthesis count checks", () => {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "watch-outcomes-"));
    onTestFinished(() => fs.rmSync(tmp, { recursive: true, force: true }));
    fs.mkdirSync(path.join(tmp, "run-state"), { recursive: true });
    fs.writeFileSync(
      path.join(tmp, "run-state", "watch.json"),
      JSON.stringify({ artifactPaths: { contactSheetCount: 0 } }),
    );
    const result = checkWatchOutcomes(tmp);
    const countFloor = result.checks.find((c) => c.id === "synthesis-count-floor");
    const perHour = result.checks.find((c) => c.id === "synthesis-per-hour");
    expect(countFloor?.severity).toBe("warn");
    expect(perHour?.severity).toBe("warn");
  });

  it("does not block overall pass when only count floors fail", () => {
    const checks = [
      { pass: false, severity: "warn", id: "synthesis-count-floor" },
      { pass: false, severity: "warn", id: "synthesis-per-hour" },
      { pass: true, severity: "fail", id: "vision-plan" },
      { pass: true, severity: "fail", id: "quality-audit" },
    ];
    expect(checks.every((c) => c.pass || c.severity === "warn")).toBe(true);
    const withBlocking = [
      ...checks,
      { pass: false, severity: "fail", id: "sheet-triage-coverage" },
    ];
    expect(withBlocking.every((c) => c.pass || c.severity === "warn")).toBe(false);
  });
});

describe("checkWatchOutcomes post-promotion audit", () => {
  /** @param {object} [audit] key-frame-quality-audit.json content; omitted, the slice has none */
  function auditChecks(audit) {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "watch-outcomes-audit-"));
    onTestFinished(() => fs.rmSync(tmp, { recursive: true, force: true }));
    fs.mkdirSync(path.join(tmp, "run-state"), { recursive: true });
    fs.writeFileSync(path.join(tmp, "run-state", "watch.json"), "{}");
    const keyFrames = path.join(tmp, "key-frames");
    fs.mkdirSync(path.join(keyFrames, "frames"), { recursive: true });
    fs.writeFileSync(path.join(keyFrames, "frames", "retry-topic.png"), "png");
    fs.writeFileSync(
      path.join(keyFrames, "key-frames-manifest.md"),
      "| Filename | Note |\n| --- | --- |\n| retry-topic.png | diagram |\n",
    );
    if (audit) {
      fs.writeFileSync(
        path.join(keyFrames, "key-frame-quality-audit.json"),
        JSON.stringify(audit),
      );
      fs.writeFileSync(path.join(keyFrames, "key-frame-quality-audit.md"), "# audit\n");
    }
    const ids = ["manifest-audit-parity", "quality-audit-failures", "quality-audit"];
    const { checks } = checkWatchOutcomes(tmp);
    return ids.map((id) => checks.find((c) => c.id === id)?.pass);
  }
  const file = {
    name: "retry-topic.png",
    pass: true,
    note: "Readable diagram; labels match the gap note.",
  };

  it("passes a slice that has a manifest and no audit", () => {
    expect(auditChecks()).toEqual([true, true, true]);
  });

  it("still holds an existing audit to its rules", () => {
    const reviewedAt = "2026-10-10T20:12:03Z";
    expect(auditChecks({ reviewedAt, files: [file] })).toEqual([true, true, true]);
    expect(auditChecks({ reviewedAt, files: [] })).toEqual([false, true, true]);
    expect(auditChecks({ reviewedAt, files: [{ ...file, pass: false }] })[1]).toBe(false);
  });
});

describe("checkWatchOutcomes research gate", () => {
  /**
   * A slice with watch.json and a research lane whose one agenda row has the given status.
   *
   * @param {{ skipResearch?: boolean, agendaStatus: string, findings?: number }} options
   */
  function sliceWithResearch({ skipResearch, agendaStatus, findings = 0 }) {
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "watch-outcomes-research-"));
    onTestFinished(() => fs.rmSync(tmp, { recursive: true, force: true }));
    fs.mkdirSync(path.join(tmp, "run-state"), { recursive: true });
    fs.writeFileSync(
      path.join(tmp, "run-state", "watch.json"),
      JSON.stringify(skipResearch === undefined ? {} : { skipResearch }),
    );
    fs.mkdirSync(path.join(tmp, "research", "findings"), { recursive: true });
    fs.writeFileSync(path.join(tmp, "RESEARCH.md"), "R".repeat(250));
    fs.writeFileSync(path.join(tmp, "research", "claim-inventory.md"), "# claims\n");
    fs.writeFileSync(
      path.join(tmp, "research", "research-agenda.md"),
      `| claim | T1 | ${agendaStatus} |\n`,
    );
    for (let i = 0; i < findings; i++) {
      fs.writeFileSync(path.join(tmp, "research", "findings", `finding-${i}.md`), "# f\n");
    }
    return tmp;
  }

  /** @param {string} sliceDir */
  const researchCheck = (sliceDir) =>
    checkWatchOutcomes(sliceDir).checks.find((c) => c.id === "research-complete");

  it("fails as blocking when an agenda row is still pending", () => {
    const check = researchCheck(sliceWithResearch({ agendaStatus: "pending" }));
    expect(check?.pass).toBe(false);
    expect(check?.severity).toBe("fail");
    expect(check?.actual).toContain("1 research-agenda rows still pending");
  });

  it("fails when a done row has no research/findings file", () => {
    const check = researchCheck(sliceWithResearch({ agendaStatus: "done" }));
    expect(check?.pass).toBe(false);
    expect(check?.actual).toContain("research-findings count (0) < done agenda rows (1)");
  });

  it("names a missing research file relative to the slice", () => {
    const sliceDir = sliceWithResearch({ agendaStatus: "done", findings: 1 });
    fs.rmSync(path.join(sliceDir, "research", "research-agenda.md"));
    expect(researchCheck(sliceDir)?.actual).toBe(
      `missing ${path.join("research", "research-agenda.md")}`,
    );
  });

  it("passes when every row is resolved and backed by a finding", () => {
    const check = researchCheck(sliceWithResearch({ agendaStatus: "done", findings: 1 }));
    expect(check?.pass).toBe(true);
  });

  it("does not block a watch that ran with --skip-research", () => {
    const check = researchCheck(sliceWithResearch({ skipResearch: true, agendaStatus: "pending" }));
    expect(check?.pass).toBe(true);
    expect(check?.actual).toBe("skipped (--skip-research)");
  });
});

/**
 * A slice with one promoted synthesis frame at 30 s of a 600 s video and the
 * given claim inventory.
 *
 * @param {string} claimInventory
 * @returns {string}
 */
function makeSessionSlice(claimInventory) {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "watch-outcomes-sessions-"));
  onTestFinished(() => fs.rmSync(tmp, { recursive: true, force: true }));
  for (const dir of ["run-state", "research", "key-frames/frames"]) {
    fs.mkdirSync(path.join(tmp, dir), { recursive: true });
  }
  fs.writeFileSync(path.join(tmp, "run-state", "watch.json"), JSON.stringify({}));
  fs.writeFileSync(
    path.join(tmp, "key-frames", "selection.json"),
    JSON.stringify({
      durationSec: 600,
      selectedFrames: [{ file: "scene_0001.png", timestampSec: 30 }],
    }),
  );
  fs.writeFileSync(path.join(tmp, "key-frames", "frames", "0001.png"), "");
  fs.writeFileSync(path.join(tmp, "research", "claim-inventory.md"), claimInventory);
  return tmp;
}

/**
 * @param {string} sliceDir
 * @param {string} id
 */
function sessionCheck(sliceDir, id) {
  return checkWatchOutcomes(sliceDir).checks.find((c) => c.id === id);
}

describe("checkWatchOutcomes session gates", () => {
  it("fails both session gates when a table-form inventory parses to no session", () => {
    const slice = makeSessionSlice(
      [
        "# Claim inventory",
        "",
        "## Session segments",
        "",
        "| ID | Window | Topic |",
        "| --- | --- | --- |",
        "| S1 | 0:04-1:33 | Opening |",
        "| S2 | 1:33-9:10 | Main talk |",
        "",
      ].join("\n"),
    );
    for (const id of ["session-visual-coverage", "session-synthesis-depth"]) {
      const check = sessionCheck(slice, id);
      expect(check?.pass).toBe(false);
      expect(check?.severity).toBe("fail");
      expect(check?.actual).toContain("no session parsed");
      expect(check?.actual).toContain("**Boundary:**");
    }
  });

  it("passes when every heading-form session holds a promoted frame", () => {
    const slice = makeSessionSlice("## 1. Opening\n\n**Boundary:** [0:00] start → [5:00] main\n");
    expect(sessionCheck(slice, "session-visual-coverage")?.pass).toBe(true);
    expect(sessionCheck(slice, "session-synthesis-depth")?.pass).toBe(true);
  });

  it("names a heading-form session that holds no promoted frame", () => {
    const slice = makeSessionSlice(
      [
        "## 1. Opening",
        "**Boundary:** [0:00] start → [5:00] main",
        "",
        "## 2. Closing",
        "**Boundary:** [5:00] main → [10:00] end",
        "",
      ].join("\n"),
    );
    const check = sessionCheck(slice, "session-visual-coverage");
    expect(check?.pass).toBe(false);
    expect(check?.actual).toBe("missing: Closing");
  });

  const twoSessions = [
    "## 1. Opening",
    "**Boundary:** [0:00] start → [5:00] main",
    "",
    "## 2. Closing",
    "**Boundary:** [5:00] main → [10:00] end",
    "",
  ].join("\n");

  it("passes both gates for a session with no frame but a talking-head-only gap row", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "key-frames", "visual-gaps.md"),
      "| Kind | Session | Note |\n| --- | --- | --- |\n| talking-head-only | Closing | webcam only |\n",
    );
    for (const id of ["session-visual-coverage", "session-synthesis-depth"]) {
      expect(sessionCheck(slice, id)?.pass).toBe(true);
    }
  });

  it("grades only the sessions that overlap a ranged slice's timeRange", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "run-state", "watch.json"),
      JSON.stringify({ timeRange: { fromSec: 0, toSec: 300, offsetSec: 0, cut: "keyframe" } }),
    );
    for (const id of ["session-visual-coverage", "session-synthesis-depth"]) {
      expect(sessionCheck(slice, id)?.pass).toBe(true);
    }
  });

  it("fails both gates and names the range when no session overlaps it", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "run-state", "watch.json"),
      JSON.stringify({ timeRange: { fromSec: 900, toSec: null, offsetSec: 900, cut: "keyframe" } }),
    );
    for (const id of ["session-visual-coverage", "session-synthesis-depth"]) {
      const check = sessionCheck(slice, id);
      expect(check?.pass).toBe(false);
      expect(check?.actual).toContain("overlaps the watch.json timeRange");
    }
  });

  it("passes both gates when every session carries a talking-head-only row and no frame exists", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "key-frames", "selection.json"),
      JSON.stringify({ durationSec: 600, selectedFrames: [] }),
    );
    fs.rmSync(path.join(slice, "key-frames", "frames", "0001.png"));
    fs.writeFileSync(
      path.join(slice, "key-frames", "visual-gaps.md"),
      "| talking-head-only | Opening | webcam |\n| talking-head-only | closing | webcam |\n",
    );
    for (const id of ["session-visual-coverage", "session-synthesis-depth"]) {
      expect(sessionCheck(slice, id)?.pass).toBe(true);
    }
  });

  it("credits only the session cell of a row whose first cell is talking-head-only", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "key-frames", "visual-gaps.md"),
      "| talking-head-only | Opening | Closing |\n| ~8m | Closing | talking-head-only |\n",
    );
    expect(sessionCheck(slice, "session-visual-coverage")?.actual).toBe("missing: Closing");
  });

  it("still fails both gates for a frameless session with no talking-head-only row", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "key-frames", "visual-gaps.md"),
      "| ~5m (300.0-312.4s) | no promoted frame |\n| talking-head-only | Opening | webcam |\n",
    );
    expect(sessionCheck(slice, "session-visual-coverage")?.actual).toBe("missing: Closing");
    expect(sessionCheck(slice, "session-synthesis-depth")?.pass).toBe(false);
  });

  it("passes session-synthesis-depth for a single-visual-session with one promoted frame on >=1h videos", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "key-frames", "selection.json"),
      JSON.stringify({
        durationSec: 5400,
        selectedFrames: [
          { file: "f1.jpg", timestampSec: 60 },
          { file: "f2.jpg", timestampSec: 120 },
          { file: "f3.jpg", timestampSec: 420 },
        ],
      }),
    );
    fs.writeFileSync(path.join(slice, "key-frames", "frames", "0002.png"), "");
    fs.writeFileSync(path.join(slice, "key-frames", "frames", "0003.png"), "");
    fs.writeFileSync(
      path.join(slice, "key-frames", "promotion-map.json"),
      JSON.stringify({ "0001.png": "f1.jpg", "0002.png": "f2.jpg", "0003.png": "f3.jpg" }),
    );
    expect(sessionCheck(slice, "session-synthesis-depth")?.pass).toBe(false);
    expect(sessionCheck(slice, "session-synthesis-depth")?.actual).toBe("thin: Closing");

    fs.writeFileSync(
      path.join(slice, "key-frames", "visual-gaps.md"),
      "| Kind | Session | Note |\n| --- | --- | --- |\n| single-visual-session | Closing | one architecture diagram only |\n",
    );
    expect(sessionCheck(slice, "session-visual-coverage")?.pass).toBe(true);
    expect(sessionCheck(slice, "session-synthesis-depth")?.pass).toBe(true);
  });

  it("still fails both gates for a single-visual-session row with zero promoted frames", () => {
    const slice = makeSessionSlice(twoSessions);
    fs.writeFileSync(
      path.join(slice, "key-frames", "selection.json"),
      JSON.stringify({
        durationSec: 5400,
        selectedFrames: [
          { file: "f1.jpg", timestampSec: 60 },
          { file: "f2.jpg", timestampSec: 120 },
        ],
      }),
    );
    fs.writeFileSync(path.join(slice, "key-frames", "frames", "0002.png"), "");
    fs.writeFileSync(
      path.join(slice, "key-frames", "promotion-map.json"),
      JSON.stringify({ "0001.png": "f1.jpg", "0002.png": "f2.jpg" }),
    );
    fs.writeFileSync(
      path.join(slice, "key-frames", "visual-gaps.md"),
      "| Kind | Session | Note |\n| --- | --- | --- |\n| single-visual-session | Closing | claimed diagram but promoted 0 |\n",
    );
    expect(sessionCheck(slice, "session-visual-coverage")?.pass).toBe(false);
    expect(sessionCheck(slice, "session-visual-coverage")?.actual).toBe("missing: Closing");
    expect(sessionCheck(slice, "session-synthesis-depth")?.pass).toBe(false);
  });
});
