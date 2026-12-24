import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  mkdirSync,
  mkdtempSync,
  readFileSync,
  renameSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";
const SCRIPT = fileURLToPath(new URL("./transcript-scope.mjs", import.meta.url));
const TEMP = mkdtempSync(join(tmpdir(), "transcript-scope-"));
after(() => rmSync(TEMP, { recursive: true, force: true }));

const FILE = "docs/conventions/session-flow.yaml";
const { transcript_scope: SPEC } = JSON.parse(
  readFileSync(new URL("../schemas/session-flow.schema.json", import.meta.url), "utf8"),
).properties;
let count = 0;
function repo(yaml) {
  const dir = join(TEMP, `r${count++}`);
  mkdirSync(join(dir, "docs", "conventions"), { recursive: true });
  spawnSync("git", ["init", "-q", dir]);
  if (yaml !== undefined) writeFileSync(join(dir, FILE), yaml);
  return dir;
}
function run(args, dir, home = join(TEMP, "home")) {
  const done = spawnSync(process.execPath, [SCRIPT, ...args], {
    cwd: dir,
    encoding: "utf8",
    env: { ...process.env, HOME: home, USERPROFILE: home },
  });
  return done.status === 0 ? done.stdout.trimEnd().split("\n") : [`exit ${done.status}`];
}
const resolve = (yaml, user) => run(user === undefined ? [] : [user], repo(yaml));

test("one layer alone decides, and an unrendered option counts as unset", () => {
  assert.deepEqual(resolve(undefined), [`transcript_scope: ${SPEC.default} (default)`]);
  assert.deepEqual(resolve(undefined, "${user_config.transcript_scope}"), [
    "transcript_scope: worktree (default)",
  ]);
  for (const value of SPEC.enum)
    assert.deepEqual(resolve(undefined, value), [`transcript_scope: ${value} (user option)`]);
  assert.deepEqual(resolve("wip_commit: true\n", "repo"), ["transcript_scope: repo (user option)"]);
});

test("with both layers the narrower wins, so a repository never widens a scan", () => {
  assert.deepEqual(resolve("transcript_scope: all\n"), [
    `transcript_scope: worktree (user option unset; ${FILE} says all)`,
  ]);
  assert.deepEqual(resolve("transcript_scope: all\n", "repo"), [
    `transcript_scope: repo (user option; ${FILE} says all)`,
  ]);
  assert.deepEqual(resolve("transcript_scope: worktree\n", "all"), [
    `transcript_scope: worktree (${FILE}; user option says all)`,
  ]);
});

test("an invalid layer is named and resolves the default", () => {
  for (const yaml of [
    "transcript_scope: wide\n",
    "transcript_scope:\n",
    "transcript_scope: [all]\n",
  ]) {
    const [line, dropped] = resolve(yaml, "all");
    assert.equal(line, `transcript_scope: worktree (default; ${FILE} is invalid)`);
    assert.match(dropped, /^dropped: transcript_scope=/);
  }
  const [line, dropped] = resolve("transcript_scope: all\n", "wide");
  assert.equal(line, `transcript_scope: worktree (user option unset; ${FILE} says all)`);
  assert.match(dropped, /from the user option/);
});

test("a file that does not parse is dropped without quoting it", () => {
  const lines = resolve("transcript_scope: all\nhunter2 is not yaml\n", "all");
  assert.equal(lines[0], `transcript_scope: worktree (default; ${FILE} is invalid)`);
  assert.equal(lines[1], `dropped: ${FILE} does not parse at line 2`);
});

test("a settings file or folder that is a symlink is not read", {
  skip: process.platform === "win32",
}, () => {
  const outside = join(TEMP, "outside");
  mkdirSync(outside);
  writeFileSync(join(outside, "session-flow.yaml"), "transcript_scope: hunter2\n");
  const linkedFile = repo();
  symlinkSync(join(outside, "session-flow.yaml"), join(linkedFile, FILE));
  const linkedFolder = repo();
  renameSync(join(linkedFolder, "docs", "conventions"), join(linkedFolder, "moved"));
  symlinkSync(outside, join(linkedFolder, "docs", "conventions"));
  for (const dir of [linkedFile, linkedFolder]) {
    assert.deepEqual(run(["all"], dir), [
      `transcript_scope: worktree (default; ${FILE} is invalid)`,
      `dropped: ${FILE} is reached through a symlink or is not a regular file`,
    ]);
  }
});

test("the repository file is skipped when the git root is or holds the home directory", () => {
  const dir = repo("transcript_scope: all\n");
  for (const home of [dir, join(dir, "me")]) {
    assert.match(
      run(["repo"], dir, home)[0],
      /^transcript_scope: repo \(user option; repository file skipped/,
    );
  }
});

test("a second argument is a usage error", () => {
  assert.deepEqual(run(["repo", "all"], repo()), ["exit 2"]);
});

test("config/session-flow.yaml takes precedence over docs/conventions/session-flow.yaml", () => {
  const dir = repo("transcript_scope: all\n");
  mkdirSync(join(dir, "config"), { recursive: true });
  writeFileSync(join(dir, "config", "session-flow.yaml"), "transcript_scope: worktree\n");
  assert.deepEqual(run(["all"], dir), [
    "transcript_scope: worktree (config/session-flow.yaml; user option says all)",
  ]);
});
