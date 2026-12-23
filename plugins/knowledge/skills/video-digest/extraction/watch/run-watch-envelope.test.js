import { execFileSync } from "node:child_process";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { createAcquisitionEnvelope } from "../adapters/adapter-contract.js";
import { acquireMedia } from "../adapters/registry.js";
import { runWatchCli } from "./run-watch.js";
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const captured = vi.hoisted(() => ({
  stderr: /** @type {string[]} */ ([]),
  stdout: /** @type {string[]} */ ([]),
}));

vi.mock("@melodic/video-digestion/shared/terminal", () => ({
  writeStderr: (/** @type {unknown} */ text) => {
    captured.stderr.push(String(text));
  },
  writeStdout: (/** @type {unknown} */ text) => {
    captured.stdout.push(String(text));
  },
}));

vi.mock("../adapters/registry.js", async (importOriginal) => {
  const actual = await importOriginal();
  return { ...actual, acquireMedia: vi.fn() };
});

vi.mock("./temp-space-check.js", () => ({
  checkTempSpace: vi.fn(async () => ({ state: "enough", message: "" })),
}));

vi.mock("../watching/orchestrate-watching.js", async (importOriginal) => {
  const actual = await importOriginal();
  return {
    ...actual,
    orchestrateWatching: vi.fn(async () => ({
      selectedFrames: [],
      targetMinFrames: 0,
      highVolume: false,
      densificationWindows: [],
      candidateCount: 0,
    })),
  };
});

vi.mock("../watching/write-watching-manifest.js", () => ({
  writeWatchingManifest: vi.fn(async () => ({
    selectionPath: "",
    coveragePlanPath: "",
    frameCount: 0,
    contactSheetCount: 0,
  })),
}));

vi.mock("./post-bootstrap-slice.js", () => ({
  postBootstrapSlice: vi.fn(() => null),
}));

import { orchestrateWatching } from "../watching/orchestrate-watching.js";

const URL = "https://www.youtube.com/watch?v=7zZy1QTvokM";
const METADATA = {
  id: "7zZy1QTvokM",
  title: "Fixture Video",
  description: "See https://example.com/docs",
  chapters: [],
  heatmap: null,
  comments: [],
};
const VTT = `WEBVTT

00:00:00.000 --> 00:00:02.000
hello world
`;

/** @type {string} */
let workRoot;
/** @type {string} */
let fixtureDir;
let previousTmpdir;

/** @param {string} name */
async function writeVtt(name) {
  const vttPath = path.join(fixtureDir, name);
  await fs.writeFile(vttPath, VTT, "utf8");
  return vttPath;
}

/** @param {string} vttPath @param {object} [overrides] */
function mediaEntry(vttPath, overrides = {}) {
  return {
    mediaPath: path.join(fixtureDir, "video.mp4"),
    captionPaths: [vttPath],
    metadataPath: path.join(fixtureDir, "info.json"),
    caption: { path: vttPath, rung: "manual-en", isAutoCaption: false },
    ...overrides,
  };
}

function sliceDir() {
  return path.join(workRoot, ".work", "youtube-watch", "fixture-video-7zZy1QTvokM");
}

async function readWatchJson() {
  const raw = await fs.readFile(path.join(sliceDir(), "run-state", "watch.json"), "utf8");
  return JSON.parse(raw);
}

/**
 * Stage progress is one stderr line at the start and end of acquire, transcript
 * (naming the strategy), and watching, in that order.
 *
 * @param {string} text
 */
function expectStageProgress(text) {
  const acquireStart = text.indexOf("watch: acquire start");
  const acquireEnd = text.indexOf("watch: acquire end");
  const transcriptStart = text.indexOf("watch: transcript start (strategy: captions)");
  const transcriptEnd = text.indexOf("watch: transcript end (strategy: captions)");
  const watchingStart = text.indexOf("watch: watching start");
  const watchingEnd = text.indexOf("watch: watching end");
  expect(acquireStart).toBeGreaterThanOrEqual(0);
  expect(acquireEnd).toBeGreaterThan(acquireStart);
  expect(transcriptStart).toBeGreaterThan(acquireEnd);
  expect(transcriptEnd).toBeGreaterThan(transcriptStart);
  expect(watchingStart).toBeGreaterThan(transcriptEnd);
  expect(watchingEnd).toBeGreaterThan(watchingStart);
}

