import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  linkSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const SCRIPT = join(HERE, "review-settings.mjs");
const FILE = "docs/conventions/review.yaml";
const dir = realpathSync(mkdtempSync(join(tmpdir(), "review-settings-")));
after(() => rmSync(dir, { recursive: true, force: true }));

const env = { ...process.env, GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1" };
for (const name of ["GIT_DIR", "GIT_WORK_TREE", "CLAUDE_PROJECT_DIR"]) delete env[name];
const git = (root, ...args) => {
  const out = spawnSync(
    "git",
    [
      "-C",
      root,
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.invalid",
      "-c",
      "commit.gpgsign=false",
      ...args,
    ],
    { encoding: "utf8", env },
  );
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
const run = (root, args, extra = {}) =>
  spawnSync(process.execPath, [SCRIPT, ...args], {
    encoding: "utf8",
    cwd: root,
    env: { ...env, ...extra },
  });
const resolved = (root, args, extra) => {
  const out = run(root, args, extra);
  assert.equal(out.status, 0, out.stderr);
  return out.stdout.trimEnd().split("\n");
};
const option = (key, value) => ["--option", `${key}=${value}`];

test("defaults, an unexpanded placeholder, and a user value", () => {
  const lines = resolved(repo(), [
    "--base",
    "HEAD",
    ...option("fanout_diversity", "${user_config.fanout_diversity}"),
    ...option("fanout_act_on_cap", "3"),
    ...option("reproduce_findings", ""),
    ...option("reproduce_findings_floor", "IMPORTANT"),
  ]);
  assert.deepEqual(lines, [
    "fanout_diversity: lens (default)",
    "fanout_act_on_cap: 3 (userConfig)",
    "reproduce_findings: off (default)",
    "reproduce_findings_floor: IMPORTANT (default)",
  ]);
});

test("the repository value wins over the user's", () => {
  const [line] = resolved(repo("fanout_diversity: model\n"), [
    "--base",
    "HEAD",
    ...option("fanout_diversity", "codex"),
  ]);
  assert.equal(line, `fanout_diversity: model (${FILE})`);
});

test("an invalid layer falls to the default, never to a lower layer", () => {
  const lines = resolved(repo("fanout_act_on_cap: 0\n"), [
    "--base",
    "HEAD",
    ...option("fanout_act_on_cap", "5"),
  ]);
  assert.equal(lines[0], "fanout_act_on_cap: 2 (default)");
  assert.match(lines[1], /^WARN .*fanout_act_on_cap=0/);
  const user = resolved(repo(), ["--base", "HEAD", ...option("fanout_diversity", "all")]);
  assert.deepEqual(user, [
    "fanout_diversity: lens (default)",
    'WARN userConfig: fanout_diversity="all" is not valid; that layer is dropped',
  ]);
});

test("a floor that is no tier sends every row to the gate unless a later layer is valid", () => {
  const bad = resolved(repo("reproduce_findings_floor: HIGH\n"), [
    "--base",
    "HEAD",
    ...option("reproduce_findings_floor", "CRITICAL"),
  ]);
  assert.equal(
    bad[0],
    `reproduce_findings_floor: HIGH is not a tier (${FILE}); every row attempted`,
  );
  const good = resolved(repo("reproduce_findings_floor: SUGGESTION\n"), [
    "--base",
    "HEAD",
    ...option("reproduce_findings_floor", "HIGH"),
  ]);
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
  const skipped = [
    "reproduce_findings: label (userConfig)",
    `INFO repository layer skipped: the reviewed change edits ${FILE}`,
  ];
  assert.deepEqual(editedValue("committed"), skipped);
  assert.deepEqual(editedValue("unstaged"), skipped);
  assert.deepEqual(editedValue("untracked"), skipped);
});

const pointer = (home) =>
  `<!-- BEGIN GENERATED: convention-home -->\n\`${home}\`\n<!-- END GENERATED: convention-home -->\n`;
const commit = (root, message) => {
  git(root, "add", "-A");
  git(root, "commit", "-q", "-m", message);
};
const boundRepo = (sub) => {
  const root = repo();
  const project = join(root, sub);
  mkdirSync(join(project, "docs/standards"), { recursive: true });
  writeFileSync(join(project, "AGENTS.md"), pointer("docs/standards"));
  writeFileSync(join(project, "docs/standards/review.yaml"), "reproduce_findings: label\n");
  commit(root, "bind");
  return { root, project };
};

for (const sub of ["", "pkg"]) {
  test(`the guard follows a bound home ${sub ? "under a project root in a subdirectory" : "at the top level"}`, () => {
    const { root, project } = boundRepo(sub);
    const file = join(sub, "docs/standards/review.yaml").replaceAll("\\", "/");
    const args = ["--base", git(root, "rev-parse", "HEAD"), ...option("reproduce_findings", "")];
    const extra = { CLAUDE_PROJECT_DIR: project };
    assert.deepEqual(resolved(root, args, extra), [`reproduce_findings: label (${file})`]);
    put(root, "reproduce_findings: off\n");
    assert.deepEqual(
      resolved(root, args, extra),
      [`reproduce_findings: label (${file})`],
      "a file the reader does not read",
    );
    writeFileSync(join(project, "docs/standards/review.yaml"), "reproduce_findings: require\n");
    const skipped = [
      "reproduce_findings: off (default)",
      `INFO repository layer skipped: the reviewed change edits ${file}`,
    ];
    assert.deepEqual(resolved(root, args, extra), skipped);
    commit(root, "edit");
    assert.deepEqual(resolved(root, args, extra), skipped);
  });
}

test("the guard follows the default home under a project root in a subdirectory", () => {
  const root = repo();
  const project = join(root, "pkg");
  put(project, "reproduce_findings: label\n");
  commit(root, "add");
  const args = ["--base", git(root, "rev-parse", "HEAD"), ...option("reproduce_findings", "")];
  assert.deepEqual(resolved(root, args, { CLAUDE_PROJECT_DIR: project }), [
    `reproduce_findings: label (pkg/${FILE})`,
  ]);
  put(project, "reproduce_findings: require\n");
  const skipped = [
    "reproduce_findings: off (default)",
    `INFO repository layer skipped: the reviewed change edits pkg/${FILE}`,
  ];
  assert.deepEqual(resolved(root, args, { CLAUDE_PROJECT_DIR: project }), skipped);
  assert.deepEqual(resolved(root, [...args, "--root", project]), skipped);
});

test("a change that moves the convention home never sets its own values", () => {
  const { root } = boundRepo("");
  mkdirSync(join(root, "docs/other"));
  writeFileSync(join(root, "docs/other/review.yaml"), "reproduce_findings: require\n");
  commit(root, "other");
  const args = ["--base", git(root, "rev-parse", "HEAD"), ...option("reproduce_findings", "")];
  const skipped = [
    "reproduce_findings: off (default)",
    "INFO repository layer skipped: the convention home differs from the one at the review base",
  ];
  for (const text of [pointer("docs/other"), pointer("docs/missing"), "# No pointer\n"]) {
    writeFileSync(join(root, "AGENTS.md"), text);
    assert.deepEqual(resolved(root, args), skipped);
  }
  writeFileSync(join(root, "AGENTS.md"), `# Unrelated edit\n${pointer("docs/standards")}`);
  assert.deepEqual(resolved(root, args), [
    "reproduce_findings: label (docs/standards/review.yaml)",
  ]);
});

test("a submodule or a symlink in place of the convention home never sets or drops a value", () => {
  const user = "reproduce_findings: require (userConfig)";
  const source = repo();
  writeFileSync(join(source, "review.yaml"), "reproduce_findings: 'off'\n");
  commit(source, "settings");
  const root = repo();
  const base = git(root, "rev-parse", "HEAD");
  git(
    root,
    "-c",
    "protocol.file.allow=always",
    "submodule",
    "--quiet",
    "add",
    source,
    "docs/conventions",
  );
  commit(root, "submodule");
  assert.deepEqual(resolved(root, ["--base", base, ...option("reproduce_findings", "require")]), [
    user,
    `INFO repository layer skipped: the reviewed change edits ${FILE}`,
  ]);
  const linked = repo();
  mkdirSync(join(linked, "docs"));
  mkdirSync(join(linked, "empty"));
  symlinkSync(join(linked, "empty"), join(linked, "docs/conventions"), "junction");
  assert.deepEqual(
    resolved(linked, ["--base", "HEAD", ...option("reproduce_findings", "require")]),
    [user],
  );
});

test("a file or a link loop on the way to the repository file never stops the script", () => {
  const args = [...option("reproduce_findings", "require")];
  const user = "reproduce_findings: require (userConfig)";
  const plain = repo();
  writeFileSync(join(plain, "docs"), "a file\n");
  commit(plain, "docs");
  assert.deepEqual(resolved(plain, ["--base", "HEAD", ...args]), [user]);
  const changed = repo();
  const base = git(changed, "rev-parse", "HEAD");
  mkdirSync(join(changed, "docs"));
  writeFileSync(join(changed, "docs/conventions"), "a file\n");
  commit(changed, "conventions");
  assert.deepEqual(resolved(changed, ["--base", base, ...args]), [user]);
  const loop = repo();
  mkdirSync(join(loop, "docs"));
  symlinkSync("conventions", join(loop, "docs/conventions"), "junction");
  const [value, note] = resolved(loop, ["--base", "HEAD", ...args]);
  assert.equal(value, user);
  if (process.platform !== "win32")
    assert.match(
      note,
      /^INFO repository layer skipped: docs\/conventions\/review\.yaml could not be read \(E/,
    );
});

test("a change to how git checks the repository file out never drops a value", () => {
  const root = repo("fanout_diversity: codex\n");
  const args = [
    "--base",
    git(root, "rev-parse", "HEAD"),
    ...option("reproduce_findings", "require"),
  ];
  const user = "reproduce_findings: require (userConfig)";
  const fresh = (attribute) => {
    writeFileSync(join(root, ".gitattributes"), `${FILE} text ${attribute}\n`);
    git(root, "add", ".gitattributes");
    git(root, "commit", "-q", "-m", attribute);
    const tree = join(dir, `w${++count}`);
    git(root, "worktree", "add", "--quiet", "--detach", tree);
    assert.equal(git(tree, "diff", "--name-only", args[1]), ".gitattributes");
    return tree;
  };
  assert.deepEqual(resolved(fresh("working-tree-encoding=UTF-16LE"), args), [
    user,
    `INFO repository layer skipped: ${FILE} is checked out with other content than at the review base`,
  ]);
  const crlf = fresh("eol=crlf");
  assert.match(readFileSync(join(crlf, FILE), "utf8"), /\r\n$/);
  assert.deepEqual(resolved(crlf, [...args, ...option("fanout_diversity", "")]), [
    user,
    `fanout_diversity: codex (${FILE})`,
  ]);
});

test("an unmoved convention home is found through a linked AGENTS.md and in a SHA-256 repository", () => {
  const label = ["reproduce_findings: label (docs/standards/review.yaml)"];
  const moved = [
    "reproduce_findings: off (default)",
    "INFO repository layer skipped: the convention home differs from the one at the review base",
  ];
  const args = (root) => [
    "--base",
    git(root, "rev-parse", "HEAD"),
    ...option("reproduce_findings", ""),
  ];
  const { root } = boundRepo("");
  mkdirSync(join(root, "agents"));
  renameSync(join(root, "AGENTS.md"), join(root, "agents/A.md"));
  symlinkSync("agents/A.md", join(root, "AGENTS.md"));
  mkdirSync(join(root, "docs/other"));
  writeFileSync(join(root, "docs/other/review.yaml"), "reproduce_findings: require\n");
  commit(root, "link");
  const linked = args(root);
  assert.deepEqual(resolved(root, linked), label);
  writeFileSync(join(root, "agents/A.md"), `# Unrelated edit\n${pointer("docs/standards")}`);
  assert.deepEqual(resolved(root, linked), label);
  writeFileSync(join(root, "agents/A.md"), pointer("docs/other"));
  assert.deepEqual(resolved(root, linked), moved);
  const { root: claude } = boundRepo("");
  renameSync(join(claude, "AGENTS.md"), join(claude, "CLAUDE.md"));
  writeFileSync(join(claude, "AGENTS.md"), "# No region\n");
  commit(claude, "claude");
  assert.deepEqual(resolved(claude, args(claude)), label);
  const sha256 = join(dir, `r${++count}`);
  mkdirSync(sha256);
  git(sha256, "init", "-q", "-b", "main", "--object-format=sha256");
  put(sha256, "reproduce_findings: label\n");
  commit(sha256, "base");
  assert.deepEqual(resolved(sha256, args(sha256)), [`reproduce_findings: label (${FILE})`]);
});

test("a convention home the base does not show is named as unreadable, not as moved", () => {
  const { root } = boundRepo("");
  const outside = join(dir, "outside.md");
  renameSync(join(root, "AGENTS.md"), outside);
  symlinkSync(outside, join(root, "AGENTS.md"));
  commit(root, "outside");
  assert.deepEqual(resolved(root, ["--base", "HEAD", ...option("reproduce_findings", "")]), [
    "reproduce_findings: off (default)",
    "INFO repository layer skipped: the convention home at the review base could not be read",
  ]);
});

test("a file the reader refuses or cannot parse drops the layer for every key and says why", () => {
  const args = [
    "--base",
    "HEAD",
    ...option("fanout_diversity", "model"),
    ...option("reproduce_findings_floor", "CRITICAL"),
  ];
  const dropped = [
    "fanout_diversity: lens (default)",
    "reproduce_findings_floor: IMPORTANT (default)",
  ];
  const unparsed = resolved(repo("fanout_diversity: [\n"), args);
  assert.deepEqual(unparsed.slice(0, 2), dropped);
  assert.match(unparsed[2], /^WARN /);
  const root = repo("fanout_diversity: codex\n");
  linkSync(join(root, FILE), join(dir, "second-link.yaml"));
  const refused = resolved(root, args);
  assert.deepEqual(refused.slice(0, 2), dropped);
  assert.match(refused[2], /^WARN docs\/conventions\/review\.yaml has 2 hard links/);
  const badFloor = resolved(root, [
    "--base",
    "HEAD",
    ...option("reproduce_findings_floor", "HIGH"),
  ]);
  assert.equal(
    badFloor[0],
    "reproduce_findings_floor: HIGH is not a tier (userConfig); every row attempted",
  );
  const broken = repo("fanout_diversity: codex\n");
  writeFileSync(join(broken, "AGENTS.md"), pointer("../outside"));
  commit(broken, "bind");
  const homeless = resolved(broken, args);
  assert.deepEqual(homeless.slice(0, 2), dropped);
  assert.match(homeless[2], /^WARN FAIL: invalid pointer path in AGENTS\.md/);
  for (const [root, home] of [
    [broken, "docs/missing"],
    [repo(), "docs/conventions"],
  ]) {
    writeFileSync(join(root, "AGENTS.md"), pointer(home));
    commit(root, "missing");
    assert.match(resolved(root, args)[2], /^WARN FAIL: pointer target directory missing/);
  }
});

test("the root rule skips a home directory", () => {
  const root = repo("fanout_diversity: model\n");
  const lines = resolved(root, ["--base", "HEAD", ...option("fanout_diversity", "")], {
    HOME: root,
    USERPROFILE: root,
  });
  assert.deepEqual(lines, [
    "fanout_diversity: lens (default)",
    "INFO repository layer skipped: the root is the home directory or holds it",
  ]);
  const link = join(dir, "home-link");
  symlinkSync(root, link, "junction");
  assert.deepEqual(
    resolved(root, ["--base", "HEAD", ...option("fanout_diversity", "")], {
      HOME: link,
      USERPROFILE: link,
    }),
    lines,
  );
});

test("the keys' values and defaults match the schema", () => {
  const schema = JSON.parse(
    readFileSync(join(HERE, "..", "schemas/review.schema.json"), "utf8"),
  ).properties;
  const root = repo();
  for (const key of [
    "fanout_diversity",
    "fanout_act_on_cap",
    "reproduce_findings",
    "reproduce_findings_floor",
  ]) {
    assert.deepEqual(resolved(root, ["--base", "HEAD", ...option(key, "")]), [
      `${key}: ${schema[key].default} (default)`,
    ]);
    for (const value of schema[key].enum ?? []) {
      const lines = resolved(root, ["--base", "HEAD", ...option(key, value)]);
      assert.equal(lines.length, 1);
      assert.match(lines[0], new RegExp(`^${key}: ${value} \\(`));
    }
  }
});

test("usage errors exit 2", () => {
  const root = repo();
  for (const args of [
    [],
    option("fanout_diversity", ""),
    ["--base", "HEAD"],
    ["--base", "HEAD", ...option("council_panel", "")],
  ]) {
    assert.equal(run(root, args).status, 2, args.join(" "));
  }
});

test("automation.json conventions.home at base resolves config/review.yaml", () => {
  const root = repo();
  mkdirSync(join(root, "config"), { recursive: true });
  writeFileSync(
    join(root, "automation.json"),
    JSON.stringify({ conventions: { home: "config" } }) + "\n",
  );
  writeFileSync(join(root, "config/review.yaml"), "reproduce_findings: label\n");
  git(root, "add", "automation.json", "config/review.yaml");
  git(root, "commit", "-qm", "bind config home");
  const lines = resolved(root, ["--base", "HEAD", ...option("reproduce_findings", "")]);
  assert.deepEqual(lines, ["reproduce_findings: label (config/review.yaml)"]);

  const sub = join(root, "pkg");
  mkdirSync(join(sub, "config"), { recursive: true });
  writeFileSync(
    join(sub, "automation.json"),
    JSON.stringify({ conventions: { home: "config" } }) + "\n",
  );
  writeFileSync(join(sub, "config/review.yaml"), "reproduce_findings: require\n");
  git(root, "add", "pkg/automation.json", "pkg/config/review.yaml");
  git(root, "commit", "-qm", "bind sub config home");
  assert.deepEqual(
    resolved(sub, ["--base", "HEAD", ...option("reproduce_findings", "")], {
      CLAUDE_PROJECT_DIR: sub,
    }),
    ["reproduce_findings: require (pkg/config/review.yaml)"],
  );
});
