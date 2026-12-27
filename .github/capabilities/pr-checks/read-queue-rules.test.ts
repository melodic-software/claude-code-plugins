// test-scope: .github/capabilities/pr-checks/read-queue-rules.ts .github/actions/log-api-budget/api-budget.bash .github/scripts/lib/step-runtime.mjs .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/scripts/pr-merge/hold-path-classes.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  copyRuleBundle,
  RULE_BUNDLE_DIR,
  RULE_BUNDLE_FILES,
  RULE_BUNDLE_MANIFEST,
} from "../../scripts/pr-merge/rule-bundle.fixture.mjs";
import { readQueueRules } from "./read-queue-rules.ts";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const HOLD_PATH_CLASSES = fileURLToPath(
  new URL("../../scripts/pr-merge/hold-path-classes.json", import.meta.url),
);
const API_BUDGET = fileURLToPath(
  new URL("../../actions/log-api-budget/api-budget.bash", import.meta.url),
);

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "read-queue-rules-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("readQueueRules warns and returns ok=false on invalid SHA", () => {
  withTempDir((dir) => {
    const logs: string[] = [];
    const outFile = join(dir, "out");
    writeFileSync(outFile, "");
    const res = readQueueRules({
      baseSha: "not-a-sha",
      runnerTemp: dir,
      githubOutput: outFile,
      log: (line) => logs.push(line),
    });
    assert.equal(res.ok, false);
    assert.equal(readFileSync(outFile, "utf8"), "");
    assert.equal(logs.length, 1);
    assert.match(logs[0] ?? "", /^::warning::the base commit 'not-a-sha' could not be read/);
  });
});

function seedQueueRepo(
  dir: string,
  files: Record<string, string | null>,
): { baseSha: string; clone: string } {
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
  const seed = join(dir, "seed");
  const origin = join(dir, "origin.git");
  const clone = join(dir, "clone");
  mkdirSync(join(seed, ".github/actions/log-api-budget"), { recursive: true });
  copyRuleBundle(join(seed, RULE_BUNDLE_DIR));
  writeFileSync(join(seed, RULE_BUNDLE_MANIFEST), JSON.stringify(RULE_BUNDLE_FILES));
  copyFileSync(API_BUDGET, join(seed, ".github/actions/log-api-budget/api-budget.bash"));
  for (const [rel, content] of Object.entries(files)) {
    const dest = join(seed, rel);
    if (content === null) {
      rmSync(dest);
      continue;
    }
    mkdirSync(join(dest, ".."), { recursive: true });
    writeFileSync(dest, content);
  }
  execFileSync("git", ["init", "-q", "-b", "main", seed], { env: gitEnv });
  execFileSync("git", ["-C", seed, "add", "-A"], { env: gitEnv });
  execFileSync("git", ["-C", seed, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "base"], {
    env: gitEnv,
  });
  const baseSha = execFileSync("git", ["-C", seed, "rev-parse", "HEAD"], {
    env: gitEnv,
    encoding: "utf8",
  }).trim();
  execFileSync("git", ["clone", "-q", "--bare", seed, origin], { env: gitEnv });
  execFileSync("git", ["-C", origin, "config", "uploadpack.allowAnySHA1InWant", "true"], {
    env: gitEnv,
  });
  execFileSync("git", ["clone", "-q", origin, clone], { env: gitEnv });
  return { baseSha, clone };
}

test("readQueueRules extracts merge-holds, api-budget, tracker.json, and pin-hold from origin SHA (config/)", () => {
  withTempDir((dir) => {
    const { baseSha, clone } = seedQueueRepo(dir, {
      "config/work-items.yaml": "tracker:\n  config:\n    role_labels:\n      human-gated: hitl\n",
      "config/pr-pipeline.yaml": "merge:\n  pin-hold: true\n",
    });
    const outFile = join(dir, "github-output");
    writeFileSync(outFile, "");
    const res = readQueueRules({
      baseSha,
      runnerTemp: join(dir, "runner"),
      githubOutput: outFile,
      cwd: clone,
    });
    assert.equal(res.ok, true);
    assert.equal(readFileSync(outFile, "utf8"), "ok=true\n");
    assert.equal(
      readFileSync(join(res.dir, "hold-path-classes.json"), "utf8"),
      readFileSync(HOLD_PATH_CLASSES, "utf8"),
    );
    assert.equal(readFileSync(join(res.dir, "pin-hold"), "utf8").trim(), "true");
    assert.deepEqual(JSON.parse(readFileSync(join(res.dir, "tracker.json"), "utf8")), {
      config: { role_labels: { "human-gated": "hitl" } },
    });
  });
});

function readSeeded(dir: string, files: Record<string, string | null>, prManifest?: string) {
  const { baseSha, clone } = seedQueueRepo(dir, files);
  if (prManifest !== undefined) {
    writeFileSync(join(clone, RULE_BUNDLE_MANIFEST), prManifest);
  }
  const logs: string[] = [];
  const res = readQueueRules({
    baseSha,
    runnerTemp: join(dir, "runner"),
    githubOutput: join(dir, "github-output"),
    cwd: clone,
    log: (line) => logs.push(line),
  });
  return { baseSha, res, logs };
}

