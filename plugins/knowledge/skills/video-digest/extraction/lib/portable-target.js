/**
 * Reduce a `--target` value to the portable name `watch.json` records (context/watch-pipeline.md
 * "Synthesis target resolution"): a local checkout path never reaches the slice.
 */

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";

import { parseGitHubUrl } from "@melodic/repo-analysis";

/** @param {string[]} args */
function git(args) {
  try {
    return execFileSync("git", args, {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  } catch {
    return null;
  }
}

/**
 * The `origin` of `dir` when `dir` is the root of a git checkout, else null. A subdirectory is not
 * a checkout: `git -C` would walk up to the enclosing repository.
 *
 * @param {string} dir
 * @returns {{ origin: string|null } | null}
 */
function checkoutOrigin(dir) {
  let real;
  try {
    if (!fs.statSync(dir).isDirectory()) return null;
    real = fs.realpathSync(dir);
  } catch {
    return null;
  }
  const top = git(["-C", dir, "rev-parse", "--show-toplevel"]);
  if (!top || fs.realpathSync(top) !== real) return null;
  return { origin: git(["-C", dir, "remote", "get-url", "origin"]) };
}

/**
 * Rewrite the GitHub origin forms the vendor parser rejects (`ssh://`, https with credentials)
 * into ones it reads. The credentials are dropped, never recorded.
 *
 * @param {string} url
 */
function normalizeOrigin(url) {
  return url
    .replace(/^ssh:\/\/git@github\.com\//i, "git@github.com:")
    .replace(/^https:\/\/[^/@]+@github\.com\//i, "https://github.com/");
}

/**
 * A path (absolute, or starting with `.` or `~`) to a checkout root becomes `owner/repo` from its
 * GitHub `origin`, else its directory name; any other path becomes its last segment. Anything else
 * is already a name: it is returned unchanged and never looked up on disk.
 *
 * @param {string} target
 * @param {{ cwd?: string, checkoutOrigin?: (dir: string) => { origin: string|null } | null }} [deps]
 * @returns {string}
 */
export function portableTargetName(target, deps = {}) {
  const { cwd = process.cwd(), checkoutOrigin: readCheckout = checkoutOrigin } = deps;
  const isPath =
    path.isAbsolute(target) || path.win32.isAbsolute(target) || /^[.~]/.test(target);
  if (!isPath) return target;
  const resolved = path.resolve(cwd, target);
  const checkout = readCheckout(resolved);
  if (checkout) {
    const parsed = parseGitHubUrl(normalizeOrigin(checkout.origin ?? ""));
    if (parsed) return `${parsed.owner}/${parsed.repo}`;
    const checkoutName = path.basename(resolved);
    if (checkoutName) return checkoutName;
  }
  const name = path.win32.basename(target.replace(/[\\/]+$/, ""));
  if (!name || name === "." || name === ".." || name === "~") {
    throw new Error(`\`--target\` ${JSON.stringify(target)} has no name in it`);
  }
  return name;
}

export const CORPUS_ONLY_TARGET = "corpus-only";

/**
 * Parse zero, one, or repeatable `--target <repo|corpus-only>` flags from CLI argv.
 *
 * Deduplicates normalized targets in insertion order and refuses mixing `corpus-only`
 * with repository targets. Single `--target` remains backward-compatible via `target`.
 *
 * @param {string[]} argv
 * @param {{ cwd?: string, checkoutOrigin?: (dir: string) => { origin: string|null } | null }} [deps]
 * @returns {{ ok: true, target: string|undefined, targets: string[]|undefined } | { ok: false, error: string }}
 */
export function parseTargetArgs(argv, deps = {}) {
  /** @type {string[]} */
  const rawTargets = [];
  for (let i = 0; i < argv.length; i += 1) {
    if (argv[i] !== "--target") continue;
    const value = argv[i + 1];
    if (!value || value.startsWith("--")) {
      return { ok: false, error: "`--target` requires a value" };
    }
    rawTargets.push(value);
    i += 1;
  }
  if (rawTargets.length === 0) {
    return { ok: true, target: undefined, targets: undefined };
  }
  /** @type {string[]} */
  const normalized = [];
  const seen = new Set();
  for (const raw of rawTargets) {
    let name;
    try {
      name = raw === CORPUS_ONLY_TARGET ? CORPUS_ONLY_TARGET : portableTargetName(raw, deps);
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : String(error) };
    }
    if (!seen.has(name)) {
      seen.add(name);
      normalized.push(name);
    }
  }
  if (normalized.includes(CORPUS_ONLY_TARGET) && normalized.length > 1) {
    return {
      ok: false,
      error: `\`--target ${CORPUS_ONLY_TARGET}\` cannot be combined with repository targets`,
    };
  }
  return {
    ok: true,
    target: normalized.length === 1 ? normalized[0] : undefined,
    targets: normalized,
  };
}
