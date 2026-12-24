#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { lstatSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import nativePath from "node:path";
import { pathToFileURL } from "node:url";

import { isHookEnabled } from "../lib/hook-enabled.mjs";

export const MEMORY_AGENTS = [
  "architecture-guardian",
  "ci-log-auditor",
  "code-reviewer",
  "doc-drift-detector",
  "security-reviewer",
];
const FINDINGS_WRITERS = ["code-reviewer", "security-reviewer"];
const STAMP = String.raw`\d{8}T\d{6}Z`;
const SLUG = "[a-z0-9._-]+";
const REPO_ID_RE = /^[a-z0-9][a-z0-9._-]*$/;
const GIT_OVERRIDE_ENV_VARS = [
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_COMMON_DIR",
  "GIT_INDEX_FILE",
  "GIT_OBJECT_DIRECTORY",
  "GIT_ALTERNATE_OBJECT_DIRECTORIES",
];

const isWindows = (pathApi) => pathApi.sep === "\\";
const normSeg = (s, pathApi) => (isWindows(pathApi) ? s.toLowerCase() : s);
const segments = (p, pathApi) => p.split(isWindows(pathApi) ? /[\\/]/ : "/");
const slashed = (p, pathApi) => (isWindows(pathApi) ? p.replaceAll("\\", "/") : p);

function physical(p, pathApi) {
  const tail = [];
  let cur = p;
  for (;;) {
    try {
      return pathApi.join(realpathSync(cur), ...tail);
    } catch {
      try {
        lstatSync(cur);
        return null;
      } catch {}
      const parent = pathApi.dirname(cur);
      if (parent === cur) return pathApi.normalize(p);
      tail.unshift(pathApi.basename(cur));
      cur = parent;
    }
  }
}

function inside(root, target, pathApi) {
  const rel = pathApi.relative(root, target);
  return rel !== "" && !pathApi.isAbsolute(rel) && segments(rel, pathApi)[0] !== "..";
}

function configDirs(env, home, pathApi) {
  const configs = [env.CLAUDE_CONFIG_DIR, home && pathApi.join(home, ".claude")];
  return [...new Set(configs.filter((c) => c && pathApi.isAbsolute(c)))];
}

function inAnyConfigDir(raw, target, configs, pathApi) {
  for (const cfg of configs) {
    if (inside(cfg, raw, pathApi)) return true;
    const physCfg = physical(cfg, pathApi);
    if (physCfg && inside(physCfg, target, pathApi)) return true;
  }
  return false;
}

export function repoIdFromCommonDir(commonDir, pathApi = nativePath) {
  if (!commonDir || !pathApi.isAbsolute(commonDir)) return null;
  const resolved = physical(commonDir, pathApi);
  if (!resolved) return null;
  let canonical = slashed(resolved, pathApi).replace(/\/+$/, "");
  if (isWindows(pathApi)) canonical = canonical.toLowerCase();
  const segs = canonical.split("/").filter(Boolean);
  const last = segs.at(-1) ?? "";
  const rawName = last === ".git" ? (segs.at(-2) ?? "") : last.replace(/\.(?:git|bare)$/i, "");
  const slug =
    rawName
      .toLowerCase()
      .replace(/[^a-z0-9._-]+/g, "-")
      .replace(/^[^a-z0-9]+|[^a-z0-9]+$/g, "")
      .slice(0, 40) || "repo";
  const hash = createHash("sha256").update(canonical).digest("hex").slice(0, 12);
  return `${slug}-${hash}`;
}

export function resolveRepoId(startDir, { pathApi = nativePath, env = process.env } = {}) {
  if (!startDir) return null;
  const cleanEnv = { ...env };
  if (cleanEnv.PATH === undefined && process.env.PATH !== undefined)
    cleanEnv.PATH = process.env.PATH;
  if (cleanEnv.SystemRoot === undefined && process.env.SystemRoot !== undefined)
    cleanEnv.SystemRoot = process.env.SystemRoot;
  for (const key of GIT_OVERRIDE_ENV_VARS) delete cleanEnv[key];
  let commonDir;
  try {
    commonDir = execFileSync(
      "git",
      ["-C", startDir, "rev-parse", "--path-format=absolute", "--git-common-dir"],
      { env: cleanEnv, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] },
    ).trim();
  } catch {
    return null;
  }
  return repoIdFromCommonDir(commonDir, pathApi);
}

function findingsSubpath(p, pathApi) {
  const segs = segments(p, pathApi);
  const claudeIndices = [];
  for (let i = 0; i < segs.length; i += 1) {
    if (normSeg(segs[i], pathApi) === ".claude") claudeIndices.push(i);
  }
  if (claudeIndices.length === 0) return slashed(p, pathApi);
  if (claudeIndices.length > 1) return null;
  const idx = claudeIndices[0];
  if (normSeg(segs[idx + 1] ?? "", pathApi) !== "worktrees") return null;
  if (!segs[idx + 2]) return null;
  const rest = segs.slice(idx + 3);
  if (rest.length === 0) return null;
  return `/${rest.join("/")}`;
}

