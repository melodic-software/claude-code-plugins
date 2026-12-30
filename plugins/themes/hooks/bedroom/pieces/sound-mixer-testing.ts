import type { On } from "claude-code";
import { expect, type MockClock } from "claude-code/testing";

import { closeMixer, type FakeMixer, isMixerTool, readMixer, runLines } from "./sound-testing.js";

declare function setTimeout(fn: () => void, ms: number): unknown;

export function mixerHost(on: On): { mixers: FakeMixer[]; useClock: (clock: MockClock) => void } {
  const mixers: FakeMixer[] = [];
  const unassigned: FakeMixer[] = [];
  const byToken = new Map<unknown, FakeMixer>();
  const mixerFor = (token: unknown): FakeMixer => {
    let m = byToken.get(token);
    if (m === undefined) {
      m = unassigned.shift()!;
      byToken.set(token, m);
    }
    return m;
  };
  on("session.usage", () => ({
    value: {
      startedAt: 0,
      context: { window: 200_000, tokens: 20_000, percent: 10 },
      rateLimits: [],
    },
  }));
  on("session.info", () => ({ value: { platform: "wsl", isHosted: false } as never }));
  on("env.get", (_, e) => ({ value: e.name === "PATH" ? "/win:/usr/bin" : undefined }));
  on("fs.exists", (_, e) => ({ value: isMixerTool(String(e.path)) }));
  on("process.run", () => ({
    value: {
      exitCode: 0,
      stdout: "W:\\room\\sounds\\bedroom\n",
      stderr: "",
      isStdoutTruncated: false,
      isStderrTruncated: false,
    },
  }));
  on("audio.play", () => ({ value: undefined }));
  let clockNow = (): number => 0;
  on("process.open", (_, e) => {
    const m: FakeMixer = { ran: [], outbox: [], ended: false, last: 0 };
    if (e.argv[0] === "powershell.exe") {
      mixers.push(m);
      unassigned.push(m);
      expect(e.argv.slice(0, 4)).toEqual([
        "powershell.exe",
        "-NoProfile",
        "-NonInteractive",
        "-EncodedCommand",
      ]);
      expect(e.argv.some((word) => word.includes("$") || word.includes("MediaPlayer"))).toBe(false);
    }
    return { value: {} };
  });
  on("process.send", (_, e) => {
    runLines(mixerFor(e.token), e.text, clockNow());
    return { value: undefined };
  });
  on("process.read", async (_, e) => ({
    value: await readMixer(
      mixerFor(e.token),
      () => clockNow(),
      (wake) => void setTimeout(wake, 20),
    ),
  }));
  on("process.close", (_, e) => {
    closeMixer(mixerFor(e.token), clockNow());
    return { value: undefined };
  });
  return {
    mixers,
    useClock: (clock) => {
      clockNow = () => clock.now();
    },
  };
}
