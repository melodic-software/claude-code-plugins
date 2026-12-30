import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import { createAcquisitionEnvelope } from "../adapters/adapter-contract.js";
import { acquireMedia } from "../adapters/registry.js";
import { detectAsrCapability, runAsrTranscription } from "./asr-transcribe.js";
import { runTranscriptCli } from "./run-transcript.js";

const captured = vi.hoisted(() => ({
  stderr: [],
  stdout: [],
}));

vi.mock("@melodic-software/video-digestion/shared/terminal", () => ({
  writeStderr: (text) => {
    captured.stderr.push(String(text));
  },
  writeStdout: (text) => {
    captured.stdout.push(String(text));
  },
}));

vi.mock("../adapters/registry.js", async (importOriginal) => {
  const actual = await importOriginal();
  return { ...actual, acquireMedia: vi.fn() };
});

vi.mock("./asr-transcribe.js", () => ({
  detectAsrCapability: vi.fn(),
  runAsrTranscription: vi.fn(),
}));

const VIDEO_URL = "https://www.youtube.com/watch?v=7zZy1QTvokM";
const METADATA = {
  id: "7zZy1QTvokM",
  title: "Fixture Video",
  description: "",
  chapters: [],
  heatmap: null,
  comments: [],
};
const VTT = `WEBVTT

00:00:00.000 --> 00:00:02.000
hello world

00:00:02.000 --> 00:00:04.000
second cue
`;

let workRoot;
let fixtureDir;

async function writeVtt(name) {
  const vttPath = path.join(fixtureDir, name);
  await fs.writeFile(vttPath, VTT, "utf8");
  return vttPath;
}

function captionEntry(vttPath) {
  return {
    mediaPath: "",
    captionPaths: [vttPath],
    metadataPath: path.join(fixtureDir, "info.json"),
    caption: { path: vttPath, rung: "manual-en", isAutoCaption: false },
  };
}

function sliceDir() {
  return path.join(workRoot, ".work", "youtube-watch", "fixture-video-7zZy1QTvokM");
}

function mockAcquiredEnvelope(entries, metadata = METADATA) {
  vi.mocked(acquireMedia).mockResolvedValue({
    success: true,
    data: createAcquisitionEnvelope({ entries, metadata, workDir: fixtureDir }),
  });
}

async function runToOutput(url = VIDEO_URL, options = []) {
  const code = await runTranscriptCli(["node", "run-transcript.js", url, ...options]);
  expect(code).toBe(0);
  return JSON.parse(captured.stdout.join(""));
}

