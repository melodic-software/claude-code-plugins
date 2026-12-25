import {
  cap,
  type Finding,
  type Fix,
  isKnown,
  localClock,
  type Route,
  ruleKey,
} from "./observer-live.js";
import { words } from "./observer-peers.js";

export type HarnessOptions = {
  harnessCheck: boolean;
  hookP95Ms: number;
  hookMinRuns: number;
  cacheMissTokens: number;
  toolSlowMs: number;
  toolRepeat: number;
  loopRepeat: number;
  contextPercents: readonly number[];
  rateLimitPercent: number;
};

export type Platform = "macos" | "windows" | "wsl" | "linux" | "unknown";
export type Where = { repo: string; platform: Platform };

export type HarnessCheck =
  | "hook-latency"
  | "cache-miss"
  | "slow-tool"
  | "loop"
  | "context"
  | "rate-limit"
  | "codify"
  | "collision";

export const DEDUPE: Readonly<Record<HarnessCheck, "session" | "machine">> = {
  "hook-latency": "machine",
  "cache-miss": "machine",
  "slow-tool": "machine",
  loop: "session",
  context: "session",
  "rate-limit": "session",
  codify: "machine",
  collision: "session",
};

type Usage = {
  cache_read_input_tokens?: number;
  cache_creation_input_tokens?: number;
  ephemeral_1h_input_tokens?: number;
  model?: string;
};
export type RateLimit = { kind: string; percentUsed: number; resetsAt?: string };
export type ContextZone = {
  zone: string;
  rank: number;
  used_percentage: number | null;
  basis_source?: string;
  bands?: { moderate_max_used_percentage?: number };
};

export const HEAVY_EDGE = 75;

export type HarnessState = {
  hooks: readonly string[];
  slow: Readonly<Record<string, number>>;
  tools: readonly string[];
  zone: number;
  heavy: boolean;
  rates: Readonly<Record<string, string>>;
  context?: number;
  turnStartedAt?: number;
  stepAt?: number;
  turnGap: number;
  lastTurnEndedAt?: number;
  ttlMinutes: number;
  model?: string;
  compacted: boolean;
  account?: string;
  accountSwitched: boolean;
  turnContext?: number;
  pending?: { usage: Usage; idleMinutes?: number; from?: number };
  turns: number;
  misses: readonly string[];
  fails: Readonly<Record<string, { error: string; n: number }>>;
  loops: readonly string[];
};

export const harnessInitial = (): HarnessState => ({
  hooks: [],
  slow: {},
  tools: [],
  zone: 0,
  heavy: false,
  rates: {},
  ttlMinutes: 5,
  compacted: false,
  accountSwitched: false,
  turnGap: 0,
  turns: 0,
  misses: [],
  fails: {},
  loops: [],
});

type MarkRow = {
  harness?: unknown;
  zone?: unknown;
  heavy?: unknown;
  window?: unknown;
  resetsAt?: unknown;
  cause?: unknown;
  finding?: unknown;
};

export const harnessResume = (rows: readonly object[]): HarnessState => {
  const s = harnessInitial();
  const rates: Record<string, string> = {};
  const misses: string[] = [];
  for (const r of rows as readonly MarkRow[]) {
    if (r.harness === "context" && typeof r.zone === "number") s.zone = r.zone;
    if (r.harness === "context" && typeof r.heavy === "boolean") s.heavy = r.heavy;
    if (
      r.harness === "rate-limit" &&
      typeof r.window === "string" &&
      typeof r.resetsAt === "string"
    )
      rates[r.window] = r.resetsAt;
    if (
      r.harness === "cache-miss" &&
      Object.is(r.finding, true) &&
      typeof r.cause === "string" &&
      !misses.includes(r.cause)
    )
      misses.push(r.cause);
  }
  return { ...s, rates, misses };
};

export type HarnessEvent =
  | { kind: "hook-runs"; runs: readonly HookRun[] }
  | { kind: "turn-started"; at: number }
  | { kind: "step"; at: number }
  | { kind: "turn-completed"; at: number; usage?: Usage }
  | { kind: "compacted" }
  | { kind: "account"; id?: string }
  | { kind: "tool-ran"; key: string; ms: number; error?: string }
  | { kind: "measured"; tokens?: number; context?: ContextZone; rateLimits: readonly RateLimit[] };

