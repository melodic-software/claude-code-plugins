// test-scope: .github/actions/log-api-budget/api-budget.bash .github/actions/log-api-budget/rate-guard.mjs .github/actions/log-api-budget/rate-guard.vectors.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { apiBudgetLibrary } from "../../scripts/lib/api-budget-library.mjs";
import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import {
  bashWith,
  makeStopFileError,
  POOL_URLS,
  untilByPool,
  withDir,
} from "./api-budget.fixtures.mjs";
import { createRateLimitLatch } from "./rate-guard.mjs";

const ROOT = process.getuid?.() === 0;
const CLI_VECTORS_URL = new URL("./rate-guard-cli.vectors.json", import.meta.url);
const VECTORS = {
  ...JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8")),
  ...(existsSync(CLI_VECTORS_URL) ? JSON.parse(readFileSync(CLI_VECTORS_URL, "utf8")) : {}),
};
const bash = bashWith(await apiBudgetLibrary());

const latchAt = (dir, now, log = () => {}) =>
  createRateLimitLatch({
    now: () => now * 1000,
    log,
    fail: () => {},
    limits: () => ({}),
    stopFile: join(dir, "api-budget", "stop"),
  });

const poolValues = (stdout) =>
  Object.fromEntries(
    stdout
      .trim()
      .split("\n")
      .map((line) => line.split(" "))
      .map(([pool, value]) => [pool, value ? Number(value) : null]),
  );

function readShell(dir, now) {
  const { stdout, stderr } = bash(
    dir,
    `date() { echo ${now}; }\nfor p in ${Object.keys(POOL_URLS).join(" ")}; do echo "$p $(api_budget_stop_until "$p")"; done`,
  );
  return { until: poolValues(stdout), stderr };
}

const readBoth = (dir, now) => ({
  shell: readShell(dir, now).until,
  node: untilByPool(latchAt(dir, now)),
});

test("the stop file reads the same in the shell and in Node: every stop_files vector", () => {
  assert.ok(VECTORS.stop_files.length > 0, "rate-guard.vectors.json holds stop_files vectors");
  for (const vector of VECTORS.stop_files) {
    withDir((dir) => {
      mkdirSync(join(dir, "api-budget"));
      writeFileSync(join(dir, "api-budget", "stop"), vector.text);
      const { shell, node } = readBoth(dir, VECTORS.vector_now);
      assert.deepEqual(shell, vector.until, `shell: ${vector.name}`);
      assert.deepEqual(node, vector.until, `node: ${vector.name}`);
    });
  }
});

test("the cause file reads the same in the shell and in Node: every stop_causes vector", () => {
  assert.ok(VECTORS.stop_causes.length > 0, "rate-guard.vectors.json holds stop_causes vectors");
  for (const vector of VECTORS.stop_causes) {
    withDir((dir) => {
      mkdirSync(join(dir, "api-budget"));
      writeFileSync(join(dir, "api-budget", "stop"), vector.stop);
      if (vector.cause !== null) {
        writeFileSync(join(dir, "api-budget", "cause"), vector.cause);
      }
      const out = bash(
        dir,
        `date() { echo ${VECTORS.vector_now}; }\nfor p in core graphql; do echo "$p $(api_budget_server_status "$p" "$(api_budget_stop_until "$p")")"; done`,
      );
      const shell = poolValues(out.stdout);
      assert.deepEqual(shell, vector.server, `shell: ${vector.name}: ${out.stderr}`);
      const latch = latchAt(dir, VECTORS.vector_now);
      assert.deepEqual(
        {
          core: latch.serverStatus(POOL_URLS.core),
          graphql: latch.serverStatus(POOL_URLS.graphql),
        },
        vector.server,
        `node: ${vector.name}`,
      );
    });
  }
});

test("the stop file reads the same in the shell and in Node: every stop_file_errors vector", () => {
  for (const vector of VECTORS.stop_file_errors) {
    if (vector.error === "EACCES" && ROOT) {
      continue;
    }
    withDir((dir) => {
      const { stop, undo } = makeStopFileError(dir, vector.layout);
      const lines = [];
      const node = untilByPool(latchAt(dir, VECTORS.vector_now, (line) => lines.push(line)));
      const { until: shell, stderr } = readShell(dir, VECTORS.vector_now);
      assert.deepEqual(shell, vector.until, `shell: ${vector.name}`);
      assert.deepEqual(node, vector.until, `node: ${vector.name}`);
      const named = `the rate guard's stop file ${stop} cannot be read`;
      const shellErrors = stderr.split("\n").filter((line) => line.startsWith("::error::"));
      const nodeErrors = lines.filter((line) => line.startsWith("::error::"));
      if (vector.error === "ENOENT") {
        assert.deepEqual([shellErrors, nodeErrors], [[], []], vector.name);
      } else {
        assert.ok(
          shellErrors.length === 4 && shellErrors.every((line) => line.includes(named)),
          `shell: ${vector.name}: ${stderr}`,
        );
        assert.ok(
          nodeErrors.length === 1 && nodeErrors[0].includes(named),
          `node: ${vector.name}: ${lines}`,
        );
      }
      undo();
    });
  }
});

test("the stop file reads the same in the shell and in Node: the stops each writer leaves", async () => {
  const now = VECTORS.vector_now;
  const until = { core: now + 3600, graphql: now + 60, search: now + 60, code_search: now + 60 };
  withDir((dir) => {
    bash(
      dir,
      `api_budget_stop core ${now + 3600} x-ratelimit-reset one || :\napi_budget_stop '*' ${now + 60} retry-after two || :`,
    );
    assert.deepEqual(readBoth(dir, now), { shell: until, node: until });
  });
  const dir = tempDir("api-budget-");
  try {
    const answers = [
      new Response("{}", {
        status: 403,
        headers: {
          "x-ratelimit-remaining": "0",
          "x-ratelimit-reset": String(now + 3600),
          "x-ratelimit-resource": "core",
        },
      }),
      new Response('{"message":"You have exceeded a secondary rate limit."}', {
        status: 403,
        headers: { "retry-after": "60" },
      }),
    ];
    await latchAt(dir, now).observe(POOL_URLS.core, answers[0]);
    await latchAt(dir, now).observe(POOL_URLS.graphql, answers[1]);
    assert.deepEqual(readBoth(dir, now), { shell: until, node: until });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
