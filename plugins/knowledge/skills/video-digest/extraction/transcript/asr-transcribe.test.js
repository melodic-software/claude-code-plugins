import { afterEach, describe, expect, it, vi } from "vitest";

import {
  detectAsrCapability,
  resetAsrDetectionCache,
  runAsrTranscription,
} from "./asr-transcribe.js";
import {
  FASTER_WHISPER_BATCH_SIZE,
  FASTER_WHISPER_MODEL,
  PYTHON_CANDIDATES,
  SPEECH_ENGINES,
} from "./speech-engines.js";

const [vibeVoice, fasterWhisper] = SPEECH_ENGINES;

function spawnResult(overrides = {}) {
  return {
    success: false,
    code: 1,
    signal: null,
    stdout: "",
    stderr: "",
    timedOut: false,
    ...overrides,
  };
}

afterEach(() => {
  resetAsrDetectionCache();
});

describe("detectAsrCapability", () => {
  it("prefers the most accurate engine that an interpreter can run", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValue(spawnResult({ success: true, code: 0, stdout: "5.27.1\n" }));
    const detection = await detectAsrCapability({ spawn });
    expect(detection.engine).toBe(vibeVoice);
    expect(spawn.mock.calls[0][1]).toEqual([...vibeVoice.probeArgs]);
  });

  it("falls back to the next engine in the same interpreter", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValueOnce(spawnResult({ code: 3, stderr: "needs a CUDA GPU" }))
      .mockResolvedValueOnce(spawnResult({ success: true, code: 0, stdout: "1.2.1\n" }));
    const detection = await detectAsrCapability({
      spawn,
      env: { VIDEO_DIGEST_ASR_PYTHON: "/venv/bin/python" },
    });
    expect(detection.engine).toBe(fasterWhisper);
    expect(detection.python).toBe("/venv/bin/python");
  });

  it("reports available via the first interpreter that exists", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValueOnce(spawnResult({ error: "ENOENT" }))
      .mockResolvedValueOnce(spawnResult({ success: true, code: 0, stdout: "1.1.0\n" }));
    const detection = await detectAsrCapability({ spawn });
    expect(detection.available).toBe(true);
    expect(detection.python).toBe("python3");
    expect(detection.version).toBe("1.1.0");
    expect(spawn).toHaveBeenCalledTimes(2);
  });

  it("reports absent (never installs) when no interpreter imports it", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValue(spawnResult({ stderr: "ModuleNotFoundError: faster_whisper" }));
    const detection = await detectAsrCapability({ spawn });
    expect(detection.available).toBe(false);
    expect(detection.python).toBeNull();
    expect(detection.engine).toBeNull();
    expect(detection.detail).toContain("not detected");
    expect(spawn).toHaveBeenCalledTimes(PYTHON_CANDIDATES.length * SPEECH_ENGINES.length);
  });

  it("probes a configured interpreter before the PATH candidates", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValueOnce(spawnResult({ success: true, code: 0, stdout: "1.2.1\n" }));
    const detection = await detectAsrCapability({
      spawn,
      env: { VIDEO_DIGEST_ASR_PYTHON: "/venv/bin/python" },
    });
    expect(spawn).toHaveBeenCalledTimes(1);
    expect(spawn.mock.calls[0][0]).toBe("/venv/bin/python");
    expect(detection.python).toBe("/venv/bin/python");
  });

  it("falls through to the PATH candidates when the configured interpreter fails", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValueOnce(spawnResult({ error: "ENOENT" }))
      .mockResolvedValueOnce(spawnResult({ success: true, code: 0, stdout: "1.1.0\n" }));
    const detection = await detectAsrCapability({
      spawn,
      env: { VIDEO_DIGEST_ASR_PYTHON: "/venv/bin/python" },
    });
    expect(spawn.mock.calls.map((call) => call[0])).toEqual(["/venv/bin/python", "python"]);
    expect(detection.python).toBe("python");
  });

  it("probes only the PATH candidates when the option is unset or blank", async () => {
    const spawn = vi.fn().mockResolvedValue(spawnResult({ error: "ENOENT" }));
    await detectAsrCapability({ spawn, env: { VIDEO_DIGEST_ASR_PYTHON: "  " } });
    expect(spawn.mock.calls.map((call) => call[0])).toEqual(["python", "python3", "py"]);
  });

  it("caches the detection per process", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValue(spawnResult({ success: true, code: 0, stdout: "1.1.0" }));
    const first = await detectAsrCapability({ spawn });
    const second = await detectAsrCapability({ spawn });
    expect(first.available).toBe(true);
    expect(second).toEqual(first);
    expect(spawn).toHaveBeenCalledTimes(1);
  });
});

