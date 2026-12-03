// GENERATED from lib/gh-run.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { delimiter, dirname, join } from "node:path";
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

/**
 * GHX_BIN by lib/gh.sh's rule, so a cwd option keeps it: a relative path gets the starting directory
 * in front, unnormalized; a rooted one (`/c/tools/ghx` in Git Bash form included) stays as given.
 * On Windows, `\tools\ghx.exe` takes the starting directory's drive.
 */
export function ghxBin(env = process.env, platform = process.platform, cwd = process.cwd()) {
  const bin = env.GHX_BIN || "gh";
  if (platform !== "win32") return bin.includes("/") && !bin.startsWith("/") ? `${cwd}/${bin}` : bin;
  if (!/[\\/]/.test(bin) || /^([A-Za-z]:|\/|\\\\)/.test(bin)) return bin;
  return bin.startsWith("\\") ? `${cwd.slice(0, 2)}${bin}` : `${cwd}\\${bin}`;
}

/** A path for Git Bash, which splits only at `/`: forward slashes on Windows. */
export function seamPath(path, platform = process.platform) {
  return platform === "win32" ? path.replaceAll("\\", "/") : path;
}

/** ghxBin as the seam reads it. */
export function seamGhxBin(env = process.env, platform = process.platform, cwd = process.cwd()) {
  return seamPath(ghxBin(env, platform, cwd), platform);
}

/** The argv prefix for one gh call: lib/gh-reads.sh by lib/gh.sh's rule, never in CI; GHX_BIN names the CLI. */
export function ghCommand(env = process.env, platform = process.platform) {
  const bash = !env.RUNNER_TEMP && existsSync(SEAM) ? seamBash(env, platform) : null;
  return bash ? [bash, seamPath(SEAM, platform)] : [ghxBin(env, platform)];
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
