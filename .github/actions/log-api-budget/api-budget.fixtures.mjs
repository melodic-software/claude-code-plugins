import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";

import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";

const WORKFLOW_RUN_ID = "39931677333";
const STOP_LINE = "core 1792751600\n"; // magic-id: allow a Unix time, not an ID

const RUNNER = {
  API_BUDGET_FORMAT: "notice",
  GITHUB_WORKFLOW_REF:
    "melodic-software/claude-code-plugins/.github/workflows/pr-require-checks.yml@refs/pull/9/merge",
  GITHUB_JOB: "ci-status",
  GITHUB_RUN_ID: WORKFLOW_RUN_ID,
  GITHUB_RUN_ATTEMPT: "2",
};

export const POOL_URLS = {
  core: "https://api.github.com/repos/o/r",
  graphql: "https://api.github.com/graphql",
  search: "https://api.github.com/search/issues?q=x",
  code_search: "https://api.github.com/search/code?q=x",
};

export const untilByPool = (latch) =>
  Object.fromEntries(Object.entries(POOL_URLS).map(([pool, url]) => [pool, latch.until(url)]));

export function withDir(fn) {
  const dir = tempDir("api-budget-");
  try {
    return fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export const bashWith = (library) =>
  function bash(dir, script, { input = "", env = {}, path = process.env.PATH } = {}) {
    const result = spawnSync("bash", ["-c", `. "${library}"\n${script}`], {
      input,
      encoding: "utf8",
      env: { PATH: path, RUNNER_TEMP: dir, TMPDIR: dir, ...RUNNER, ...env },
    });
    return {
      stdout: result.stdout,
      stderr: result.stderr,
      status: result.status,
      signal: result.signal,
    };
  };

export function makeStopFileError(dir, layout) {
  const budget = join(dir, "api-budget");
  const stop = join(budget, "stop");
  if (layout === "api-budget-is-file") {
    writeFileSync(budget, "");
    return { stop, undo: () => {} };
  }
  mkdirSync(budget);
  if (layout === "stop-unreadable") {
    writeFileSync(stop, STOP_LINE);
    chmodSync(stop, 0o000);
  } else if (layout === "stop-is-directory") {
    mkdirSync(stop);
  } else if (layout === "api-budget-unsearchable") {
    writeFileSync(stop, STOP_LINE);
    chmodSync(budget, 0o600);
  }
  return { stop, undo: () => chmodSync(budget, 0o755) };
}

const setEnv = (vars) => {
  for (const [key, value] of Object.entries(vars)) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
};

export async function withEnv(vars, fn) {
  const saved = Object.fromEntries(Object.keys(vars).map((key) => [key, process.env[key]]));
  try {
    setEnv(vars);
    return await fn();
  } finally {
    setEnv(saved);
  }
}
