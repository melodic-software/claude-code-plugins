import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const SCRIPT = join(HERE, "review-settings.mjs");
const FILE = "docs/conventions/review.yaml";
const dir = mkdtempSync(join(tmpdir(), "review-settings-"));
after(() => rmSync(dir, { recursive: true, force: true }));

const env = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
for (const name of ["GIT_DIR", "GIT_WORK_TREE", "CLAUDE_PROJECT_DIR"]) delete env[name];
const git = (root, ...args) => {
  const out = spawnSync("git", ["-C", root, "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", ...args], { encoding: "utf8", env });
  assert.equal(out.status, 0, out.stderr);
  return out.stdout.trim();
};
const put = (root, content) => {
  mkdirSync(join(root, "docs/conventions"), { recursive: true });
  writeFileSync(join(root, FILE), content);
};
let count = 0;
const repo = (content) => {
  const root = join(dir, `r${++count}`);
  mkdirSync(root);
  git(root, "init", "-q", "-b", "main");
  if (content !== undefined) put(root, content);
  git(root, "add", "-A");
  git(root, "commit", "-q", "--allow-empty", "-m", "base");
  return root;
};
const run = (root, args, extra = {}) => spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8", cwd: root, env: { ...env, ...extra } });
const resolved = (root, args, extra) => {
  const out = run(root, args, extra);
  assert.equal(out.status, 0, out.stderr);
  return out.stdout.trimEnd().split("\n");
};
const option = (key, value) => ["--option", `${key}=${value}`];

test("defaults, an unexpanded placeholder, and a user value", () => {
  const lines = resolved(repo(), ["--base", "HEAD",
    ...option("fanout_diversity", "${user_config.fanout_diversity}"), ...option("fanout_act_on_cap", "3"),
    ...option("reproduce_findings", ""), ...option("reproduce_findings_floor", "IMPORTANT")]);
  assert.deepEqual(lines, ["fanout_diversity: lens (default)", "fanout_act_on_cap: 3 (userConfig)",
    "reproduce_findings: off (default)", "reproduce_findings_floor: IMPORTANT (default)"]);
});

test("the repository value wins over the user's", () => {
  const [line] = resolved(repo("fanout_diversity: model\n"), ["--base", "HEAD", ...option("fanout_diversity", "codex")]);
  assert.equal(line, `fanout_diversity: model (${FILE})`);
});

test("an invalid layer falls to the default, never to a lower layer", () => {
  const lines = resolved(repo("fanout_act_on_cap: 0\n"), ["--base", "HEAD", ...option("fanout_act_on_cap", "5")]);
  assert.equal(lines[0], "fanout_act_on_cap: 2 (default)");
  assert.match(lines[1], /^WARN .*fanout_act_on_cap=0/);
  const user = resolved(repo(), ["--base", "HEAD", ...option("fanout_diversity", "all")]);
  assert.deepEqual(user, ["fanout_diversity: lens (default)", 'WARN userConfig: fanout_diversity="all" is not valid; that layer is dropped']);
});

test("a floor that is no tier sends every row to the gate unless a later layer is valid", () => {
  const bad = resolved(repo("reproduce_findings_floor: HIGH\n"), ["--base", "HEAD", ...option("reproduce_findings_floor", "CRITICAL")]);
  assert.equal(bad[0], `reproduce_findings_floor: HIGH is not a tier (${FILE}); every row attempted`);
  const good = resolved(repo("reproduce_findings_floor: SUGGESTION\n"), ["--base", "HEAD", ...option("reproduce_findings_floor", "HIGH")]);
  assert.equal(good[0], `reproduce_findings_floor: SUGGESTION (${FILE})`);
});

const editedValue = (edit) => {
  const root = repo(edit === "untracked" ? undefined : "fanout_diversity: lens\n");
  const base = git(root, "rev-parse", "HEAD");
  put(root, "reproduce_findings: require\n");
  if (edit === "committed") git(root, "commit", "-q", "-am", "edit");
  return resolved(root, ["--base", base, ...option("reproduce_findings", "label")]);
};

test("a change that edits the repository file never sets its own values", () => {
  const skipped = ["reproduce_findings: label (userConfig)", `INFO repository layer skipped: the reviewed change edits ${FILE}`];
  assert.deepEqual(editedValue("committed"), skipped);
  assert.deepEqual(editedValue("unstaged"), skipped);
  assert.deepEqual(editedValue("untracked"), skipped);
});

test("a file that does not parse drops the layer for every key", () => {
  const lines = resolved(repo("fanout_diversity: [\n"), ["--base", "HEAD", ...option("fanout_diversity", "model")]);
  assert.equal(lines[0], "fanout_diversity: lens (default)");
  assert.match(lines[1], /^WARN /);
});

test("the root rule skips a home directory", () => {
  const root = repo("fanout_diversity: model\n");
  const lines = resolved(root, ["--base", "HEAD", ...option("fanout_diversity", "")], { HOME: root, USERPROFILE: root });
  assert.deepEqual(lines, ["fanout_diversity: lens (default)", "INFO repository layer skipped: the root is the home directory or holds it"]);
});

test("the keys' values and defaults match the schema", () => {
  const schema = JSON.parse(readFileSync(join(HERE, "..", "schemas/review.schema.json"), "utf8")).properties;
  const root = repo();
  for (const key of ["fanout_diversity", "reproduce_findings", "reproduce_findings_floor"]) {
    for (const value of schema[key].enum) {
      const lines = resolved(root, ["--base", "HEAD", ...option(key, value)]);
      assert.equal(lines.length, 1);
      assert.match(lines[0], new RegExp(`^${key}: ${value} \\(`));
    }
  }
});

test("usage errors exit 2", () => {
  const root = repo();
  for (const args of [[], option("fanout_diversity", ""), ["--base", "HEAD"], ["--base", "HEAD", ...option("council_panel", "")]]) {
    assert.equal(run(root, args).status, 2, args.join(" "));
  }
});
