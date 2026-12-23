// test-scope: .github/actions/log-api-budget/api-budget.bash .github/actions/log-api-budget/rate-guard.mjs .github/actions/log-api-budget/rate-guard.vectors.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { apiBudgetLibrary } from "../../scripts/lib/api-budget-library.mjs";
import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { createRateLimitLatch } from "./rate-guard.mjs";

const ROOT = process.getuid?.() === 0;
const LIB = await apiBudgetLibrary();

const RUNNER = {
  API_BUDGET_FORMAT: "notice",
  GITHUB_WORKFLOW_REF: "melodic-software/claude-code-plugins/.github/workflows/pr-require-checks.yml@refs/pull/9/merge",
  GITHUB_JOB: "ci-status",
  GITHUB_RUN_ID: "39931677333",
  GITHUB_RUN_ATTEMPT: "2",
};

const POOL_URLS = {
  core: "https://api.github.com/repos/o/r",
  graphql: "https://api.github.com/graphql",
  search: "https://api.github.com/search/issues?q=x",
  code_search: "https://api.github.com/search/code?q=x",
};

function withDir(fn) {
  const dir = tempDir("api-budget-");
  try {
    return fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function bash(dir, script, { input = "", env = {}, path = process.env.PATH } = {}) {
  const result = spawnSync("bash", ["-c", `. "${LIB}"\n${script}`], {
    input,
    encoding: "utf8",
    env: { PATH: path, RUNNER_TEMP: dir, TMPDIR: dir, ...RUNNER, ...env },
  });
  return { stdout: result.stdout, stderr: result.stderr, status: result.status, signal: result.signal };
}

function readBoth(dir, now) {
  const script = `date() { echo ${now}; }\nfor p in ${Object.keys(POOL_URLS).join(" ")}; do echo "$p $(api_budget_stop_until "$p")"; done`;
  const shell = Object.fromEntries(
    bash(dir, script)
      .stdout.trim()
      .split("\n")
      .map((line) => line.split(" "))
      .map(([pool, at]) => [pool, at ? Number(at) : null]),
  );
  const latch = createRateLimitLatch({
    now: () => now * 1000,
    log: () => {},
    fail: () => {},
    limits: () => ({}),
    stopFile: join(dir, "api-budget", "stop"),
  });
  const node = Object.fromEntries(Object.entries(POOL_URLS).map(([pool, url]) => [pool, latch.until(url)]));
  return { shell, node };
}

function prepareStopErrorLayout(layout, budget, stop) {
  if (layout === "api-budget-is-file") {
    writeFileSync(budget, "");
    return;
  }
  mkdirSync(budget);
  if (layout === "stop-unreadable") {
    writeFileSync(stop, "core 1792751600\n");
    chmodSync(stop, 0o000);
  } else if (layout === "stop-is-directory") {
    mkdirSync(stop);
  } else if (layout === "api-budget-unsearchable") {
    writeFileSync(stop, "core 1792751600\n");
    chmodSync(budget, 0o600);
  }
}

test("the stop file reads the same in the shell and in Node: every stop_files vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  assert.ok(vectors.stop_files.length > 0, "rate-guard.vectors.json holds stop_files vectors");
  for (const vector of vectors.stop_files) {
    withDir((dir) => {
      mkdirSync(join(dir, "api-budget"));
      writeFileSync(join(dir, "api-budget", "stop"), vector.text);
      const { shell, node } = readBoth(dir, vectors.vector_now);
      assert.deepEqual(shell, vector.until, `shell: ${vector.name}`);
      assert.deepEqual(node, vector.until, `node: ${vector.name}`);
    });
  }
});

test("the cause file reads the same in the shell and in Node: every stop_causes vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  assert.ok(vectors.stop_causes.length > 0, "rate-guard.vectors.json holds stop_causes vectors");
  for (const vector of vectors.stop_causes) {
    withDir((dir) => {
      mkdirSync(join(dir, "api-budget"));
      writeFileSync(join(dir, "api-budget", "stop"), vector.stop);
      if (vector.cause !== null) {
        writeFileSync(join(dir, "api-budget", "cause"), vector.cause);
      }
      const out = bash(
        dir,
        `date() { echo ${vectors.vector_now}; }\nfor p in core graphql; do echo "$p $(api_budget_server_status "$p" "$(api_budget_stop_until "$p")")"; done`,
      );
      const shell = Object.fromEntries(
        out.stdout
          .trim()
          .split("\n")
          .map((line) => line.split(" "))
          .map(([pool, status]) => [pool, status ? Number(status) : null]),
      );
      assert.deepEqual(shell, vector.server, `shell: ${vector.name}: ${out.stderr}`);
      const latch = createRateLimitLatch({
        now: () => vectors.vector_now * 1000,
        log: () => {},
        fail: () => {},
        limits: () => ({}),
        stopFile: join(dir, "api-budget", "stop"),
      });
      assert.deepEqual(
        { core: latch.serverStatus(POOL_URLS.core), graphql: latch.serverStatus(POOL_URLS.graphql) },
        vector.server,
        `node: ${vector.name}`,
      );
    });
  }
});