function isFindingsPath(p, agent, pathApi) {
  const sub = findingsSubpath(p, pathApi);
  if (!sub) return false;
  const report = new RegExp(
    String.raw`/reviews/${SLUG}/${STAMP}-${agent}(?:-(?:[2-9]|[1-9]\d+))?\.md$`,
  );
  if (report.test(sub)) return true;
  return (
    agent === "code-reviewer" &&
    new RegExp(`/reviews/${SLUG}/loosened-check-patterns\\.json$`).test(sub)
  );
}

function inMemoryPartition(target, agent, repoId, configs, pathApi) {
  if (!repoId || !REPO_ID_RE.test(repoId)) return false;
  for (const cfg of configs) {
    const agentDir = pathApi.join(cfg, "agent-memory", `review-${agent}`);
    const partitionDir = pathApi.join(agentDir, repoId);
    const physAgentDir = physical(agentDir, pathApi);
    const physPartitionDir = physical(partitionDir, pathApi);
    if (!physAgentDir || !physPartitionDir) continue;
    if (
      normSeg(pathApi.relative(physAgentDir, physPartitionDir), pathApi) !==
      normSeg(repoId, pathApi)
    )
      continue;
    if (inside(physPartitionDir, target, pathApi)) return true;
  }
  return false;
}

export function decide(
  payload,
  { pathApi = nativePath, env = process.env, home = homedir(), cwd = process.cwd(), repoId } = {},
) {
  const m = /^review:([a-z-]+)$/.exec(String(payload?.agent_type ?? ""));
  if (!m || !MEMORY_AGENTS.includes(m[1])) return null;
  if (payload.tool_name !== "Write" && payload.tool_name !== "Edit") return null;
  const agent = m[1];
  const writer = FINDINGS_WRITERS.includes(agent);
  const raw = String(payload.tool_input?.file_path ?? "");
  const configs = configDirs(env, home, pathApi);
  const segs = segments(raw, pathApi);
  const validRaw =
    Boolean(raw) && pathApi.isAbsolute(raw) && !segs.includes("..") && !segs.includes(".");
  const target = validRaw ? physical(raw, pathApi) : null;

  if (
    target &&
    writer &&
    !inAnyConfigDir(raw, target, configs, pathApi) &&
    isFindingsPath(raw, agent, pathApi) &&
    isFindingsPath(target, agent, pathApi)
  ) {
    return null;
  }

  const startDir = payload?.cwd || env.CLAUDE_PROJECT_DIR || cwd;
  const activeRepoId =
    repoId !== undefined
      ? typeof repoId === "string" && REPO_ID_RE.test(repoId)
        ? repoId
        : null
      : resolveRepoId(startDir, { pathApi, env });

  if (target && inMemoryPartition(target, agent, activeRepoId, configs, pathApi)) return null;

  const findingsNote = writer
    ? ` or its findings path (<memory root>/reviews/<branch-slug>/<stamp>-${agent}.md)`
    : "";
  if (!activeRepoId) {
    return `review:${agent} ${payload.tool_name} denied: ${raw || "(no file_path)"} — no git repository resolved for ${startDir || "(no cwd)"} (per-repository memory partition required${findingsNote})`;
  }
  const roots = configs.map((c) =>
    pathApi.join(c, "agent-memory", `review-${agent}`, activeRepoId),
  );
  const memoryDir = roots.length
    ? roots.map((r) => `${slashed(r, pathApi)}/`).join(" or ")
    : `<config dir>/agent-memory/review-${agent}/${activeRepoId}/`;
  const allowed = `${memoryDir}${findingsNote}`;
  return `review:${agent} ${payload.tool_name} denied: ${raw || "(no file_path)"} is outside ${allowed}`;
}

function main() {
  if (process.argv[2] === "--repo-id") {
    const dir = process.argv[3] || process.cwd();
    const id = resolveRepoId(dir);
    if (!id) {
      process.stderr.write(`memory-write-gate: no git repository resolved for ${dir}\n`);
      process.exitCode = 1;
      return;
    }
    process.stdout.write(`${id}\n`);
    return;
  }
  let raw = "";
  process.stdin.on("data", (d) => {
    raw += d;
  });
  process.stdin.on("end", () => {
    let payload;
    try {
      payload = JSON.parse(raw);
    } catch {
      return;
    }
    const reason = decide(payload);
    if (!reason || !isHookEnabled("review", "memory_write_gate_enabled", true, { security: true }))
      return;
    process.stdout.write(
      JSON.stringify({
        hookSpecificOutput: {
          hookEventName: "PreToolUse",
          permissionDecision: "deny",
          permissionDecisionReason: reason,
        },
      }),
    );
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
