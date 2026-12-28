#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const DEFAULT_BASELINE_REL = "scripts/banned-suffix-baseline.txt";
const SOURCE_EXT_RE = /\.(?:[cm]?js|[cm]?ts|py|sh|bash|ps1|go)$/u;
const EXCLUDED_DIR_RE =
  /(?:^|\/)(?:fixtures|(?<!^plugins\/)evals|vendor|testdata)\/|^plugins\/evals\/long-tasks\//u;
const TEST_OR_FIXTURE_FILE_RE =
  /(?:\.test\.|(?:^|\/)test_|_test\.|(?:^|[/_-])test[-_]helpers?\.|(?:^|\/)cli-helpers\.|(?:^|\/)test-git-helpers\.)/iu;
export const BANNED_SUFFIX_RE =
  /(?:^|[-_])(utils?|helpers?|common|misc|manager|handlers?|service|coordinator)$/iu;

const GIT_MAX_BUFFER = 64 * 1024 * 1024;

export function matchBannedSuffix(relPath) {
  const normalized = relPath.replaceAll("\\", "/");
  if (!SOURCE_EXT_RE.test(normalized)) return null;
  if (EXCLUDED_DIR_RE.test(normalized)) return null;
  if (TEST_OR_FIXTURE_FILE_RE.test(normalized)) return null;
  const stem = path.posix.basename(normalized).replace(SOURCE_EXT_RE, "");
  const match = BANNED_SUFFIX_RE.exec(stem);
  return match ? match[1].toLowerCase() : null;
}

export function loadBaseline(baselinePath) {
  if (!existsSync(baselinePath)) return new Set();
  const entries = new Set();
  for (const rawLine of readFileSync(baselinePath, "utf8").split(/\r?\n/u)) {
    const cleaned = rawLine.replace(/#.*/u, "").trim();
    if (cleaned) entries.add(cleaned.replaceAll("\\", "/"));
  }
  return entries;
}

function listCandidateFiles(rootDir) {
  const raw = execFileSync(
    "git",
    ["-C", rootDir, "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
    { encoding: "utf8", maxBuffer: GIT_MAX_BUFFER },
  );
  return raw
    .split("\0")
    .filter(Boolean)
    .filter((rel) => existsSync(path.join(rootDir, rel)));
}

export function evaluateBannedSuffixes({ rootDir, baselinePath, files = null }) {
  const candidates = files ?? listCandidateFiles(rootDir);
  const baseline = loadBaseline(baselinePath);
  const violations = [];
  const seen = new Set();

  for (const rel of candidates) {
    const normalized = rel.replaceAll("\\", "/");
    const suffix = matchBannedSuffix(normalized);
    if (!suffix) continue;
    seen.add(normalized);
    if (!baseline.has(normalized)) {
      violations.push({ path: normalized, suffix });
    }
  }

  const stale = [];
  for (const entry of baseline) {
    if (!seen.has(entry)) {
      stale.push(entry);
    }
  }

  violations.sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  stale.sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  return {
    ok: violations.length === 0 && stale.length === 0,
    scanned: candidates.length,
    baselined: baseline.size,
    violations,
    stale,
  };
}

function usage() {
  return [
    "Usage: check-banned-suffixes.mjs [--root <dir>] [--baseline <path>] [--check]",
    "",
    "Ratchet guard preventing new production source files with banned noise-word suffixes",
    "(util/utils, helper/helpers, common, misc, manager, handler/handlers, service, coordinator).",
  ].join("\n");
}

const VALUE_FLAG_KEYS = new Map([
  ["--root", "rootDir"],
  ["--baseline", "baselineOverride"],
]);

function applyCliArg(arg, nextArg, state) {
  if (arg === "--help" || arg === "-h") {
    state.showHelp = true;
    return { consumed: 0 };
  }
  if (arg === "--check") return { consumed: 0 };
  const key = VALUE_FLAG_KEYS.get(arg);
  if (key) {
    if (nextArg === undefined) {
      return { error: `check-banned-suffixes: ${arg} requires a value\n` };
    }
    state[key] = path.resolve(nextArg);
    return { consumed: 1 };
  }
  return { error: `check-banned-suffixes: unknown option: ${arg}\n` };
}

function parseCliArgs(argv) {
  const state = { rootDir: process.cwd(), baselineOverride: null, showHelp: false };
  for (let i = 0; i < argv.length; i += 1) {
    const step = applyCliArg(argv[i], argv[i + 1], state);
    if (step.error) return { error: step.error };
    i += step.consumed;
  }
  return { ...state, error: null };
}

export function main(argv, { stdout = process.stdout, stderr = process.stderr } = {}) {
  const parsed = parseCliArgs(argv);
  if (parsed.error) {
    stderr.write(parsed.error);
    return 2;
  }
  if (parsed.showHelp) {
    stdout.write(`${usage()}\n`);
    return 0;
  }

  const baselinePath = parsed.baselineOverride ?? path.join(parsed.rootDir, DEFAULT_BASELINE_REL);
  const result = evaluateBannedSuffixes({ rootDir: parsed.rootDir, baselinePath });

  if (result.ok) {
    stdout.write(
      `check-banned-suffixes: ${result.scanned} file(s) scanned; 0 new banned-suffix files (${result.baselined} legacy baselined).\n`,
    );
    return 0;
  }

  for (const v of result.violations) {
    stderr.write(
      `${v.path}: banned noise-word filename suffix '${v.suffix}'. Fix: rename to a capability- or domain-specific name (not a fix: adding to ${DEFAULT_BASELINE_REL}).\n`,
    );
  }
  for (const s of result.stale) {
    stderr.write(
      `${DEFAULT_BASELINE_REL}: stale entry '${s}' no longer matches a tracked banned-suffix file; delete its line so the ratchet stays tight.\n`,
    );
  }
  return 1;
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
