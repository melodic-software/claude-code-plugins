import fs from "node:fs";
import path from "node:path";

import { describe, expect, it } from "vitest";

import { acquireYouTubeMedia } from "./acquire.js";
import { buildYtDlpArgs } from "./build-yt-dlp-args.js";
import {
  classifyYtDlpMediaFailure,
  formatYtDlpFailureMessage,
  isYtDlpEjsChallengeError,
  parseYtDlpEjsProbe,
} from "./yt-dlp-ejs.js";

const FIXTURES_DIR = path.join(import.meta.dirname, "fixtures");
const readFixture = (name) => fs.readFileSync(path.join(FIXTURES_DIR, name), "utf8");

describe("yt-dlp EJS readiness and error classification", () => {
  it("detects installed yt-dlp-ejs from captured yt-dlp --verbose output", () => {
    const res = parseYtDlpEjsProbe(readFixture("yt-dlp-verbose-ejs-available.txt"));
    expect(res.status).toBe("available");
    expect(res.version).toBe("yt_dlp_ejs-0.9.0");
    expect(res.message).toBe("available (yt_dlp_ejs-0.9.0)");
  });

  it("reports missing yt-dlp-ejs with strictly local remediation and never remote components", () => {
    const res = parseYtDlpEjsProbe(readFixture("yt-dlp-verbose-ejs-missing.txt"));
    expect(res.status).toBe("missing");
    expect(res.message).toContain("yt-dlp[default]");
    expect(res.message).toContain("yt-dlp-ejs");
    expect(res.message).not.toContain("--remote-components");
    expect(res.message).not.toContain("ejs:github");
  });

  it("reports unknown when optional libraries line is absent", () => {
    const res = parseYtDlpEjsProbe(readFixture("yt-dlp-no-url-usage.txt"));
    expect(res.status).toBe("unknown");
    expect(res.message).not.toContain("--remote-components");
  });

  it("classifies n challenge solving failed distinctly from datacenter HTTP 403", () => {
    const ejsWith403 = [
      "WARNING: [youtube] c3Zw3I_aowU: n challenge solving failed: Some (or all) formats may be missing.",
      "ERROR: unable to download video data: HTTP Error 403: Forbidden",
    ].join("\n");
    const plain403 = "ERROR: unable to download video data: HTTP Error 403: Forbidden";

    expect(isYtDlpEjsChallengeError(ejsWith403)).toBe(true);
    expect(classifyYtDlpMediaFailure(ejsWith403)).toBe("ejs-challenge-failed");
    expect(isYtDlpEjsChallengeError(plain403)).toBe(false);
    expect(classifyYtDlpMediaFailure(plain403)).toBe("http-403");
    expect(classifyYtDlpMediaFailure("network timeout")).toBe("other");

    const formatted = formatYtDlpFailureMessage(ejsWith403, "fallback");
    expect(formatted).toContain("YouTube EJS n-challenge solving failed");
    expect(formatted).toContain("not a datacenter HTTP 403");
    expect(formatted).toContain("yt-dlp[default]");
    expect(formatted).not.toContain("--remote-components");
    expect(formatYtDlpFailureMessage(plain403, "fallback")).toBe(plain403);
  });

  it("never passes --remote-components in buildYtDlpArgs", () => {
    const args = buildYtDlpArgs("https://www.youtube.com/watch?v=c3Zw3I_aowU", {
      mode: "full",
      outputTemplate: "/tmp/out/%(id)s.%(ext)s",
      workDir: "/tmp/out",
      env: {},
    });
    expect(args).not.toContain("--remote-components");
    expect(args.join(" ")).not.toContain("ejs:github");
  });

  it("surfaces local EJS remediation when acquireYouTubeMedia hits n-challenge failure", async () => {
    const stderr = [
      "WARNING: [youtube] c3Zw3I_aowU: n challenge solving failed: Some (or all) formats may be missing.",
      "ERROR: unable to download video data: HTTP Error 403: Forbidden",
    ].join("\n");

    const outcome = await acquireYouTubeMedia(
      "https://www.youtube.com/watch?v=c3Zw3I_aowU",
      { workDir: "/tmp/work", mode: "full", videoId: "c3Zw3I_aowU" },
      {
        spawn: async () => ({
          success: false,
          error: stderr,
          step: "spawn",
          context: {},
          durationMs: 1,
          data: { stdout: "", stderr, exitCode: 1 },
        }),
        listFiles: async () => [],
        readFile: async () => "{}",
        sleep: async () => {},
        withThrottle: async (fn) => fn(),
      },
    );

    expect(outcome.success).toBe(false);
    expect(outcome.error).toContain("YouTube EJS n-challenge solving failed");
    expect(outcome.error).toContain("yt-dlp[default]");
    expect(outcome.error).not.toContain("--remote-components");
  });
});
