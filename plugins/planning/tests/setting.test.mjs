import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "..", "scripts", "setting.mjs");
const UNSET = "${user_config.native_suggestions}";
const made = [];
after(() => made.forEach((d) => rmSync(d, { recursive: true, force: true })));

function repo({ team, personal, git = true, files = {} } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "planning-setting-"));
  made.push(dir);
  if (git)
    spawnSync("git", ["init", "-q", dir], {
      env: {
        ...process.env,
        GIT_CONFIG_GLOBAL: process.env.GIT_CONFIG_GLOBAL || "/dev/null",
        GIT_CONFIG_NOSYSTEM: "1",
      },
    });
  const home = join(dir, "docs", "conventions");
  mkdirSync(home, { recursive: true });
  if (team !== undefined) writeFileSync(join(home, "planning.yaml"), team);
  if (personal !== undefined) writeFileSync(join(home, "planning.local.yaml"), personal);
  for (const [path, text] of Object.entries(files)) {
    mkdirSync(dirname(join(dir, path)), { recursive: true });
    writeFileSync(join(dir, path), text);
  }
  return dir;
}

const pointer = (...lines) =>
  `<!-- BEGIN GENERATED: convention-home -->\n${lines.join("\n")}\n<!-- END GENERATED: convention-home -->\n`;

function get(root, { user = UNSET, key = "native_suggestions", projectDir, cwd, extra = [] } = {}) {
  const env = { ...process.env };
  delete env.CLAUDE_PROJECT_DIR;
  if (projectDir) env.CLAUDE_PROJECT_DIR = projectDir;
  const args = [SCRIPT, "get", key, "--user", user, ...(root ? ["--root", root] : []), ...extra];
  const r = spawnSync(process.execPath, args, { encoding: "utf8", env, cwd });
  return { status: r.status, lines: r.stdout.trim().split("\n"), stderr: r.stderr };
}

test("team planning.yaml off resolves off from the team layer", () => {
  const r = get(repo({ team: "native_suggestions: off\n" }));
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(r.lines, ["native_suggestions=off (team)"]);
});

test("personal planning.local.yaml on wins over team off", () => {
  const r = get(repo({ team: "native_suggestions: off\n", personal: "native_suggestions: on\n" }));
  assert.deepEqual(r.lines, ["native_suggestions=on (personal)"]);
});

test("team off wins over the user option on", () => {
  const r = get(repo({ team: "native_suggestions: off\n" }), { user: "on" });
  assert.deepEqual(r.lines, ["native_suggestions=off (team)"]);
});

test("an invalid personal value is named and dropped to the default, never the lower team value", () => {
  const r = get(
    repo({ team: "native_suggestions: off\n", personal: "native_suggestions: sometimes\n" }),
  );
  assert.equal(r.lines[0], "native_suggestions=on (default)");
  assert.equal(r.lines.length, 2, "one line names the dropped layer");
  assert.match(r.lines[1], /^native_suggestions: dropped personal layer: .*sometimes/);
});

test("an invalid team value under a valid personal value leaves the personal value", () => {
  const r = get(
    repo({ team: "native_suggestions: maybe\n", personal: "native_suggestions: off\n" }),
  );
  assert.equal(r.lines[0], "native_suggestions=off (personal)");
  assert.match(r.lines[1], /dropped team layer: .*maybe/);
});

test("an invalid user option is dropped and the default applies", () => {
  const r = get(repo(), { user: "nope" });
  assert.equal(r.lines[0], "native_suggestions=on (default)");
  assert.match(r.lines[1], /dropped user layer: .*nope/);
});

test("the user option off applies when no file sets the key", () => {
  assert.deepEqual(get(repo()).lines, ["native_suggestions=on (default)"]);
  assert.deepEqual(get(repo(), { user: "off" }).lines, ["native_suggestions=off (user)"]);
});

