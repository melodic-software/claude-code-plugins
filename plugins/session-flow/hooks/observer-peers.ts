import type { Finding } from "./observer-live.js";

export const PEER_PREFIX = "peer:";
export const PEER_TTL_MS = 12 * 3_600_000;
export const PEER_LIST_MAX = 100;
const VALUE_MAX = 400;

export type ItemKind = "file" | "branch" | "pr" | "issue";
export type Item = { kind: ItemKind; value: string };
export type Peer = {
  sessionId: string;
  root: string;
  cwd: string;
  updatedAt: number;
  files: string[];
  branches: string[];
  prs: string[];
  issues: string[];
};

const LISTS: Record<ItemKind, "files" | "branches" | "prs" | "issues"> = {
  file: "files",
  branch: "branches",
  pr: "prs",
  issue: "issues",
};
const FILE_TOOLS: Record<string, "file_path" | "notebook_path"> = {
  Write: "file_path",
  Edit: "file_path",
  NotebookEdit: "notebook_path",
};
const PR_WRITES = /^(create|merge|comment|review|edit|close|reopen|ready)$/;
const ISSUE_WRITES = /^(comment|edit|close|reopen|delete|transfer|pin|unpin|lock|unlock)$/;

export const peerKey = (sessionId: string) => `${PEER_PREFIX}${sessionId}`;

const slug = (owner: string, name: string) =>
  `${owner}/${name.replace(/\.git$/, "")}`.toLowerCase();

export const repoSlug = (remote: string) => {
  const m = /github\.com[:/]([^/\s]+)\/([^/\s]+?)\/?$/.exec(remote.trim());
  return m ? slug(m[1]!, m[2]!) : undefined;
};

export const peerInitial = (sessionId: string, root: string, cwd: string, at: number): Peer => ({
  sessionId,
  root,
  cwd,
  updatedAt: at,
  files: [],
  branches: [],
  prs: [],
  issues: [],
});

export const words = (command: string) =>
  command
    .trim()
    .split(/\s+/)
    .filter((w) => !/^\w+=/.test(w));

const flag = (ws: readonly string[], names: readonly string[]) => {
  for (let i = 0; i < ws.length; i++) {
    const w = ws[i]!;
    for (const n of names) {
      if (w === n) return ws[i + 1];
      if (w.startsWith(`${n}=`)) return w.slice(n.length + 1);
    }
  }
  return undefined;
};

const withoutValuesOf = (ws: readonly string[], flags: readonly string[]) =>
  ws.filter((_, n) => !flags.includes(ws[n - 1] ?? ""));

