import { deduplicateFrames as realDeduplicateFrames } from "@melodic/video-digestion/frames/dedup";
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

describe("orchestrateWatching", () => {
  it("composes probe, scene-detect, anchors, and contact sheets with DI fakes", async () => {
    const extractSceneFrames = vi.fn(async () => ({
      method: "scene-detection",
      count: 3,
      sceneCount: 3,
      frames: [
        { path: "/tmp/scene_0001.png", file: "scene_0001.png", timestampSec: null },
        { path: "/tmp/scene_0002.png", file: "scene_0002.png", timestampSec: null },
        { path: "/tmp/scene_0003.png", file: "scene_0003.png", timestampSec: null },
      ],
    }));

    const deduplicateFrames = passThroughDedup();

    const createContactSheet = vi.fn(async (paths, outputPath) => ({
      outputPath,
      inputPaths: paths,
      tile: "4x4",
      frameCount: paths.length,
    }));

    const probeVideoDuration = vi.fn(async () => ({ durationSec: 120, formatName: "mp4" }));
    const extractAnchorFrames = vi.fn(async () => [
      { path: "/tmp/anchor_0001.png", file: "anchor_0001.png", timestampSec: 60, isInterval: true },
    ]);

    const state = await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [{ startSec: 10, endSec: 20, text: "Let me show you this code demo" }],
        maxFrameGapSec: 120,
      },
      {
        extractSceneFrames,
        deduplicateFrames,
        createContactSheet,
        probeVideoDuration,
        extractAnchorFrames,
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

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
    const extractSceneFrames = vi.fn(async () => ({
      method: "scene-detection",
      count: 2,
      sceneCount: 2,
      frames: [
        { path: "/tmp/scene_0001.png", file: "scene_0001.png", timestampSec: null },
        { path: "/tmp/scene_0002.png", file: "scene_0002.png", timestampSec: null },
      ],
    }));

    const deduplicateFrames = passThroughDedup();

    const createContactSheet = vi.fn(async (paths, outputPath) => ({
      outputPath,
      inputPaths: paths,
      frameCount: paths.length,
    }));
    const probeVideoDuration = vi.fn(async () => ({ durationSec: 120, formatName: "mp4" }));
    const extractAnchorFrames = vi.fn(async () => [
      { path: "/tmp/anchor_0073.png", file: "anchor_0073.png", timestampSec: 73, isInterval: false },
    ]);

    const state = await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [{ startSec: 10, endSec: 20, text: "Let me show you this code demo" }],
      },
      {
        extractSceneFrames,
        deduplicateFrames,
        createContactSheet,
        probeVideoDuration,
        extractAnchorFrames,
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

    const anchor = state.uniqueFrames.find((frame) => frame.path === "/tmp/anchor_0073.png");
    expect(anchor?.timestampSec).toBe(73);
  });

  it("keeps measured scene times through both dedup passes and leaves an untimed frame null", async () => {
    const extractSceneFrames = vi.fn(async () => ({
      method: "scene-detection",
      count: 3,
      sceneCount: 3,
      frames: [
        {
          path: "/tmp/scene_0001.png",
          file: "scene_0001.png",
          timestampSec: 12.5,
          timestampSource: "scene-detection",
        },
        {
          path: "/tmp/scene_0002.png",
          file: "scene_0002.png",
          timestampSec: 47.25,
          timestampSource: "scene-detection",
        },
        { path: "/tmp/scene_0003.png", file: "scene_0003.png", timestampSec: null },
      ],
    }));

    const deduplicateFrames = passThroughDedup();

    const state = await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [{ startSec: 10, endSec: 20, text: "Let me show you this code demo" }],
      },
      {
        extractSceneFrames,
        deduplicateFrames,
        createContactSheet: vi.fn(async (paths, outputPath) => ({
          outputPath,
          inputPaths: paths,
          frameCount: paths.length,
        })),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 120, formatName: "mp4" })),
        extractAnchorFrames: vi.fn(async () => [
          { path: "/tmp/anchor_0073.png", file: "anchor_0073.png", timestampSec: 73 },
        ]),
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

    const byFile = Object.fromEntries(state.uniqueFrames.map((frame) => [frame.file, frame]));
    expect(byFile["scene_0001.png"].timestampSec).toBe(12.5);
    expect(byFile["scene_0002.png"].timestampSec).toBe(47.25);
    expect(byFile["scene_0003.png"].timestampSec).toBeNull();
    expect(byFile["anchor_0073.png"].timestampSource).toBe("anchor");
  });

  async function watchSparseScenes(options = {}) {
    const extractAnchorFrames = vi.fn(async (_videoPath, _dir, timestampsSec) =>
      timestampsSec.map((t) => ({
        path: `/tmp/anchor_${t}.png`,
        file: `anchor_${t}.png`,
        timestampSec: t,
        isInterval: true,
      })),
    );
    const state = await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [],
        ...options,
      },
      {
        extractSceneFrames: vi.fn(async () => ({
          method: "scene-detection",
          count: 3,
          sceneCount: 3,
          frames: [
            { path: "/tmp/scene_0001.png", file: "scene_0001.png", timestampSec: 0 },
            { path: "/tmp/scene_0002.png", file: "scene_0002.png", timestampSec: 200 },
            { path: "/tmp/scene_0003.png", file: "scene_0003.png", timestampSec: null },
          ],
        })),
        deduplicateFrames: passThroughDedup(),
        createContactSheet: vi.fn(async (paths, outputPath) => ({
          outputPath,
          inputPaths: paths,
          frameCount: paths.length,
        })),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 300, formatName: "mp4" })),
        extractAnchorFrames,
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );
    const requested = extractAnchorFrames.mock.calls.flatMap((call) => call[2]);
    return { state, requested };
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
    const extractAnchorFrames = vi.fn(async (_videoPath, _dir, timestampsSec) =>
      timestampsSec.map((t) => ({
        path: `/tmp/anchor_${t}.png`,
        file: `anchor_${t}.png`,
        timestampSec: t,
      })),
    );
    await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [],
      },
      {
        extractSceneFrames: vi.fn(async () => ({
          method: "scene-detection",
          count: 4,
          sceneCount: 4,
          frames: [
            { path: "/tmp/scene_0001.png", file: "scene_0001.png", timestampSec: 0 },
            { path: "/tmp/scene_0002.png", file: "scene_0002.png", timestampSec: 100 },
            { path: "/tmp/scene_0003.png", file: "scene_0003.png", timestampSec: null },
            { path: "/tmp/scene_0004.png", file: "scene_0004.png" },
          ],
        })),
        deduplicateFrames: passThroughDedup(),
        createContactSheet: vi.fn(async (paths, outputPath) => ({
          outputPath,
          inputPaths: paths,
          frameCount: paths.length,
        })),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 300, formatName: "mp4" })),
        extractAnchorFrames,
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

    const requested = extractAnchorFrames.mock.calls.flatMap((call) => call[2]);
    expect(requested.filter((t) => t > 100 && t < 300).length).toBeGreaterThan(0);
  });

  it("does not refill a static stretch whose frames dedup dropped", async () => {
    const keepFirstDedup = vi.fn(async (inputs) => {
      const frames = inputs.map((input) => ({ ...input }));
      const unique = frames.slice(0, 1);
      return { frames, unique, total: frames.length, duplicates: frames.length - 1 };
    });
    const extractAnchorFrames = vi.fn(async (_videoPath, _dir, timestampsSec) =>
      timestampsSec.map((t) => ({
        path: `/tmp/anchor_${t}.png`,
        file: `anchor_${t}.png`,
        timestampSec: t,
      })),
    );
    await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [],
        maxFrameGapSec: 60,
      },
      {
        extractSceneFrames: vi.fn(async () => ({
          method: "scene-detection",
          count: 7,
          sceneCount: 7,
          frames: [0, 50, 100, 150, 200, 250, 300].map((t) => ({
            path: `/tmp/scene_${t}.png`,
            file: `scene_${t}.png`,
            timestampSec: t,
          })),
        })),
        deduplicateFrames: keepFirstDedup,
        createContactSheet: vi.fn(async (paths, outputPath) => ({
          outputPath,
          inputPaths: paths,
          frameCount: paths.length,
        })),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 300, formatName: "mp4" })),
        extractAnchorFrames,
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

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
      return timestampsSec.map((t) => ({
        path: `/tmp/pass${pass}_${t}.png`,
        file: `pass${pass}_${t}.png`,
        timestampSec: t,
      }));
    });

    const mediaState = await orchestrateWatching(
      {
        videoPath: "/tmp/ranged.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: cuesInMediaTime(fullVideoCues, range),
        maxFrameGapSec: 10,
      },
      {
        extractSceneFrames: vi.fn(async () => ({
          method: "scene-detection",
          count: 2,
          sceneCount: 2,
          frames: [0, 1200].map((t) => ({
            path: `/tmp/scene_${t}.png`,
            file: `scene_${t}.png`,
            timestampSec: t,
          })),
        })),
        deduplicateFrames: passThroughDedup(),
        createContactSheet: vi.fn(async (paths, outputPath) => ({
          outputPath,
          inputPaths: paths,
          frameCount: paths.length,
        })),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 1200, formatName: "mp4" })),
        extractAnchorFrames,
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );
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

    const state = await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [],
        maxFrameGapSec: 120,
      },
      {
        extractSceneFrames: vi.fn(async () => ({
          method: "scene-detection",
          count: 2,
          sceneCount: 2,
          frames: [0, 10].map((t, i) => ({
            path: `/tmp/scene_000${i + 1}.png`,
            file: `scene_000${i + 1}.png`,
            timestampSec: t,
          })),
        })),
        deduplicateFrames: (inputs, options, deps) =>
          realDeduplicateFrames(inputs, options, { hashImage: hashImageFile, ...deps }),
        hashImageFile,
        createContactSheet: vi.fn(async () => null),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 20, formatName: "mp4" })),
        extractAnchorFrames: vi.fn(async () =>
          [5, 15].map((t) => ({
            path: `/tmp/anchor_${t}.png`,
            file: `anchor_${t}.png`,
            timestampSec: t,
          })),
        ),
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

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
  ])("reports highVolume=$highVolume for $sheets contact sheets", async ({ sheets, highVolume }) => {
    const frameCount = sheets * 16;
    const state = await orchestrateWatching(
      {
        videoPath: "/tmp/video.mp4",
        framesDir: "/tmp/frames",
        contactSheetsDir: "/tmp/sheets",
        cues: [],
        maxFrameGapSec: 3600,
      },
      {
        extractSceneFrames: vi.fn(async () => ({
          method: "scene-detection",
          count: frameCount,
          sceneCount: frameCount,
          frames: Array.from({ length: frameCount }, (_, i) => ({
            path: `/tmp/scene_${i}.png`,
            file: `scene_${i}.png`,
            timestampSec: i * 20,
          })),
        })),
        deduplicateFrames: passThroughDedup(),
        createContactSheet: vi.fn(async (paths, outputPath) => ({
          outputPath,
          inputPaths: paths,
          frameCount: paths.length,
        })),
        probeVideoDuration: vi.fn(async () => ({ durationSec: 3600, formatName: "mp4" })),
        extractAnchorFrames: vi.fn(async () => []),
        log: { info: vi.fn(), warn: vi.fn() },
      },
    );

    expect(state.contactSheets).toHaveLength(sheets);
    expect(state.highVolume).toBe(highVolume);
  });
});
