// test-scope: plugins/evals/scripts/case_covers.py plugins/evals/scripts/case_skills.py plugins/evals/skills/validate/scripts/validate-cases.py
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, posix } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "compare-arms.sh");
const ROOT = mkdtempSync(join(tmpdir(), "compare-arms-"));
after(() => rmSync(ROOT, { recursive: true, force: true }));

const git = (repo, ...args) => {
  const out = spawnSync(
    "git",
    [
      "-C",
      repo,
      "-c",
      "user.name=t",
      "-c",
      "user.email=t@example.com",
      "-c",
      "commit.gpgsign=false",
      ...args,
    ],
    { encoding: "utf8" },
  );
  assert.equal(out.status, 0, out.stderr);
  return out.stdout.trim();
};
const write = (repo, path, text) => {
  mkdirSync(dirname(join(repo, path)), { recursive: true });
  writeFileSync(join(repo, path), text);
};
const commit = (repo, files, message) => {
  for (const [path, text] of Object.entries(files)) write(repo, path, text);
  git(repo, "add", "-A");
  git(repo, "commit", "-q", "-m", message);
  return git(repo, "rev-parse", "HEAD");
};

const SKILL = "plugins/p/skills/s/SKILL.md";
const CASE = "plugins/p/evals/c1/case.yaml";
const skillText = (rule) => `---\nname: s\ndescription: d\n---\n${rule}\n`;
const NEW_RULE = { [SKILL]: skillText("New rule.") };
const bashCase = (name) =>
  `schema_version: "1.1"\nname: ${name}\ngraders:\n  - name: ran\n    type: tool_used\n    tool: Bash\n`;
const ONLY_BASH = { ...NEW_RULE, [CASE]: bashCase("c1") };
let repos = 0;
function fixture(change, mainAfter = {}) {
  const repo = join(ROOT, `r${repos++}`);
  mkdirSync(repo);
  git(repo, "init", "-q", "-b", "main");
  const base = commit(
    repo,
    {
      [SKILL]: skillText("Old rule."),
      [CASE]: 'plugins: ["../.."]\nname: c1\n',
      "plugins/p/tests/x.sh": "echo old\n",
    },
    "base",
  );
  git(repo, "switch", "-q", "-c", "pr");
  const head = commit(repo, change, "pr");
  git(repo, "switch", "-q", "main");
  const main = Object.keys(mainAfter).length ? commit(repo, mainAfter, "main moves") : base;
  return { repo, base, head, main };
}

function run({ repo, main, head, script = SCRIPT }, selection = {}) {
  const out = join(repo, "..", `${repo.split("/").at(-1)}-out`);
  const output = join(ROOT, `${repo.split("/").at(-1)}-gh-output`);
  writeFileSync(output, "");
  const result = spawnSync("bash", [script], {
    encoding: "utf8",
    env: {
      ...process.env,
      REPO: repo,
      MAIN_SHA: main,
      HEAD_SHA: head,
      PLUGIN: "p",
      OUT: out,
      GITHUB_OUTPUT: output,
      ...selection,
    },
  });
  const values = Object.fromEntries(
    readFileSync(output, "utf8")
      .split("\n")
      .filter(Boolean)
      .map((line) => line.split("=")),
  );
  const patch = (side) => readFileSync(join(out, side, "edit.patch"), "utf8");
  return { status: result.status, stdout: result.stdout + result.stderr, values, patch, out };
}

const applies = (repo, patchFile) =>
  spawnSync("git", ["-C", repo, "apply", "--check", patchFile]).status === 0;

test("after carries the head's skill text and cases; before keeps the old text with the head's cases; nothing else moves", () => {
  const f = fixture({
    ...NEW_RULE,
    "plugins/p/evals/c2/case.yaml": 'plugins: ["../.."]\nname: c2\n',
    "plugins/p/tests/x.sh": "echo new\n",
  });
  const r = run(f);
  assert.equal(r.status, 0, r.stdout);
  assert.equal(r.values["merge-base"], f.base);
  assert.match(r.patch("after"), /\+New rule\./);
  assert.match(r.patch("after"), /evals\/c2\/case\.yaml/);
  assert.match(r.patch("before"), /evals\/c2\/case\.yaml/);
  assert.doesNotMatch(r.patch("before"), /SKILL\.md/);
  for (const side of ["before", "after"]) assert.doesNotMatch(r.patch(side), /tests\/x\.sh/);
  assert.match(r.values["after-sha256"], /^[0-9a-f]{64}$/);
  assert.ok(applies(f.repo, join(r.out, "after", "edit.patch")));
  assert.ok(applies(f.repo, join(r.out, "before", "edit.patch")));
});