test("the stop file reads the same in the shell and in Node: every stop_file_errors vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  for (const vector of vectors.stop_file_errors) {
    if (vector.error === "EACCES" && ROOT) {
      continue;
    }
    withDir((dir) => {
      const budget = join(dir, "api-budget");
      const stop = join(budget, "stop");
      prepareStopErrorLayout(vector.layout, budget, stop);
      const lines = [];
      const latch = createRateLimitLatch({
        now: () => vectors.vector_now * 1000,
        log: (line) => lines.push(line),
        fail: () => {},
        limits: () => ({}),
        stopFile: stop,
      });
      const node = Object.fromEntries(Object.entries(POOL_URLS).map(([pool, url]) => [pool, latch.until(url)]));
      const out = bash(
        dir,
        `date() { echo ${vectors.vector_now}; }\nfor p in ${Object.keys(POOL_URLS).join(" ")}; do echo "$p $(api_budget_stop_until "$p")"; done`,
      );
      const shell = Object.fromEntries(
        out.stdout
          .trim()
          .split("\n")
          .map((line) => line.split(" "))
          .map(([pool, at]) => [pool, at ? Number(at) : null]),
      );
      assert.deepEqual(shell, vector.until, `shell: ${vector.name}`);
      assert.deepEqual(node, vector.until, `node: ${vector.name}`);
      const named = `the rate guard's stop file ${stop} cannot be read`;
      const shellErrors = out.stderr.split("\n").filter((line) => line.startsWith("::error::"));
      const nodeErrors = lines.filter((line) => line.startsWith("::error::"));
      if (vector.error === "ENOENT") {
        assert.deepEqual([shellErrors, nodeErrors], [[], []], vector.name);
      } else {
        assert.ok(shellErrors.length === 4 && shellErrors.every((line) => line.includes(named)), `shell: ${vector.name}: ${out.stderr}`);
        assert.ok(nodeErrors.length === 1 && nodeErrors[0].includes(named), `node: ${vector.name}: ${lines}`);
      }
      if (vector.layout === "api-budget-unsearchable") {
        chmodSync(budget, 0o755);
      }
    });
  }
});

test("the stop file reads the same in the shell and in Node: the stops each writer leaves", async () => {
  const now = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8")).vector_now;
  const until = { core: now + 3600, graphql: now + 60, search: now + 60, code_search: now + 60 };
  withDir((dir) => {
    bash(dir, `api_budget_stop core ${now + 3600} x-ratelimit-reset one || :\napi_budget_stop '*' ${now + 60} retry-after two || :`);
    assert.deepEqual(readBoth(dir, now), { shell: until, node: until });
  });
  const dir = tempDir("api-budget-");
  try {
    const answers = [
      new Response("{}", {
        status: 403,
        headers: { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(now + 3600), "x-ratelimit-resource": "core" },
      }),
      new Response('{"message":"You have exceeded a secondary rate limit."}', { status: 403, headers: { "retry-after": "60" } }),
    ];
    const options = {
      now: () => now * 1000,
      log: () => {},
      fail: () => {},
      limits: () => ({}),
      stopFile: join(dir, "api-budget", "stop"),
    };
    await createRateLimitLatch(options).observe(POOL_URLS.core, answers[0]);
    await createRateLimitLatch(options).observe(POOL_URLS.graphql, answers[1]);
    assert.deepEqual(readBoth(dir, now), { shell: until, node: until });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
