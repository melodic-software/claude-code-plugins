// test-scope: .github/*/package.json scripts/*/package.json
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/test-tmp.mjs";
import { concurrencyArgs, MAX_CONCURRENCY } from "./node-test.mjs";

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const WRAPPER = path.join(REPO, "scripts/node-test.mjs");
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

describe("concurrencyArgs", () => {
  test("defaults to one below the core count, capped at MAX_CONCURRENCY and floored at 1", () => {
    assert.deepEqual(concurrencyArgs([], 24), [`--test-concurrency=${MAX_CONCURRENCY}`]);
    assert.deepEqual(concurrencyArgs([], 4), ["--test-concurrency=3"]);
    assert.deepEqual(concurrencyArgs([], 1), ["--test-concurrency=1"]);
  });

  test("keeps a caller's bounded value", () => {
    assert.deepEqual(concurrencyArgs(["--test-concurrency=2", "a.test.mjs"], 24), []);
  });

  for (const flag of [
    "--test-concurrency=0",
    "--test-concurrency=-1",
    `--test-concurrency=${MAX_CONCURRENCY + 1}`,
    "--test-concurrency=x",
    "--test-concurrency",
  ]) {
    test(`refuses ${flag}`, () => assert.throws(() => concurrencyArgs([flag], 24), /is refused/));
  }
});

describe("node-test.mjs", () => {
  const dir = tempDir("node-test-");
  const log = path.join(dir, "log");
  for (let i = 0; i < 8; i++) {
    writeFileSync(
      path.join(dir, `t${i}.test.mjs`),
      `import { test as fixtureTest } from "node:test";
import { appendFileSync } from "node:fs";
fixtureTest("t", async () => {
  appendFileSync(${JSON.stringify(log)}, "+\\n");
  await new Promise((r) => setTimeout(r, 300));
  appendFileSync(${JSON.stringify(log)}, "-\\n");
});
`,
    );
  }
  const { NODE_TEST_CONTEXT: _, ...env } = process.env;
  const run = (...args) =>
    spawnSync(process.execPath, [WRAPPER, ...args], { cwd: dir, encoding: "utf8", env });

  test("runs every test file in the working directory with at most MAX_CONCURRENCY at once", () => {
    writeFileSync(log, "");
    const r = run();
    assert.equal(r.status, 0, r.stderr);
    let open = 0;
    let peak = 0;
    for (const mark of readFileSync(log, "utf8").trim().split("\n")) {
      open += mark === "+" ? 1 : -1;
      peak = Math.max(peak, open);
    }
    assert.match(r.stdout, /\bpass 8\b/);
    assert.ok(peak >= 1 && peak <= MAX_CONCURRENCY, `peak ${peak}`);
  });

  test("exits 2 on a refused value without running a test", () => {
    writeFileSync(log, "");
    const r = run("--test-concurrency=0");
    assert.equal(r.status, 2);
    assert.match(r.stderr, /is refused/);
    assert.equal(readFileSync(log, "utf8"), "");
  });
});

test("every package.json test script under .github/ and scripts/ runs through node-test.mjs", () => {
  const files = execFileSync(
    "git",
    ["ls-files", "--", ".github/**/package.json", "scripts/**/package.json"],
    { cwd: REPO, encoding: "utf8" },
  )
    .split("\n")
    .filter((file) => file && existsSync(path.join(REPO, file)));
  const wrong = [];
  for (const file of files) {
    const script = JSON.parse(readFileSync(path.join(REPO, file), "utf8")).scripts?.test;
    if (script === undefined) continue;
    const m = /^node (?:"\$\(git rev-parse --show-toplevel\)\/(\S+)"|(\S+))$/.exec(script);
    const target = m?.[1]
      ? path.resolve(REPO, m[1])
      : m?.[2]
        ? path.resolve(REPO, path.dirname(file), m[2])
        : null;
    const wrapped = target === WRAPPER;
    if (!wrapped) wrong.push(`${file}: ${JSON.stringify(script)}`);
  }
  assert.ok(files.length >= 16, `found only ${files.length} package.json files`);
  assert.deepEqual(
    wrong,
    [],
    `point these at ${path.relative(REPO, WRAPPER)} (node <relative path>)`,
  );
});