test("with main moved on the changed file, before restores the merge base's text and both patches apply to main", () => {
  const f = fixture(NEW_RULE, { [SKILL]: skillText("Main rule.") });
  const r = run(f);
  assert.equal(r.status, 0, r.stdout);
  assert.match(r.patch("before"), /\+Old rule\./);
  assert.match(r.patch("after"), /\+New rule\./);
  assert.ok(applies(f.repo, join(r.out, "before", "edit.patch")));
});

test("an unchanged main leaves the before patch empty with an empty sum", () => {
  const r = run(fixture(NEW_RULE));
  assert.equal(r.status, 0, r.stdout);
  assert.equal(r.patch("before"), "");
  assert.equal(r.values["before-sha256"], "");
});

test("a change select-plugins refuses or a change to cases only is refused (exit 3) and builds nothing", () => {
  for (const change of [
    { "plugins/p/skills/s/run.sh": "echo hi\n" },
    { [CASE]: 'plugins: ["../.."]\nname: c1\ndescription: more\n' },
  ]) {
    const r = run(fixture(change));
    assert.equal(r.status, 3, r.stdout);
    assert.deepEqual(r.values, { refused: "true" }, "a refusal writes only its marker");
  }
});

test("no change under the plugin is a wrong target (exit 1), not a refusal", () => {
  const wrong = run(fixture({ "plugins/p/tests/x.sh": "echo new\n" }));
  assert.equal(wrong.status, 1);
  assert.deepEqual(wrong.values, {}, "a wrong target writes no refusal marker");
});

test("reference/ markdown and README.md beside a skill edit are carried: after has the head's text, before the merge base's", () => {
  const f = fixture(
    {
      ...NEW_RULE,
      "plugins/p/reference/x.md": "New reference.\n",
      "plugins/p/README.md": "New readme.\n",
    },
    { "plugins/p/reference/x.md": "Main reference.\n" },
  );
  const r = run(f);
  assert.equal(r.status, 0, r.stdout);
  assert.match(r.patch("after"), /\+New reference\./);
  assert.match(r.patch("after"), /\+New readme\./);
  assert.doesNotMatch(r.patch("before"), /\+New reference\.|\+New readme\./);
  assert.match(
    r.patch("before"),
    /reference\/x\.md/,
    "before restores the merge base's reference text over main's",
  );
  assert.ok(applies(f.repo, join(r.out, "after", "edit.patch")));
  assert.ok(applies(f.repo, join(r.out, "before", "edit.patch")));
});

test("a reference/ or README.md change with no suite change is a wrong target; a non-markdown reference file is refused", () => {
  for (const path of ["plugins/p/reference/x.md", "plugins/p/README.md"]) {
    const r = run(fixture({ [path]: "cut\n" }));
    assert.equal(r.status, 1, path);
    assert.deepEqual(r.values, {}, path);
  }
  const script = run(fixture({ ...NEW_RULE, "plugins/p/reference/run.sh": "echo hi\n" }));
  assert.equal(script.status, 3);
  assert.deepEqual(script.values, { refused: "true" });
  assert.match(script.stdout, /plugins\/p\/reference\/run\.sh: not markdown/);
});

test("a context/ markdown edit is carried: after has the head's text, before the merge base's", () => {
  const CONTEXT = "plugins/p/context/rules.md";
  const f = fixture({ [CONTEXT]: "New context.\n" }, { [CONTEXT]: "Main context.\n" });
  const r = run(f);
  assert.equal(r.status, 0, r.stdout);
  assert.match(r.patch("after"), /\+New context\./);
  assert.match(r.patch("before"), /context\/rules\.md/);
  assert.doesNotMatch(r.patch("before"), /\+New context\./);
  assert.ok(applies(f.repo, join(r.out, "after", "edit.patch")));
  assert.ok(applies(f.repo, join(r.out, "before", "edit.patch")));
});

