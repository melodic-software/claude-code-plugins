// test-scope: .github/capabilities/pr-checks/mark-lanes.sh .github/actions/log-api-budget/api-budget.bash
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { chmodSync, copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const SCRIPT = fileURLToPath(new URL("./mark-lanes.sh", import.meta.url));
const API_BUDGET = fileURLToPath(
  new URL("../../actions/log-api-budget/api-budget.bash", import.meta.url),
);

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "mark-lanes-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function makeBareRepoWithApiBudget(dir: string): string {
  const gitEnv = {
    PATH: process.env.PATH,
    HOME: dir,
    GIT_CONFIG_GLOBAL: "/dev/null",
    GIT_CONFIG_NOSYSTEM: "1",
    GIT_AUTHOR_NAME: "t",
    GIT_AUTHOR_EMAIL: "t@t",
    GIT_COMMITTER_NAME: "t",
    GIT_COMMITTER_EMAIL: "t@t",
  };
  const work = join(dir, "work");
  const bare = join(dir, "bare.git");
  mkdirSync(join(work, ".github", "actions", "log-api-budget"), { recursive: true });
  copyFileSync(API_BUDGET, join(work, ".github", "actions", "log-api-budget", "api-budget.bash"));
  execFileSync("git", ["init", "-q", "-b", "main", work], { env: gitEnv });
  execFileSync("git", ["-C", work, "add", ".github/actions/log-api-budget/api-budget.bash"], {
    env: gitEnv,
  });
  execFileSync("git", ["-C", work, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "init"], {
    env: gitEnv,
  });
  execFileSync("git", ["init", "-q", "--bare", bare], { env: gitEnv });
  execFileSync("git", ["-C", bare, "fetch", "-q", work, "refs/heads/main"], { env: gitEnv });
  return bare;
}

function writeGhStub(dir: string, failCount: number): void {
  const head =
    "HTTP/2.0 200 OK\\r\\nX-Ratelimit-Limit: 5000\\r\\nX-Ratelimit-Remaining: 4988\\r\\nX-Ratelimit-Used: 12\\r\\nX-Ratelimit-Reset: 1792748042\\r\\nX-Ratelimit-Resource: core\\r\\n\\r\\n";
  writeFileSync(
    join(dir, "gh"),
    `#!/usr/bin/env bash
n=$(($(cat "${dir}/n" 2>/dev/null || echo 0) + 1)); echo "$n" >"${dir}/n"
printf '%s\\n' "$*" >>"${dir}/calls"
if [[ $1 == api && $2 == -i ]]; then
  printf '${head}{}'
else
  printf '{}'
fi
((n > ${failCount}))
`,
  );
  writeFileSync(join(dir, "sleep"), "#!/usr/bin/env bash\nexit 0\n");
  chmodSync(join(dir, "gh"), 0o755);
  chmodSync(join(dir, "sleep"), 0o755);
}

test("mark-lanes.sh posts pending ci-lanes status and logs api-calls", () => {
  withTempDir((dir) => {
    const bare = makeBareRepoWithApiBudget(dir);
    writeGhStub(dir, 0);
    const res = spawnSync("bash", [SCRIPT, bare], {
      encoding: "utf8",
      env: {
        PATH: `${dir}:${process.env.PATH ?? ""}`,
        RUNNER_TEMP: dir,
        TMPDIR: dir,
        GITHUB_REPOSITORY: "o/r",
        GITHUB_SERVER_URL: "https://github.com",
        GITHUB_RUN_ID: "42",
        GITHUB_SHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        HEAD_SHA: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      },
    });
    assert.equal(res.status, 0, res.stderr);
    assert.match(res.stdout, /^Marked ci-lanes pending on a{40}\.$/m);
    assert.match(res.stdout, /^::notice title=api-calls::github-token=1 /m);
  });
});

test("mark-lanes.sh retries transient failures and fails closed after 3 attempts", () => {
  withTempDir((dir) => {
    const bare = makeBareRepoWithApiBudget(dir);
    writeGhStub(dir, 3);
    const res = spawnSync("bash", [SCRIPT, bare], {
      encoding: "utf8",
      env: {
        PATH: `${dir}:${process.env.PATH ?? ""}`,
        RUNNER_TEMP: dir,
        TMPDIR: dir,
        GITHUB_REPOSITORY: "o/r",
        GITHUB_SERVER_URL: "https://github.com",
        GITHUB_RUN_ID: "42",
        GITHUB_SHA: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        HEAD_SHA: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      },
    });
    assert.equal(res.status, 1);
    assert.match(res.stdout, /^::error::could not mark ci-lanes pending on a{40};/m);
    assert.match(res.stdout, /^::notice title=api-calls::github-token=3 /m);
  });
});
