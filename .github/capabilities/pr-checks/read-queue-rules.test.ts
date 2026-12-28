// test-scope: .github/capabilities/pr-checks/read-queue-rules.ts .github/actions/log-api-budget/api-budget.bash .github/scripts/lib/step-runtime.mjs .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/merge-holds/*.mjs .github/scripts/pr-merge/hold-path-classes.json .github/scripts/pr-merge/fixtures/rule-bundle-manifests.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join, relative } from "node:path";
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
const MANIFEST_CASES: readonly {
  readonly name: string;
  readonly manifest: string;
  readonly files: readonly string[] | null;
}[] = JSON.parse(
  readFileSync(
    new URL("../../scripts/pr-merge/fixtures/rule-bundle-manifests.json", import.meta.url),
    "utf8",
  ),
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

const EXECUTABLE = "100755";
const SYMLINK = "120000";
const SUBMODULE = "160000";

function seedQueueRepo(
  dir: string,
  files: Record<string, string | null>,
  modes: Record<string, string> = {},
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
      rmSync(dest, { recursive: true });
      continue;
    }
    mkdirSync(join(dest, ".."), { recursive: true });
    writeFileSync(dest, content);
  }
  execFileSync("git", ["init", "-q", "-b", "main", seed], { env: gitEnv });
  execFileSync("git", ["-C", seed, "add", "-A"], { env: gitEnv });
  for (const [path, mode] of Object.entries(modes)) {
    const object =
      mode === SUBMODULE
        ? "1".repeat(40)
        : execFileSync("git", ["-C", seed, "rev-parse", `:${path}`], {
            env: gitEnv,
            encoding: "utf8",
          }).trim();
    execFileSync(
      "git",
      ["-C", seed, "update-index", "--add", "--cacheinfo", `${mode},${object},${path}`],
      { env: gitEnv },
    );
  }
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

interface SeededRead {
  readonly modes?: Record<string, string>;
  readonly editClone?: (clone: string) => void;
}

function readSeeded(
  dir: string,
  files: Record<string, string | null>,
  { modes, editClone }: SeededRead = {},
) {
  const { baseSha, clone } = seedQueueRepo(dir, files, modes);
  editClone?.(clone);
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

function assertUnreadable({ baseSha, res, logs }: ReturnType<typeof readSeeded>): void {
  assert.equal(res.ok, false);
  assert.equal(existsSync(res.dir), false);
  assert.deepEqual(logs, [
    `::warning::the base commit '${baseSha}' could not be read; ci-status judges the holds.`,
  ]);
}

function corruptObject(clone: string, spec: string): void {
  const object = execFileSync("git", ["-C", clone, "rev-parse", spec], { encoding: "utf8" }).trim();
  const path = join(clone, ".git/objects", object.slice(0, 2), object.slice(2));
  rmSync(path);
  writeFileSync(path, "corrupt");
}

const RULE_MODULE = 'export const from = "base";\n';
const SINGLE_FILE_RULES = { [`${RULE_BUNDLE_DIR}/merge-holds.mjs`]: RULE_MODULE };

test("the base commit's manifest picks the rule files, not the pull request's", () => {
  withTempDir((dir) => {
    const { res } = readSeeded(
      dir,
      {
        ...SINGLE_FILE_RULES,
        [RULE_BUNDLE_MANIFEST]: JSON.stringify(["merge-holds.mjs", "rules/base.mjs"]),
        [`${RULE_BUNDLE_DIR}/rules/base.mjs`]: RULE_MODULE,
      },
      {
        editClone: (clone) =>
          writeFileSync(
            join(clone, RULE_BUNDLE_MANIFEST),
            JSON.stringify(["hold-path-classes.json"]),
          ),
      },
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
      [`${RULE_BUNDLE_DIR}/merge-holds`]: null,
      ...SINGLE_FILE_RULES,
    });
    assert.equal(res.ok, true);
    assert.equal(readFileSync(join(res.dir, "merge-holds.mjs"), "utf8"), RULE_MODULE);
    assert.ok(existsSync(join(res.dir, "hold-path-classes.json")));
    assert.equal(existsSync(join(res.dir, "merge-holds")), false);
  });
});

const DEEP_RULE = `${RULE_BUNDLE_DIR}/rules/deep.mjs`;

for (const { name, manifest, files } of MANIFEST_CASES) {
  const outcome = files === null ? "no rules are read" : "the listed files are read";
  test(`${outcome} when the base commit's manifest ${name}`, () => {
    withTempDir((dir) => {
      const read = readSeeded(dir, {
        ...SINGLE_FILE_RULES,
        [RULE_BUNDLE_MANIFEST]: manifest,
        [DEEP_RULE]: RULE_MODULE,
      });
      if (files === null) {
        assertUnreadable(read);
        return;
      }
      assert.equal(read.res.ok, true);
      const written = readdirSync(read.res.dir, { recursive: true, withFileTypes: true })
        .filter((entry) => entry.isFile() && entry.name !== "api-budget.bash")
        .map((entry) => relative(read.res.dir, join(entry.parentPath, entry.name)));
      assert.deepEqual(new Set(written), new Set(files));
    });
  });
}