test("a context/ file that is not markdown, plugin.json or probes/ builds nothing", () => {
  const script = run(fixture({ ...NEW_RULE, "plugins/p/context/lookup.sh": "echo hi\n" }));
  assert.equal(script.status, 3);
  assert.deepEqual(script.values, { refused: "true" });
  assert.match(script.stdout, /select-plugins\.mjs refuses/);
  assert.match(
    script.stdout,
    /plugins\/p\/context\/lookup\.sh: /,
    "the refusal's reasons still reach the log",
  );
  for (const path of ["plugins/p/.claude-plugin/plugin.json", "plugins/p/probes/p.md"]) {
    const r = run(fixture({ ...NEW_RULE, [path]: "{}\n" }));
    assert.equal(r.status, 3, path);
    assert.match(r.stdout, new RegExp(`would not carry ${path.replaceAll(".", "\\.")}`));
  }
});

const BASH_CASE = {
  "plugins/p/evals/needs-bash/case.yaml": bashCase("needs-bash"),
};

const JUDGED_CASE = {
  "plugins/p/evals/judged/case.yaml":
    'schema_version: "1.1"\nname: judged\ngraders:\n  - name: clear\n    type: llm\n    criteria: x\n',
};

test("a suite whose every deterministic case needs a tool compare mode does not grant is refused (exit 4) whatever the selection", () => {
  const f = fixture({ ...ONLY_BASH, ...JUDGED_CASE });
  for (const selection of [{ CASES: "c1" }, { CASE: "c*" }, {}]) {
    const r = run(f, selection);
    assert.equal(r.status, 4, `${JSON.stringify(selection)}: ${r.stdout}`);
    assert.deepEqual(
      r.values,
      { refused: "tool-not-granted" },
      "the refusal writes only its marker, no patch sum",
    );
    assert.match(
      r.stdout,
      /::error::every deterministic case in plugins\/p needs a tool compare mode does not grant, for a tool_used grader, a skill's pre-computed line or allowed_tools \(Bash\)/,
    );
  }
});

test("a selection whose every case needs such a tool, in a suite with a case it can measure, is refused as selection-only (exit 5)", () => {
  const f = fixture({ ...NEW_RULE, ...BASH_CASE });
  for (const selection of [{ CASES: "needs-bash" }, { CASE: "needs-bash" }]) {
    const r = run(f, selection);
    assert.equal(r.status, 5, `${JSON.stringify(selection)}: ${r.stdout}`);
    assert.deepEqual(
      r.values,
      { refused: "selection-not-granted" },
      "the refusal writes only its marker, no patch sum",
    );
    assert.match(r.stdout, /needs-bash dropped: a tool_used grader needs Bash/);
    assert.match(
      r.stdout,
      /::error::every selected case needs a tool compare mode does not grant, for a tool_used grader, a skill's pre-computed line or allowed_tools \(Bash\), while the suite has cases it can measure/,
    );
  }
});

test("a case whose allowed_tools declares Bash with only a max: 0 grader is dropped and refused like a tool_used case", () => {
  const declaredCase = {
    "plugins/p/evals/declares-bash/case.yaml":
      'schema_version: "1.1"\nname: declares-bash\ngraders:\n  - name: no-bash\n    type: tool_used\n    tool: Bash\n    min: 0\n    max: 0\n',
    "plugins/p/evals/declares-bash/prompt.md":
      "---\nallowed_tools: [Skill, Bash, Read]\n---\n\nCheck.\n",
  };
  const whole = run(
    fixture(NEW_RULE, {
      [CASE]: declaredCase["plugins/p/evals/declares-bash/case.yaml"].replace(
        "name: declares-bash",
        "name: c1",
      ),
      "plugins/p/evals/c1/prompt.md": declaredCase["plugins/p/evals/declares-bash/prompt.md"],
    }),
  );
  assert.equal(whole.status, 4, whole.stdout);
  assert.deepEqual(whole.values, { refused: "tool-not-granted" });
  assert.match(whole.stdout, /c1 dropped: allowed_tools declares Bash/);

  const selected = run(fixture(NEW_RULE, declaredCase), { CASES: "declares-bash" });
  assert.equal(selected.status, 5, selected.stdout);
  assert.deepEqual(selected.values, { refused: "selection-not-granted" });
  assert.match(selected.stdout, /declares-bash dropped: allowed_tools declares Bash/);
});