describe("runWatchCli envelope consumption", () => {
  beforeEach(async () => {
    workRoot = await fs.mkdtemp(path.join(os.tmpdir(), "watch-envelope-root-"));
    fixtureDir = await fs.mkdtemp(path.join(os.tmpdir(), "watch-envelope-fix-"));
    previousTmpdir = process.env.TMPDIR;
    process.env.TMPDIR = fixtureDir;
    process.env.VIDEO_DIGEST_WORK_ROOT = workRoot;
    captured.stderr.length = 0;
    captured.stdout.length = 0;
    vi.mocked(acquireMedia).mockReset();
    vi.mocked(orchestrateWatching).mockClear();
  });

  afterEach(async () => {
    if (previousTmpdir === undefined) delete process.env.TMPDIR;
    else process.env.TMPDIR = previousTmpdir;
    delete process.env.VIDEO_DIGEST_WORK_ROOT;
    await fs.rm(workRoot, { recursive: true, force: true });
    await fs.rm(fixtureDir, { recursive: true, force: true });
  });

  it("consumes a 1-entry envelope through the full watch bootstrap", async () => {
    const vttPath = await writeVtt("7zZy1QTvokM.en.vtt");
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({
        entries: [mediaEntry(vttPath)],
        metadata: METADATA,
        workDir: fixtureDir,
      }),
    });

    const code = await runWatchCli(["node", "run-watch.js", URL, "--skip-research"]);
    expect(code).toBe(0);
    expectStageProgress(captured.stderr.join("\n"));

    const output = JSON.parse(captured.stdout.join(""));
    expect(output.entryCount).toBe(1);
    expect(output.videoSlug).toBe("fixture-video-7zZy1QTvokM");
    expect(output.status).toBe("vision");
    expect(vi.mocked(orchestrateWatching)).toHaveBeenCalledOnce();
    expect(vi.mocked(orchestrateWatching).mock.calls[0][0].cues).toEqual([
      { startSec: 0, endSec: 2, text: "hello world" },
    ]);

    const state = await readWatchJson();
    expect(state.phases.acquire.metrics.entryCount).toBe(1);
    expect(state.phases.transcript.metrics.cueCount).toBe(1);
    expect(state.phases.watching).not.toBeNull();
    expect(state.phases.harvest.metrics.linkCount).toBe(1);
    expect(state.phases.research.metrics.skipped).toBe(true);

    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript.txt"), "utf8"),
    ).resolves.toContain("hello world");
  });

  it("records a --target checkout path as its portable owner/repo name", async () => {
    const checkout = path.join(fixtureDir, "widgets-checkout");
    await fs.mkdir(checkout);
    execFileSync("git", ["init", "-q", checkout]);
    execFileSync("git", [
      "-C",
      checkout,
      "remote",
      "add",
      "origin",
      "git@github.com:acme/widgets.git",
    ]);
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({ entries: [], metadata: METADATA, workDir: fixtureDir }),
    });

    const code = await runWatchCli(["node", "run-watch.js", URL, "--target", checkout]);
    expect(code).toBe(0);
    expect((await readWatchJson()).target).toBe("acme/widgets");
  });

  it("records repeatable --target flags and accepts --target corpus-only", async () => {
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({ entries: [], metadata: METADATA, workDir: fixtureDir }),
    });

    const multiCode = await runWatchCli([
      "node",
      "run-watch.js",
      URL,
      "--target",
      "standards",
      "--target",
      "ci-workflows",
    ]);
    expect(multiCode).toBe(0);
    const multiState = await readWatchJson();
    expect(multiState.target).toBeUndefined();
    expect(multiState.targets).toEqual(["standards", "ci-workflows"]);

    const corpusCode = await runWatchCli(["node", "run-watch.js", URL, "--target", "corpus-only"]);
    expect(corpusCode).toBe(0);
    const corpusState = await readWatchJson();
    expect(corpusState.target).toBe("corpus-only");
    expect(corpusState.targets).toBeUndefined();

    const mixedCode = await runWatchCli([
      "node",
      "run-watch.js",
      URL,
      "--target",
      "corpus-only",
      "--target",
      "standards",
    ]);
    expect(mixedCode).toBe(1);
  });

  it("consumes a 0-entry envelope as a well-formed text-only slice", async () => {
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({ entries: [], metadata: METADATA, workDir: fixtureDir }),
    });

    const code = await runWatchCli(["node", "run-watch.js", URL]);
    expect(code).toBe(0);
    expectStageProgress(captured.stderr.join("\n"));
    expect(captured.stderr.join("\n")).toContain("watch: watching end (skipped: no media entries)");

    const output = JSON.parse(captured.stdout.join(""));
    expect(output.entryCount).toBe(0);
    expect(output.textOnly).toBe(true);
    expect(vi.mocked(orchestrateWatching)).not.toHaveBeenCalled();

    const state = await readWatchJson();
    expect(state.phases.acquire.metrics.entryCount).toBe(0);
    expect(state.phases.transcript.metrics.skipped).toBe(true);
    expect(state.phases.watching.metrics.skipped).toBe(true);
    expect(state.phases.vision.metrics.skipped).toBe(true);
    expect(state.phases.harvest).not.toBeNull();

    await expect(
      fs.readFile(path.join(sliceDir(), "source", "harvested-links.json"), "utf8"),
    ).resolves.toContain("https://example.com/docs");
    await expect(fs.readFile(path.join(sliceDir(), "README.md"), "utf8")).resolves.toContain(
      "Fixture Video",
    );
  });

  it("consumes an N-entry envelope: primary watched, arity recorded, every caption transcribed", async () => {
    const first = await writeVtt("first.en.vtt");
    const second = await writeVtt("second.en.vtt");
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({
        entries: [
          mediaEntry(first),
          mediaEntry(second, { mediaPath: path.join(fixtureDir, "video-2.mp4") }),
        ],
        metadata: METADATA,
        workDir: fixtureDir,
      }),
    });

    const code = await runWatchCli(["node", "run-watch.js", URL]);
    expect(code).toBe(0);

    const output = JSON.parse(captured.stdout.join(""));
    expect(output.entryCount).toBe(2);
    expect(vi.mocked(orchestrateWatching)).toHaveBeenCalledOnce();
    expect(vi.mocked(orchestrateWatching).mock.calls[0][0].videoPath).toBe(
      path.join(fixtureDir, "video.mp4"),
    );

    const state = await readWatchJson();
    expect(state.phases.acquire.metrics.entryCount).toBe(2);
    expect(state.phases.acquire.metrics.primaryMedia).toEqual({
      video: "video.mp4",
      infoJson: "info.json",
      caption: "first.en.vtt",
    });
    expect(state.phases.transcript.metrics.transcriptCount).toBe(2);

    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript.txt"), "utf8"),
    ).resolves.toContain("hello world");
    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript-2.txt"), "utf8"),
    ).resolves.toContain("hello world");
  });

  it("pairs watching and transcript.txt on the media-bearing entry when entry 0 is medialess", async () => {
    const captionOnly = await writeVtt("caption-only.en.vtt");
    const withMedia = await writeVtt("with-media.en.vtt");
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({
        entries: [
          mediaEntry(captionOnly, { mediaPath: "" }),
          mediaEntry(withMedia, { mediaPath: path.join(fixtureDir, "video-2.mp4") }),
        ],
        metadata: METADATA,
        workDir: fixtureDir,
      }),
    });

    const code = await runWatchCli(["node", "run-watch.js", URL]);
    expect(code).toBe(0);

    expect(vi.mocked(orchestrateWatching)).toHaveBeenCalledOnce();
    expect(vi.mocked(orchestrateWatching).mock.calls[0][0].videoPath).toBe(
      path.join(fixtureDir, "video-2.mp4"),
    );

    const state = await readWatchJson();
    expect(state.phases.acquire.metrics.entryCount).toBe(2);
    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript.txt"), "utf8"),
    ).resolves.toContain("hello world");
    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript-1.txt"), "utf8"),
    ).resolves.toContain("hello world");
    await expect(fs.access(path.join(sliceDir(), "source", "transcript-2.txt"))).rejects.toThrow();
  });

  /** @param {number} metadataDurationSec @param {number} probedDurationSec */
  async function watchWithDurations(metadataDurationSec, probedDurationSec) {
    const vttPath = await writeVtt("7zZy1QTvokM.en.vtt");
    vi.mocked(acquireMedia).mockResolvedValue({
      success: true,
      data: createAcquisitionEnvelope({
        entries: [mediaEntry(vttPath)],
        metadata: { ...METADATA, durationSec: metadataDurationSec },
        workDir: fixtureDir,
      }),
    });
    vi.mocked(orchestrateWatching).mockResolvedValueOnce({
      selectedFrames: [],
      targetMinFrames: 0,
      highVolume: false,
      densificationWindows: [],
      candidateCount: 0,
      probedDurationSec,
    });
    return runWatchCli(["node", "run-watch.js", URL, "--skip-research"]);
  }

  it("records both durations in watch.json and the README when metadata and probe disagree", async () => {
    expect(await watchWithDurations(10446, 3995)).toBe(0);

    expect((await readWatchJson()).durationMismatch).toMatchObject({
      metadataDurationSec: 10446,
      probedDurationSec: 3995,
    });
    await expect(fs.readFile(path.join(sliceDir(), "README.md"), "utf8")).resolves.toContain(
      "## Duration mismatch",
    );
  });

  it("records no duration mismatch when metadata and probe agree", async () => {
    expect(await watchWithDurations(3995, 3995)).toBe(0);

    expect((await readWatchJson()).durationMismatch).toBeUndefined();
    await expect(fs.readFile(path.join(sliceDir(), "README.md"), "utf8")).resolves.not.toContain(
      "## Duration mismatch",
    );
  });
});
