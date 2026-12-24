import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "../lib/diagram-settings.mjs");
const scratch = mkdtempSync(join(tmpdir(), "diagram-settings-"));
after(() => rmSync(scratch, { recursive: true, force: true }));
const HOME = join(scratch, "home");
mkdirSync(HOME);
const env = {
  ...process.env,
  HOME,
  USERPROFILE: HOME,
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_NOSYSTEM: "1",
};
delete env.CLAUDE_PROJECT_DIR;

const git = (cwd, ...args) => {
  const r = spawnSync(
    "git",
    [
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.com",
      "-c",
      "commit.gpgsign=false",
      "-C",
      cwd,
      ...args,
    ],
    { encoding: "utf8", env },
  );
  assert.equal(r.status, 0, r.stderr);
};
let repos = 0;
function repo({ committed, team = committed, local, origin = true } = {}) {
  const dir = join(scratch, `repo-${++repos}`);
  const conventions = join(dir, "docs/conventions");
  mkdirSync(conventions, { recursive: true });
  git(dir, "init", "-q", "-b", "main");
  writeFileSync(join(dir, "README.md"), "fixture\n");
  if (committed) writeFileSync(join(conventions, "visualization.yaml"), committed);
  git(dir, "add", ".");
  git(dir, "commit", "-q", "-m", "fixture");
  if (origin) {
    git(scratch, "init", "-q", "--bare", "-b", "main", `${dir}.git`);
    git(dir, "remote", "add", "origin", `${dir}.git`);
    git(dir, "push", "-q", "origin", "main");
  }
  rmSync(join(conventions, "visualization.yaml"), { force: true });
  if (team) writeFileSync(join(conventions, "visualization.yaml"), team);
  if (local) writeFileSync(join(conventions, "visualization.local.yaml"), local);
  return dir;
}
function lines(cwd, key, option = "", more = {}) {
  const r = spawnSync(process.execPath, [SCRIPT, key, "--option", option], {
    cwd,
    encoding: "utf8",
    env: { ...env, ...more },
  });
  assert.equal(r.status, 0, r.stderr);
  return r.stdout.trimEnd().split("\n");
}
const TEAM = "docs/conventions/visualization.yaml";
const LOCAL = "docs/conventions/visualization.local.yaml";

test("hosted_canvas: deny from any one layer wins over allow in the others", () => {
  const allow = "hosted_canvas: allow\n";
  const deny = "hosted_canvas: deny\n";
  assert.deepEqual(lines(repo({ committed: allow, local: allow }), "hosted_canvas", "deny"), [
    "hosted_canvas: deny (the hosted_canvas option)",
  ]);
  assert.deepEqual(
    lines(repo({ committed: allow, team: deny, local: allow }), "hosted_canvas", "allow"),
    [`hosted_canvas: deny (${TEAM})`],
  );
  assert.deepEqual(lines(repo({ committed: allow, local: deny }), "hosted_canvas", "allow"), [
    `hosted_canvas: deny (${LOCAL})`,
  ]);
  for (const team of [allow, undefined]) {
    const dir = repo({ committed: deny, team: deny });
    rmSync(join(dir, TEAM));
    if (team) writeFileSync(join(dir, TEAM), team);
    assert.deepEqual(
      lines(dir, "hosted_canvas", "allow"),
      [`hosted_canvas: deny (${TEAM} on the default branch)`],
      "a branch cannot drop it",
    );
  }
});

