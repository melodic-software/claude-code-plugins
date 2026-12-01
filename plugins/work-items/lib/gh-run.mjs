// GENERATED from lib/gh-run.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { delimiter, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export class RateLimited extends Error {}

const SEAM = fileURLToPath(new URL("./gh-reads.sh", import.meta.url));
const COOL_DOWN_EXIT = 75;

/** Git Bash on Windows, found beside git, never System32's WSL bash; elsewhere bash. */
export function seamBash(env = process.env, platform = process.platform) {
  if (platform !== "win32") return "bash";
  for (const dir of (env.PATH ?? env.Path ?? "").split(delimiter)) {
    if (dir && existsSync(join(dir, "git.exe"))) {
      const bash = join(dirname(dir), "bin", "bash.exe");
      return existsSync(bash) ? bash : null;
    }
  }
  return null;
}

/** The argv prefix for one gh call: lib/gh-reads.sh by lib/gh.sh's rule, never in CI. */
export function ghCommand(env = process.env) {
  const wrapper = env.GHX_READ_WRAPPER || env.SOURCE_CONTROL_GH;
  const bash = !env.RUNNER_TEMP && wrapper === "reads" && existsSync(SEAM) ? seamBash(env) : null;
  return bash ? [bash, SEAM] : ["gh"];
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
      env: pre.length ? { ...env, GHX_TAG: env.GHX_TAG || tag } : env,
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
