import type { ModelForkResult, On, ToolCallResult } from "claude-code";
import {
  type Engine,
  test as kitTest,
  type MockClock,
  mock,
  type TestBody,
  type TestOptions,
} from "claude-code/testing";

import { addItems, peerInitial, peerKey } from "./observer-peers.js";

const ON = { options: { observer_enabled: true, observer_step_check: true } };
export const test = (name: string, ...rest: [TestBody] | [TestOptions, TestBody]) =>
  rest.length === 1
    ? kitTest(name, ON, rest[0])
    : kitTest(name, { ...rest[0], options: { ...ON.options, ...rest[0].options } }, rest[1]);

export const SID = "sess-1";
export const DATA = "/data";
export const PROJECT = "/proj";
export const PEER = "sess-2";
export const SHARED = `${PROJECT}/src/x.ts`;
const TEAM_SCRIPT = "/plugin/lib/observer-team.mjs";
const liveFile = (sid: string) => `${DATA}/session-flow-observer/live-${sid}.jsonl`;
export const LIVE = liveFile(SID);
const LEDGERS = `${PROJECT}/.work/running-retros`;
const fileKey = (path: string) => path.replace(/^[A-Za-z]:/, "").replaceAll("\\", "/");
export const FINDING =
  "finding: Merged without reading the pr-verify verdict.\ncategory: verification\nrule: R6 merge only after the verdict (handoff Current rules)\nevidence: gh pr merge ran before monitor-poll --verdict";
export const IMPROVEMENT_FINDING =
  "finding: The flaky test failure was not raised.\ncategory: improvement\nrule: AGENTS.md: fix what you find in place\nevidence: the second run passed and nothing was said";
export const USAGE = {
  input_tokens: 10,
  output_tokens: 5,
  cache_read_input_tokens: 900,
  cache_creation_input_tokens: 0,
};
export const BAND = {
  plugin: "session-flow",
  component: "AbovePrompt",
  viewport: { columns: 120, rows: 40 },
  props: {
    hasSurvey: false,
    isCollapsed: false,
    isWorking: false,
    maxRows: 10,
    bodyColumns: 120,
    scroll: { offset: 0, bodyRows: 9 },
    view: {},
  },
} as const;
const TYPED = {
  origin: { kind: "composer" },
  presentation: { isFullscreen: false, columns: 120 },
} as const;

export type World = {
  sid: string;
  files: Record<string, string>;
  store: Record<string, unknown>;
  storeGate?: (key: string) => Promise<void> | undefined;
  forks: string[];
  replies: (() => Promise<ModelForkResult>)[];
  fills: string[];
  toasts: string[];
  rewrites: string[];
  clock: MockClock;
  runs: (readonly string[])[];
  gitCommonDir?: string;
  toplevel?: string;
  appends: string[];
  submits: string[];
  aborts: string[];
  registered: string[];
  appendDeny?: string;
  team?: object;
  offsets: number[];
  readError?: string;
  redactError?: string;
  toolUses?: { name: string; input: unknown }[];
  toolResult?: (e: {
    tool: string;
    file_path?: unknown;
    command?: unknown;
  }) => Promise<ToolCallResult<string> | undefined> | ToolCallResult<string> | undefined;
};