export type HarnessFinding = { check: HarnessCheck; finding: Finding };
export type HarnessResult = { state: HarnessState; findings: HarnessFinding[]; rows: object[] };

export const p95 = (values: readonly number[]) => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.max(0, Math.ceil(sorted.length * 0.95) - 1)] ?? 0;
};

const safe = (text: string) => text.replace(/["'`$\\‘-‟]/g, "");
const slug = (text: string) => {
  const name = text
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");
  if (name.length <= 40) return name;
  const cut = name.slice(0, 40);
  if (name[40] === "-") return cut;
  const at = cut.lastIndexOf("-");
  return at > 0 ? cut.slice(0, at) : cut;
};
const clip = (text: string, max: number) => {
  if (text.length <= max) return text;
  const cut = text.slice(0, max - 1);
  if (text[max - 1] === " ") return `${cut.trimEnd()}…`;
  const at = cut.lastIndexOf(" ");
  return `${(at > 0 ? cut.slice(0, at) : cut).trimEnd()}…`;
};

export const sessionCommand = (where: Where, name: string, prompt: string) => {
  const repo = where.repo.replace(/'/g, where.platform === "windows" ? "''" : `'\\''`);
  const run = `claude -n ${slug(name)} "${safe(prompt)}"`;
  return where.platform === "windows" ? `Set-Location '${repo}'; ${run}` : `cd '${repo}' && ${run}`;
};

const here = (how: string): Fix => ({ route: "here", how });
const session = (where: Where, name: string, how: string, prompt: string): Fix => ({
  route: "session",
  how,
  command: sessionCommand(where, name, prompt),
});
const finding = (
  check: HarnessCheck,
  text: string,
  rule: string,
  evidence: string,
  fix: Fix,
  urgency?: Route,
): HarnessFinding => ({
  check,
  finding: {
    finding: text,
    category: "harness",
    rule,
    evidence,
    fix,
    ...(urgency ? { urgency } : {}),
  },
});

export const commandKey = (tool: string, command?: string) => {
  if (tool !== "Bash" || command === undefined) return tool;
  return `Bash: ${words(command).slice(0, 2).join(" ")}`.trim();
};

const hookRuns = (
  s: HarnessState,
  e: Extract<HarnessEvent, { kind: "hook-runs" }>,
  o: HarnessOptions,
  where: Where,
): HarnessResult => {
  const byHook = new Map<string, number[]>();
  for (const r of e.runs) {
    const ms = byHook.get(r.hook);
    if (ms) ms.push(r.ms);
    else byHook.set(r.hook, [r.ms]);
  }
  const findings: HarnessFinding[] = [];
  const hooks = [...s.hooks];
  for (const [hook, ms] of byHook) {
    if (hooks.includes(hook) || ms.length < o.hookMinRuns) continue;
    const p = p95(ms);
    if (p <= o.hookP95Ms) continue;
    hooks.push(hook);
    findings.push(
      finding(
        "hook-latency",
        `Hook ${hook} is slow: its p95 latency is over the ${o.hookP95Ms} ms budget.`,
        `A hook's p95 latency stays at or under ${o.hookP95Ms} ms (setting: observer_hook_p95_ms)`,
        `${hook}: p95 ${p} ms, max ${Math.max(...ms)} ms, ${ms.length} runs`,
        session(
          where,
          `hook-${hook}`,
          "profile and speed up the hook in a dedicated session",
          `Hook ${hook} ran with p95 ${p} ms over ${ms.length} runs. Find where it is defined, profile it, and bring its p95 under ${o.hookP95Ms} ms without weakening what it checks.`,
        ),
        "band",
      ),
    );
  }
  return {
    state: { ...s, hooks },
    findings,
    rows: findings.map((f) => ({ harness: f.check, subject: f.finding.evidence })),
  };
};

const missCause = (s: HarnessState, usage: Usage, idleMinutes: number | undefined) => {
  if (s.compacted) return "compaction";
  if (idleMinutes !== undefined && idleMinutes > s.ttlMinutes) return "idle";
  if (s.accountSwitched) return "account-switch";
  if (s.model !== undefined && usage.model !== undefined && usage.model !== s.model)
    return "model-switch";
  return "prefix-change";
};

