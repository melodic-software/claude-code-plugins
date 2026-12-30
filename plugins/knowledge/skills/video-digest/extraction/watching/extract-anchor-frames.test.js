import fs from "node:fs";
import os from "node:os";
import path from "node:path";

import { isIntervalFrame } from "@melodic-software/video-digestion/frames/dedup";
import { describe, expect, it, onTestFinished, vi } from "vitest";

import {
  anchorFrameFileName,
  extractAnchorFrames,
  formatElapsedMinutes,
} from "./extract-anchor-frames.js";

describe("formatElapsedMinutes", () => {
  it("formats minutes and seconds", () => {
    expect(formatElapsedMinutes(125)).toBe("2m05s");
  });
});

describe("anchorFrameFileName", () => {
  it("encodes timestamp in filename", () => {
    expect(anchorFrameFileName(1, 42.5)).toBe("anchor_00042500_0001.png");
  });
});

describe("extractAnchorFrames heartbeat", () => {
  it("logs progress at interval", async () => {
    const log = { info: vi.fn(), warn: vi.fn() };
    const spawn = vi.fn(async () => ({ success: true }));
    const timestamps = [1, 2, 3, 4, 5];

    const outputDir = fs.mkdtempSync(path.join(os.tmpdir(), "anchor-frames-"));
    onTestFinished(() => fs.rmSync(outputDir, { recursive: true, force: true }));
    await extractAnchorFrames("video.mp4", outputDir, timestamps, {
      spawn,
      heartbeatInterval: 2,
      staleSilenceMs: 0,
      log,
    });

    expect(log.info).toHaveBeenCalled();
    expect(log.info.mock.calls.some((c) => String(c[0]).includes("anchor 1/5"))).toBe(true);
    expect(log.info.mock.calls.some((c) => String(c[0]).includes("anchor 5/5"))).toBe(true);
  });
});

describe("extractAnchorFrames input", () => {
  it.each([
    { input: "https://example.com/video.mp4", sendsUserAgent: true },
    { input: "video.mp4", sendsUserAgent: false },
  ])("passes a user agent to ffmpeg only for a remote input: $input", async (row) => {
    const spawn = vi.fn(async () => ({ success: true }));
    const outputDir = fs.mkdtempSync(path.join(os.tmpdir(), "anchor-frames-"));
    onTestFinished(() => fs.rmSync(outputDir, { recursive: true, force: true }));

    await extractAnchorFrames(row.input, outputDir, [1], { spawn });

    const args = spawn.mock.calls[0][1];
    expect(args.includes("-user_agent")).toBe(row.sendsUserAgent);
    expect(args.includes("Mozilla/5.0")).toBe(row.sendsUserAgent);
  });
});

describe("extractAnchorFrames result", () => {
  it("gives an anchor frame the capture type dedup reads from its file name", async () => {
    const spawn = vi.fn(async (_command, args) => {
      fs.writeFileSync(args.at(-1), "png");
      return { success: true };
    });
    const outputDir = fs.mkdtempSync(path.join(os.tmpdir(), "anchor-frames-"));
    onTestFinished(() => fs.rmSync(outputDir, { recursive: true, force: true }));

    const [frame] = await extractAnchorFrames("video.mp4", outputDir, [1], { spawn });

    expect(frame.isInterval).toBe(isIntervalFrame(frame.file));
  });
});
