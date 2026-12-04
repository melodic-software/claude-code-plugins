#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { violations } from "./schema-check.mjs";

const GENERATE_SCHEMA = JSON.parse(readFileSync(new URL("./generate.schema.json", import.meta.url), "utf8"));
export const BASELINE_TIMEOUT_MS = 240000;
export const MAX_MUTANT_TIMEOUT_MS = 240000;

export function planShards(generation, { maxPerShard = 2, maxShards = 4 } = {}) {
  if (generation?.outcome !== "generated" || !Array.isArray(generation.mutants) || generation.mutants.length === 0) {
    return [];
  }
  const byFile = new Map();
  for (const [index, mutant] of generation.mutants.entries()) {
    const key = String(mutant?.path ?? "");
    if (!byFile.has(key)) byFile.set(key, []);
    byFile.get(key).push(index);
  }
  const buckets = [];
  for (const group of byFile.values()) {
    const existing = buckets.find((bucket) => bucket.length + group.length <= maxPerShard);
    if (existing) {
      existing.push(...group);
    } else if (buckets.length < maxShards) {
      buckets.push([...group]);
    } else {
      buckets.reduce((a, b) => (a.length <= b.length ? a : b)).push(...group);
    }
  }
  return buckets.map((indices, index) => ({ index, total: buckets.length, indices }));
}

export function mergeShards(generation, shards, { expectedShards = 0, shardResult = "" } = {}) {
  const shape = violations(generation, GENERATE_SCHEMA);
  if (shape.length) return { outcome: "refused", detail: `the generation does not match its schema (${shape[0]})`, mutants: [] };
  if (generation.outcome !== "generated") return { outcome: generation.outcome, detail: generation.detail, mutants: [] };
  const out = generation.mutants.map((m) => ({ ...m, state: "not-run" }));
  let restoreFailed = null;
  let budgetNote = false;
  for (const shard of shards) {
    if (!shard || !Array.isArray(shard.mutants)) continue;
    if (shard.outcome === "restore-failed" && restoreFailed === null) restoreFailed = shard.detail;
    if (typeof shard.detail === "string" && shard.detail.includes("wall-clock budget reached")) budgetNote = true;
    for (let i = 0; i < out.length && i < shard.mutants.length; i++) {
      if (shard.mutants[i]?.state && shard.mutants[i].state !== "not-run") {
        out[i] = { ...out[i], state: shard.mutants[i].state };
      }
    }
  }
  if (restoreFailed !== null) {
    return { outcome: "restore-failed", detail: restoreFailed, mutants: out };
  }
  const files = new Set(out.map((m) => m.path)).size;
  const invalid = out.filter((m) => m.state === "invalid").length;
  const notes = [];
  if (budgetNote) notes.push("wall-clock budget reached; remaining mutants not-run");
  const badResult = shardResult && shardResult !== "success" && shardResult !== "skipped";
  if ((expectedShards > 0 && shards.length < expectedShards) || badResult) {
    notes.push(`incomplete shards: ${shards.length}/${expectedShards || "?"}${badResult ? ` (shard job ${shardResult})` : ""}`);
  }
  const suffix = notes.length ? ` (${notes.join("; ")})` : "";
  return {
    outcome: "reported",
    detail: `${out.length} mutants over ${files} files, ${invalid} invalid.${suffix} ${generation.detail}`.slice(0, 500),
    mutants: out,
  };
}

export function readConfig(text) {
  const globs = [];
  let inMutate = false;
  for (const line of text.split("\n")) {
    if (/^mutate:\s*$/.test(line)) {
      inMutate = true;
      continue;
    }
    if (inMutate) {
      const item = line.match(/^\s+-\s+"([^"]+)"\s*$/);
      if (item) globs.push(item[1]);
      else if (/^\S/.test(line)) inMutate = false;
    }
  }
  const timeout = text.match(/^timeout-ms:\s*(\d+)\s*$/m);
  return { globs, timeoutMs: timeout ? Number(timeout[1]) : 0 };
}

export function globPattern(glob) {
  let source = "";
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i];
    if (glob.startsWith("**/", i)) {
      source += "(?:.*/)?";
      i += 2;
    } else if (glob.startsWith("**", i)) {
      source += ".*";
      i += 1;
    } else if (c === "*") source += "[^/]*";
    else if (c === "?") source += "[^/]";
    else source += c.replace(/[.+^${}()|[\]\\]/g, "\\$&");
  }
  return new RegExp(`^${source}$`);
}

export function inScope(path, globs) {
  let kept = false;
  for (const glob of globs) {
    if (glob.startsWith("!")) {
      if (globPattern(glob.slice(1)).test(path)) kept = false;
    } else if (globPattern(glob).test(path)) {
      kept = true;
    }
  }
  return kept;
}

export function applyProblem({ path, line, old_string: oldText }, { globs, text, tracked }) {
  if (path.split("/").some((part) => part === "." || part === "..")) return "path has a . or .. segment";
  if (!tracked) return "not a tracked file";
  if (!inScope(path, globs)) return "outside the mutate globs";
  if (text === null) return "unreadable";
  const at = text.indexOf(oldText);
  if (at < 0) return "old_string not found";
  if (text.indexOf(oldText, at + 1) >= 0) return "old_string occurs more than once";
  const first = text.slice(0, at).split("\n").length;
  const last = first + oldText.split("\n").length - 1;
  if (line < first || line > last) return "old_string does not cover line";
  return "";
}

export function stateOf({ status, timedOut }) {
  if (timedOut) return "timeout";
  if (status === 0) return "survived";
  if (status === 1) return "killed";
  if (status === 2) return "no-coverage";
  return "invalid";
}