const MUTED: readonly string[] = ["compaction", "idle", "account-switch"];

const settle = (
  s: HarnessState,
  tokens: number | undefined,
  o: HarnessOptions,
  where: Where,
): HarnessResult => {
  const p = s.pending;
  if (p === undefined || tokens === undefined)
    return { state: { ...s, context: tokens ?? s.context }, findings: [], rows: [] };
  const next: HarnessState = {
    ...s,
    pending: undefined,
    compacted: false,
    accountSwitched: false,
    context: tokens,
    turns: s.turns + 1,
  };
  const usage = p.usage;
  next.model = usage.model ?? s.model;
  next.ttlMinutes = (usage.ephemeral_1h_input_tokens ?? 0) > 0 ? 60 : s.ttlMinutes;
  const written = usage.cache_creation_input_tokens ?? 0;
  const growth = p.from !== undefined ? Math.max(0, tokens - p.from) : written;
  const rewritten = written - growth;
  if (s.turns === 0 || rewritten < o.cacheMissTokens)
    return { state: next, findings: [], rows: [] };
  const cause = missCause(s, usage, p.idleMinutes);
  const row = { harness: "cache-miss", cause, rewritten, written };
  if (MUTED.includes(cause) || s.misses.includes(cause))
    return { state: next, findings: [], rows: [row] };
  next.misses = [...s.misses, cause];
  const rule = `A turn rewrites under ${o.cacheMissTokens} tokens of cached prompt it could have read (setting: observer_cache_miss_tokens)`;
  const evidence = `${rewritten} tokens rewritten (${written} written, context grew ${growth})`;
  const f =
    cause === "model-switch"
      ? finding(
          "cache-miss",
          `The prompt cache was rewritten because the model changed from ${s.model} to ${usage.model}.`,
          rule,
          evidence,
          here(
            "stay on one model for the rest of the session; each switch rewrites the whole cache",
          ),
          "band",
        )
      : finding(
          "cache-miss",
          "The prompt cache was rewritten mid-session without a break, compaction or model switch.",
          rule,
          evidence,
          session(
            where,
            "cache-miss",
            "find what changed the prompt prefix in a dedicated session",
            `A Claude Code session in this repository rewrote ${rewritten} tokens of cached prompt mid-session with no idle gap, compaction or model switch. Find what changed the prompt prefix (an instruction file, a plugin, MCP server or tool set, a hook that edits context) and stop it changing mid-session. /session-flow:audit-sessions and /harness-ops:audit-performance can help.`,
          ),
          "band",
        );
  return { state: next, findings: [f], rows: [{ ...row, finding: true }] };
};

const edgeOf = (c: ContextZone) => {
  const edge = c.bands?.moderate_max_used_percentage;
  return typeof edge === "number" && Number.isFinite(edge) ? edge : HEAVY_EDGE;
};

const windowName = (kind: string) => {
  const name = kind.replace(/^([a-z]+)_(hour|day|week|month)(?=_|$)/, "$1-$2").replace(/_/g, " ");
  return name.charAt(0).toUpperCase() + name.slice(1);
};

const resetTime = (at: string) => {
  const ms = Date.parse(at);
  return Number.isNaN(ms) ? at : localClock(ms);
};