test("a selection that keeps one measurable case, mixes in a case dropped for a judge, or is a glob over a measurable suite, builds both patches", () => {
  const f = fixture({ ...NEW_RULE, ...BASH_CASE, ...JUDGED_CASE });
  for (const selection of [
    { CASES: "needs-bash c1" },
    { CASES: "needs-bash judged" },
    { CASE: "needs-*" },
    {},
  ]) {
    const r = run(f, selection);
    assert.equal(r.status, 0, `${JSON.stringify(selection)}: ${r.stdout}`);
    assert.match(r.values["after-sha256"], /^[0-9a-f]{64}$/, JSON.stringify(selection));
  }
});

test("a probes compare skips the check of evals/ and keeps every refusal of the pull request's change", () => {
  const f = fixture(ONLY_BASH);
  const built = run(f, { PROBES: "true", CASES: "p-s-pos-1" });
  assert.equal(built.status, 0, built.stdout);
  assert.match(built.values["after-sha256"], /^[0-9a-f]{64}$/);
  assert.equal(run(f, { PROBES: "false" }).status, 4);
  for (const [change, reason] of [
    [
      { ...NEW_RULE, "plugins/p/probes/s.json": "{}\n" },
      /would not carry plugins\/p\/probes\/s\.json/,
    ],
    [
      {
        ...NEW_RULE,
        [CASE]: `plugins: ["../..", "${posix.relative(posix.dirname(CASE), "plugins/q")}"]\nname: c1\n`,
      },
      /loads (?:\.\.\/){3}q, outside plugins\/p/,
    ],
    [
      { [SKILL]: "---\nname: s\ndescription: d\nallowed-tools: Bash\n---\nOld rule.\n" },
      /changes frontmatter allowed-tools/,
    ],
  ]) {
    const r = run(fixture(change), { PROBES: "true", CASE: "p-s-*" });
    assert.equal(r.status, 3, r.stdout);
    assert.match(r.stdout, reason);
    assert.deepEqual(r.values, { refused: "true" });
  }
});

test("a bundled source missing from MAIN_SHA comes from the prepared base checkout, and an edit to its pin is refused", () => {
  const repo = join(ROOT, `r${repos++}`);
  mkdirSync(repo);
  git(repo, "init", "-q", "-b", "main");
  const evalScripts = ".github/scripts/plugin-eval";
  const checkout = join(dirname(SCRIPT), "../../..");
  for (const part of [evalScripts, ".github/scripts/lib", "plugins/evals"])
    cpSync(join(checkout, part), join(repo, part), { recursive: true });
  const base = commit(
    repo,
    {
      ".gitignore": "/lib/\n",
      ".claude-plugin/marketplace.json": "{}\n",
      [SKILL]: skillText("Old rule."),
      [CASE]: 'plugins: ["../.."]\nname: c1\n',
      "shared-files.json": "{}\n",
      "scripts/prepare-shared-files.sh":
        'cd "$(dirname "$0")/.." && mkdir -p lib && printf -- \'---\\ntype: tool_used\\ntool: Bash\\n---\\n\' >lib/bash-grader.md\n',
      "scripts/plugin-bundles.d/graders.txt":
        "lib/bash-grader.md plugins/p/evals/c1/graders/bash-grader.md\n",
    },
    "base",
  );
  const script = join(repo, evalScripts, "compare-arms.sh");
  git(repo, "switch", "-q", "-c", "pr-skill-only");
  const headSkillOnly = commit(repo, NEW_RULE, "pr edits skill only");
  git(repo, "checkout", "-q", "--detach", base);
  const prepared = run({ repo, main: base, head: headSkillOnly, script });
  assert.equal(prepared.status, 4, prepared.stdout);
  assert.deepEqual(prepared.values, { refused: "tool-not-granted" });

  git(repo, "switch", "-q", "-c", "pr-pin", base);
  const headPin = commit(repo, { ...NEW_RULE, "shared-files.json": '{"a":1}\n' }, "pr moves pin");
  git(repo, "checkout", "-q", "--detach", base);
  const moved = run({ repo, main: base, head: headPin, script });
  assert.equal(moved.status, 3, moved.stdout);
  assert.match(moved.stdout, /bundled canonicals shared-files\.json/);
});

