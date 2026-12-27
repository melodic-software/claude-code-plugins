import { describe, expect, it } from "vitest";

import { adapter as youtubeAdapter } from "../adapters/youtube.js";
import { adapterSourceDeclarations } from "./acquire.js";
import {
  buildYtDlpArgs,
  resolveYtDlpAuthArgs,
  YT_DLP_AUDIO_FORMAT,
  YT_DLP_SUB_FORMAT,
  YT_DLP_SUB_LANGS,
  YT_DLP_VIDEO_FORMAT,
} from "./build-yt-dlp-args.js";

const URL = "https://www.youtube.com/watch?v=7zZy1QTvokM";
const WORK_DIR = "/tmp/youtube-work";
const OUTPUT = `${WORK_DIR}/%(id)s.%(ext)s`;

const build = (mode, extra = {}, url = URL) =>
  buildYtDlpArgs(url, { mode, outputTemplate: OUTPUT, workDir: WORK_DIR, env: {}, ...extra });

describe("buildYtDlpArgs", () => {
  it("includes caption and metadata flags for full mode", () => {
    const args = build("full", { source: adapterSourceDeclarations(youtubeAdapter) });

    expect(args).toContain("--write-subs");
    expect(args).toContain("--write-auto-subs");
    expect(args).toContain("--sub-langs");
    expect(args.indexOf("--sub-langs")).toBeLessThan(args.length - 1);
    expect(args[args.indexOf("--sub-langs") + 1]).toBe(YT_DLP_SUB_LANGS);
    expect(args).toContain("--sub-format");
    expect(args[args.indexOf("--sub-format") + 1]).toBe(YT_DLP_SUB_FORMAT);
    expect(args).toContain("--retries");
    expect(args).toContain("--sleep-requests");
    expect(args).toContain("--sleep-subtitles");
    expect(args).toContain("--write-info-json");
    expect(args).toContain("--write-comments");
    expect(args).toContain("--extractor-args");
    expect(args[args.indexOf("--extractor-args") + 1]).toBe(youtubeAdapter.extractorArgs);
    expect(args).toContain("-f");
    expect(args[args.indexOf("-f") + 1]).toBe(YT_DLP_VIDEO_FORMAT);
    expect(args).toContain("--remux-video");
    expect(args[args.indexOf("--remux-video") + 1]).toBe("mp4");
    expect(args.at(-2)).toBe("--");
    expect(args.at(-1)).toBe(URL);
  });

  it("pushes neither comment flags nor extractor args without source declarations", () => {
    const args = build("full");

    expect(args).toContain("--write-info-json");
    expect(args).not.toContain("--write-comments");
    expect(args).not.toContain("--extractor-args");
  });

  it("forces --no-playlist so a playlist watch URL fetches only the one video", () => {
    const args = build("full", {}, "https://www.youtube.com/watch?v=abc&list=PL123");
    expect(args).toContain("--no-playlist");
  });

  it("omits caption flags in video-only mode", () => {
    const args = build("video-only");

    expect(args).not.toContain("--write-subs");
    expect(args).not.toContain("--write-auto-subs");
    expect(args).not.toContain("--skip-download");
    expect(args).toContain("-f");
    expect(args).toContain("--remux-video");
  });

  it("downloads only audio, without captions, in audio-only mode", () => {
    const args = build("audio-only");

    expect(args[args.indexOf("-f") + 1]).toBe(YT_DLP_AUDIO_FORMAT);
    expect(args).not.toContain("--write-subs");
    expect(args).not.toContain("--remux-video");
    expect(args).not.toContain("--skip-download");
  });

  it("bounds the media download to a section only when media is downloaded", () => {
    const ranged = build("video-only", { downloadSection: "*1:00:00-1:20:00" });
    expect(ranged[ranged.indexOf("--download-sections") + 1]).toBe("*1:00:00-1:20:00");
    expect(ranged.indexOf("--download-sections")).toBeLessThan(ranged.indexOf("--"));

    const captionsOnly = build("captions-only", { downloadSection: "*1:00:00-1:20:00" });
    expect(captionsOnly).not.toContain("--download-sections");

    const unranged = build("video-only");
    expect(unranged).not.toContain("--download-sections");
  });

  it("skips video download in transcript mode", () => {
    const args = build("transcript");

    expect(args).toContain("--skip-download");
    expect(args).not.toContain("-f");
    expect(args).not.toContain("--remux-video");
  });

  it("routes temp files through the working directory", () => {
    const args = build("transcript");

    expect(args).toContain("--paths");
    expect(args[args.indexOf("--paths") + 1]).toBe(`temp:${WORK_DIR}`);
  });

  it("does not leak process.env cookie settings into isolated argv", () => {
    const previous = process.env.VIDEO_DIGEST_YT_DLP_COOKIES_FILE;
    process.env.VIDEO_DIGEST_YT_DLP_COOKIES_FILE = "/tmp/should-not-appear.txt";
    try {
      const args = build("full");
      expect(args).not.toContain("--cookies");
      expect(args).not.toContain("/tmp/should-not-appear.txt");
    } finally {
      if (previous === undefined) {
        delete process.env.VIDEO_DIGEST_YT_DLP_COOKIES_FILE;
      } else {
        process.env.VIDEO_DIGEST_YT_DLP_COOKIES_FILE = previous;
      }
    }
  });

  it("appends default js runtime before the URL", () => {
    const args = build("transcript");
    expect(args).toContain("--js-runtimes");
    expect(args[args.indexOf("--js-runtimes") + 1]).toBe("node");
    expect(args.at(-2)).toBe("--");
    expect(args.at(-1)).toBe(URL);
  });

  it("uses cookies-from-browser when configured and the source declares the capability", () => {
    const args = resolveYtDlpAuthArgs(
      { VIDEO_DIGEST_YT_DLP_COOKIES_FROM_BROWSER: "chrome" },
      {},
      true,
    );
    expect(args).toEqual(["--cookies-from-browser", "chrome", "--js-runtimes", "node"]);
  });

  it("ignores the browser-cookie env without the capability (closed by default)", () => {
    const args = resolveYtDlpAuthArgs({ VIDEO_DIGEST_YT_DLP_COOKIES_FROM_BROWSER: "chrome" });
    expect(args).toEqual(["--js-runtimes", "node"]);
  });

  it("a cookies FILE stays allowed without the browser-cookie capability", () => {
    const args = resolveYtDlpAuthArgs({ VIDEO_DIGEST_YT_DLP_COOKIES_FILE: "/tmp/cookies.txt" });
    expect(args).toEqual(["--cookies", "/tmp/cookies.txt", "--js-runtimes", "node"]);
  });

  it("prefers cookies file over browser", () => {
    const args = resolveYtDlpAuthArgs(
      {
        VIDEO_DIGEST_YT_DLP_COOKIES_FILE: "/tmp/cookies.txt",
        VIDEO_DIGEST_YT_DLP_COOKIES_FROM_BROWSER: "chrome",
      },
      {},
      true,
    );
    expect(args).toEqual(["--cookies", "/tmp/cookies.txt", "--js-runtimes", "node"]);
  });

  it("omits js runtimes when disabled", () => {
    const args = resolveYtDlpAuthArgs({ VIDEO_DIGEST_YT_DLP_JS_RUNTIMES: "off" });
    expect(args).toEqual([]);
  });

  it("still honors the deprecated YOUTUBE_-prefixed spellings", () => {
    const args = resolveYtDlpAuthArgs({
      YOUTUBE_YT_DLP_COOKIES_FILE: "/tmp/legacy-cookies.txt",
      YOUTUBE_YT_DLP_JS_RUNTIMES: "off",
    });
    expect(args).toEqual(["--cookies", "/tmp/legacy-cookies.txt"]);
  });

  it("prefers the new spelling when both old and new are set", () => {
    const args = resolveYtDlpAuthArgs({
      VIDEO_DIGEST_YT_DLP_COOKIES_FILE: "/tmp/new-cookies.txt",
      YOUTUBE_YT_DLP_COOKIES_FILE: "/tmp/legacy-cookies.txt",
      VIDEO_DIGEST_YT_DLP_JS_RUNTIMES: "off",
    });
    expect(args).toEqual(["--cookies", "/tmp/new-cookies.txt"]);
  });

  it("auth override wins over env for browser cookies", () => {
    const args = resolveYtDlpAuthArgs(
      { VIDEO_DIGEST_YT_DLP_COOKIES_FROM_BROWSER: "chrome" },
      { cookiesFromBrowser: "edge" },
      true,
    );
    expect(args).toEqual(["--cookies-from-browser", "edge", "--js-runtimes", "node"]);
  });
});