describe("runAsrTranscription", () => {
  it("runs faster-whisper with the pinned model and batch size, without term hints", async () => {
    const payload = {
      model: FASTER_WHISPER_MODEL,
      language: "en",
      segments: [
        {
          start: 0,
          end: 2.5,
          text: " hello world ",
          words: [
            { start: 0, end: 1, word: " hello" },
            { start: 1, end: 2.5, word: " world" },
          ],
        },
      ],
    };
    const spawn = vi
      .fn()
      .mockResolvedValue(spawnResult({ success: true, code: 0, stdout: JSON.stringify(payload) }));

    const result = await runAsrTranscription({
      mediaPath: "/w/clip.mp4",
      python: "python",
      engine: fasterWhisper,
      termHints: ["Claude Code", "MySkills"],
      spawn,
    });

    const [command, args] = spawn.mock.calls[0];
    expect(command).toBe("python");
    expect(args).toContain("--media");
    expect(args).toContain("/w/clip.mp4");
    expect(args).toContain(FASTER_WHISPER_MODEL);
    expect(args).toContain(String(FASTER_WHISPER_BATCH_SIZE));
    expect(args.join(" ")).not.toContain("MySkills");
    expect(args[0]).toMatch(/faster_whisper_transcribe\.py$/);

    expect(result.success).toBe(true);
    expect(result.cues).toEqual([{ startSec: 0, endSec: 2.5, text: "hello world" }]);
    expect(result.words).toHaveLength(2);
    expect(result.language).toBe("en");
    expect(result.model).toBe(FASTER_WHISPER_MODEL);
  });

  it("passes term hints to VibeVoice and keeps its speaker numbers", async () => {
    const segments = [
      { start: 0, end: 1, text: "Who built it?", speaker: 0 },
      { start: 1, end: 2, text: "I did.", speaker: 1 },
      { start: 2, end: 3, text: "(crosstalk)" },
    ];
    const spawn = vi
      .fn()
      .mockResolvedValue(
        spawnResult({ success: true, code: 0, stdout: JSON.stringify({ segments }) }),
      );
    const run = (termHints) =>
      runAsrTranscription({
        mediaPath: "/w/clip.webm",
        python: "python",
        engine: vibeVoice,
        termHints,
        spawn,
      });

    const result = await run(["form·Z", "--odd"]);
    expect(spawn.mock.calls[0][1]).toContain("--terms=form·Z, --odd");
    expect(result.cues).toEqual([
      { startSec: 0, endSec: 1, text: "Who built it?", speaker: 0 },
      { startSec: 1, endSec: 2, text: "I did.", speaker: 1 },
      { startSec: 2, endSec: 3, text: "(crosstalk)" },
    ]);

    await run([]);
    expect(spawn.mock.calls[1][1].join(" ")).not.toContain("--terms");
  });

  it("surfaces a helper failure as an error result, never a throw", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValue(spawnResult({ stderr: "faster-whisper not importable: boom", code: 3 }));
    const result = await runAsrTranscription({
      mediaPath: "/w/clip.mp4",
      python: "python",
      engine: fasterWhisper,
      spawn,
    });
    expect(result.success).toBe(false);
    expect(result.error).toContain("not importable");
  });

  it("rejects malformed helper output", async () => {
    const spawn = vi
      .fn()
      .mockResolvedValue(spawnResult({ success: true, code: 0, stdout: "not json" }));
    const result = await runAsrTranscription({
      mediaPath: "/w/clip.mp4",
      python: "python",
      engine: fasterWhisper,
      spawn,
    });
    expect(result.success).toBe(false);
    expect(result.error).toContain("not valid JSON");
  });
});