function cover(harness, path, ms, root) {
  const started = Date.now();
  const r = spawnSync("timeout", ["--kill-after=10", String(Math.ceil(ms / 1000)), "bash", harness, path], {
    cwd: root,
    stdio: "ignore",
  });
  return { status: r.status, timedOut: r.status === 124 || r.status === 137, ms: Date.now() - started };
}

const git = (root, ...args) => spawnSync("git", ["-C", root, ...args], { encoding: "utf8" });

const readText = (file) => {
  try {
    return readFileSync(file, "utf8");
  } catch {
    return null;
  }
};

export function execute(generation, { root, harness, config, run = cover, indices = null, maxWallMs = 0, now = Date.now }) {
  const shape = violations(generation, GENERATE_SCHEMA);
  if (shape.length) return { outcome: "refused", detail: `the generation does not match its schema (${shape[0]})`, mutants: [] };
  if (generation.outcome !== "generated") return { outcome: generation.outcome, detail: generation.detail, mutants: [] };
  const { globs, timeoutMs } = readConfig(config);
  const snapshot = git(root, "status", "--porcelain").stdout;
  const out = generation.mutants.map((m) => ({ ...m, state: "not-run" }));
  const selected = Array.isArray(indices) ? new Set(indices) : null;
  const startedAt = now();
  const baselines = new Map();
  let invalid = 0;
  let budgetStopped = false;
  for (const [index, mutant] of out.entries()) {
    if (selected !== null && !selected.has(index)) continue;
    if (maxWallMs > 0 && now() - startedAt >= maxWallMs) {
      budgetStopped = true;
      break;
    }
    const file = join(root, mutant.path);
    const tracked = git(root, "ls-files", "--error-unmatch", "--", mutant.path).status === 0;
    const text = tracked ? readText(file) : null;
    if (applyProblem(mutant, { globs, text, tracked })) {
      mutant.state = "invalid";
      invalid++;
      continue;
    }
    if (!baselines.has(mutant.path)) baselines.set(mutant.path, run(harness, mutant.path, BASELINE_TIMEOUT_MS, root));
    const baseline = baselines.get(mutant.path);
    if (baseline.timedOut || (baseline.status !== 0 && baseline.status !== 2)) continue;
    if (baseline.status === 2) {
      mutant.state = "no-coverage";
      continue;
    }
    const original = readFileSync(file);
    writeFileSync(file, text.replace(mutant.old_string, () => mutant.new_string));
    try {
      const mutantTimeout = Math.min(MAX_MUTANT_TIMEOUT_MS, Math.max(timeoutMs, 1.5 * baseline.ms + 5000));
      mutant.state = stateOf(run(harness, mutant.path, mutantTimeout, root));
    } finally {
      writeFileSync(file, original);
    }
    const clean = git(root, "diff", "--quiet", "--", mutant.path).status === 0 && git(root, "status", "--porcelain").stdout === snapshot;
    if (!clean) {
      return {
        outcome: "restore-failed",
        detail: `the tracked tree differed from its starting state after mutant ${index + 1}; later mutants did not run`,
        mutants: out,
      };
    }
  }
  const files = new Set(out.map((m) => m.path)).size;
  const suffix = budgetStopped ? " (wall-clock budget reached; remaining mutants not-run)" : "";
  return {
    outcome: "reported",
    detail: `${out.length} mutants over ${files} files, ${invalid} invalid.${suffix} ${generation.detail}`.slice(0, 500),
    mutants: out,
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  if (args[0] === "plan") {
    let generation;
    try {
      generation = JSON.parse(readFileSync(args[1], "utf8"));
    } catch (error) {
      console.error(`execute: cannot read ${args[1]}: ${error.message}`);
      process.exit(2);
    }
    console.log(JSON.stringify(planShards(generation)));
  } else if (args[0] === "merge") {
    const [, input, output, ...shardFiles] = args;
    let generation;
    try {
      generation = JSON.parse(readFileSync(input, "utf8"));
    } catch (error) {
      console.error(`execute: cannot read ${input}: ${error.message}`);
      process.exit(2);
    }
    const shards = shardFiles.map((file) => JSON.parse(readFileSync(file, "utf8")));
    const expectedShards = Number(process.env.SHARD_COUNT || 0) || 0;
    const shardResult = process.env.SHARD_RESULT ?? "";
    const result = mergeShards(generation, shards, { expectedShards, shardResult });
    writeFileSync(output, `${JSON.stringify(result)}\n`);
    const counts = {};
    for (const m of result.mutants) counts[m.state] = (counts[m.state] ?? 0) + 1;
    console.log(`execute: ${result.outcome}; ${JSON.stringify(counts)}`);
  } else {
    const [input, output] = args;
    let generation;
    try {
      generation = JSON.parse(readFileSync(input, "utf8"));
    } catch (error) {
      console.error(`execute: cannot read ${input}: ${error.message}`);
      process.exit(2);
    }
    const indices = process.env.SHARD_INDICES ? JSON.parse(process.env.SHARD_INDICES) : null;
    const maxWallMs = Number(process.env.MAX_WALL_MS || 0) || 0;
    const result = execute(generation, {
      root: process.env.ROOT ?? process.cwd(),
      harness: process.env.COVERING_TESTS,
      config: readFileSync(process.env.CONFIG, "utf8"),
      indices,
      maxWallMs,
    });
    writeFileSync(output, `${JSON.stringify(result)}\n`);
    const counts = {};
    for (const m of result.mutants) counts[m.state] = (counts[m.state] ?? 0) + 1;
    console.log(`execute: ${result.outcome}; ${JSON.stringify(counts)}`);
  }
}