const pushBranch = (ws: readonly string[]) => {
  const args = ws.filter((w) => !w.startsWith("-"));
  const ref = args.length >= 2 ? args[args.length - 1]! : undefined;
  if (ref === undefined) return undefined;
  const dst = ref.includes(":") ? ref.slice(ref.indexOf(":") + 1) : ref;
  return dst === "" || dst === "HEAD"
    ? undefined
    : dst.replace(/^\+/, "").replace(/^refs\/heads\//, "");
};

const ghTarget = (ws: readonly string[]) => {
  for (const w of ws) {
    if (/^#?\d+$/.test(w)) return { n: w.replace("#", "") };
    const url = /\/([^/]+)\/([^/]+)\/(?:pull|issues)\/(\d+)/.exec(w);
    if (url) return { n: url[3]!, repo: slug(url[1]!, url[2]!) };
  }
  return undefined;
};

const repoFlag = (value: string | undefined) => {
  const parts = value?.split("/").filter(Boolean) ?? [];
  return parts.length >= 2 ? slug(parts.at(-2)!, parts.at(-1)!) : undefined;
};

const untilRedirect = (ws: string[]) => {
  const at = ws.findIndex((w) => /^(\d*[<>]|&>)/.test(w));
  return at < 0 ? ws : ws.slice(0, at);
};

export const touched = (
  tool: string,
  input: Readonly<Record<string, unknown>>,
  repo: string,
): Item[] => {
  const field = FILE_TOOLS[tool];
  if (field !== undefined) {
    const path = input[field];
    return typeof path === "string" && path !== "" ? [{ kind: "file", value: path }] : [];
  }
  const command = input.command;
  if (tool !== "Bash" || typeof command !== "string") return [];
  const items: Item[] = [];
  for (const part of command.split(/&&|\|\||[;|\n]/)) {
    const ws = untilRedirect(words(part));
    const g = ws.indexOf("git");
    if (g >= 0) {
      let j = g + 1;
      while (ws[j]?.startsWith("-")) j += ws[j] === "-C" || ws[j] === "-c" ? 2 : 1;
      if (ws[j] !== "push") continue;
      const branch = pushBranch(
        withoutValuesOf(ws.slice(j + 1), ["-o", "--push-option", "--repo"]),
      );
      if (branch !== undefined) items.push({ kind: "branch", value: `${repo}@${branch}` });
      continue;
    }
    const i = ws.findIndex((w, n) => w === "gh" && (ws[n + 1] === "pr" || ws[n + 1] === "issue"));
    if (i < 0) continue;
    const noun = ws[i + 1] as "pr" | "issue";
    const verb = ws[i + 2] ?? "";
    if (!(noun === "pr" ? PR_WRITES : ISSUE_WRITES).test(verb)) continue;
    const rest = withoutValuesOf(ws.slice(i + 3), [
      "-R",
      "--repo",
      "-b",
      "--body",
      "-t",
      "--title",
    ]);
    const target = ghTarget(rest);
    if (target === undefined) continue;
    items.push({
      kind: noun,
      value: `${target.repo ?? repoFlag(flag(ws, ["-R", "--repo"])) ?? repo}#${target.n}`,
    });
  }
  return items;
};

export const addItems = (p: Peer, items: readonly Item[], at: number): Peer => {
  const next: Peer = {
    ...p,
    updatedAt: at,
    files: [...p.files],
    branches: [...p.branches],
    prs: [...p.prs],
    issues: [...p.issues],
  };
  for (const { kind, value } of items) {
    const list = next[LISTS[kind]];
    const v = value.slice(0, VALUE_MAX);
    const at = list.indexOf(v);
    if (at >= 0) list.splice(at, 1);
    list.push(v);
    if (list.length > PEER_LIST_MAX) list.splice(0, list.length - PEER_LIST_MAX);
  }
  return next;
};

const isPeer = (v: unknown): v is Peer =>
  typeof v === "object" &&
  v !== null &&
  typeof (v as Peer).sessionId === "string" &&
  typeof (v as Peer).updatedAt === "number" &&
  Object.values(LISTS).every((k) => Array.isArray((v as Peer)[k]));

const label: Record<ItemKind, string> = {
  file: "file",
  branch: "branch",
  pr: "pull request",
  issue: "issue",
};

export const collisionFinding = (peer: Peer, item: Item): Finding => ({
  finding: `Another live session (${peer.sessionId}, in ${peer.cwd}) is also working on the ${label[item.kind]} ${item.value}.`,
  category: "harness",
  rule: "observer_collision_check: two live sessions do not change the same file, branch, pull request or issue without agreeing who owns it",
  evidence: `session ${peer.sessionId} (cwd ${peer.cwd}) recorded ${label[item.kind]} ${item.value}; it last wrote its record at ${new Date(peer.updatedAt).toISOString()}`,
  fix: {
    route: "here",
    how: `agree who owns it before going on: message that session with SendMessage, or from a mod with $.session.send({ to: { sessionId: '${peer.sessionId}' }, text }); nothing is sent until you choose to`,
  },
});

export type Collisions = { findings: Finding[]; notified: string[]; stale: string[] };

const itemsOf = (p: Peer): Item[] =>
  (Object.keys(LISTS) as ItemKind[]).flatMap((kind) =>
    p[LISTS[kind]].map((value) => ({ kind, value })),
  );

export const collisions = (
  me: Peer,
  records: readonly { key: string; value: unknown }[],
  now: number,
  notified: readonly string[],
): Collisions => {
  const items = itemsOf(me);
  const findings: Finding[] = [];
  const seen = [...notified];
  const stale: string[] = [];
  for (const { key, value } of records) {
    if (!key.startsWith(PEER_PREFIX) || key === peerKey(me.sessionId)) continue;
    if (!isPeer(value) || now - value.updatedAt > PEER_TTL_MS) {
      stale.push(key);
      continue;
    }
    for (const item of items) {
      if (!value[LISTS[item.kind]].includes(item.value)) continue;
      const id = `${value.sessionId}\n${item.kind}:${item.value}`;
      if (seen.includes(id)) continue;
      seen.push(id);
      findings.push(collisionFinding(value, item));
    }
  }
  return { findings, notified: seen, stale };
};