const measured = (
  s: HarnessState,
  e: Extract<HarnessEvent, { kind: "measured" }>,
  o: HarnessOptions,
  where: Where,
): HarnessResult => {
  const r = settle(s, e.tokens, o, where);
  let state = r.state;
  const findings = [...r.findings];
  const rows = [...r.rows];
  const c = e.context;
  const zoneMode = o.contextPercents.length === 0;
  const pct = c?.used_percentage ?? undefined;
  const level =
    c === undefined
      ? undefined
      : zoneMode
        ? c.rank
        : pct === undefined
          ? undefined
          : o.contextPercents.filter((t) => pct >= t).length;
  if (c !== undefined && level !== undefined) {
    const edge = edgeOf(c);
    const heavy = pct === undefined ? s.heavy : pct >= edge;
    const append = heavy && !s.heavy;
    const of = c.basis_source === "auto_compact" ? "the auto-compact window" : "the full window";
    const at = pct === undefined ? `an unknown share of ${of}` : `${pct}% of ${of}`;
    const rise = level > s.zone;
    if (rise || append) {
      const found = finding(
        "context",
        !rise
          ? `Context use reached ${edge}%: it is at ${at}.`
          : zoneMode
            ? `Context reached the ${c.zone} zone: ${at}.`
            : `Context use crossed ${o.contextPercents[level - 1]}%: it is at ${at}.`,
        !rise
          ? `Context use at or past ${edge}%, where context-usage's heavy zone starts, is reported once each time it gets there`
          : zoneMode
            ? "Each rise of the context zone context-usage publishes is reported while no percent list is set (setting: observer_context_percents)"
            : `Each crossing of ${o.contextPercents.join(", ")}% context use is reported (setting: observer_context_percents)`,
        `${e.tokens ?? "unknown"} tokens, ${at}${zoneMode ? `, ${c.zone} zone` : ""}`,
        here(
          "make sure every decision and pending question is in a durable file (nothing to do if they already are); at the next natural break, /session-flow:workflow says whether to compact, clear or hand off",
        ),
        append ? "next" : "band",
      );
      findings.push(
        append && c.basis_source === "auto_compact"
          ? { ...found, finding: { ...found.finding, autoCompact: true } }
          : found,
      );
      rows.push({
        harness: "context",
        subject: found.finding.evidence,
        zone: level,
        ...(append ? { heavy: true } : heavy || pct === undefined ? {} : { heavy: false }),
      });
    } else if (s.heavy && !heavy)
      rows.push({ harness: "context", zone: level, heavy: false, finding: false });
    state = { ...state, zone: level, heavy };
  }
  const rates = { ...state.rates };
  for (const w of e.rateLimits) {
    const mark = w.resetsAt ?? "unknown";
    if (w.percentUsed < o.rateLimitPercent || rates[w.kind] === mark) continue;
    rates[w.kind] = mark;
    findings.push(
      finding(
        "rate-limit",
        `${windowName(w.kind)} usage limit ${w.percentUsed}% used${w.resetsAt ? `; resets ${resetTime(w.resetsAt)}` : ""}`,
        `A usage limit at or past ${o.rateLimitPercent}% used is reported once per reset (setting: observer_rate_limit_percent)`,
        `${w.kind}: ${w.percentUsed}% used${w.resetsAt ? `, resets ${w.resetsAt}` : ""}`,
        here(
          "no action needed now: keep working; if the limit is reached, requests fail until the reset shown, and the person decides whether to wait",
        ),
        "band",
      ),
    );
    rows.push({
      harness: "rate-limit",
      subject: findings.at(-1)!.finding.evidence,
      window: w.kind,
      resetsAt: mark,
    });
  }
  state = { ...state, rates };
  return { state, findings, rows };
};

export const errorKey = (text: string) =>
  text
    .split(/\r?\n/)
    .map((l) => l.trim().replace(/\d+/g, "#"))
    .filter((l) => l !== "")
    .join("\n")
    .slice(0, 4000);

