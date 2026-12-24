import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import {
  downsampleSelectedFrames,
  RECOVER_USAGE,
  recoverWatchBootstrapCli,
  resolveRecoverySourceUrl,
} from "./recover-watch-bootstrap.js";
import { createWatchState, readWatchState, writeWatchState } from "./watch-state.js";

const captured = vi.hoisted(() => ({
  stderr: /** @type {string[]} */ ([]),
  probedDurationSec: /** @type {number|null} */ (null),
}));

vi.mock("@melodic/video-digestion/media/ffprobe-duration", () => ({
  probeVideoDuration: async () =>
    captured.probedDurationSec === null ? null : { durationSec: captured.probedDurationSec },
}));

vi.mock("@melodic/video-digestion/shared/terminal", () => ({
  writeStderr: (/** @type {unknown} */ text) => {
    captured.stderr.push(String(text));
  },
  writeStdout: () => {},
}));

/** @type {string} */
let sliceDir;

describe("recovery source-URL resolution", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-source-"));
    captured.stderr.length = 0;
  });

  afterEach(async () => {
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  it("reads sourceUrl from the slice's persisted watch.json — never synthesized", async () => {
    const sourceUrl = "https://x.com/someone/status/1234567890";
    await writeWatchState(
      sliceDir,
      createWatchState({ videoId: "1234567890", videoSlug: "slug", sourceUrl, title: "T" }),
    );

    await expect(resolveRecoverySourceUrl(sliceDir)).resolves.toBe(sourceUrl);
  });

  it("returns null when the slice has no persisted state", async () => {
    await expect(resolveRecoverySourceUrl(sliceDir)).resolves.toBeNull();
  });

  it("recovery CLI fails closed before touching artifacts when sourceUrl is missing", async () => {
    const code = await recoverWatchBootstrapCli([
      "node",
      "recover-watch-bootstrap.js",
      sliceDir,
      path.join(sliceDir, "work"),
      path.join(sliceDir, "frames"),
      path.join(sliceDir, "sheets"),
    ]);

    expect(code).toBe(1);
    expect(captured.stderr.join("\n")).toContain("no sourceUrl");
  });
});

describe("recovery frame times", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-times-"));
    captured.stderr.length = 0;
  });

  afterEach(async () => {
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  it("reloads frame times from frame-times.json and leaves frames without a basis untimed", async () => {
    const code = await recoverSeededSlice();

    expect(code).toBe(0);
    const selection = JSON.parse(
      await fs.readFile(path.join(sliceDir, "key-frames", "selection.json"), "utf8"),
    );
    const timeByFile = Object.fromEntries(
      selection.selectedFrames.map((frame) => [frame.file, frame.timestampSec]),
    );
    expect(timeByFile).toEqual({
      "scene_0001.png": 12.5,
      "scene_0002.png": 47.25,
      "scene_0003.png": null,
      "anchor_00073000_0001.png": 73,
    });
  });
});

describe("recovery maximum frame gap", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-gap-"));
    captured.stderr.length = 0;
  });

  afterEach(async () => {
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  /** @param {string} lane @param {string} file */
  async function readSliceJson(lane, file) {
    return JSON.parse(await fs.readFile(path.join(sliceDir, lane, file), "utf8"));
  }

  it("plans with the maxFrameGapSec the run recorded and keeps it in watch.json", async () => {
    expect(await recoverSeededSlice({ maxFrameGapSec: 30 })).toBe(0);

    expect((await readSliceJson("key-frames", "coverage-plan.json")).maxFrameGapSec).toBe(30);
    expect((await readSliceJson("run-state", "watch.json")).maxFrameGapSec).toBe(30);
  });

  it("falls back to the medium-tier 6s default when the run recorded no value", async () => {
    expect(await recoverSeededSlice()).toBe(0);

    expect((await readSliceJson("key-frames", "coverage-plan.json")).maxFrameGapSec).toBe(6);
    expect((await readSliceJson("run-state", "watch.json")).maxFrameGapSec).toBe(6);
  });

  it.each([0, "abc"])("falls back to the medium-tier 6s default for a recorded %j", async (value) => {
    expect(await recoverSeededSlice({ maxFrameGapSec: value })).toBe(0);

    expect((await readSliceJson("key-frames", "coverage-plan.json")).maxFrameGapSec).toBe(6);
    expect((await readSliceJson("run-state", "watch.json")).maxFrameGapSec).toBe(6);
  });
});

