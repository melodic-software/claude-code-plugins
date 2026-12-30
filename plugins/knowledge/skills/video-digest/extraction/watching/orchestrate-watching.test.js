import { deduplicateFrames as realDeduplicateFrames } from "@melodic-software/video-digestion/frames/dedup";
import { describe, expect, it, vi } from "vitest";

import { cuesInMediaTime, watchingInVideoTime } from "../lib/time-range.js";
import { orchestrateWatching } from "./orchestrate-watching.js";

function passThroughDedup() {
  return vi.fn(async (inputs) => {
    const unique = inputs.map((input) =>
      typeof input === "string"
        ? { path: input, file: input.split("/").pop(), timestampSec: null }
        : { ...input },
    );
    return { frames: unique, unique, total: unique.length, duplicates: 0 };
  });
}

const DEMO_CUES = [{ startSec: 10, endSec: 20, text: "Let me show you this code demo" }];

function frameAt(file, timestampSec, extra = {}) {
  return { path: `/tmp/${file}`, file, timestampSec, ...extra };
}

function sceneFrames(frames) {
  return vi.fn(async () => ({
    method: "scene-detection",
    count: frames.length,
    sceneCount: frames.length,
    frames,
  }));
}

function anchorsAtRequestedTimes(extra = {}) {
  return vi.fn(async (_videoPath, _dir, timestampsSec) =>
    timestampsSec.map((t) => frameAt(`anchor_${t}.png`, t, extra)),
  );
}

const requestedTimes = (extractAnchorFrames) =>
  extractAnchorFrames.mock.calls.flatMap((call) => call[2]);

function runWatching({ scenes, durationSec, input = {}, deps = {} }) {
  return orchestrateWatching(
    {
      videoPath: "/tmp/video.mp4",
      framesDir: "/tmp/frames",
      contactSheetsDir: "/tmp/sheets",
      cues: [],
      ...input,
    },
    {
      extractSceneFrames: sceneFrames(scenes),
      deduplicateFrames: passThroughDedup(),
      createContactSheet: vi.fn(async (paths, outputPath) => ({
        outputPath,
        inputPaths: paths,
        frameCount: paths.length,
      })),
      probeVideoDuration: vi.fn(async () => ({ durationSec, formatName: "mp4" })),
      log: { info: vi.fn(), warn: vi.fn() },
      ...deps,
    },
  );
}