const errorLine = (error: string) =>
  cap(error.split("\n").find((l) => !/^exit code #$/i.test(l)) ?? error.split("\n")[0] ?? "", 160);

const loop = (
  s: HarnessState,
  e: Extract<HarnessEvent, { kind: "tool-ran" }>,
  o: HarnessOptions,
): HarnessResult => {
  if (e.error === undefined) {
    const fails = Object.fromEntries(Object.entries(s.fails).filter(([k]) => k !== e.key));
    return { state: { ...s, fails }, findings: [], rows: [] };
  }
  const last = s.fails[e.key];
  const n = last?.error === e.error ? last.n + 1 : 1;
  const state = { ...s, fails: { ...s.fails, [e.key]: { error: e.error, n } } };
  const id = `${e.key}\n${e.error}`;
  if (o.loopRepeat < 1 || n < o.loopRepeat || s.loops.includes(id))
    return { state, findings: [], rows: [] };
  const f = finding(
    "loop",
    `${e.key} failed ${n} times in a row with the same error: ${clip(errorLine(e.error), 80) || "no error text"}`,
    `A tool call that fails the same way ${o.loopRepeat} times in a row is a loop; change the approach instead of retrying (setting: observer_loop_repeat)`,
    `${n} failures: ${errorLine(e.error) || "no error text"}`,
    here(
      "stop retrying: read the error, then change the command or the approach, or report what blocks it",
    ),
    "band",
  );
  return {
    state: { ...state, loops: [...s.loops, id] },
    findings: [f],
    rows: [{ harness: "loop", subject: e.key }],
  };
};

const slowTool = (
  s: HarnessState,
  e: Extract<HarnessEvent, { kind: "tool-ran" }>,
  o: HarnessOptions,
): HarnessResult => {
  const none = { state: s, findings: [], rows: [] };
  if (e.ms < o.toolSlowMs || s.tools.includes(e.key)) return none;
  const n = (s.slow[e.key] ?? 0) + 1;
  const state = { ...s, slow: { ...s.slow, [e.key]: n } };
  if (n < o.toolRepeat) return { ...none, state };
  const f = finding(
    "slow-tool",
    `${e.key} has run slowly ${n} times this session.`,
    `A tool call that runs over ${o.toolSlowMs / 1000} s ${o.toolRepeat} times in a session is worth narrowing (settings: observer_tool_slow_seconds, observer_tool_repeat)`,
    `${n} calls over ${o.toolSlowMs / 1000} s, the last ${Math.round(e.ms / 1000)} s`,
    here(
      "narrow what it runs (one test file, one package), reuse its last output, or run it in the background",
    ),
    "band",
  );
  return {
    state: { ...state, tools: [...s.tools, e.key] },
    findings: [f],
    rows: [{ harness: "slow-tool", subject: e.key }],
  };
};

const toolRan = (
  s: HarnessState,
  e: Extract<HarnessEvent, { kind: "tool-ran" }>,
  o: HarnessOptions,
): HarnessResult => {
  const a = loop(s, e, o);
  const b = slowTool(a.state, e, o);
  return { state: b.state, findings: [...a.findings, ...b.findings], rows: [...a.rows, ...b.rows] };
};

export const harness = (
  s: HarnessState,
  e: HarnessEvent,
  o: HarnessOptions,
  where: Where,
): HarnessResult => {
  const none = (state: HarnessState = s): HarnessResult => ({ state, findings: [], rows: [] });
  if (!o.harnessCheck) return none();
  switch (e.kind) {
    case "hook-runs":
      return hookRuns(s, e, o, where);
    case "turn-started":
      return none({ ...s, turnStartedAt: e.at, stepAt: e.at, turnGap: 0, turnContext: s.context });
    case "step":
      return none({
        ...s,
        stepAt: e.at,
        turnGap: s.stepAt === undefined ? s.turnGap : Math.max(s.turnGap, e.at - s.stepAt),
      });
    case "turn-completed": {
      const between =
        s.lastTurnEndedAt !== undefined && s.turnStartedAt !== undefined
          ? s.turnStartedAt - s.lastTurnEndedAt
          : undefined;
      const idleMinutes =
        between === undefined && s.turnGap === 0
          ? undefined
          : Math.max(between ?? 0, s.turnGap) / 60_000;
      return none({
        ...s,
        lastTurnEndedAt: e.at,
        pending: e.usage ? { usage: e.usage, idleMinutes, from: s.turnContext } : s.pending,
      });
    }
    case "compacted":
      return none({ ...s, compacted: true });
    case "account":
      return none(
        e.id === undefined || e.id === s.account
          ? s
          : { ...s, account: e.id, accountSwitched: s.accountSwitched || s.account !== undefined },
      );
    case "tool-ran":
      return toolRan(s, e, o);
    case "measured":
      return measured(s, e, o, where);
  }
};

export type RuleRow = { sid: string; outcome?: string; rule?: string; ruleKey?: string };
export type CodifyRule = { rule: string; key: string; source?: string };

const KEY = /^[sr]:[0-9a-f]{8}$/;

export const isCodified = (done: readonly string[], key: string, rule: string) =>
  done.includes(key) ||
  isKnown(
    rule,
    done.filter((d) => !KEY.test(d)),
  );

const keyOfRow = (r: RuleRow) =>
  r.ruleKey ?? (r.rule === undefined ? undefined : ruleKey({ rule: r.rule }));

export const codify = (
  rows: readonly RuleRow[],
  { rule, key, source }: CodifyRule,
  threshold: number,
  where: Where,
): HarnessFinding | undefined => {
  if (threshold < 1) return undefined;
  const hits = rows.filter((r) => r.outcome === "shown" && keyOfRow(r) === key);
  const sessions = new Set(hits.map((r) => r.sid)).size;
  if (hits.length < threshold || sessions < 2) return undefined;
  const written = source === undefined || source === "conversation" ? undefined : source;
  return finding(
    "codify",
    `A rule was broken in ${hits.length} observer findings across ${sessions} sessions: ${clip(rule, 100)}`,
    `A rule the observer reports ${threshold} or more times across sessions is turned into a check (setting: observer_codify_threshold).`,
    `${hits.length} findings in ${sessions} sessions cite: ${rule}`,
    session(
      where,
      `codify-${written ?? rule}`,
      "codify it into a check in a dedicated session",
      `/corrections:codify ${rule}${written === undefined ? "" : ` (written in ${written})`}`,
    ),
  );
};

export const accountFrom = (text: string) => {
  let id: string | undefined;
  for (const line of text.split("\n")) {
    if (!line.includes("credential_org")) continue;
    try {
      const e = JSON.parse(line) as {
        isSidechain?: unknown;
        attachment?: { type?: unknown; organizationUuid?: unknown };
      };
      if (
        !Object.is(e.isSidechain, true) &&
        e.attachment?.type === "credential_org" &&
        typeof e.attachment.organizationUuid === "string"
      )
        id = e.attachment.organizationUuid;
    } catch {}
  }
  return id;
};

export const READ_MAX = 4 * 1024 * 1024;

const strayContinuationBytes = (s: string) => /^\uFFFD{0,3}/.exec(s)![0].length;

export type HookRun = { hook: string; ms: number };

type HookRecord = {
  isSidechain?: unknown;
  subtype?: unknown;
  hookInfos?: unknown;
  attachment?: {
    type?: unknown;
    hookEvent?: unknown;
    hookName?: unknown;
    command?: unknown;
    durationMs?: unknown;
  };
};

export const hookRunsFrom = (text: string): HookRun[] =>
  text.split("\n").flatMap((line) => {
    if (!line.includes("stop_hook_summary") && !line.includes('"hook_')) return [];
    try {
      const r = JSON.parse(line) as HookRecord;
      if (Object.is(r.isSidechain, true)) return [];
      if (r.subtype === "stop_hook_summary" && Array.isArray(r.hookInfos)) {
        return (r.hookInfos as { command?: unknown; durationMs?: unknown }[]).flatMap((h) =>
          typeof h?.durationMs === "number"
            ? [
                {
                  hook: `Stop: ${typeof h.command === "string" ? h.command : "?"}`,
                  ms: h.durationMs,
                },
              ]
            : [],
        );
      }
      const a = r.attachment;
      if (
        a === undefined ||
        (a.type !== "hook_success" && a.type !== "hook_non_blocking_error") ||
        typeof a.durationMs !== "number"
      )
        return [];
      const event =
        typeof a.hookEvent === "string" ? a.hookEvent : String(a.hookName ?? "?").split(":")[0];
      if (event === "Stop") return [];
      const label =
        typeof a.command === "string"
          ? a.command
          : typeof a.hookName === "string"
            ? a.hookName
            : "?";
      return [{ hook: `${event}: ${label}`, ms: a.durationMs }];
    } catch {
      return [];
    }
  });

export const transcriptScan = async (
  read: (offset: number, length: number) => Promise<string>,
  at: number,
  size: number,
  max = READ_MAX,
) => {
  let id: string | undefined;
  const runs: HookRun[] = [];
  while (at < size) {
    const length = Math.min(max, size - at);
    const text = await read(at, length);
    const lines = text.slice(0, text.lastIndexOf("\n") + 1);
    id = accountFrom(lines) ?? id;
    runs.push(...hookRunsFrom(lines));
    if (lines !== "")
      at += new TextEncoder().encode(lines).length - 2 * strayContinuationBytes(lines);
    else if (length === max) at += length;
    if (length < max) break;
  }
  return { id, runs, at };
};
