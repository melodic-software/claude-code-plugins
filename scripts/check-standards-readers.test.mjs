// test-scope: scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdirSync, renameSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/test-tmp.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const SCRIPT = path.join(import.meta.dirname, "check-standards-readers.mjs");
const OWN_URL = "https://github.com/melodic-software/claude-code-plugins";
const RECORD = "schemas/ecosystem-commands/record.json";
const MOVED_RECORD = "schemas/records/record.json";
const HOOK = "plugins/guardrails/hook.sh";
const GUIDANCE_CHECK = "plugins/engineering-guidance/scripts/check.mjs";
const COMMIT_TEST = "components/commit-convention/commit-convention.test.sh";
const COMMIT_TEST_PACKAGE = "components/pr-convention-policy";

const git = (folder, ...args) => execFileSync("git", ["-C", folder, ...args], { stdio: "pipe" });

function writeFiles(folder, files) {
  for (const [name, text] of Object.entries(files)) {
    mkdirSync(path.join(folder, path.dirname(name)), { recursive: true });
    writeFileSync(path.join(folder, name), text);
  }
}

function makeRepository(folder, files) {
  mkdirSync(folder);
  git(folder, "init", "--quiet", "--initial-branch=main");
  writeFiles(folder, files);
  git(folder, "add", "--all");
  git(folder, "commit", "--quiet", "--message=main");
  return folder;
}

const packageFiles = (folder) => {
  const fixture = { name: "fixture", version: "1.0.0" };
  return {
    [`${folder}/package.json`]: JSON.stringify(fixture),
    [`${folder}/package-lock.json`]: JSON.stringify({
      ...fixture,
      lockfileVersion: 3,
      packages: { "": fixture },
    }),
  };
};

const checkoutStep = (inputs) => ({
  uses: "actions/checkout@v7",
  with: { repository: "melodic-software/claude-code-plugins", ...inputs },
});

function writeStandards(folder, { records, checkedOut, patterns = [] }) {
  const steps = [
    checkoutStep({ "sparse-checkout": checkedOut.join("\n") }),
    ...patterns.map((pattern) =>
      checkoutStep({ "sparse-checkout": pattern, "sparse-checkout-cone-mode": false }),
    ),
  ];
  writeFiles(folder, {
    ...packageFiles("distribution"),
    ...packageFiles(COMMIT_TEST_PACKAGE),
    ".github/workflows/checks.yml": JSON.stringify({
      jobs: { policies: { steps: [{ parallel: steps }] } },
    }),
    "docs/conventions/ecosystems/ecosystem-commands.test.mjs": `
      import { existsSync } from "node:fs";
      const found = ${JSON.stringify(records)}.some((file) => existsSync(process.env.CLAUDE_CODE_PLUGINS_DIR + "/" + file));
      if (!found) throw new Error("the record is missing");
    `,
    [COMMIT_TEST]: `
      plugins="$(mktemp -d)"
      trap 'rm -rf "$plugins"' EXIT
      git clone -q --depth 1 --filter=blob:none --sparse ${OWN_URL} "$plugins" &&
      git -C "$plugins" sparse-checkout set plugins/guardrails; bash "$plugins/${HOOK}"
    `,
  });
}

const READS_OLD_PLACE = {
  records: [RECORD],
  checkedOut: ["schemas/ecosystem-commands", "plugins/engineering-guidance"],
};

function setUp({ standards = READS_OLD_PLACE } = {}) {
  const root = tempDir("standards-readers-test-");
  const globalConfig = path.join(root, "gitconfig");
  const ciWorkflows = path.join(root, "ci-workflows");
  writeFileSync(
    globalConfig,
    `[user]\n\tname = fixture\n\temail = fixture@example.invalid\n[url "file://${ciWorkflows}"]\n\tinsteadOf = https://github.com/melodic-software/ci-workflows\n`,
  );
  process.env.GIT_CONFIG_GLOBAL = globalConfig;
  makeRepository(ciWorkflows, { "README.md": "fixture\n" });
  const origin = makeRepository(path.join(root, "origin"), {
    [RECORD]: "{}\n",
    [HOOK]: "exit 0\n",
    [GUIDANCE_CHECK]: "",
    "README.md": "fixture\n",
  });
  const change = path.join(root, "change");
  execFileSync("git", ["clone", "--quiet", origin, change]);
  const standardsDir = path.join(root, "standards");
  writeStandards(standardsDir, standards);
  return { origin, change, standardsDir };
}

function check({ change, standardsDir }) {
  git(change, "commit", "--quiet", "--all", "--message=change");
  const { NODE_TEST_CONTEXT: _, ...env } = process.env;
  return spawnSync(process.execPath, [SCRIPT, "origin/main"], {
    cwd: change,
    encoding: "utf8",
    env: { ...env, STANDARDS_DIR: standardsDir },
  });
}

function move(change, from, to) {
  mkdirSync(path.join(change, path.dirname(to)), { recursive: true });
  git(change, "mv", from, to);
}

test("names a moved file that standards still reads at its old place", () => {
  const repositories = setUp();
  move(repositories.change, RECORD, MOVED_RECORD);
  const { status, stderr } = check(repositories);
  assert.equal(status, 1, stderr);
  assert.match(
    stderr,
    new RegExp(`${RECORD} moved to ${MOVED_RECORD}\\. .*Fix: first merge .* Not a fix: `),
  );
});