export const world = (on: On, env: Record<string, string> = {}, hasProcess = true) => {
  const w: World = {
    sid: SID,
    gitCommonDir: `${PROJECT}/.git`,
    files: {},
    store: {},
    forks: [],
    replies: [],
    fills: [],
    toasts: [],
    rewrites: [],
    clock: mock.clock(on, { now: 1_791_050_400_000 }),
    runs: [],
    appends: [],
    submits: [],
    aborts: [],
    registered: [],
    offsets: [],
  };
  const ran = (exitCode: number, stdout: string, stderr = "") => ({
    value: { exitCode, stdout, stderr, isStdoutTruncated: false, isStderrTruncated: false },
  });
  on("process.run", ($: unknown, e: { argv: readonly string[]; init?: { stdin?: string } }) => {
    if (!hasProcess) throw new Error("process.run is not available on this surface");
    if (e.argv[1] === TEAM_SCRIPT)
      return ran(0, JSON.stringify(w.team ?? { observer: {}, guidance: "", notes: [] }));
    w.runs.push(e.argv);
    if (e.argv[0] === "git" && e.argv.includes("--show-toplevel"))
      return w.toplevel ? ran(0, `${w.toplevel}\n`) : ran(128, "", "not a git repository");
    if (e.argv[0] === "git")
      return w.gitCommonDir ? ran(0, `${w.gitCommonDir}\n`) : ran(128, "", "not a git repository");
    if ((e.argv[2] as string).includes("rmSync")) return ran(0, "");
    const path = e.argv[3] as string;
    w.files[path] = (w.files[path] ?? "") + (e.init?.stdin ?? "");
    return ran(0, "");
  });
  on(
    "ui.toast",
    ($: unknown, e: { text: string }) => (w.toasts.push(e.text), { value: undefined }),
  );
  on(
    "command.register",
    ($: unknown, e: { name: string }) => (
      w.registered.push(e.name), { value: { command: e.name } }
    ),
  );
  on("command.run", () => ({ text: "beneath" }));
  mock.env(on, env);
  on("session.id", () => ({ value: w.sid }));
  on("process.hookEnv", () => ({
    value: { CLAUDE_PLUGIN_DATA: DATA, CLAUDE_PROJECT_DIR: PROJECT, CLAUDE_PLUGIN_ROOT: "/plugin" },
  }));
  on("fs.exists", ($: unknown, e: { path: string }) => {
    const path = fileKey(e.path);
    return { value: path in w.files || Object.keys(w.files).some((f) => f.startsWith(`${path}/`)) };
  });
  on("fs.read", ($: unknown, e: { path: string; offset?: number; length?: number }) => {
    const path = fileKey(e.path);
    if (!(path in w.files) || path === w.readError) throw new Error(`ENOENT: ${e.path}`);
    if (e.offset !== undefined) w.offsets.push(e.offset);
    const from = e.offset ?? 0;
    return {
      value: new TextDecoder().decode(
        new TextEncoder()
          .encode(w.files[path]!)
          .slice(from, e.length === undefined ? undefined : from + e.length),
      ),
    };
  });
  on("fs.stat", ($: unknown, e: { path: string }) => {
    const file = w.files[fileKey(e.path)];
    if (file === undefined) throw new Error(`ENOENT: ${e.path}`);
    return {
      value: {
        kind: "file",
        size: new TextEncoder().encode(file).length,
        mtimeMs: 1_791_050_400_000,
        isLink: false,
      },
    };
  });
  on("fs.write", ($: unknown, e: { path: string; text: string }) => {
    const path = fileKey(e.path);
    if (path in w.files) w.rewrites.push(path);
    w.files[path] = e.text;
    return { value: undefined };
  });
  on("fs.list", ($: unknown, e: { path: string }) => {
    const prefix = `${fileKey(e.path)}/`;
    return {
      value: Object.keys(w.files)
        .filter((f) => f.startsWith(prefix) && !f.slice(prefix.length).includes("/"))
        .map((f) => ({
          name: f.slice(prefix.length),
          kind: "file",
          size: 0,
          mtimeMs: 1_791_050_400_000,
          isLink: false,
        })),
    };
  });
  on("store.get", ($: unknown, e: { key: string }) => {
    const gate = w.storeGate?.(e.key);
    return gate === undefined
      ? { value: w.store[e.key] }
      : gate.then(() => ({ value: w.store[e.key] }));
  });
  on("store.set", ($: unknown, e: { key: string; value: unknown }) => {
    w.store[e.key] = e.value;
    return { value: undefined };
  });
  on(
    "store.delete",
    ($: unknown, e: { key: string }) => (delete w.store[e.key], { value: undefined }),
  );
  on("store.keys", () => ({ value: Object.keys(w.store) }));
  on("model.fork", async ($: unknown, e: { prompt: string }) => {
    w.forks.push(e.prompt);
    const reply = w.replies.shift();
    return {
      value: reply ? await reply() : { isAnswered: true, text: "finding: none", usage: USAGE },
    };
  });
  on(
    "prompt.fill",
    ($: unknown, e: { text: string }) => (
      w.fills.push(e.text), { isFilled: true, text: e.text, cursor: e.text.length }
    ),
  );
  on("session.redact", ($: unknown, e: { text: string }) => {
    if (w.redactError !== undefined && e.text.includes(w.redactError))
      throw new Error("redact failed");
    return { value: e.text.replace(/sk-[a-z0-9]+/g, "<REDACTED: API key>") };
  });
  on("ui.invalidate", () => ({ value: undefined }));
  on("session.start", () => ({ cwd: PROJECT }));
  on("session.end", (_, e) => ({ sessionId: e.sessionId }));
  on("turn.start", ($: unknown, e: { turnId: string }) => ({ turnId: e.turnId }));
  on("turn.complete", () => ({ text: "done" }));
  on(
    "tool.call",
    async (_, e) => (await w.toolResult?.(e)) ?? { result: { stdout: "ok" }, text: "ok" },
  );
  on("prompt.submit", ($: unknown, e: { text: string; origin?: { kind: string } }) => {
    if (e.origin?.kind === "plugin") w.submits.push(e.text);
    return { text: e.text };
  });
  on(
    "turn.abort",
    ($: unknown, e: { turnId: string }) => (w.aborts.push(e.turnId), { value: undefined }),
  );
  on("session.append", (_, e, next) => {
    if (w.appendDeny !== undefined) return { deny: w.appendDeny };
    const first = e.message.content[0];
    w.appends.push(
      first !== undefined && "text" in first && typeof first.text === "string" ? first.text : "",
    );
    return next(e);
  });
  on("turn.step", async function* ($: unknown, e: { turnId: string; index: number }) {
    yield* [];
    return {
      turnId: e.turnId,
      index: e.index,
      answer: "ok",
      toolUses: w.toolUses ?? [],
      stopReason: "end_turn",
      usage: null,
    };
  });
  on("ui.render", () => ({ type: "Text", props: {}, children: ["beneath"] }));
  return w;
};