test("hosted_canvas: allow only when every layer and the default branch were read", () => {
  assert.deepEqual(lines(repo(), "hosted_canvas", "${user_config.hosted_canvas}"), [
    "hosted_canvas: allow (plugin default)",
  ]);
  assert.deepEqual(lines(repo({ committed: "hosted_canvas: allow\n" }), "hosted_canvas"), [
    `hosted_canvas: allow (${TEAM})`,
  ]);
  assert.match(
    lines(repo({ origin: false }), "hosted_canvas", "allow")[0],
    /^hosted_canvas: deny \(default-branch read failed: git ls-remote/,
  );
});

test("hosted_canvas: an unknown value is named and dropped, a file that does not parse counts as deny", () => {
  const dropped = lines(repo({ committed: "hosted_canvas: maybe\n" }), "hosted_canvas", "allow");
  assert.match(dropped[0], /"hosted_canvas": "maybe" is not one of/);
  assert.equal(dropped.at(-1), "hosted_canvas: allow (the hosted_canvas option)");
  const broken = lines(repo({ local: "hosted_canvas: [\n" }), "hosted_canvas", "allow");
  assert.equal(broken.at(-1), `hosted_canvas: deny (${LOCAL} could not be read)`);
});

test("no file counts outside a repository, at the home directory or above it", () => {
  const plain = join(scratch, "plain");
  mkdirSync(join(plain, "docs/conventions"), { recursive: true });
  writeFileSync(join(plain, TEAM), "hosted_canvas: deny\n");
  assert.deepEqual(lines(plain, "hosted_canvas", "allow"), [
    "hosted_canvas: allow (the hosted_canvas option)",
  ]);
  const dir = repo({ committed: "hosted_canvas: deny\n" });
  assert.deepEqual(lines(dir, "hosted_canvas", "allow", { HOME: dir, USERPROFILE: dir }), [
    "hosted_canvas: allow (the hosted_canvas option)",
  ]);
});

test("hosted_canvas: deny when git itself cannot read the repository", () => {
  const dir = repo({ committed: "hosted_canvas: deny\n" });
  assert.deepEqual(lines(dir, "hosted_canvas", "allow", { PATH: join(scratch, "no-git") }), [
    "hosted_canvas: deny (git could not read the repository: ENOENT)",
  ]);
  assert.match(
    lines(dir, "hosted_canvas", "allow", { GIT_TEST_ASSUME_DIFFERENT_OWNER: "1" })[0],
    /^hosted_canvas: deny \(git could not read the repository: fatal: detected dubious ownership/,
  );
});

test("a wrong key or a missing flag is a usage error", () => {
  for (const args of [["medium", "--option", "x"], ["hosted_canvas", "deny"], []]) {
    assert.equal(spawnSync(process.execPath, [SCRIPT, ...args], { env }).status, 2, args.join(" "));
  }
});

test("hosted_canvas: config/visualization.yaml and config/visualization.local.yaml take precedence over docs/conventions", () => {
  const dir = repo({ committed: "hosted_canvas: allow\n" });
  mkdirSync(join(dir, "config"), { recursive: true });
  writeFileSync(join(dir, "config/visualization.yaml"), "hosted_canvas: deny\n");
  git(dir, "add", "config/visualization.yaml");
  git(dir, "commit", "-q", "-m", "config deny");
  git(dir, "push", "-q", "origin", "main");
  assert.deepEqual(lines(dir, "hosted_canvas", "allow"), [
    "hosted_canvas: deny (config/visualization.yaml)",
  ]);
  rmSync(join(dir, "config/visualization.yaml"));
  assert.deepEqual(lines(dir, "hosted_canvas", "allow"), [
    "hosted_canvas: deny (config/visualization.yaml on the default branch)",
  ]);
  const localDir = repo({ committed: "hosted_canvas: allow\n" });
  mkdirSync(join(localDir, "config"), { recursive: true });
  writeFileSync(join(localDir, "config/visualization.yaml"), "hosted_canvas: allow\n");
  writeFileSync(join(localDir, "config/visualization.local.yaml"), "hosted_canvas: deny\n");
  assert.deepEqual(lines(localDir, "hosted_canvas", "allow"), [
    "hosted_canvas: deny (config/visualization.local.yaml)",
  ]);
  const mixedDir = repo({ committed: "hosted_canvas: allow\n", local: "hosted_canvas: deny\n" });
  mkdirSync(join(mixedDir, "config"), { recursive: true });
  writeFileSync(join(mixedDir, "config/visualization.yaml"), "hosted_canvas: allow\n");
  assert.deepEqual(lines(mixedDir, "hosted_canvas", "allow"), [`hosted_canvas: deny (${LOCAL})`]);
  writeFileSync(join(mixedDir, "config/visualization.local.yaml"), "hosted_canvas: allow\n");
  assert.deepEqual(
    lines(mixedDir, "hosted_canvas", "allow"),
    [`hosted_canvas: deny (${LOCAL})`],
    "untracked allow in config/ never masks deny in docs/conventions/",
  );
  git(mixedDir, "add", "config/visualization.local.yaml");
  git(mixedDir, "commit", "-q", "-m", "tracked local allow");
  assert.deepEqual(
    lines(mixedDir, "hosted_canvas", "allow"),
    [`hosted_canvas: deny (${LOCAL})`],
    "committed config/visualization.local.yaml never masks untracked docs/conventions/ deny",
  );
  const committedLocalDeny = repo({ committed: "hosted_canvas: allow\n" });
  mkdirSync(join(committedLocalDeny, "config"), { recursive: true });
  writeFileSync(
    join(committedLocalDeny, "config/visualization.local.yaml"),
    "hosted_canvas: deny\n",
  );
  git(committedLocalDeny, "add", "config/visualization.local.yaml");
  git(committedLocalDeny, "commit", "-q", "-m", "committed local deny");
  assert.deepEqual(
    lines(committedLocalDeny, "hosted_canvas", "allow"),
    ["hosted_canvas: deny (config/visualization.local.yaml)"],
    "committed local deny still resolves deny",
  );
  const partialTeam = repo({ committed: "hosted_canvas: deny\n" });
  mkdirSync(join(partialTeam, "config"), { recursive: true });
  writeFileSync(join(partialTeam, "config/visualization.yaml"), "diagram_target: auto\n");
  git(partialTeam, "add", "config/visualization.yaml");
  git(partialTeam, "commit", "-q", "-m", "partial config team");
  git(partialTeam, "push", "-q", "origin", "main");
  assert.deepEqual(
    lines(partialTeam, "hosted_canvas", "allow"),
    [`hosted_canvas: deny (${TEAM})`],
    "partial config/ team file never drops docs/conventions/ deny",
  );
});
