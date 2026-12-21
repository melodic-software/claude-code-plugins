import { spawnSync } from "node:child_process";
import process from "node:process";
import { pathToFileURL } from "node:url";

const VALID_MODES = new Set([
  "native-push",
  "native-publish",
  "push-branches",
  "publish",
]);

export function buildWriteCommand(
  env: Readonly<Record<string, string | undefined>>,
): { readonly script: string; readonly arg: string; readonly extraEnv: Record<string, string> } | null {
  const token = env.GH_TOKEN ?? "";
  const mode = env.WRITE_MODE ?? "";
  if (!token || !VALID_MODES.has(mode)) {
    return null;
  }
  const release = env.RELEASE ?? "";
  const baseSha = env.BASE_SHA ?? "";
  const modeArg = env.MODE_ARG ?? "";
  const runnerTemp = env.RUNNER_TEMP ?? "";
  const workspace = env.GITHUB_WORKSPACE ?? "";

  if (mode === "native-push") {
    return {
      script: ".base/.github/scripts/upstream-apply-changelog/native-baseline-publish.mjs",
      arg: "push",
      extraEnv: { RELEASE: release, BASE_SHA: baseSha, BASELINE_SUMMARY: modeArg },
    };
  }
  if (mode === "native-publish") {
    return {
      script: ".base/.github/scripts/upstream-apply-changelog/native-baseline-publish.mjs",
      arg: "publish",
      extraEnv: { RELEASE: release, HEAD_SHA: modeArg, BASELINE_REPORT: env.REPORT ?? "" },
    };
  }
  if (mode === "push-branches") {
    return {
      script: ".base/.github/scripts/upstream-apply-changelog/upstream-apply-changelog.mjs",
      arg: "push",
      extraEnv: {
        RELEASE: release,
        BASE_SHA: baseSha,
        PLAN_FILE: `${runnerTemp}/plan/plan.json`,
        BUNDLE_FILE: `${runnerTemp}/plan/branches.bundle`,
        SYNTHETIC: modeArg,
        REPO_DIR: `${workspace}/.base`,
      },
    };
  }
  return {
    script: ".base/.github/scripts/upstream-apply-changelog/upstream-apply-changelog.mjs",
    arg: "publish",
    extraEnv: {
      RELEASE: release,
      BASE_SHA: baseSha,
      PLAN_FILE: `${runnerTemp}/plan/plan.json`,
      HEADS: modeArg,
    },
  };
}

export function main(env: NodeJS.ProcessEnv = process.env): number {
  const token = env.GH_TOKEN ?? "";
  if (!token) {
    return 0;
  }
  const cmd = buildWriteCommand(env);
  if (!cmd) {
    process.stderr.write(`::error::unknown write mode: ${env.WRITE_MODE ?? ""}\n`);
    return 1;
  }
  const run = spawnSync(process.execPath, [cmd.script, cmd.arg], {
    stdio: "inherit",
    env: { ...env, API_BUDGET_TOKEN: "lanes-app", ...cmd.extraEnv },
  });
  return run.status ?? 1;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
