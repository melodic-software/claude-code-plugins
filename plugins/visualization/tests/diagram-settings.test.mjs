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
const env = { ...process.env, HOME, USERPROFILE: HOME, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
delete env.CLAUDE_PROJECT_DIR;

const git = (cwd, ...args) => {
  const r = spawnSync("git", ["-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", "-C", cwd, ...args], { encoding: "utf8", env });
  assert.equal(r.status, 0, r.stderr);
};
let repos = 0;
/** A repository whose origin's default branch holds `committed`, with `team` and `local` in the working tree. */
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
  const r = spawnSync(process.execPath, [SCRIPT, key, "--option", option], { cwd, encoding: "utf8", env: { ...env, ...more } });
  assert.equal(r.status, 0, r.stderr);
  return r.stdout.trimEnd().split("\n");
}
const TEAM = "docs/conventions/visualization.yaml";
const LOCAL = "docs/conventions/visualization.local.yaml";

test("hosted_canvas: deny from any one layer wins over allow in the others", () => {
  const allow = "hosted_canvas: allow\n";
  const deny = "hosted_canvas: deny\n";
  assert.deepEqual(lines(repo({ committed: allow, local: allow }), "hosted_canvas", "deny"), ["hosted_canvas: deny (the hosted_canvas option)"]);
  assert.deepEqual(lines(repo({ committed: allow, team: deny, local: allow }), "hosted_canvas", "allow"), [`hosted_canvas: deny (${TEAM})`]);
  assert.deepEqual(lines(repo({ committed: allow, local: deny }), "hosted_canvas", "allow"), [`hosted_canvas: deny (${LOCAL})`]);
  for (const team of [allow, undefined]) {
    const dir = repo({ committed: deny, team: deny });
    rmSync(join(dir, TEAM));
    if (team) writeFileSync(join(dir, TEAM), team);
    assert.deepEqual(lines(dir, "hosted_canvas", "allow"), [`hosted_canvas: deny (${TEAM} on the default branch)`], "a branch cannot drop it");
  }
});

test("hosted_canvas: allow only when every layer and the default branch were read", () => {
  assert.deepEqual(lines(repo(), "hosted_canvas", "${user_config.hosted_canvas}"), ["hosted_canvas: allow (plugin default)"]);
  assert.deepEqual(lines(repo({ committed: "hosted_canvas: allow\n" }), "hosted_canvas"), [`hosted_canvas: allow (${TEAM})`]);
  assert.match(lines(repo({ origin: false }), "hosted_canvas", "allow")[0], /^hosted_canvas: deny \(default-branch read failed: git ls-remote/);
});

test("hosted_canvas: an unknown value is named and dropped, a file that does not parse counts as deny", () => {
  const dropped = lines(repo({ committed: "hosted_canvas: maybe\n" }), "hosted_canvas", "allow");
  assert.match(dropped[0], /"hosted_canvas": "maybe" is not one of/);
  assert.equal(dropped.at(-1), "hosted_canvas: allow (the hosted_canvas option)");
  const broken = lines(repo({ local: "hosted_canvas: [\n" }), "hosted_canvas", "allow");
  assert.equal(broken.at(-1), `hosted_canvas: deny (${LOCAL} could not be read)`);
});

test("diagram_target: the later layer wins and an invalid value drops only its layer", () => {
  assert.deepEqual(lines(repo({ origin: false }), "diagram_target"), ["diagram_target: auto (plugin default)"]);
  assert.deepEqual(lines(repo({ committed: "diagram_target: tldraw\n", local: "diagram_target: excalidraw\n" }), "diagram_target", "terminal"), [`diagram_target: excalidraw (${LOCAL})`]);
  const out = lines(repo({ committed: "diagram_target: tldraw\n", local: "diagram_target: paper\n" }), "diagram_target", "terminal");
  assert.match(out[0], /"paper" is not one of/);
  assert.equal(out[1], `diagram_target: tldraw (${TEAM})`);
});

test("native_suggestions: the highest layer that sets it decides, and an invalid value there means on", () => {
  assert.deepEqual(lines(repo({ origin: false }), "native_suggestions"), ["native_suggestions: on (plugin default)"]);
  assert.deepEqual(lines(repo({ committed: "native_suggestions: off\n" }), "native_suggestions", "on"), [`native_suggestions: off (${TEAM})`]);
  const out = lines(repo({ committed: "native_suggestions: off\n", local: "native_suggestions: never\n" }), "native_suggestions", "off");
  assert.match(out[0], /"never" is not one of/);
  assert.equal(out[1], `native_suggestions: on (${LOCAL} is not valid)`);
});

test("no file counts outside a repository, at the home directory or above it", () => {
  const plain = join(scratch, "plain");
  mkdirSync(join(plain, "docs/conventions"), { recursive: true });
  writeFileSync(join(plain, TEAM), "hosted_canvas: deny\n");
  assert.deepEqual(lines(plain, "hosted_canvas", "allow"), ["hosted_canvas: allow (the hosted_canvas option)"]);
  const dir = repo({ committed: "hosted_canvas: deny\n" });
  assert.deepEqual(lines(dir, "hosted_canvas", "allow", { HOME: dir, USERPROFILE: dir }), ["hosted_canvas: allow (the hosted_canvas option)"]);
});

test("hosted_canvas: deny when git itself cannot read the repository", () => {
  const dir = repo({ committed: "hosted_canvas: deny\n" });
  assert.deepEqual(lines(dir, "hosted_canvas", "allow", { PATH: join(scratch, "no-git") }), ["hosted_canvas: deny (git could not read the repository: ENOENT)"]);
  assert.match(lines(dir, "hosted_canvas", "allow", { GIT_TEST_ASSUME_DIFFERENT_OWNER: "1" })[0], /^hosted_canvas: deny \(git could not read the repository: fatal: detected dubious ownership/);
  assert.deepEqual(lines(dir, "diagram_target", "terminal", { PATH: join(scratch, "no-git") }), ["settings files not read, git failed: ENOENT", "diagram_target: terminal (the diagram_target option)"]);
});

test("a wrong key or a missing flag is a usage error", () => {
  for (const args of [["medium", "--option", "x"], ["hosted_canvas", "deny"], []]) {
    assert.equal(spawnSync(process.execPath, [SCRIPT, ...args], { env }).status, 2, args.join(" "));
  }
});
