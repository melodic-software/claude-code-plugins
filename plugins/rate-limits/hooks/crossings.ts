import type { SessionRateLimit } from "claude-code";

const RESET_SLACK_MS = 60_000;
export const WINDOWS = [
  { kind: "five_hour", name: "5-hour", short: "5h" },
  { kind: "seven_day", name: "7-day", short: "7d" },
] as const;
export const RANK = { quiet: 0, approach: 1, edge: 2 } as const;

export type Level = "quiet" | "approach" | "edge";
export type Event = Level | "reset";
export type Crossing = Exclude<Event, "quiet">;
export type Reading = Map<string, SessionRateLimit>;
export type Due = { event: Event; limit: SessionRateLimit | undefined };
export type Voided = { cause: "account" | "reset"; kinds: string[] };
export type Edges = { threshold: number; approach: number };
type Held = { level: Level; resetsMs: number };
export type WindowState = {
  levels: Map<string, Held>;
  pending: Map<string, Due>;
  toastQueue: [string, Crossing][];
  heldToasts: [string, Crossing][];
  handoff: Map<string, Due>;
  voided: Voided | undefined;
};

export const resetsMsOf = (limit: SessionRateLimit) =>
  limit.resetsAt === undefined ? Number.NaN : Date.parse(limit.resetsAt);

export const levelOf = (percent: number, cfg: Edges): Level =>
  percent >= cfg.threshold ? "edge" : percent >= cfg.approach ? "approach" : "quiet";

type Turn = {
  st: WindowState;
  cfg: Edges;
  nowMs: number;
  changes: [string, Crossing][];
  moved: string[];
};

const isLoud = (st: WindowState, kind: string, prev: Held): boolean =>
  prev.level !== "quiet" || st.pending.has(kind) || st.handoff.has(kind);

const endWindow = (turn: Turn, kind: string, prev: Held, limit: SessionRateLimit | undefined) => {
  const { st, changes } = turn;
  st.levels.delete(kind);
  if (prev.level !== "edge") {
    st.pending.delete(kind);
    return;
  }
  st.pending.set(kind, { event: "reset", limit });
  changes.push([kind, "reset"]);
};

// Invariant: gives the level that still holds for this window, after an end or a move of it is noted.
const settleWindow = (
  turn: Turn,
  kind: string,
  limit: SessionRateLimit | undefined,
): Held | undefined => {
  const { st, nowMs, moved } = turn;
  const prev = st.levels.get(kind);
  if (prev === undefined) return undefined;
  if (limit === undefined || prev.resetsMs <= nowMs) {
    endWindow(turn, kind, prev, limit);
    return undefined;
  }
  const hasMoved =
    Number.isFinite(prev.resetsMs) && resetsMsOf(limit) < prev.resetsMs - RESET_SLACK_MS;
  if (!hasMoved) return prev;
  if (isLoud(st, kind, prev)) moved.push(kind);
  dropWindows(st, [kind]);
  return undefined;
};

const recordLevel = (turn: Turn, kind: string, limit: SessionRateLimit, prev: Held | undefined) => {
  const { st, cfg, changes } = turn;
  const level = levelOf(limit.percentUsed, cfg);
  if (prev !== undefined && RANK[level] <= RANK[prev.level]) return;
  const resetsMs = resetsMsOf(limit);
  st.levels.set(kind, {
    level,
    resetsMs: Number.isFinite(resetsMs) ? resetsMs : Number.POSITIVE_INFINITY,
  });
  if (level === "quiet") return;
  st.pending.set(kind, { event: level, limit });
  if (prev !== undefined) changes.push([kind, level]);
};

export const recordCrossings = (st: WindowState, reading: Reading, cfg: Edges, nowMs: number) => {
  const turn: Turn = { st, cfg, nowMs, changes: [], moved: [] };
  for (const { kind } of WINDOWS) {
    const limit = reading.get(kind);
    const prev = settleWindow(turn, kind, limit);
    if (limit !== undefined) recordLevel(turn, kind, limit, prev);
  }
  const { changes, moved } = turn;
  if (moved.length > 0) st.voided = mergeVoided(st.voided, { cause: "reset", kinds: moved });
  return changes;
};

export const mergeVoided = (a: Voided | undefined, b: Voided | undefined): Voided | undefined => {
  if (a === undefined || b === undefined) return a ?? b;
  if (a.cause === "account") return a;
  if (b.cause === "account") return b;
  return { cause: "reset", kinds: [...new Set([...a.kinds, ...b.kinds])] };
};

export const dropWindows = (st: WindowState, kinds: readonly string[]) => {
  for (const kind of kinds) {
    st.levels.delete(kind);
    st.pending.delete(kind);
    st.handoff.delete(kind);
  }
  st.toastQueue = st.toastQueue.filter(([kind]) => !kinds.includes(kind));
  st.heldToasts = st.heldToasts.filter(([kind]) => !kinds.includes(kind));
};