test("no rules are read when the base commit lacks a file its manifest lists", () => {
  withTempDir((dir) => {
    assertUnreadable(
      readSeeded(dir, {
        ...SINGLE_FILE_RULES,
        [RULE_BUNDLE_MANIFEST]: '["merge-holds.mjs","absent.mjs"]',
      }),
    );
  });
});

for (const [name, listed] of [
  ["every split module", ["merge-holds.mjs"]],
  [
    "one split module",
    RULE_BUNDLE_FILES.filter((file: string) => file !== "merge-holds/line-output.mjs"),
  ],
  [
    "the hold path classes",
    RULE_BUNDLE_FILES.filter((file: string) => file !== "hold-path-classes.json"),
  ],
] as const) {
  test(`no rules are read when the base commit's manifest omits ${name}`, () => {
    withTempDir((dir) => {
      const read = readSeeded(dir, { [RULE_BUNDLE_MANIFEST]: JSON.stringify(listed) });
      assertUnreadable(read);
      assert.equal(existsSync(join(dir, "github-output")), false);
    });
  });
}

test("files left by an earlier read do not complete an incomplete manifest", () => {
  withTempDir((dir) => {
    copyRuleBundle(join(dir, "runner/queue-rules"));
    assertUnreadable(readSeeded(dir, { [RULE_BUNDLE_MANIFEST]: '["merge-holds.mjs"]' }));
  });
});

test("no rules are read when the base commit has the split modules but no manifest", () => {
  withTempDir((dir) => {
    assertUnreadable(readSeeded(dir, { [RULE_BUNDLE_MANIFEST]: null }));
  });
});

for (const [name, path] of [
  ["manifest", RULE_BUNDLE_MANIFEST],
  ["rule folder", RULE_BUNDLE_DIR],
  ["listed rule file", `${RULE_BUNDLE_DIR}/merge-holds/cli.mjs`],
] as const) {
  test(`no rules are read when the base commit's ${name} is unreadable`, () => {
    withTempDir((dir) => {
      assertUnreadable(
        readSeeded(dir, {}, { editClone: (clone) => corruptObject(clone, `HEAD:${path}`) }),
      );
    });
  });
}

test("no rules are read when config/ is unreadable, whatever docs/conventions/ says", () => {
  withTempDir((dir) => {
    const yaml = "merge:\n  pin-hold: true\n";
    assertUnreadable(
      readSeeded(
        dir,
        { "config/pr-pipeline.yaml": yaml, "docs/conventions/pr-pipeline.yaml": `${yaml}# old\n` },
        { editClone: (clone) => corruptObject(clone, "HEAD:config/pr-pipeline.yaml") },
      ),
    );
  });
});

const LISTS_DEEP_RULE = JSON.stringify(["merge-holds.mjs", "rules/deep.mjs"]);

for (const [kind, mode] of [
  ["symlink", SYMLINK],
  ["submodule", SUBMODULE],
] as const) {
  for (const [name, path] of [
    ["manifest", RULE_BUNDLE_MANIFEST],
    ["listed rule file", DEEP_RULE],
  ] as const) {
    test(`no rules are read when the base commit's ${name} is a ${kind}`, () => {
      withTempDir((dir) => {
        assertUnreadable(
          readSeeded(
            dir,
            {
              ...SINGLE_FILE_RULES,
              [RULE_BUNDLE_MANIFEST]: LISTS_DEEP_RULE,
              [DEEP_RULE]: RULE_MODULE,
            },
            { modes: { [path]: mode } },
          ),
        );
      });
    });
  }
}

test("no rules are read when the base commit's manifest is a directory", () => {
  withTempDir((dir) => {
    assertUnreadable(
      readSeeded(dir, { [RULE_BUNDLE_MANIFEST]: null, [`${RULE_BUNDLE_MANIFEST}/a.json`]: "[]" }),
    );
  });
});

test("no rules are read when the base commit's listed rule file is a directory", () => {
  withTempDir((dir) => {
    assertUnreadable(
      readSeeded(dir, {
        ...SINGLE_FILE_RULES,
        [RULE_BUNDLE_MANIFEST]: LISTS_DEEP_RULE,
        [`${DEEP_RULE}/a.mjs`]: RULE_MODULE,
      }),
    );
  });
});

test("an executable manifest and rule file are read as regular files", () => {
  withTempDir((dir) => {
    const { res } = readSeeded(
      dir,
      {
        ...SINGLE_FILE_RULES,
        [RULE_BUNDLE_MANIFEST]: LISTS_DEEP_RULE,
        [DEEP_RULE]: RULE_MODULE,
      },
      { modes: { [RULE_BUNDLE_MANIFEST]: EXECUTABLE, [DEEP_RULE]: EXECUTABLE } },
    );
    assert.equal(res.ok, true);
    assert.equal(readFileSync(join(res.dir, "rules/deep.mjs"), "utf8"), RULE_MODULE);
  });
});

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