/**
 * Seed `sliceDir` with a recorded watch.json and the temp work, frames and
 * contact-sheet dirs an interrupted run leaves behind, then run recovery.
 *
 * @param {{ maxFrameGapSec?: unknown, timeRange?: { fromSec: number, toSec: number|null } }} [recorded] - fields the original run recorded
 * @param {Record<string, unknown>} [info] - extra fields for the seeded info.json
 * @returns {Promise<number>} the recovery CLI's exit code
 */
async function recoverSeededSlice(recorded = {}, info = {}) {
  const workDir = path.join(sliceDir, "work");
  const framesDir = path.join(sliceDir, "frames");
  const sheetsDir = path.join(sliceDir, "sheets");
  for (const dir of [workDir, framesDir, sheetsDir]) await fs.mkdir(dir, { recursive: true });

  await writeWatchState(
    sliceDir,
    {
      ...createWatchState({
        videoId: "abc123",
        videoSlug: "slug",
        sourceUrl: "https://www.youtube.com/watch?v=abc123",
        title: "T",
        ...recorded,
      }),
      ...("skipResearch" in recorded ? { skipResearch: recorded.skipResearch } : {}),
    },
  );
  await fs.writeFile(path.join(workDir, "abc123.mp4"), "");
  await fs.writeFile(
    path.join(workDir, "abc123.en.vtt"),
    "WEBVTT\n\n00:00:00.000 --> 00:01:00.000\nintro\n\n00:01:00.000 --> 00:02:00.000\noutro\n",
  );
  await fs.writeFile(
    path.join(workDir, "abc123.info.json"),
    JSON.stringify({ id: "abc123", title: "T", description: "", ...info }),
  );
  for (const file of [
    "scene_0001.png",
    "scene_0002.png",
    "scene_0003.png",
    "anchor_00073000_0001.png",
  ]) {
    await fs.writeFile(path.join(framesDir, file), "");
  }
  await fs.writeFile(
    path.join(framesDir, "frame-times.json"),
    JSON.stringify({
      "scene_0001.png": { timestampSec: 12.5, timestampSource: "scene-detection" },
      "scene_0002.png": { timestampSec: 47.25, timestampSource: "scene-detection" },
    }),
  );
  await fs.writeFile(path.join(sheetsDir, "sheet_001.jpg"), "");

  return recoverWatchBootstrapCli([
    "node",
    "recover-watch-bootstrap.js",
    sliceDir,
    workDir,
    framesDir,
    sheetsDir,
  ]);
}

describe("recovered watch.json", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-state-"));
    captured.stderr.length = 0;
  });

  afterEach(async () => {
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  it("records the watching and harvest phases a normal run records, marked recovered", async () => {
    expect(await recoverSeededSlice()).toBe(0);

    const statePath = path.join(sliceDir, "run-state", "watch.json");
    const state = JSON.parse(await fs.readFile(statePath, "utf8"));
    expect(Object.keys(state)).toEqual([
      "videoId",
      "videoSlug",
      "sourceUrl",
      "title",
      "maxFrameGapSec",
      "status",
      "phases",
      "tempSession",
      "frameSelection",
      "artifactPaths",
    ]);
    expect(state.frameSelection).toEqual({
      selectedCount: 4,
      targetMinFrames: expect.any(Number),
      highVolume: false,
      overCap: false,
      candidateCount: 4,
    });
    expect(Object.entries(state.phases.watching.metrics)).toEqual([
      ["selectedCount", 4],
      ["highVolume", false],
      ["densificationWindows", expect.any(Number)],
      ["frameCount", 4],
      ["contactSheetCount", 1],
      ["targetMinFrames", state.frameSelection.targetMinFrames],
      ["recovered", true],
    ]);
    expect(state.phases.harvest.metrics).toEqual({ linkCount: 0, recovered: true });
    expect(
      await fs.readFile(path.join(sliceDir, "source", "harvested-links.json"), "utf8"),
    ).toBe("[]\n");
  });
});

describe("recovery keeps the run's own settings", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-settings-"));
  });

  afterEach(async () => {
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  it("carries targets, source metadata and the research skip into the new watch.json", async () => {
    const recorded = {
      targets: ["repo-a", "repo-b"],
      sourceMetadata: { "source:kind": "clip" },
      skipResearch: true,
    };
    expect(await recoverSeededSlice(recorded)).toBe(0);

    const state = await readWatchState(sliceDir);
    expect(state).toMatchObject(recorded);
    expect(state?.phases.research?.metrics).toEqual({ skipped: true });
  });
});

