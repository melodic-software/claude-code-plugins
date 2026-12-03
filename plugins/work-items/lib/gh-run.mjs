// GENERATED from lib/gh-run.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { delimiter, dirname, isAbsolute, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export class RateLimited extends Error {}

const SEAM = fileURLToPath(new URL("./gh-reads.sh", import.meta.url));
const COOL_DOWN_EXIT = 75;

/** Git Bash on Windows, found beside git, never System32's WSL bash; elsewhere the bash on PATH; null without one. */
export function seamBash(env = process.env, platform = process.platform) {
  const dirs = (env.PATH ?? env.Path ?? "").split(delimiter).filter(Boolean);
  if (platform !== "win32") return dirs.some((dir) => existsSync(join(dir, "bash"))) ? "bash" : null;
  for (const dir of dirs) {
    if (existsSync(join(dir, "git.exe"))) {
      const bash = join(dirname(dir), "bin", "bash.exe");
      return existsSync(bash) ? bash : null;
    }
  }
  return null;
}

/** GHX_BIN, a relative path resolved against the starting directory as lib/gh.sh does, so a cwd option keeps it. */
export function ghxBin(env = process.env) {
  const bin = env.GHX_BIN || "gh";
  return /[\\/]/.test(bin) && !isAbsolute(bin) ? resolve(bin) : bin;
}

/** ghxBin for the seam: Git Bash's `type -P` splits a path only at `/`, so Windows gets forward slashes. */
export function seamGhxBin(env = process.env, platform = process.platform) {
  const bin = ghxBin(env);
  return platform === "win32" ? bin.replaceAll("\\", "/") : bin;
}

/** The argv prefix for one gh call: lib/gh-reads.sh by lib/gh.sh's rule, never in CI; GHX_BIN names the CLI. */
export function ghCommand(env = process.env) {
  const bash = !env.RUNNER_TEMP && existsSync(SEAM) ? seamBash(env) : null;
  return bash ? [bash, SEAM] : [ghxBin(env)];
}

/** Run gh once; a rate-limit answer or the seam's cool-down throws RateLimited. */
export function runGh(args, { encoding = "utf8", cwd, maxBuffer = 1 << 30, env = process.env, tag = "node" } = {}) {
  const [cmd, ...pre] = ghCommand(env);
  try {
    return execFileSync(cmd, [...pre, ...args], {
      cwd,
      encoding,
      maxBuffer,
      stdio: ["ignore", "pipe", "pipe"],
      env: pre.length ? { ...env, GHX_TAG: env.GHX_TAG || tag, ...(env.GHX_BIN && { GHX_BIN: seamGhxBin(env) }) } : env,
    });
  } catch (error) {
    const output = `${error.stderr ?? ""}${error.stdout ?? ""}`;
    const why = output.trim().split("\n")[0] || error.message;
    if ((pre.length && error.status === COOL_DOWN_EXIT) || /rate limit|HTTP 429|secondary rate/i.test(output)) {
      throw new RateLimited(`gh ${args[1] ?? ""}: ${why}`);
    }
    throw new Error(`gh ${args.slice(0, 2).join(" ")}: ${why}`);
  }
}
