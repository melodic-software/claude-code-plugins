import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

import { afterEach, beforeEach, describe, expect, it } from "vitest";

import { createRunStats, runLessonExtraction } from "./extract-course-run.js";

const LESSON_DIR = path.join("modules", "01-intro", "01-welcome");
let root;

beforeEach(() => {
  root = mkdtempSync(path.join(tmpdir(), "course-frames-"));
});
afterEach(() => rmSync(root, { recursive: true, force: true }));

function makeCourse(lesson) {
  return {
    title: "Frames",
    modules: [
      {
        position: 1,
        title: "Intro",
        slug: "01-intro",
        lessons: [{ position: 1, title: "Welcome", duration: "1m 0s", ...lesson }],
      },
    ],
  };
}

function run(script, ...args) {
  return spawnSync(
    process.execPath,
    [path.join(import.meta.dirname, script), "--course-dir", root, ...args],
    { encoding: "utf8", timeout: 20000 },
  );
}

const json = (...parts) => readFileSync(path.join(root, ...parts), "utf8");

describe("frame CLIs read the lesson directory", () => {
  beforeEach(() => {
    writeFileSync(
      path.join(root, "course.json"),
      JSON.stringify(makeCourse({ hasScreenshots: true })),
    );
    mkdirSync(path.join(root, LESSON_DIR, "screenshots", "scene-01"), { recursive: true });
  });

  it("classify-frames summary counts the frames under screenshots", () => {
    writeFileSync(path.join(root, LESSON_DIR, "screenshots", "scene-01", "scene_0001.png"), "x");

    const result = run("classify-frames.js", "--phase", "summary");

    expect(result.status).toBe(0);
    expect(`${result.stdout}${result.stderr}`).toContain("Grand total: 1 frames");
  });

  it("classify-frames dedup writes an empty report when no lesson has frames", () => {
    expect(run("classify-frames.js", "--phase", "dedup").status).toBe(0);
    expect(json("dedup-report.json")).toBe("{}");
  });

  it("generate-manifests writes manifest.json beside the frames", () => {
    const frames = [{ file: "scene_0001.png", isInterval: false, likelyDuplicate: false }];
    writeFileSync(
      path.join(root, "dedup-report.json"),
      JSON.stringify({ M1L1: { total: 1, duplicates: 0, frames } }),
    );
    writeFileSync(path.join(root, LESSON_DIR, "transcript.md"), "[0:00] Hello\n\n");

    expect(run("generate-manifests.js").status).toBe(0);

    const manifest = [
      {
        file: "scene_0001.png",
        timestamp: 0,
        timestampEstimated: true,
        type: "code",
        description: null,
        keep: true,
        transcriptContext: "Hello",
      },
    ];
    expect(json(LESSON_DIR, "screenshots", "manifest.json")).toBe(
      JSON.stringify(manifest, null, 2),
    );
  });
});

describe("generate-manifests frame times", () => {
  it("takes a measured time from frame-times.json and marks only interpolated times as estimated", () => {
    const course = makeCourse({ hasScreenshots: true, duration: "1h 0m 0s" });
    writeFileSync(path.join(root, "course.json"), JSON.stringify(course));
    const sceneDir = path.join(root, LESSON_DIR, "screenshots", "scene-01");
    mkdirSync(sceneDir, { recursive: true });
    writeFileSync(
      path.join(sceneDir, "frame-times.json"),
      JSON.stringify({ "interval_0001.png": { timestampSec: 15, timestampSource: "interval" } }),
    );
    const frames = ["interval_0001.png", "interval_0002.png"].map((file) => ({
      file,
      isInterval: true,
      likelyDuplicate: false,
    }));
    writeFileSync(
      path.join(root, "dedup-report.json"),
      JSON.stringify({ M1L1: { total: 2, duplicates: 0, frames } }),
    );

    expect(run("generate-manifests.js").status).toBe(0);

    const manifest = JSON.parse(json(LESSON_DIR, "screenshots", "manifest.json"));
    expect(manifest.map((f) => [f.timestamp, f.timestampEstimated])).toEqual([
      [15, false],
      [3600, true],
    ]);
  });
});

describe("runLessonExtraction", () => {
  async function extract(lesson) {
    const course = makeCourse(lesson);
    const frameCalls = [];
    const result = (data) => async () => ({ success: true, data });
    const stats = createRunStats();
    const quiet = () => {};
    await runLessonExtraction({
      args: { skipTranscripts: false, extractFrames: true },
      adapter: {
        buildLessonUrl: () => "https://school.example/welcome",
        detectResources: result({ hasDownload: false, hasVideo: true }),
        extractTranscript: result("[0:00] Hello"),
        extractHlsUrl: result("https://cdn.example/master.m3u8"),
        extractResources: result({
          downloads: [{ label: "a.zip", href: "https://x.example/a.zip" }],
        }),
      },
      course,
      courseJson: path.join(root, "course.json"),
      extractFramesFn: async (...args) => {
        frameCalls.push(args);
        return { count: 3, method: "scene" };
      },
      ffmpegReferer: "",
      frameConfig: {},
      log: { info: quiet, warn: quiet, logResult: quiet },
      modulesDir: path.join(root, "modules"),
      navigateWithFallback: async () => true,
      page: {
        goto: async () => {},
        waitForLoadState: async () => {},
        waitForTimeout: async () => {},
      },
      platformCfg: {},
      skipTitles: new Set(),
      stats,
      tracker: { item: quiet },
    });
    return { course, frameCalls, stats };
  }

  it("writes the transcript, resources, frames and course.json of a video lesson", async () => {
    const { course, frameCalls, stats } = await extract({});

    expect(json(LESSON_DIR, "transcript.md")).toContain("[0:00] Hello");
    const resources = { downloads: [{ label: "a.zip", href: "https://x.example/a.zip" }] };
    expect(json(LESSON_DIR, "resources.json")).toBe(JSON.stringify(resources, null, 2));
    expect(frameCalls).toEqual([
      [
        "https://cdn.example/master.m3u8",
        path.join(root, LESSON_DIR, "screenshots", "scene-01"),
        "",
        {},
      ],
    ]);
    expect(stats.framesExtracted).toBe(3);
    expect(course.modules[0].lessons[0].hasScreenshots).toBe(true);
    expect(json("course.json")).toBe(JSON.stringify(course, null, 2));
  });

  it("extracts neither transcript nor frames for a lesson with no duration", async () => {
    const { frameCalls } = await extract({ duration: "" });

    expect(frameCalls).toEqual([]);
    expect(existsSync(path.join(root, LESSON_DIR, "transcript.md"))).toBe(false);
    expect(existsSync(path.join(root, LESSON_DIR, "resources.json"))).toBe(true);
  });
});