describe("runTranscriptCli envelope consumption", () => {
  beforeEach(async () => {
    workRoot = await fs.mkdtemp(path.join(os.tmpdir(), "transcript-envelope-root-"));
    fixtureDir = await fs.mkdtemp(path.join(os.tmpdir(), "transcript-envelope-fix-"));
    vi.stubEnv("VIDEO_DIGEST_WORK_ROOT", workRoot);
    captured.stderr.length = 0;
    captured.stdout.length = 0;
    vi.mocked(acquireMedia).mockReset();
  });

  afterEach(async () => {
    vi.unstubAllEnvs();
    await fs.rm(workRoot, { recursive: true, force: true });
    await fs.rm(fixtureDir, { recursive: true, force: true });
  });

  it("consumes a 1-entry envelope with the historical single-transcript layout", async () => {
    const vttPath = await writeVtt("7zZy1QTvokM.en.vtt");
    mockAcquiredEnvelope([captionEntry(vttPath)]);

    const output = await runToOutput();
    expect(output.entryCount).toBe(1);
    expect(output.videoSlug).toBe("fixture-video-7zZy1QTvokM");
    expect(output.captionRung).toBe("manual-en");
    expect(output.videoDownloaded).toBe(false);
    expect(output.transcriptPath).toBe(path.join(sliceDir(), "source", "transcript.txt"));

    const transcript = await fs.readFile(output.transcriptPath, "utf8");
    expect(transcript).toContain("hello world");
    await expect(fs.readFile(path.join(sliceDir(), "README.md"), "utf8")).resolves.toContain(
      "Fixture Video",
    );
  });

  it("keeps cues out of the CLI's transcripts rows", async () => {
    const vttPath = await writeVtt("7zZy1QTvokM.en.vtt");
    mockAcquiredEnvelope([captionEntry(vttPath)]);

    const output = await runToOutput();
    expect(output.transcripts).toHaveLength(1);
    for (const row of output.transcripts) expect(row).not.toHaveProperty("cues");
  });

  it("caption-absent X entry exits 0 with the named transcriptDegradation provenance field", async () => {
    const xUrl = "https://x.com/someone/status/1001551623938805763";
    mockAcquiredEnvelope(
      [
        {
          mediaPath: "",
          captionPaths: [],
          metadataPath: path.join(fixtureDir, "info.json"),
          caption: null,
        },
      ],
      { id: "1001551417340022785", title: "Fixture Post", description: "" },
    );

    const output = await runToOutput(xUrl);
    expect(output.transcriptPath).toBeNull();
    expect(output.transcriptStrategy).toBeNull();
    expect(output.transcriptDegradation).toContain("no captions were selected");
  });

  it("transcribes downloaded audio when asr is asked for and an engine is available", async () => {
    vi.mocked(detectAsrCapability).mockResolvedValue({
      available: true,
      python: "python3",
      detail: "VibeVoice 5.27.1 via python3",
    });
    vi.mocked(runAsrTranscription).mockResolvedValue({
      success: true,
      model: "test-model",
      cues: [
        { startSec: 0, endSec: 2, text: "Who built it?", speaker: 0 },
        { startSec: 2, endSec: 4, text: "I did.", speaker: 1 },
      ],
    });
    mockAcquiredEnvelope([
      {
        mediaPath: path.join(fixtureDir, "7zZy1QTvokM.webm"),
        captionPaths: [],
        metadataPath: path.join(fixtureDir, "info.json"),
        caption: null,
      },
    ]);
    const termsFile = path.join(fixtureDir, "terms.txt");
    await fs.writeFile(termsFile, "form·Z\n\nform·Z\r\nfrustum\n", "utf8");

    const output = await runToOutput(VIDEO_URL, [
      "--transcript-strategy",
      "asr",
      "--speech-terms",
      termsFile,
    ]);

    expect(vi.mocked(acquireMedia).mock.calls[0][1]).toMatchObject({
      mode: "audio-only",
      skipCaptionWait: true,
    });
    expect(vi.mocked(runAsrTranscription).mock.calls[0][0].termHints).toEqual([
      "form·Z",
      "frustum",
    ]);
    expect(output).toMatchObject({ videoDownloaded: false, audioDownloaded: true });
    expect(output.transcripts[0].asrModel).toBe("test-model");
    await expect(fs.readFile(output.transcriptPath, "utf8")).resolves.toBe(
      "[0:00] Speaker 1: Who built it?\n\n[0:02] Speaker 2: I did.\n",
    );
  });

  it("downloads no audio and keeps the captions when asr is asked for without an engine", async () => {
    vi.mocked(detectAsrCapability).mockResolvedValue({
      available: false,
      python: null,
      detail: "not detected",
    });
    mockAcquiredEnvelope([captionEntry(await writeVtt("7zZy1QTvokM.en.vtt"))]);

    const output = await runToOutput(VIDEO_URL, ["--transcript-strategy", "asr"]);

    expect(vi.mocked(acquireMedia).mock.calls[0][1].mode).toBe("transcript");
    expect(output.transcriptStrategy).toBe("captions");
    expect(output.transcriptDegradation).toContain("not available");
  });

  it("rejects a --speech-terms file that cannot be read", async () => {
    const missing = path.join(fixtureDir, "absent.txt");
    const code = await runTranscriptCli([
      "node",
      "run-transcript.js",
      VIDEO_URL,
      "--speech-terms",
      missing,
    ]);
    expect(code).toBe(1);
    expect(captured.stderr.join("\n")).toContain("--speech-terms could not be read");
  });

  it("rejects an unknown --transcript-strategy override", async () => {
    const code = await runTranscriptCli([
      "node",
      "run-transcript.js",
      VIDEO_URL,
      "--transcript-strategy",
      "telepathy",
    ]);
    expect(code).toBe(1);
    expect(captured.stderr.join("\n")).toContain("--transcript-strategy requires one of");
  });

  it("consumes a 0-entry envelope as a well-formed metadata-only slice", async () => {
    mockAcquiredEnvelope([]);

    const output = await runToOutput();
    expect(output.entryCount).toBe(0);
    expect(output.transcriptPath).toBeNull();
    expect(output.captionRung).toBeNull();
    expect(output.transcripts).toEqual([]);

    await expect(fs.readFile(path.join(sliceDir(), "README.md"), "utf8")).resolves.toContain(
      "Fixture Video",
    );
    await expect(fs.access(path.join(sliceDir(), "source", "transcript.txt"))).rejects.toThrow();
  });

  it("consumes an N-entry envelope: primary owns transcript.txt and the legacy fields", async () => {
    const first = await writeVtt("first.en.vtt");
    const second = await writeVtt("second.en.vtt");
    const third = await writeVtt("third.en.vtt");
    const primaryWithMedia = {
      ...captionEntry(second),
      mediaPath: path.join(fixtureDir, "second.mp4"),
    };
    mockAcquiredEnvelope([captionEntry(first), primaryWithMedia, captionEntry(third)]);

    const output = await runToOutput();
    expect(output.entryCount).toBe(3);
    expect(output.captionRung).toBe("manual-en");
    expect(output.captionPath).toBe(second);
    expect(output.transcriptPath).toBe(path.join(sliceDir(), "source", "transcript.txt"));
    expect(output.videoDownloaded).toBe(true);
    expect(output.transcripts.map((t) => [t.entryIndex, path.basename(t.transcriptPath)])).toEqual([
      [0, "transcript-1.txt"],
      [1, "transcript.txt"],
      [2, "transcript-3.txt"],
    ]);

    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript.txt"), "utf8"),
    ).resolves.toContain("hello world");
    await expect(
      fs.readFile(path.join(sliceDir(), "source", "transcript-1.txt"), "utf8"),
    ).resolves.toContain("hello world");
  });
});