test("--default is the value when no layer sets the key, and every layer still beats it", () => {
  const bare = repo();
  const extra = ["--default", "off"];
  assert.deepEqual(get(bare, { extra }).lines, ["native_suggestions=off (default)"]);
  assert.deepEqual(get(bare, { user: "auto", extra }).lines, ["native_suggestions=off (default)"]);
  assert.deepEqual(get(bare, { user: "auto" }).lines, ["native_suggestions=on (default)"]);
  assert.deepEqual(get(bare, { user: "on", extra }).lines, ["native_suggestions=on (user)"]);
  assert.deepEqual(get(repo({ team: "native_suggestions: on\n" }), { extra }).lines, [
    "native_suggestions=on (team)",
  ]);
  const dropped = get(repo({ team: "native_suggestions: maybe\n" }), { extra });
  assert.equal(dropped.lines[0], "native_suggestions=on (default)");
  const bad = get(bare, { extra: ["--default", "nope"] });
  assert.equal(bad.status, 2);
  assert.match(bad.stderr, /--default "nope" is not a native_suggestions value \(on, off\)/);
});

test("an unexpanded user_config token is unset", () => {
  assert.deepEqual(get(repo({ team: "plan_store: local\n" }), { user: UNSET }).lines, [
    "native_suggestions=on (default)",
  ]);
});

test("a user value equal to the default is reported as the default", () => {
  assert.deepEqual(get(repo(), { user: "on" }).lines, ["native_suggestions=on (default)"]);
});

test("a root, CLAUDE_PROJECT_DIR or working directory inside the repository is anchored at its git toplevel", () => {
  const dir = repo({ team: "native_suggestions: off\n", files: { "plugins/x/README.md": "x\n" } });
  const sub = join(dir, "plugins", "x");
  assert.deepEqual(get(sub).lines, ["native_suggestions=off (team)"], "--root at a subdirectory");
  assert.deepEqual(
    get(null, { projectDir: sub }).lines,
    ["native_suggestions=off (team)"],
    "CLAUDE_PROJECT_DIR at a subdirectory",
  );
  assert.deepEqual(
    get(null, { cwd: sub }).lines,
    ["native_suggestions=off (team)"],
    "working directory in a subdirectory",
  );
});

test("a bound convention home is read instead of docs/conventions", () => {
  const dir = repo({
    files: {
      "AGENTS.md": pointer("Team conventions live in `team/conventions`."),
      "team/conventions/planning.yaml": "native_suggestions: off\n",
    },
  });
  assert.deepEqual(get(dir).lines, ["native_suggestions=off (team)"]);
});

test("a malformed convention-home pointer skips both file layers and names the cause", () => {
  const dir = repo({
    team: "native_suggestions: off\n",
    files: { "AGENTS.md": pointer("Home: `docs/conventions`", "Home: `docs/conventions`") },
  });
  const r = get(dir);
  assert.equal(r.lines[0], "native_suggestions=on (default)");
  assert.match(
    r.lines[1],
    /^native_suggestions: file layers skipped: the convention home is unresolved/,
  );
});

test("a personal file that does not parse drops that layer to the default, never the lower team value", () => {
  const r = get(repo({ team: "native_suggestions: off\n", personal: "- off\n" }));
  assert.equal(r.lines[0], "native_suggestions=on (default)");
  assert.match(r.lines[1], /^native_suggestions: dropped personal layer: /);
});

test("outside a git work tree the file layers are skipped", () => {
  assert.deepEqual(get(repo({ team: "native_suggestions: off\n", git: false })).lines, [
    "native_suggestions=on (default)",
  ]);
});

test("a key the command does not resolve is a usage error", () => {
  const r = get(repo(), { key: "plan_store" });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /not a key this command resolves/);
});

test("ask_when resolves the team file over the user option", () => {
  const dir = repo({ team: "ask_when: stop-list\n" });
  assert.deepEqual(get(dir, { user: "${user_config.ask_when}", key: "ask_when" }).lines, [
    "ask_when=stop-list (team)",
  ]);
  assert.deepEqual(get(repo(), { user: "stop-list", key: "ask_when" }).lines, [
    "ask_when=stop-list (user)",
  ]);
  assert.deepEqual(get(repo(), { user: "${user_config.ask_when}", key: "ask_when" }).lines, [
    "ask_when=decision (default)",
  ]);
});

test("domain_docs has no user layer and reads a quoted off from the team file", () => {
  assert.deepEqual(
    get(repo({ team: 'domain_docs: "off"\n' }), { user: "ask", key: "domain_docs" }).lines,
    ["domain_docs=off (team)"],
  );
  assert.deepEqual(get(repo(), { user: "off", key: "domain_docs" }).lines, [
    "domain_docs=auto (default)",
  ]);
});