test("asks to correct a file here when only its content broke a check", () => {
  const repositories = setUp();
  writeFiles(repositories.change, { [HOOK]: "echo planted; exit 1\n" });
  const { status, stderr } = check(repositories);
  assert.equal(status, 1, stderr);
  assert.match(
    stderr,
    new RegExp(
      `planted\n[^]*::error::${HOOK} changed\\. .*Fix: correct the files here .* Not a fix: `,
    ),
  );
});

test("asks to update a branch from main when main changed the same folders later", () => {
  const repositories = setUp({
    standards: {
      records: [MOVED_RECORD],
      checkedOut: [...READS_OLD_PLACE.checkedOut, "schemas/records"],
    },
  });
  move(repositories.origin, RECORD, MOVED_RECORD);
  git(repositories.origin, "commit", "--quiet", "--message=move");
  git(repositories.change, "fetch", "--quiet");
  writeFiles(repositories.change, { [GUIDANCE_CHECK]: "process.exitCode = 0;\n" });
  const { status, stderr } = check(repositories);
  assert.equal(status, 1, stderr);
  assert.match(
    stderr,
    new RegExp(
      `::error::${GUIDANCE_CHECK} changed\\. .*Fix: main changed .* first update this branch`,
    ),
  );
  assert.doesNotMatch(stderr, / moved to | is gone/);
});

test("names a deleted file that a standards test clones by itself", () => {
  const repositories = setUp();
  git(repositories.change, "rm", "--quiet", HOOK);
  const { status, stderr } = check(repositories);
  assert.equal(status, 1, stderr);
  assert.match(stderr, new RegExp(`${HOOK} is gone\\. components/commit-convention/`));
});

test("passes a move that standards already follows", () => {
  const repositories = setUp({
    standards: {
      records: [RECORD, MOVED_RECORD],
      checkedOut: [...READS_OLD_PLACE.checkedOut, "schemas/records"],
    },
  });
  move(repositories.change, RECORD, MOVED_RECORD);
  const { status, stdout, stderr } = check(repositories);
  assert.equal(status, 0, stderr);
  assert.match(stdout, /pass with this change: docs\/conventions\/ecosystems\//);
});

test("reads the folders of standards beside a checkout by file pattern", () => {
  const repositories = setUp({
    standards: { ...READS_OLD_PLACE, patterns: ["*.py\n/pyrightconfig.json"] },
  });
  writeFiles(repositories.change, { [GUIDANCE_CHECK]: "process.exitCode = 0;\n" });
  const { status, stdout, stderr } = check(repositories);
  assert.equal(status, 0, stderr);
  assert.match(stdout, /pass with this change: docs\/conventions\/ecosystems\//);
});

test("fails a move to a folder that standards does not check out", () => {
  const repositories = setUp({
    standards: { ...READS_OLD_PLACE, records: [RECORD, MOVED_RECORD] },
  });
  move(repositories.change, RECORD, MOVED_RECORD);
  const { status, stderr } = check(repositories);
  assert.equal(status, 1, stderr);
});

test("sees a file whose name is not ASCII", () => {
  const record = "schemas/ecosystem-commands/r\u00e9cord.json";
  const repositories = setUp({ standards: { ...READS_OLD_PLACE, records: [record] } });
  writeFiles(repositories.origin, { [record]: "{}\n" });
  git(repositories.origin, "add", "--all");
  git(repositories.origin, "commit", "--quiet", "--message=record");
  git(repositories.change, "pull", "--quiet");
  git(repositories.change, "rm", "--quiet", record);
  const { status, stderr } = check(repositories);
  assert.equal(status, 1, stderr);
  assert.match(stderr, new RegExp(`${record} is gone`));
});

test("says that a move is unchecked when the check fails with main too", () => {
  const repositories = setUp({ standards: { ...READS_OLD_PLACE, records: ["schemas/gone.json"] } });
  move(repositories.change, RECORD, MOVED_RECORD);
  const { status, stdout, stderr } = check(repositories);
  assert.equal(status, 0, stderr);
  assert.match(
    stdout,
    new RegExp(
      `the record is missing[^]*::warning::.*unchecked by it\\. ${RECORD} moved to ${MOVED_RECORD}`,
    ),
  );
});

test("starts no check when standards reads none of the changed files", () => {
  const repositories = setUp({ standards: { ...READS_OLD_PLACE, records: ["schemas/gone.json"] } });
  writeFiles(repositories.change, { "README.md": "changed\n" });
  const { status, stdout, stderr } = check(repositories);
  assert.equal(status, 0, stderr);
  assert.match(stdout, /^No file changed that a check of melodic-software\/standards reads/);
});

test("passes an unrelated change after standards renames a test and removes a package", () => {
  const repositories = setUp();
  renameSync(
    path.join(repositories.standardsDir, COMMIT_TEST),
    path.join(repositories.standardsDir, "renamed.test.sh"),
  );
  rmSync(path.join(repositories.standardsDir, COMMIT_TEST_PACKAGE), { recursive: true });
  writeFiles(repositories.change, { "README.md": "changed\n" });
  const { status, stdout, stderr } = check(repositories);
  assert.equal(status, 0, stderr);
  assert.match(
    stdout,
    new RegExp(
      `::warning::${COMMIT_TEST} is no longer in .*unchecked by it.*\n^No file changed`,
      "m",
    ),
  );
});