describe("orchestrateWatching", () => {
  it("composes probe, scene-detect, anchors, and contact sheets with DI fakes", async () => {
    const extractSceneFrames = sceneFrames([
      frameAt("scene_0001.png", null),
      frameAt("scene_0002.png", null),
      frameAt("scene_0003.png", null),
    ]);
    const probeVideoDuration = vi.fn(async () => ({ durationSec: 120, formatName: "mp4" }));
    const extractAnchorFrames = vi.fn(async () => [
      frameAt("anchor_0001.png", 60, { isInterval: true }),
    ]);

    const state = await runWatching({
      input: { cues: DEMO_CUES, maxFrameGapSec: 120 },
      deps: { extractSceneFrames, probeVideoDuration, extractAnchorFrames },
    });

    expect(probeVideoDuration).toHaveBeenCalledOnce();
    expect(extractSceneFrames).toHaveBeenCalledOnce();
    expect(extractAnchorFrames).toHaveBeenCalledOnce();
    expect(state.selectedFrames.length).toBeGreaterThan(0);
    expect(state.densificationWindows.length).toBeGreaterThan(0);
    expect(state.coveragePlan).toBeDefined();
    expect(state.contactSheets).toHaveLength(1);
    expect(state.overCap).toBe(false);
  });

  it("preserves exact anchor timestamps through the second dedup pass", async () => {
    const state = await runWatching({
      scenes: [frameAt("scene_0001.png", null), frameAt("scene_0002.png", null)],
      durationSec: 120,
      input: { cues: DEMO_CUES },
      deps: {
        extractAnchorFrames: vi.fn(async () => [
          frameAt("anchor_0073.png", 73, { isInterval: false }),
        ]),
      },
    });

    const anchor = state.uniqueFrames.find((frame) => frame.path === "/tmp/anchor_0073.png");
    expect(anchor?.timestampSec).toBe(73);
  });

  it("keeps measured scene times through both dedup passes and leaves an untimed frame null", async () => {
    const state = await runWatching({
      scenes: [
        frameAt("scene_0001.png", 12.5, { timestampSource: "scene-detection" }),
        frameAt("scene_0002.png", 47.25, { timestampSource: "scene-detection" }),
        frameAt("scene_0003.png", null),
      ],
      durationSec: 120,
      input: { cues: DEMO_CUES },
      deps: { extractAnchorFrames: vi.fn(async () => [frameAt("anchor_0073.png", 73)]) },
    });

    const byFile = Object.fromEntries(state.uniqueFrames.map((frame) => [frame.file, frame]));
    expect(byFile["scene_0001.png"].timestampSec).toBe(12.5);
    expect(byFile["scene_0002.png"].timestampSec).toBe(47.25);
    expect(byFile["scene_0003.png"].timestampSec).toBeNull();
    expect(byFile["anchor_0073.png"].timestampSource).toBe("anchor");
  });

  async function watchSparseScenes(input = {}) {
    const extractAnchorFrames = anchorsAtRequestedTimes({ isInterval: true });
    const state = await runWatching({
      scenes: [
        frameAt("scene_0001.png", 0),
        frameAt("scene_0002.png", 200),
        frameAt("scene_0003.png", null),
      ],
      durationSec: 300,
      input,
      deps: { extractAnchorFrames },
    });
    return { state, requested: requestedTimes(extractAnchorFrames) };
  }

  it("extracts a frame inside a gap between scene frames longer than the maximum gap", async () => {
    const { state, requested } = await watchSparseScenes();

    expect(state.coveragePlan.maxFrameGapSec).toBe(6);
    expect(state.coveragePlan.forceStratifiedPass).toBe(false);
    expect(requested.some((t) => t > 0 && t < 200)).toBe(true);
    const filled = state.uniqueFrames.find(
      (frame) => frame.timestampSec > 0 && frame.timestampSec < 200,
    );
    expect(filled?.timestampSource).toBe("anchor");
  });

  it("never counts an untimed frame as coverage of a gap", async () => {
    const extractAnchorFrames = anchorsAtRequestedTimes();
    await runWatching({
      scenes: [
        frameAt("scene_0001.png", 0),
        frameAt("scene_0002.png", 100),
        frameAt("scene_0003.png", null),
        { path: "/tmp/scene_0004.png", file: "scene_0004.png" },
      ],
      durationSec: 300,
      deps: { extractAnchorFrames },
    });

    const requested = requestedTimes(extractAnchorFrames);
    expect(requested.filter((t) => t > 100 && t < 300).length).toBeGreaterThan(0);
  });

  it("does not refill a static stretch whose frames dedup dropped", async () => {
    const keepFirstDedup = vi.fn(async (inputs) => {
      const frames = inputs.map((input) => ({ ...input }));
      const unique = frames.slice(0, 1);
      return { frames, unique, total: frames.length, duplicates: frames.length - 1 };
    });
    const extractAnchorFrames = anchorsAtRequestedTimes();
    await runWatching({
      scenes: [0, 50, 100, 150, 200, 250, 300].map((t) => frameAt(`scene_${t}.png`, t)),
      durationSec: 300,
      input: { maxFrameGapSec: 60 },
      deps: { deduplicateFrames: keepFirstDedup, extractAnchorFrames },
    });

    expect(extractAnchorFrames.mock.calls.length).toBeLessThanOrEqual(1);
  });

  it("uses a caller's maximum gap in place of the default", async () => {
    const { state, requested } = await watchSparseScenes({ maxFrameGapSec: 250 });

    expect(state.coveragePlan.maxFrameGapSec).toBe(250);
    expect(requested).toEqual([]);
  });

  it("keeps a ranged run's gap-fill frames inside the range in full-video time", async () => {
    const range = { fromSec: 3600, toSec: 4800 };
    const fullVideoCues = [
      { startSec: 100, endSec: 110, text: "Before the range: look at this slide" },
      { startSec: 4000, endSec: 4010, text: "Inside the range: look at this slide" },
      { startSec: 7000, endSec: 7010, text: "After the range: look at this slide" },
    ];
    let pass = 0;
    const extractAnchorFrames = vi.fn(async (_videoPath, _dir, timestampsSec) => {
      pass += 1;
      return timestampsSec.map((t) => frameAt(`pass${pass}_${t}.png`, t));
    });

    const mediaState = await runWatching({
      scenes: [0, 1200].map((t) => frameAt(`scene_${t}.png`, t)),
      durationSec: 1200,
      input: {
        videoPath: "/tmp/ranged.mp4",
        cues: cuesInMediaTime(fullVideoCues, range),
        maxFrameGapSec: 10,
      },
      deps: { extractAnchorFrames },
    });
    const state = watchingInVideoTime(mediaState, { offsetSec: range.fromSec, offsetErrorSec: 0 });

    expect(extractAnchorFrames).toHaveBeenCalledTimes(2);
    const fillFrames = state.uniqueFrames.filter((frame) => frame.file.startsWith("pass2_"));
    expect(fillFrames.length).toBeGreaterThan(0);
    for (const frame of fillFrames) {
      expect(frame.timestampSec).toBeGreaterThanOrEqual(range.fromSec);
      expect(frame.timestampSec).toBeLessThanOrEqual(range.toSec);
    }
  });

  it("drops an anchor that hashes like the scene frame before it in the second dedup pass", async () => {
    const hashes = {
      "/tmp/scene_0001.png": "0000000000000000",
      "/tmp/scene_0002.png": "ffffffffffffffff",
      "/tmp/anchor_5.png": "0000000000000001",
      "/tmp/anchor_15.png": "00000000ffffffff",
    };
    const hashImageFile = vi.fn(async (path) => hashes[path]);

    const state = await runWatching({
      scenes: [frameAt("scene_0001.png", 0), frameAt("scene_0002.png", 10)],
      durationSec: 20,
      input: { maxFrameGapSec: 120 },
      deps: {
        deduplicateFrames: (inputs, options, deps) =>
          realDeduplicateFrames(inputs, options, { hashImage: hashImageFile, ...deps }),
        hashImageFile,
        createContactSheet: vi.fn(async () => null),
        extractAnchorFrames: vi.fn(async () => [5, 15].map((t) => frameAt(`anchor_${t}.png`, t))),
      },
    });

    expect(state.uniqueFrames.map(({ file, phash }) => [file, phash])).toEqual([
      ["scene_0001.png", "0000000000000000"],
      ["scene_0002.png", "ffffffffffffffff"],
      ["anchor_15.png", "00000000ffffffff"],
    ]);
    expect(hashImageFile.mock.calls.map(([path]) => path)).toEqual([
      "/tmp/scene_0001.png",
      "/tmp/scene_0002.png",
      "/tmp/anchor_5.png",
      "/tmp/anchor_15.png",
    ]);
  });

  it.each([
    { sheets: 7, highVolume: false },
    { sheets: 8, highVolume: true },
  ])(
    "reports highVolume=$highVolume for $sheets contact sheets",
    async ({ sheets, highVolume }) => {
      const frameCount = sheets * 16;
      const state = await runWatching({
        scenes: Array.from({ length: frameCount }, (_, i) => frameAt(`scene_${i}.png`, i * 20)),
        durationSec: 3600,
        input: { maxFrameGapSec: 3600 },
        deps: { extractAnchorFrames: vi.fn(async () => []) },
      });

      expect(state.contactSheets).toHaveLength(sheets);
      expect(state.highVolume).toBe(highVolume);
    },
  );
});