describe("recovery duration mismatch", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-mismatch-"));
    captured.stderr.length = 0;
    await fs.writeFile(path.join(sliceDir, "README.md"), "# Slice\n");
  });

  afterEach(async () => {
    captured.probedDurationSec = null;
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  it("records a metadata versus probed mismatch in watch.json and the README", async () => {
    captured.probedDurationSec = 3995;

    expect(await recoverSeededSlice({}, { duration: 10446 })).toBe(0);

    const state = JSON.parse(
      await fs.readFile(path.join(sliceDir, "run-state", "watch.json"), "utf8"),
    );
    expect(state.durationMismatch).toMatchObject({
      metadataDurationSec: 10446,
      probedDurationSec: 3995,
    });
    expect(await fs.readFile(path.join(sliceDir, "README.md"), "utf8")).toContain(
      "## Duration mismatch",
    );
  });

  it("records nothing when the durations agree", async () => {
    captured.probedDurationSec = 10446;

    expect(await recoverSeededSlice({}, { duration: 10446 })).toBe(0);

    const state = JSON.parse(
      await fs.readFile(path.join(sliceDir, "run-state", "watch.json"), "utf8"),
    );
    expect(state.durationMismatch).toBeUndefined();
    expect(await fs.readFile(path.join(sliceDir, "README.md"), "utf8")).not.toContain(
      "## Duration mismatch",
    );
  });
});

describe("recovery of a ranged slice", () => {
  beforeEach(async () => {
    sliceDir = await fs.mkdtemp(path.join(os.tmpdir(), "recover-ranged-"));
    captured.stderr.length = 0;
    await fs.writeFile(path.join(sliceDir, "README.md"), "# Slice\n");
  });

  afterEach(async () => {
    captured.probedDurationSec = null;
    await fs.rm(sliceDir, { recursive: true, force: true });
  });

  it("adds the recorded range's start to every frame time and keeps the range", async () => {
    captured.probedDurationSec = 125;

    const recorded = { timeRange: { fromSec: 30, toSec: 150 } };
    expect(await recoverSeededSlice(recorded, { duration: 200 })).toBe(0);

    const selection = JSON.parse(
      await fs.readFile(path.join(sliceDir, "key-frames", "selection.json"), "utf8"),
    );
    const timeByFile = Object.fromEntries(
      selection.selectedFrames.map((frame) => [frame.file, frame.timestampSec]),
    );
    expect(timeByFile).toEqual({
      "scene_0001.png": 42.5,
      "scene_0002.png": 77.25,
      "scene_0003.png": null,
      "anchor_00073000_0001.png": 103,
    });
    const state = JSON.parse(
      await fs.readFile(path.join(sliceDir, "run-state", "watch.json"), "utf8"),
    );
    expect(state.timeRange).toEqual({
      fromSec: 30,
      toSec: 150,
      offsetSec: 30,
      cut: "keyframe",
      offsetErrorSec: 5,
    });
    expect(state.durationMismatch).toBeUndefined();
  });
});

describe("recovery CLI argument validation", () => {
  beforeEach(() => {
    captured.stderr.length = 0;
  });

  it.each([
    ["no arguments", []],
    ["only slice-dir", ["slice"]],
    ["only slice-dir and workDir", ["slice", "work"]],
    ["missing contactSheetsDir", ["slice", "work", "frames"]],
    ["empty contactSheetsDir", ["slice", "work", "frames", ""]],
  ])("prints usage and returns 1 with %s", async (_label, args) => {
    const code = await recoverWatchBootstrapCli(["node", "recover-watch-bootstrap.js", ...args]);

    expect(code).toBe(1);
    expect(captured.stderr.join("\n")).toContain(RECOVER_USAGE);
  });
});

describe("stratified downsample reporting", () => {
  it("reports the pre-downsample count, not the post-downsample count", () => {
    const selected = Array.from({ length: 50 }, (_, i) => ({ path: `f${i}.png` }));

    const result = downsampleSelectedFrames(selected, 16);

    expect(result.selected).toHaveLength(16);
    expect(result.droppedCount).toBe(34);
    expect(result.warning).toContain("downsampled 50 → 16 frames");
    expect(result.warning).not.toContain("16 → 16");
  });

  it("keeps the selection and stays silent when it already fits", () => {
    const selected = Array.from({ length: 12 }, (_, i) => ({ path: `f${i}.png` }));

    const result = downsampleSelectedFrames(selected, 16);

    expect(result.selected).toBe(selected);
    expect(result.droppedCount).toBe(0);
    expect(result.warning).toBeNull();
  });

  it("samples across the whole selection rather than truncating the tail", () => {
    const selected = Array.from({ length: 8 }, (_, i) => ({ path: `f${i}.png` }));

    const result = downsampleSelectedFrames(selected, 4);

    expect(result.selected.map((f) => f.path)).toEqual([
      "f0.png",
      "f2.png",
      "f4.png",
      "f6.png",
    ]);
  });
});