test("compare-arms reads bundled graders from MAIN_SHA and refuses PR edits to bundled canonicals or plugin bundle entries", () => {
  const repo = join(ROOT, `r${repos++}`);
  mkdirSync(repo);
  git(repo, "init", "-q", "-b", "main");
  const base = commit(
    repo,
    {
      [SKILL]: skillText("Old rule."),
      [CASE]: 'plugins: ["../.."]\nname: c1\n',
      "lib/bash-grader.md": "---\ntype: tool_used\ntool: Bash\n---\n",
      "lib/helper.sh": "#!/usr/bin/env bash\necho base\n",
      "lib/helper-part.awk": "BEGIN { print 1 }\n",
      "scripts/plugin-bundles.d/graders.txt":
        "lib/bash-grader.md plugins/p/evals/c1/graders/bash-grader.md\n",
      "scripts/plugin-bundles.d/shell.txt": "lib/helper.sh plugins/p/lib/helper.sh\n",
      "scripts/plugin-bundle-parts.txt": "lib/helper.sh lib/helper-part.awk\n",
    },
    "base",
  );
  git(repo, "switch", "-q", "-c", "pr-skill-only");
  const headSkillOnly = commit(repo, NEW_RULE, "pr edits skill only");
  const bundledGrader = run({ repo, main: base, head: headSkillOnly });
  assert.equal(bundledGrader.status, 4, bundledGrader.stdout);
  assert.deepEqual(bundledGrader.values, { refused: "tool-not-granted" });

  git(repo, "switch", "-q", "-c", "pr-tamper", base);
  const headTamper = commit(
    repo,
    {
      ...NEW_RULE,
      "scripts/plugin-bundles.d/shell.txt": "lib/helper.sh plugins/other/lib/helper.sh\n",
    },
    "pr changes plugin bundle entries",
  );
  const tampered = run({ repo, main: base, head: headTamper });
  assert.equal(tampered.status, 3, tampered.stdout);
  assert.deepEqual(tampered.values, { refused: "true" });
  assert.match(tampered.stdout, /bundle manifest entries for plugins\/p/);

  git(repo, "switch", "-q", "-c", "pr-delete-manifest", base);
  git(repo, "rm", "-q", "scripts/plugin-bundles.d/graders.txt");
  const headDeleted = commit(repo, NEW_RULE, "pr deletes domain bundle manifest");
  const deleted = run({ repo, main: base, head: headDeleted });
  assert.equal(deleted.status, 3, deleted.stdout);
  assert.deepEqual(deleted.values, { refused: "true" });
  assert.match(deleted.stdout, /bundle manifest entries for plugins\/p/);

  git(repo, "switch", "-q", "-c", "pr-unrelated-manifest", base);
  const headUnrelated = commit(
    repo,
    {
      ...NEW_RULE,
      "scripts/plugin-bundles.d/shell.txt": `${[
        "lib/helper.sh plugins/p/lib/helper.sh",
        "lib/helper.sh plugins/other/lib/helper.sh",
      ].join("\n")}\n`,
    },
    "pr adds unrelated plugin bundle entry",
  );
  const unrelated = run({ repo, main: base, head: headUnrelated });
  assert.equal(unrelated.status, 4, unrelated.stdout);
  assert.deepEqual(unrelated.values, { refused: "tool-not-granted" });

  git(repo, "switch", "-q", "-c", "pr-canon", base);
  const headCanon = commit(
    repo,
    { ...NEW_RULE, "lib/helper-part.awk": "BEGIN { print 2 }\n" },
    "pr edits bundled part",
  );
  const canonChanged = run({ repo, main: base, head: headCanon });
  assert.equal(canonChanged.status, 3, canonChanged.stdout);
  assert.deepEqual(canonChanged.values, { refused: "true" });
  assert.match(canonChanged.stdout, /bundled canonicals lib\/helper-part\.awk/);
});