declare function setTimeout(fn: () => void, ms: number): unknown;
export const settle = () => new Promise<void>((r) => setTimeout(r, 0));
export const start = ($: Engine, isInteractive = true) =>
  $.session.start({ cwd: PROJECT, surface: isInteractive ? "terminal" : null, isInteractive });
export const turn = ($: Engine, turnId: string) => $.turn.start({ turnId, text: "go" });
export const step = async ($: Engine, turnId: string, index: number, agentId?: string) => {
  for await (const c of $.turn.step({
    turnId,
    index,
    model: "m",
    messageCount: 1,
    ...(agentId ? { agentId } : {}),
  }))
    void c;
  await settle();
};
export const steps = async ($: Engine, turnId: string, upTo: number) => {
  for (let i = 0; i <= upTo; i++) await step($, turnId, i);
};
export const startAndStep = async ($: Engine, upTo: number) => {
  await start($);
  await turn($, "t1");
  await steps($, "t1", upTo);
};
export const complete = async ($: Engine, turnId: string, extra: object = {}) => {
  await $.turn.complete({
    turnId,
    answer: "done",
    durationMs: 1,
    isAborted: false,
    reason: "answer",
    ...extra,
  });
  await settle();
};
export const bash = ($: Engine) => $.tool.call({ tool: "Bash", command: "true" });
export const person = ($: Engine) =>
  $.prompt.submit({ text: "next", wait: false, origin: { kind: "composer" } });
export const live = (w: World, sid = SID) =>
  (w.files[liveFile(sid)] ?? "")
    .trim()
    .split("\n")
    .filter(Boolean)
    .map((l) => JSON.parse(l));
export const ledgerFiles = (w: World) =>
  Object.keys(w.files).filter(
    (f) => f.startsWith(`${LEDGERS}/`) || f.startsWith(`${DATA}/artifacts/running-retros/`),
  );
export const ledgerOf = (w: World) => {
  const [ledger] = ledgerFiles(w).filter((f) => f.endsWith(".md"));
  if (ledger === undefined) throw new Error("no running-retro ledger was written");
  return ledger;
};
export const pressBand = async ($: Engine, key: string) => {
  const ui = await $.ui.mount({ ...BAND, surface: "terminal" });
  await ui.press({ key });
  await ui.unmount();
};
export const observerCommand = ($: Engine, args: string) =>
  $.command.run({ command: "observer", args, ...TYPED });
export const endSession = ($: Engine, reason: "clear" | "resume" | "prompt_input_exit") =>
  $.session.end({ reason, sessionId: SID, resume: { id: SID } });
export const peerRecord = (w: World, path = SHARED) => {
  w.store[peerKey(PEER)] = addItems(
    peerInitial(PEER, PROJECT, "/wt-2", w.clock.now()),
    [{ kind: "file", value: path }],
    w.clock.now(),
  );
};
type Found = { text: string; props: Record<string, unknown> };
export const leaf = async (
  ui: { findAll: (q: { type: string; text: string }) => Promise<Found[]> },
  text: string,
) => (await ui.findAll({ type: "Text", text })).find((t) => t.text === text);
export const answer = (text: string) => async (): Promise<ModelForkResult> => ({
  isAnswered: true,
  text,
  usage: USAGE,
});
export const heldReply = (w: World) => {
  let release = (_: ModelForkResult) => {};
  w.replies.push(() => new Promise((r) => (release = r)));
  return (text: string) => release({ isAnswered: true, text, usage: USAGE });
};
