import type { On, ProcessSpawnChunk, ProcessSpawnResult } from "claude-code";
import { type Engine, type MockClock, mock } from "claude-code/testing";

import { STORE_KEY } from "./saved.js";

export { STORE_KEY };

export const fixturePath = (path: string) => path.replace(/^[A-Za-z]:/, "").replaceAll("\\", "/");

export function inWindow(x: number, y: number, aspect: number): { x: number; y: number } {
  const width = Math.min(1600, 1000 * aspect);
  const height = Math.min(1000, 1600 / aspect);
  return { x: (x - 800) / width + 0.5, y: (y - 500) / height + 0.5 };
}

export const BACKDROP = {
  plugin: "themes",
  surface: "desktop",
  component: "Backdrop",
  props: { scene: "bedroom", plugin: "themes", glass: false },
} as const;

export const EVENING = new Date(2026, 10, 19, 20, 0, 0).getTime();

export const QUIET = { time: "dusk", weather: "clear", hall: false, signal: false } as const;

export type Room = {
  clock: MockClock;
  store: Map<string, unknown>;
  run: (args: string) => Promise<string>;
  values: () => Promise<Record<string, number> | undefined>;
  source: () => Promise<string | undefined>;
  toasts: string[];
  themes: string[];
  events: () => string[];
  writes: string[];
  unmount: () => Promise<void>;
};

export async function startRoom(
  $: Engine,
  on: On,
  options: { saved?: unknown; now?: number; hold?: boolean; fakes?: boolean; early?: boolean } = {},
): Promise<Room> {
  const clock = mock.clock(on, { now: options.now ?? EVENING });
  const store = new Map<string, unknown>(
    options.saved === undefined ? [] : [[STORE_KEY, options.saved]],
  );
  on("store.get", (_, e) => ({ value: store.get(e.key) }));
  on("store.set", (_, e) => {
    store.set(e.key, JSON.parse(JSON.stringify(e.value)));
    return { value: undefined };
  });
  on("store.delete", (_, e) => {
    store.delete(e.key);
    return { value: undefined };
  });
  on("store.keys", () => ({ value: [...store.keys()] }));
  const toasts: string[] = [];
  on("command.register", () => ({ value: { command: "bedroom" } }));
  const themes: string[] = [];
  on("theme.set", (_, e) => {
    themes.push(
      `set ${e.backdrop !== undefined && "scene" in e.backdrop ? e.backdrop.scene : "none"}`,
    );
    return { value: { isDrawn: true, requestId: "backdrop" } };
  });
  on("theme.clear", () => {
    themes.push("clear");
    return { value: { isDrawn: false, reason: "cleared" } };
  });
  const writes: string[] = [];
  on("fs.write", (_, e) => {
    writes.push(e.path);
    return { value: undefined };
  });
  const log: string[] = [];
  on("ui.log", (_, e) => {
    log.push(String(e.text));
    return { value: undefined };
  });
  on("ui.toast", (_, e) => {
    toasts.push(String(e.text));
    return { value: undefined };
  });
  on("ui.place", (_, e) => ({ value: { isPlaced: true, requestId: e.id } }));
  if (options.fakes ?? true) {
    on("session.usage", () => ({
      value: {
        startedAt: clock.now(),
        context: { window: 200_000, tokens: 20_000, percent: 10 },
        rateLimits: [],
      },
    }));
    on("process.run", () => ({
      value: {
        exitCode: 0,
        stdout: "",
        stderr: "",
        isStdoutTruncated: false,
        isStderrTruncated: false,
      },
    }));
    on("audio.play", () => ({ value: undefined }));
    on("process.spawn", async function* (): AsyncGenerator<
      ProcessSpawnChunk,
      { value: ProcessSpawnResult }
    > {
      yield* [];
      return { value: { code: 0, signal: null } };
    });
    on("process.open", () => ({ value: {} }));
    on("process.send", () => ({ value: undefined }));
    on("process.read", () => ({ value: { exit: { code: 0, signal: null } } }));
    on("process.close", () => ({ value: undefined }));
  }
  on("session.start", (_, e) => ({ cwd: e.cwd }));
  const first = options.early ? await $.ui.mount({ ...BACKDROP }) : undefined;
  await $.session.start({ cwd: "/", surface: "desktop", isInteractive: true });
  const ui = first ?? (await $.ui.mount({ ...BACKDROP }));
  if (options.hold ?? true) await clock.advance(7300);
  return {
    clock,
    store,
    toasts,
    themes,
    writes,
    events: () => [...log],
    run: async (args) => {
      const reply = await $.command.run({
        command: "bedroom",
        args,
        origin: { kind: "composer" } as never,
        presentation: {} as never,
      });
      return String((reply as { text?: unknown }).text ?? "");
    },
    values: async () =>
      (await ui.find({ type: "Shader" }))?.props.values as Record<string, number> | undefined,
    source: async () => (await ui.find({ type: "Svg" }))?.props.source as string | undefined,
    unmount: () => ui.unmount(),
  };
}

export function changed(
  a: Record<string, number> | undefined,
  b: Record<string, number> | undefined,
): string[] {
  const names = new Set([...Object.keys(a ?? {}), ...Object.keys(b ?? {})]);
  return [...names].filter((name) => a?.[name] !== b?.[name]);
}