const RULE_MODULE = 'export const from = "base";\n';

test("the base commit's manifest picks the rule files, not the pull request's", () => {
  withTempDir((dir) => {
    const { res } = readSeeded(
      dir,
      {
        [RULE_BUNDLE_MANIFEST]: JSON.stringify(["merge-holds.mjs", "rules/base.mjs"]),
        [`${RULE_BUNDLE_DIR}/rules/base.mjs`]: RULE_MODULE,
      },
      JSON.stringify(["hold-path-classes.json"]),
    );
    assert.equal(res.ok, true);
    assert.equal(readFileSync(join(res.dir, "rules/base.mjs"), "utf8"), RULE_MODULE);
    assert.ok(existsSync(join(res.dir, "merge-holds.mjs")));
    assert.equal(existsSync(join(res.dir, "hold-path-classes.json")), false);
  });
});

test("a base commit older than the manifest gives its two rule files", () => {
  withTempDir((dir) => {
    const { res } = readSeeded(dir, {
      [RULE_BUNDLE_MANIFEST]: null,
      [`${RULE_BUNDLE_DIR}/merge-holds.mjs`]: RULE_MODULE,
    });
    assert.equal(res.ok, true);
    assert.equal(readFileSync(join(res.dir, "merge-holds.mjs"), "utf8"), RULE_MODULE);
    assert.ok(existsSync(join(res.dir, "hold-path-classes.json")));
    assert.equal(existsSync(join(res.dir, "merge-holds")), false);
  });
});

for (const [name, manifest] of [
  ["is not JSON", "merge-holds.mjs\n"],
  ["is empty", "[]"],
  ["is not a list", '{"files":["merge-holds.mjs"]}'],
  ["leaves the rule folder", '["merge-holds.mjs","../lib/lane-vocabulary.mjs"]'],
  ["names an absolute path", '["/etc/hostname"]'],
  ["names a file the base lacks", '["merge-holds.mjs","absent.mjs"]'],
] as const) {
  test(`no rules are read when the base commit's manifest ${name}`, () => {
    withTempDir((dir) => {
      const { baseSha, res, logs } = readSeeded(dir, { [RULE_BUNDLE_MANIFEST]: manifest });
      assert.equal(res.ok, false);
      assert.equal(existsSync(res.dir), false);
      assert.deepEqual(logs, [
        `::warning::the base commit '${baseSha}' could not be read; ci-status judges the holds.`,
      ]);
    });
  });
}

test("readQueueRules falls back to docs/conventions/ when config/ is absent", () => {
  withTempDir((dir) => {
    const { baseSha, clone } = seedQueueRepo(dir, {
      "docs/conventions/work-items.yaml":
        "tracker:\n  config:\n    role_labels:\n      human-gated: legacy-hitl\n",
      "docs/conventions/pr-pipeline.yaml": "merge:\n  pin-hold: true\n",
    });
    const outFile = join(dir, "github-output");
    writeFileSync(outFile, "");
    const res = readQueueRules({
      baseSha,
      runnerTemp: join(dir, "runner"),
      githubOutput: outFile,
      cwd: clone,
    });
    assert.equal(res.ok, true);
    assert.equal(readFileSync(join(res.dir, "pin-hold"), "utf8").trim(), "true");
    assert.deepEqual(JSON.parse(readFileSync(join(res.dir, "tracker.json"), "utf8")), {
      config: { role_labels: { "human-gated": "legacy-hitl" } },
    });
  });
});

test("readQueueRules prefers config/ over docs/conventions/ when both exist", () => {
  withTempDir((dir) => {
    const { baseSha, clone } = seedQueueRepo(dir, {
      "config/work-items.yaml":
        "tracker:\n  config:\n    role_labels:\n      human-gated: config-hitl\n",
      "config/pr-pipeline.yaml": "merge:\n  pin-hold: false\n",
      "docs/conventions/work-items.yaml":
        "tracker:\n  config:\n    role_labels:\n      human-gated: legacy-hitl\n",
      "docs/conventions/pr-pipeline.yaml": "merge:\n  pin-hold: true\n",
    });
    const outFile = join(dir, "github-output");
    writeFileSync(outFile, "");
    const res = readQueueRules({
      baseSha,
      runnerTemp: join(dir, "runner"),
      githubOutput: outFile,
      cwd: clone,
    });
    assert.equal(res.ok, true);
    assert.equal(readFileSync(join(res.dir, "pin-hold"), "utf8").trim(), "false");
    assert.deepEqual(JSON.parse(readFileSync(join(res.dir, "tracker.json"), "utf8")), {
      config: { role_labels: { "human-gated": "config-hitl" } },
    });
  });
});

test("readQueueRules gives the same warning when the base commit cannot be fetched", () => {
  withTempDir((dir) => {
    const logs: string[] = [];
    const baseSha = "0".repeat(40);
    const res = readQueueRules({
      baseSha,
      runnerTemp: dir,
      cwd: dir,
      log: (line) => logs.push(line),
    });
    assert.deepEqual(res, { ok: false, dir: join(dir, "queue-rules") });
    assert.deepEqual(logs, [
      `::warning::the base commit '${baseSha}' could not be read; ci-status judges the holds.`,
    ]);
  });
});
