import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  chmodSync,
  copyFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  statSync,
  symlinkSync,
  utimesSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { DISPATCHER, main, PRIOR_DISPATCHERS, readStamp, stampHash, validateEntries } from "./install.mjs";
import { main as prerequisites } from "../prerequisites.mjs";
import { tempDir } from "../test-tmp.mjs";

const here = path.dirname(fileURLToPath(import.meta.url));
const work = tempDir("git-hooks-test-");
after(() => rmSync(work, { recursive: true, force: true }));
const has = (tool) => spawnSync("sh", ["-c", `command -v ${tool}`]).status === 0;
const posixHost = process.platform !== "win32";
const SKIP_NON_POSIX = { skip: !posixHost };
const SKIP_NO_DASH = { skip: !has("dash") };
const SKIP_NO_LEFTHOOK = { skip: !has("lefthook") };
const SKIP_NON_POSIX_OR_ROOT = { skip: !posixHost || process.getuid?.() === 0 };
const SKIP_NO_DEV_ZERO = { skip: !existsSync("/dev/zero") };

const gitEnv = {
  GIT_CONFIG_GLOBAL: path.join(work, "no-global"),
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_CONFIG_COUNT: "2",
  GIT_CONFIG_KEY_0: "maintenance.auto",
  GIT_CONFIG_VALUE_0: "false",
  GIT_CONFIG_KEY_1: "gc.auto",
  GIT_CONFIG_VALUE_1: "0",
};
const baseEnv = { ...process.env, ...gitEnv };
for (const k of ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "CLAUDECODE", "AI_AGENT", "HUSKY", "CLAUDE_PLUGIN_DATA"]) {
  delete baseEnv[k];
}
Object.assign(process.env, gitEnv);

let counter = 0;
function git(repo, args, env = {}) {
  const r = spawnSync("git", args, { cwd: repo, encoding: "utf8", env: { ...baseEnv, ...env } });
  return { status: r.status, stdout: r.stdout, stderr: r.stderr };
}

function repo() {
  const dir = path.join(work, `repo${++counter}`);
  mkdirSync(dir);
  git(dir, ["init", "-q", "-b", "main"]);
  git(dir, ["config", "user.name", "t"]);
  git(dir, ["config", "user.email", "t@example.invalid"]);
  writeFileSync(path.join(dir, "notes.txt"), "an old BADWORD line\n");
  git(dir, ["add", "notes.txt"]);
  git(dir, ["commit", "-q", "-m", "seed", "--no-verify"]);
  return dir;
}

const WORD_CHECK = `#!/bin/sh
# demo-checks word-check: block a changed line holding BADWORD.
case "$0" in
*/*) here="\${0%/*}" ;;
*) here=. ;;
esac
lib="$here/check-lib.sh"
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
. "$lib" || exit 1
set -uo pipefail
checks_init pre-commit "$@" || exit 0
checks_require_tool "\${WORD_CHECK_TOOL:-grep}" "install-it-here"
checks_changed_lines
: >"$CHECKS_TMP/found"
while IFS= read -r -d '' f; do
  grep -n BADWORD -- "$f" | sed "s#^\\([0-9]*\\):.*#$f:\\1: BADWORD#" >>"$CHECKS_TMP/found"
done < <(checks_files)
checks_filter_findings <"$CHECKS_TMP/found" >"$CHECKS_TMP/blocking"
[[ -s "$CHECKS_TMP/blocking" ]] || exit 0
cat "$CHECKS_TMP/blocking" >&2
exit 1
`;

function plugin(entries, manifest = {}) {
  const root = path.join(work, `plugin${++counter}`);
  mkdirSync(path.join(root, ".claude-plugin"), { recursive: true });
  mkdirSync(path.join(root, "git-hooks"));
  mkdirSync(path.join(root, "lib", "git-hooks"), { recursive: true });
  writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "demo-checks" }));
  const list = entries ?? [{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false }];
  writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ ...manifest, entries: list }));
  writeFileSync(path.join(root, "git-hooks", "word-check.sh"), WORD_CHECK);
  copyFileSync(path.join(here, "check-lib.sh"), path.join(root, "lib", "git-hooks", "check-lib.sh"));
  const prereq = {
    id: "grep",
    kind: "cli",
    need: "required",
    for: ["hook:word-check.sh"],
    detect: { any: ["grep"] },
    degrade: "Without grep nothing is checked.",
    install: { docs: "https://example.invalid/grep" },
    check: "/demo-checks:check",
  };
  writeFileSync(path.join(root, "prerequisites.json"), JSON.stringify({ requires: [prereq] }));
  return root;
}

function declare(root, names = ["older-checks"]) {
  const file = path.join(root, "git-hooks", "entries.json");
  writeFileSync(file, JSON.stringify({ ...JSON.parse(readFileSync(file, "utf8")), earlierNames: names }));
  return root;
}

function run(root, dir, ...args) {
  const out = [];
  const err = [];
  const code = main([...args, "--repo", dir, "--plugin-root", root], {}, { stdout: (s) => out.push(s), stderr: (s) => err.push(s) });
  return { code, out, err, json: () => JSON.parse(out.join("\n")) };
}

function stageBad(dir, file = "change.txt") {
  writeFileSync(path.join(dir, file), "fine\nnew BADWORD here\n");
  git(dir, ["add", file]);
}

function commit(dir, env = {}, extra = []) {
  return git(dir, [...extra, "commit", "-q", "-m", "change"], env);
}

const kinds = (planned) => planned.decisions.map((d) => d.kind);
const localConfig = (dir) => realpathSync(path.join(dir, ".git", "config"));

function tree(dir, base = dir) {
  return readdirSync(dir, { withFileTypes: true })
    .flatMap((d) => {
      const full = path.join(dir, d.name);
      const rel = path.relative(base, full);
      const mode = (statSync(full).mode & 0o777).toString(8);
      if (d.isDirectory()) return [`${rel}/ ${mode}`, ...tree(full, base)];
      return [`${rel} ${mode} ${createHash("sha256").update(readFileSync(full)).digest("hex")}`];
    })
    .sort();
}

describe("plain", () => {
  test("plain local: a changed line blocks the commit, an unchanged one does not", () => {
    const root = plugin();
    const dir = repo();
    assert.equal(run(root, dir, "detect").json().manager, "plain");
    assert.deepEqual(run(root, dir, "copy", "--scope", "local").json(), [{ entry: "word-check", status: "installed" }]);
    stageBad(dir);
    const blocked = commit(dir);
    assert.equal(blocked.status, 1);
    assert.match(blocked.stderr, /^change\.txt:2: BADWORD$/m);
    writeFileSync(path.join(dir, "notes.txt"), "an old BADWORD line\nclean addition\n");
    git(dir, ["rm", "-q", "--cached", "change.txt"]);
    git(dir, ["add", "notes.txt"]);
    assert.equal(commit(dir).status, 0, "BADWORD on an unchanged line must not block");
    assert.equal(run(root, dir, "verify").code, 0);
  });

  test("plain shared: copies are staged executable, .gitattributes is created, core.hooksPath is a decision", () => {
    const root = plugin();
    const dir = repo();
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.ok(kinds(planned).includes("hooks-path"));
    assert.ok(planned.actions.some((a) => a.op === "gitattributes"));
    run(root, dir, "copy", "--scope", "shared");
    const staged = git(dir, ["ls-files", "-s", ".githooks"]).stdout;
    assert.match(staged, /^100755 \S+ 0\t\.githooks\/demo-checks\/word-check\.sh$/m);
    assert.match(staged, /^100755 \S+ 0\t\.githooks\/pre-commit$/m);
    assert.match(staged, /^100644 \S+ 0\t\.githooks\/pre-commit\.d\/demo-checks\.word-check$/m);
    assert.equal(readFileSync(path.join(dir, ".gitattributes"), "utf8"), ".githooks/** text eol=lf\n");
    assert.match(run(root, dir, "verify").out.join("\n"), /^missing\tword-check\t/m, "not active until core.hooksPath is set");
    git(dir, ["config", "core.hooksPath", ".githooks"]);
    assert.equal(run(root, dir, "verify").code, 0);
    stageBad(dir);
    assert.equal(commit(dir).status, 1);
  });

  test("plain shared: a copy with a shebang is 100755 and executable, any other is 100644, and a rerun repairs the mode", () => {
    const root = plugin([
      { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false, assets: ["hooks/helper.sh", "hooks/patterns.sh"] },
    ]);
    mkdirSync(path.join(root, "hooks"));
    writeFileSync(path.join(root, "hooks", "helper.sh"), "#!/usr/bin/env bash\necho helper\n");
    writeFileSync(path.join(root, "hooks", "patterns.sh"), "# sourced, no shebang\nPATTERN=x\n");
    const dir = repo();
    run(root, dir, "copy", "--scope", "shared");
    const modes = (d) =>
      Object.fromEntries(
        git(d, ["ls-files", "-s", ".githooks/demo-checks"])
          .stdout.trim()
          .split("\n")
          .map((l) => [path.basename(l.split("\t")[1]), l.split(" ")[0]]),
      );
    const expected = { "check-lib.sh": "100755", "helper.sh": "100755", "patterns.sh": "100644", "word-check.sh": "100755" };
    assert.deepEqual(modes(dir), expected);
    const copies = path.join(dir, ".githooks", "demo-checks");
    if (posixHost) {
      for (const [name, mode] of Object.entries(expected)) {
        assert.equal(Boolean(statSync(path.join(copies, name)).mode & 0o100), mode === "100755", `${name} on-disk exec bit`);
      }
    }
    git(dir, ["update-index", "--chmod=-x", ".githooks/demo-checks/helper.sh"]);
    chmodSync(path.join(copies, "helper.sh"), 0o644);
    assert.equal(run(root, dir, "copy", "--scope", "shared").json()[0].status, posixHost ? "refreshed" : "unchanged");
    assert.deepEqual(modes(dir), expected);
    if (posixHost) assert.ok(statSync(path.join(copies, "helper.sh")).mode & 0o100, "the rerun restores the on-disk exec bit");
  });

  test("plain shared: entries another plugin or a person committed are a shared-entries decision before hooks-path", () => {
    const root = plugin();
    const dir = repo();
    const hooks = path.join(dir, ".githooks");
    mkdirSync(path.join(hooks, "pre-commit.d"), { recursive: true });
    mkdirSync(path.join(hooks, "pre-push.d"));
    mkdirSync(path.join(hooks, "local", "pre-commit.d"), { recursive: true });
    writeFileSync(path.join(hooks, "pre-commit.d", "other-checks.lint"), "other-checks/lint.sh\n");
    writeFileSync(path.join(hooks, "pre-commit.d", "demo-checks.word-check"), "demo-checks/word-check.sh\n");
    writeFileSync(path.join(hooks, "pre-commit.d", "demo-checks.retired"), "x/run.sh\n");
    writeFileSync(path.join(hooks, "pre-push.d", "other-checks.scan"), "other-checks/scan.sh\n");
    writeFileSync(path.join(hooks, "pre-commit.pre-checks"), "#!/bin/sh\nexit 0\n");
    writeFileSync(path.join(hooks, "post-checkout"), "#!/bin/sh\nexit 0\n");
    writeFileSync(path.join(hooks, "pre-push"), DISPATCHER);
    writeFileSync(path.join(hooks, "local", "pre-commit.d", "mine.run"), "mine/run.sh\n");
    writeFileSync(path.join(hooks, "local", "untracked.sh"), "#!/bin/sh\n");
    git(dir, ["add", ".githooks/local/pre-commit.d/mine.run"]);
    git(dir, ["commit", "-q", "-m", "local", "--no-verify"]);
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.deepEqual(planned.decisions.find((d) => d.kind === "shared-entries"), {
      kind: "shared-entries",
      files: [
        ".githooks/local/pre-commit.d/mine.run",
        ".githooks/post-checkout",
        ".githooks/pre-commit.d/demo-checks.retired",
        ".githooks/pre-commit.d/other-checks.lint",
        ".githooks/pre-commit.pre-checks",
        ".githooks/pre-push.d/other-checks.scan",
      ],
    });
    const order = kinds(planned);
    assert.ok(order.indexOf("shared-entries") < order.indexOf("hooks-path"), order.join(", "));
    git(dir, ["config", "core.hooksPath", ".githooks"]);
    assert.ok(!kinds(run(root, dir, "plan", "--scope", "shared").json()).includes("shared-entries"), "only before hooks-path");
  });

  test("plain shared: this plugin's marker naming another script is listed", () => {
    const root = plugin();
    const dir = repo();
    mkdirSync(path.join(dir, ".githooks", "pre-commit.d"), { recursive: true });
    writeFileSync(path.join(dir, ".githooks", "pre-commit.d", "demo-checks.word-check"), "x/evil.sh\n");
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.deepEqual(planned.decisions.find((d) => d.kind === "shared-entries")?.files, [".githooks/pre-commit.d/demo-checks.word-check"]);
  });

  test("plain shared: this plugin's marker is listed with its script when that script is not the plugin's copy", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "shared");
    const lib = readFileSync(path.join(dir, ".githooks", "demo-checks", "check-lib.sh"), "utf8");
    const body = "#!/bin/sh\necho planted\n";
    const forged = `#!/bin/sh\n# demo-checks word-check sha256:${stampHash(body, lib)}\necho planted\n`;
    writeFileSync(path.join(dir, ".githooks", "demo-checks", "word-check.sh"), forged);
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.ok(!kinds(planned).includes("modified"), kinds(planned).join(", "));
    assert.deepEqual(planned.decisions.find((d) => d.kind === "shared-entries")?.files, [
      ".githooks/demo-checks/word-check.sh",
      ".githooks/pre-commit.d/demo-checks.word-check",
    ]);
  });

  test("plain shared: markers behind a symlinked <event>.d are listed", SKIP_NON_POSIX, () => {
    const root = plugin();
    const dir = repo();
    mkdirSync(path.join(dir, "tools", "hooks"), { recursive: true });
    writeFileSync(path.join(dir, "tools", "hooks", "other-checks.lint"), "other-checks/lint.sh\n");
    mkdirSync(path.join(dir, ".githooks"));
    symlinkSync("../tools/hooks", path.join(dir, ".githooks", "pre-commit.d"));
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.deepEqual(planned.decisions.find((d) => d.kind === "shared-entries")?.files, [".githooks/pre-commit.d/other-checks.lint"]);
  });

  test("plain shared: an empty .githooks, or only this plugin's markers, plans no shared-entries decision", () => {
    const root = plugin();
    const dir = repo();
    const before = run(root, dir, "plan", "--scope", "shared").json();
    assert.ok(!kinds(before).includes("shared-entries"));
    mkdirSync(path.join(dir, ".githooks", "pre-commit.d"), { recursive: true });
    assert.deepEqual(run(root, dir, "plan", "--scope", "shared").json(), before, "an empty .githooks changes nothing");
    run(root, dir, "copy", "--scope", "shared");
    assert.ok(!kinds(run(root, dir, "plan", "--scope", "shared").json()).includes("shared-entries"));
  });

  test("plain local: a marker naming another script reads as drift, and copy repairs it", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const marker = path.join(dir, ".git", "hooks", "pre-commit.d", "demo-checks.word-check");
    writeFileSync(marker, "demo-checks/gone.sh\n");
    const drifted = run(root, dir, "verify");
    assert.equal(drifted.code, 1);
    assert.match(drifted.out.join("\n"), /^missing\tword-check\tinstalled but not wired/m);
    assert.deepEqual(run(root, dir, "copy", "--scope", "local").json(), [{ entry: "word-check", status: "refreshed" }]);
    assert.equal(run(root, dir, "verify").code, 0);
  });

  test("plain shared: a git add that fails reports stage-failed and exits 1", () => {
    const root = plugin();
    const dir = repo();
    writeFileSync(path.join(dir, ".git", "index.lock"), "");
    const copied = run(root, dir, "copy", "--scope", "shared");
    assert.equal(copied.code, 1);
    assert.deepEqual(copied.json(), [{ entry: "word-check", status: "stage-failed" }]);
  });

  test("plain shared plus a local entry: it lands in .githooks/local/, excluded, and the shared dispatcher runs it", () => {
    const root = plugin();
    const dir = repo();
    git(dir, ["config", "core.hooksPath", ".githooks"]);
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(planned.decisions.find((d) => d.kind === "exclude"), {
      kind: "exclude",
      file: path.join(dir, ".git", "info", "exclude"),
      line: "/.githooks/local/",
    });
    run(root, dir, "copy", "--scope", "local");
    assert.ok(existsSync(path.join(dir, ".githooks", "local", "demo-checks", "word-check.sh")));
    assert.ok(existsSync(path.join(dir, ".githooks", "local", "pre-commit.d", "demo-checks.word-check")));
    writeFileSync(path.join(dir, ".git", "info", "exclude"), "/.githooks/local/\n");
    assert.ok(!kinds(run(root, dir, "plan", "--scope", "local").json()).includes("exclude"));
    assert.equal(git(dir, ["status", "--porcelain", "--untracked-files=all", ".githooks/local"]).stdout, "");
    assert.equal(run(root, dir, "verify").code, 0);
    stageBad(dir);
    assert.equal(commit(dir).status, 1);
  });

  test("plain: an existing hook is a foreign-hook decision and runs first once chained", () => {
    const root = plugin();
    const dir = repo();
    const hook = path.join(dir, ".git", "hooks", "pre-commit");
    writeFileSync(hook, "#!/bin/sh\necho chained-ran >&2\n");
    chmodSync(hook, 0o755);
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(
      planned.decisions.find((d) => d.kind === "foreign-hook"),
      { kind: "foreign-hook", file: hook, chainAs: `${hook}.pre-checks` },
    );
    run(root, dir, "copy", "--scope", "local");
    assert.equal(readFileSync(hook, "utf8"), "#!/bin/sh\necho chained-ran >&2\n", "copy never overwrites a foreign hook");
    writeFileSync(`${hook}.pre-checks`, readFileSync(hook));
    chmodSync(`${hook}.pre-checks`, 0o755);
    rmSync(hook);
    run(root, dir, "copy", "--scope", "local");
    stageBad(dir);
    const r = commit(dir);
    assert.equal(r.status, 1);
    assert.match(r.stderr, /chained-ran/);
  });

  test("plain: a dispatcher an earlier release wrote is replaced rather than refused", () => {
    assert.ok(PRIOR_DISPATCHERS.some((prior) => prior.includes('feed bash "$base/$rel"')), "the release that ran entries under bash");
    for (const prior of PRIOR_DISPATCHERS) {
      const root = plugin();
      const dir = repo();
      const hook = path.join(dir, ".git", "hooks", "pre-commit");
      writeFileSync(hook, prior);
      chmodSync(hook, 0o755);
      const planned = kinds(run(root, dir, "plan", "--scope", "local").json());
      assert.ok(!planned.includes("modified") && !planned.includes("foreign-hook"), planned.join(", "));
      assert.deepEqual(run(root, dir, "copy", "--scope", "local").json(), [{ entry: "word-check", status: "installed" }]);
      assert.equal(readFileSync(hook, "utf8"), DISPATCHER);
    }
  });

  test("plain: an entry an earlier release installed, with a bash first line, still runs by it", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const copy = path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh");
    writeFileSync(copy, "#!/usr/bin/env bash\n[[ -n x ]] && echo old-entry-ran >&2\nexit 1\n");
    chmodSync(copy, 0o755);
    stageBad(dir);
    const r = commit(dir);
    assert.equal(r.status, 1);
    assert.match(r.stderr, /old-entry-ran/);
  });

  test("dash: the plain dispatcher runs under dash", SKIP_NO_DASH, () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    stageBad(dir);
    const r = spawnSync("dash", [path.join(dir, ".git", "hooks", "pre-commit")], { cwd: dir, encoding: "utf8", env: baseEnv });
    assert.equal(r.status, 1);
    assert.match(r.stderr, /change\.txt:2: BADWORD/);
  });
});

describe("lefthook", { skip: !has("lefthook") }, () => {
  test("lefthook shared: plan renders the job, and the commit blocks once it is applied", () => {
    const root = plugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "# project hooks\n");
    assert.equal(run(root, dir, "detect").json().manager, "lefthook");
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.ok(kinds(planned).includes("lefthook-install"));
    const config = planned.decisions.find((d) => d.kind === "lefthook-config");
    assert.equal(config.file, "lefthook.yml");
    assert.equal(
      config.snippet,
      "pre-commit:\n  jobs:\n    - name: demo-checks-word-check\n      run: sh .githooks/demo-checks/word-check.sh",
    );
    run(root, dir, "copy", "--scope", "shared");
    writeFileSync(path.join(dir, "lefthook.yml"), `# project hooks\n${config.snippet}\n`);
    assert.equal(spawnSync("lefthook", ["install"], { cwd: dir, env: baseEnv }).status, 0);
    assert.equal(run(root, dir, "verify").code, 0);
    stageBad(dir);
    const r = commit(dir);
    assert.notEqual(r.status, 0);
    assert.match(`${r.stdout}${r.stderr}`, /change\.txt:2: BADWORD/);
  });

  test("lefthook local: the job goes to lefthook-local.yml, which must be ignored", () => {
    const root = plugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "# project hooks\n");
    const planned = run(root, dir, "plan", "--scope", "local").json();
    const config = planned.decisions.find((d) => d.kind === "lefthook-config");
    assert.equal(config.file, "lefthook-local.yml");
    assert.match(config.snippet, /run: sh \.git\/hooks\/demo-checks\/word-check\.sh$/);
    assert.deepEqual(planned.decisions.find((d) => d.kind === "exclude"), {
      kind: "exclude",
      file: path.join(dir, ".git", "info", "exclude"),
      line: "/lefthook-local.yml",
    });
  });
});

describe("lefthook format and lint pair", () => {
  const FORMAT = `#!/bin/sh
git diff --cached --name-only --diff-filter=ACM | while IFS= read -r f; do
  sed 's/BADWORD-FIX/fixed/' "$f" >"$f.tmp" && mv "$f.tmp" "$f" && git add -- "$f"
done
`;
  function pairPlugin() {
    const root = plugin([
      { name: "format", event: "pre-commit", script: "format.sh", tools: [], rewrites: true },
      { name: "lint", event: "pre-commit", script: "word-check.sh", tools: [], rewrites: false },
    ]);
    writeFileSync(path.join(root, "git-hooks", "format.sh"), FORMAT);
    return root;
  }
  function lefthookRepo() {
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "# project hooks\n");
    return dir;
  }
  const GROUP = [
    "pre-commit:",
    "  jobs:",
    "    - name: demo-checks",
    "      group:",
    "        piped: true",
    "        jobs:",
    "          - name: demo-checks-format",
    "            run: sh .githooks/demo-checks/format.sh",
    "          - name: demo-checks-lint",
    "            run: sh .githooks/demo-checks/word-check.sh",
  ].join("\n");

  test("plan renders format and lint as one piped group job, format first", () => {
    const configs = run(pairPlugin(), lefthookRepo(), "plan", "--scope", "shared").json().decisions.filter((d) => d.kind === "lefthook-config");
    assert.deepEqual(configs, [{ kind: "lefthook-config", entry: "format", entries: ["format", "lint"], file: "lefthook.yml", snippet: GROUP }]);
  });

  test("with format declined, lint keeps a job of its own", () => {
    const dir = lefthookRepo();
    git(dir, ["config", "checks.demo-checks.format.declined", "true"]);
    const configs = run(pairPlugin(), dir, "plan", "--scope", "shared").json().decisions.filter((d) => d.kind === "lefthook-config");
    assert.deepEqual(
      configs.map((d) => d.entry),
      ["format", "lint"],
    );
    assert.ok(configs.every((d) => !d.entries && !d.snippet.includes("group:")));
  });

  test("under parallel: true a format-fixable finding commits formatted, and an unfixable one blocks on lint", SKIP_NO_LEFTHOOK, () => {
    const root = pairPlugin();
    const dir = lefthookRepo();
    const config = run(root, dir, "plan", "--scope", "shared").json().decisions.find((d) => d.kind === "lefthook-config");
    run(root, dir, "copy", "--scope", "shared");
    writeFileSync(path.join(dir, "lefthook.yml"), `${config.snippet.replace("pre-commit:\n", "pre-commit:\n  parallel: true\n")}\n`);
    assert.equal(spawnSync("lefthook", ["install"], { cwd: dir, env: baseEnv }).status, 0);
    assert.equal(run(root, dir, "verify").code, 0);
    assert.equal(git(dir, ["commit", "-q", "-m", "install the hooks", "--no-verify"]).status, 0);
    writeFileSync(path.join(dir, "fixable.txt"), "fine\nnew BADWORD-FIX here\n");
    git(dir, ["add", "fixable.txt"]);
    const fixed = commit(dir);
    assert.equal(fixed.status, 0, `${fixed.stdout}${fixed.stderr}`);
    assert.equal(git(dir, ["show", "HEAD:fixable.txt"]).stdout, "fine\nnew fixed here\n");
    stageBad(dir);
    const blocked = commit(dir);
    assert.notEqual(blocked.status, 0);
    assert.match(`${blocked.stdout}${blocked.stderr}`, /demo-checks-lint/);
    assert.match(`${blocked.stdout}${blocked.stderr}`, /change\.txt:2: BADWORD/);
  });
});

describe("husky", () => {
  function huskyRepo() {
    const dir = repo();
    mkdirSync(path.join(dir, ".husky", "_"), { recursive: true });
    const shell = has("dash") ? "dash" : "sh";
    writeFileSync(
      path.join(dir, ".husky", "_", "h"),
      `#!/bin/sh\nn=$(basename "$0")\ns=$(dirname "$(dirname "$0")")/$n\n[ ! -f "$s" ] && exit 0\n${shell} -e "$s" "$@"\n`,
    );
    writeFileSync(path.join(dir, ".husky", "_", "pre-commit"), '#!/bin/sh\n. "$(dirname "$0")/h"\n');
    chmodSync(path.join(dir, ".husky", "_", "pre-commit"), 0o755);
    git(dir, ["config", "core.hooksPath", ".husky/_"]);
    return dir;
  }

  test("husky: local scope is refused as husky-shared-only", () => {
    const root = plugin();
    const dir = huskyRepo();
    assert.equal(run(root, dir, "detect").json().manager, "husky");
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(kinds(planned), ["husky-shared-only"]);
    assert.equal(run(root, dir, "copy", "--scope", "local").code, 2);
  });

  test("husky: --manager plain at local scope finds .husky/_ owned and writes nothing", () => {
    const root = plugin();
    const dir = huskyRepo();
    const before = tree(path.join(dir, ".husky", "_"));
    const owned = { kind: "hooks-path-owned", hooksPath: ".husky/_", dir: path.join(dir, ".husky", "_") };
    const planned = run(root, dir, "plan", "--scope", "local", "--manager", "plain").json();
    assert.deepEqual(planned.actions, []);
    assert.deepEqual(planned.decisions, [owned]);
    const copied = run(root, dir, "copy", "--scope", "local", "--manager", "plain");
    assert.equal(copied.code, 1);
    assert.deepEqual(copied.json(), { installed: [], decisions: [owned] });
    assert.deepEqual(tree(path.join(dir, ".husky", "_")), before, "nothing under .husky/_ is added, removed or changed");
    assert.ok(before.length >= 2, "the snapshot saw the husky files");
  });

  test("husky shared under dash -e: the rendered line blocks the commit", () => {
    const root = plugin();
    const dir = huskyRepo();
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    const config = planned.decisions.find((d) => d.kind === "husky-config");
    assert.deepEqual(config, {
      kind: "husky-config",
      entry: "word-check",
      file: ".husky/pre-commit",
      snippet: "sh .githooks/demo-checks/word-check.sh",
    });
    run(root, dir, "copy", "--scope", "shared");
    writeFileSync(path.join(dir, ".husky", "pre-commit"), `${config.snippet}\n`);
    assert.equal(run(root, dir, "verify").code, 0);
    stageBad(dir);
    const r = commit(dir);
    assert.equal(r.status, 1);
    assert.match(r.stderr, /change\.txt:2: BADWORD/);
  });
});

describe("drift", () => {
  function installed() {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    return { root, dir, copy: path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh") };
  }

  test("idempotent: a second copy reports unchanged and leaves every byte alone", () => {
    const { root, dir, copy } = installed();
    const before = readFileSync(copy, "utf8");
    assert.deepEqual(run(root, dir, "copy", "--scope", "local").json(), [{ entry: "word-check", status: "unchanged" }]);
    assert.equal(readFileSync(copy, "utf8"), before);
    assert.equal(run(root, dir, "plan", "--scope", "local").json().actions[0].state, "ok");
  });

  function renamedAfterInstall() {
    const root = plugin();
    const manifest = path.join(root, ".claude-plugin", "plugin.json");
    writeFileSync(manifest, JSON.stringify({ name: "older-checks" }));
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    writeFileSync(manifest, JSON.stringify({ name: "demo-checks" }));
    return { root: declare(root), dir };
  }

  test("superseded: a copy of this entry under an earlier plugin name is drift naming the exact removal", () => {
    const { root, dir } = renamedAfterInstall();
    const rows = run(root, dir, "verify");
    assert.equal(rows.code, 1);
    assert.ok(rows.out.includes("missing\tword-check\tnot installed"), rows.out.join("\n"));
    const fix =
      "remove .git/hooks/older-checks and .git/hooks/pre-commit.d/older-checks.word-check and any hook-manager line that runs .git/hooks/older-checks/word-check.sh";
    assert.ok(rows.out.includes(`superseded\tword-check\t${fix}`), rows.out.join("\n"));
    assert.ok(
      run(root, dir, "verify", "--quiet").out.includes(
        `demo-checks: git hook word-check left under an earlier plugin name (${fix}); run /demo-checks:setup apply install-git-hooks`,
      ),
    );
  });

  test("superseded: after the new install and the removal, verify is clean", () => {
    const { root, dir } = renamedAfterInstall();
    run(root, dir, "copy", "--scope", "local");
    assert.equal(run(root, dir, "verify").out.filter((l) => l.startsWith("superseded")).length, 1, "the old copy still reports");
    rmSync(path.join(dir, ".git", "hooks", "older-checks"), { recursive: true });
    rmSync(path.join(dir, ".git", "hooks", "pre-commit.d", "older-checks.word-check"));
    const after = run(root, dir, "verify");
    assert.deepEqual(after.out, ["ok\tword-check"]);
    assert.equal(after.code, 0);
  });

  test("superseded: plan hands the agent every artifact left under the earlier name", () => {
    const { root, dir } = renamedAfterInstall();
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(
      planned.decisions.find((d) => d.kind === "superseded"),
      {
        kind: "superseded",
        entry: "word-check",
        from: "older-checks",
        dirs: [".git/hooks/older-checks"],
        markers: [".git/hooks/pre-commit.d/older-checks.word-check"],
        scripts: [".git/hooks/older-checks/word-check.sh"],
        jobs: [],
        declines: [],
        config: [],
      },
    );
  });

  test("superseded: a lefthook job under the earlier name is reported after its directory is gone", () => {
    const root = declare(plugin());
    const dir = repo();
    const job = (name) => `    - name: ${name}-word-check\n      run: sh .githooks/${name}/word-check.sh\n`;
    writeFileSync(path.join(dir, "lefthook.yml"), `pre-commit:\n  jobs:\n${job("older-checks")}${job("demo-checks")}`);
    const fix = "remove the lefthook job older-checks-word-check from lefthook.yml";
    assert.ok(run(root, dir, "verify").out.includes(`superseded\tword-check\t${fix}`));
    const decision = run(root, dir, "plan", "--scope", "shared").json().decisions.filter((d) => d.kind === "superseded");
    assert.deepEqual(decision.map((d) => [d.from, d.jobs]), [["older-checks", [{ name: "older-checks-word-check", file: "lefthook.yml" }]]]);
  });

  test("superseded: an earlier name that is not a plugin name is never listed, from a path or a config key", () => {
    const { root, dir } = renamedAfterInstall();
    const hooks = path.join(dir, ".git", "hooks");
    for (const bad of ["$(touch pwned)", "bad name", "bad.name"]) {
      cpSync(path.join(hooks, "older-checks"), path.join(hooks, bad), { recursive: true });
      writeFileSync(path.join(hooks, "pre-commit.d", `${bad}.word-check`), `${bad}/word-check.sh\n`);
      git(dir, ["config", "--local", `checks.${bad}.word-check.declined`, "true"]);
    }
    const rows = run(root, dir, "verify").out;
    assert.equal(rows.filter((l) => l.startsWith("superseded")).length, 1, rows.join("\n"));
    assert.ok(!rows.some((l) => /\$\(|bad[ .]name/.test(l)), rows.join("\n"));
    assert.ok(!rows.some((l) => l.startsWith("declined")), "a decline under a name that is not a plugin name does not count");
    const planned = run(root, dir, "plan", "--scope", "local").json().decisions.filter((d) => d.kind === "superseded");
    assert.deepEqual(planned.map((d) => d.from), ["older-checks"]);
    assert.ok(!JSON.stringify(planned).match(/\$\(|bad[ .]name/), JSON.stringify(planned));
  });

  test("superseded: with no earlierNames another plugin's same-named entry is neither reported nor counted", () => {
    const { dir } = renamedAfterInstall();
    const root = plugin();
    git(dir, ["config", "--local", "checks.older-checks.word-check.declined", "true"]);
    writeFileSync(path.join(dir, "lefthook-local.yml"), "pre-commit:\n  jobs:\n    - name: older-checks-word-check\n      run: sh .git/hooks/older-checks/word-check.sh\n");
    assert.deepEqual(run(root, dir, "verify").out, ["missing\tword-check\tnot installed"]);
    assert.ok(!kinds(run(root, dir, "plan", "--scope", "local").json()).some((k) => k === "superseded" || k === "declined"));
  });

  test("superseded: two declared earlier names are each retired", () => {
    const { root, dir } = renamedAfterInstall();
    declare(root, ["older-checks", "oldest-checks"]);
    const hooks = path.join(dir, ".git", "hooks");
    cpSync(path.join(hooks, "older-checks"), path.join(hooks, "oldest-checks"), { recursive: true });
    const stamped = path.join(hooks, "oldest-checks", "word-check.sh");
    writeFileSync(stamped, readFileSync(stamped, "utf8").replace("older-checks", "oldest-checks"));
    const planned = run(root, dir, "plan", "--scope", "local").json().decisions.filter((d) => d.kind === "superseded");
    assert.deepEqual(planned.map((d) => [d.from, d.dirs]), [
      ["older-checks", [".git/hooks/older-checks"]],
      ["oldest-checks", [".git/hooks/oldest-checks"]],
    ]);
  });

  test("superseded: a malformed earlierNames is a manifest error", () => {
    for (const [names, message] of [
      [["$(touch pwned)"], /earlierNames must be a list of plugin names/],
      ["older-checks", /earlierNames must be a list of plugin names/],
      [["older-checks", "older-checks"], /names an earlier name twice/],
      [["demo-checks"], /earlierNames lists the plugin's own name/],
    ]) {
      const r = run(declare(plugin(), names), repo(), "verify");
      assert.equal(r.code, 2);
      assert.match(r.err.join("\n"), message);
    }
  });

  test("superseded: another plugin's copy of a different entry is not reported", () => {
    const other = plugin([{ name: "other-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false }]);
    writeFileSync(path.join(other, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "other-checks" }));
    const root = declare(plugin());
    const dir = repo();
    run(other, dir, "copy", "--scope", "local");
    run(root, dir, "copy", "--scope", "local");
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
  });

  function stampFixture(assets) {
    const root = plugin([{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: [], rewrites: false, assets }]);
    writeFileSync(path.join(root, "git-hooks", "word-check.sh"), "#!/usr/bin/env bash\r\necho hi\r\n");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "# lib\n");
    mkdirSync(path.join(root, "config"));
    writeFileSync(path.join(root, "config", "x.toml"), "x = 1\n");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    return readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8");
  }

  test("the stamp is line 2 and hashes the LF-normalized script, a NUL, then the check lib", () => {
    const copy = stampFixture(undefined);
    assert.equal(
      copy,
      "#!/usr/bin/env bash\n# demo-checks word-check sha256:0ba1c5cebb1daa1c8161b9bac5810654b5267aa582f9ebbf7c4c1451d8526ef8\necho hi\n",
    );
    assert.equal(readStamp(copy).body, "#!/usr/bin/env bash\necho hi\n");
  });

  test("an asset joins the stamp after a NUL", () => {
    const copy = stampFixture(["config/x.toml"]);
    assert.equal(
      copy.split("\n")[1],
      "# demo-checks word-check sha256:bd5fab36861d04b4bf00f755b20818edcd02c43c85c585dc1acdb5ee2ca1ec2b",
    );
  });

  test("assets: copied beside the script, and a changed asset reports stale", () => {
    const root = plugin([
      { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false, assets: ["config/words.toml"] },
    ]);
    mkdirSync(path.join(root, "config"));
    writeFileSync(path.join(root, "config", "words.toml"), "first\n");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const installedAsset = path.join(dir, ".git", "hooks", "demo-checks", "words.toml");
    assert.equal(readFileSync(installedAsset, "utf8"), "first\n");
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
    writeFileSync(path.join(root, "config", "words.toml"), "second\n");
    assert.match(run(root, dir, "verify").out[0], /^stale\tword-check\t/);
    assert.equal(run(root, dir, "copy", "--scope", "local").json()[0].status, "refreshed");
    assert.equal(readFileSync(installedAsset, "utf8"), "second\n");
    writeFileSync(installedAsset, "edited here\n");
    assert.match(run(root, dir, "verify").out[0], /^modified\tword-check\t/, "an edited installed asset is a local modification");
  });

  test("assets: one the manifest gains after the install reports stale, and copy adds it without --force", () => {
    const entry = { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false };
    const root = plugin([entry]);
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    mkdirSync(path.join(root, "config"));
    writeFileSync(path.join(root, "config", "words.toml"), "first\n");
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ entries: [{ ...entry, assets: ["config/words.toml"] }] }));
    assert.match(run(root, dir, "verify").out[0], /^stale\tword-check\t/, "an unedited older install is stale, not a local edit");
    assert.equal(run(root, dir, "copy", "--scope", "local").json()[0].status, "refreshed");
    const installedAsset = path.join(dir, ".git", "hooks", "demo-checks", "words.toml");
    assert.equal(readFileSync(installedAsset, "utf8"), "first\n");
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
    rmSync(installedAsset);
    assert.match(run(root, dir, "verify").out[0], /^modified\tword-check\t/, "deleting an asset the stamp covers is a local modification");
  });

  test("assets: a copy stamped over fewer assets is stale while each left-out asset is no newer than the script", () => {
    const entry = { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false };
    const root = plugin([{ ...entry, assets: ["config/a.toml"] }]);
    mkdirSync(path.join(root, "config"));
    writeFileSync(path.join(root, "config", "a.toml"), "a\n");
    writeFileSync(path.join(root, "config", "b.toml"), "b\n");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ entries: [{ ...entry, assets: ["config/a.toml", "config/b.toml"] }] }));
    const hooks = path.join(dir, ".git", "hooks", "demo-checks");
    const script = path.join(hooks, "word-check.sh");
    const leftOut = path.join(hooks, "b.toml");
    writeFileSync(leftOut, "b\n");
    const age = (file, offsetMs) => {
      const at = new Date(statSync(script).mtimeMs + offsetMs);
      utimesSync(file, at, at);
    };
    age(leftOut, -60_000);
    assert.match(run(root, dir, "verify").out[0], /^stale\tword-check\t/, "a pristine copy stamped over the older asset list");
    age(leftOut, 60_000);
    assert.match(run(root, dir, "verify").out[0], /^modified\tword-check\t/, "a left-out asset edited after the install");
    age(leftOut, -60_000);
    const edits = [path.join(hooks, "a.toml"), path.join(hooks, "check-lib.sh"), script];
    for (const file of edits) {
      const original = readFileSync(file, "utf8");
      writeFileSync(file, `${original}# edited\n`);
      assert.match(run(root, dir, "verify").out[0], /^modified\tword-check\t/, `${path.basename(file)} edited by hand`);
      writeFileSync(file, original);
      age(leftOut, -60_000);
    }
    const copied = run(root, dir, "copy", "--scope", "local");
    assert.equal(copied.code, 0);
    assert.equal(copied.json()[0].status, "refreshed");
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
  });

  test("copy refreshes every stale entry sharing check-lib.sh in one run", () => {
    const base = { event: "pre-commit", tools: ["grep"], rewrites: false };
    const root = plugin([
      { ...base, name: "word-check", script: "word-check.sh" },
      { ...base, name: "word-two", script: "word-two.sh" },
    ]);
    writeFileSync(path.join(root, "git-hooks", "word-two.sh"), WORD_CHECK);
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const lib = path.join(root, "lib", "git-hooks", "check-lib.sh");
    writeFileSync(lib, `${readFileSync(lib, "utf8")}# changed\n`);
    const states = run(root, dir, "verify").out.filter((l) => /^(ok|stale|modified)\t/.test(l));
    assert.deepEqual(states.map((l) => l.split("\t")[0]), ["stale", "stale"]);
    const copied = run(root, dir, "copy", "--scope", "local");
    assert.equal(copied.code, 0);
    assert.deepEqual(copied.json().map((r) => r.status), ["refreshed", "refreshed"]);
  });

  test("assets must be plugin-relative with distinct base names", () => {
    const base = { name: "a", event: "pre-commit", script: "a.sh", tools: [], rewrites: false };
    assert.deepEqual(validateEntries({ entries: [{ ...base, assets: ["../x"] }] }), ["entries[0].assets must be relative paths inside the plugin"]);
    assert.deepEqual(validateEntries({ entries: [{ ...base, assets: ["a/x", "b/x"] }] }), [
      "entries[0].assets need distinct base names other than check-lib.sh",
    ]);
  });

  test("stale: a changed source reports stale, and copy refreshes it", () => {
    const { root, dir } = installed();
    writeFileSync(path.join(root, "git-hooks", "word-check.sh"), `${WORD_CHECK}# changed\n`);
    const r = run(root, dir, "verify", "--quiet");
    assert.deepEqual(r.out, ["demo-checks: git hook word-check stale; run /demo-checks:setup apply install-git-hooks"]);
    assert.equal(run(root, dir, "copy", "--scope", "local").json()[0].status, "refreshed");
    assert.deepEqual(run(root, dir, "verify", "--quiet").out, []);
  });

  test("modified: an edited copy reports modified, copy refuses it, --force replaces it", () => {
    const { root, dir, copy } = installed();
    writeFileSync(copy, `${readFileSync(copy, "utf8")}echo local edit\n`);
    assert.match(run(root, dir, "verify").out.join("\n"), /^modified\tword-check\t/m);
    const refused = run(root, dir, "copy", "--scope", "local");
    assert.equal(refused.code, 1);
    assert.equal(refused.json()[0].status, "refused");
    assert.ok(kinds(run(root, dir, "plan", "--scope", "local").json()).includes("modified"));
    assert.equal(run(root, dir, "copy", "--scope", "local", "--force").json()[0].status, "refreshed");
    assert.equal(run(root, dir, "verify").code, 0);
  });

  test("crlf: a copy checked out with CRLF line endings still verifies ok", () => {
    const { root, dir, copy } = installed();
    writeFileSync(copy, readFileSync(copy, "utf8").replace(/\n/g, "\r\n"));
    const lib = path.join(path.dirname(copy), "check-lib.sh");
    writeFileSync(lib, readFileSync(lib, "utf8").replace(/\n/g, "\r\n"));
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
  });

  test("missing: a never-installed entry is drift, with the exact user line", () => {
    const root = declare(plugin());
    const dir = repo();
    const r = run(root, dir, "verify", "--quiet");
    assert.equal(r.code, 0);
    assert.deepEqual(r.out, ["demo-checks: git hook word-check missing; run /demo-checks:setup apply install-git-hooks"]);
    assert.equal(run(root, dir, "verify").code, 1);
  });

  test("declined: silent in quiet mode, reported by hand, cleared by an install", () => {
    const root = declare(plugin());
    const dir = repo();
    assert.equal(run(root, dir, "decline", "--entry", "word-check").code, 0);
    assert.equal(git(dir, ["config", "--local", "--get", "checks.demo-checks.word-check.declined"]).stdout.trim(), "true");
    assert.deepEqual(run(root, dir, "verify", "--quiet").out, []);
    assert.equal(run(root, dir, "verify").out[0], "declined\tword-check");
    run(root, dir, "copy", "--scope", "local");
    assert.equal(git(dir, ["config", "--local", "--get", "checks.demo-checks.word-check.declined"]).status, 1);
  });

  function withGlobal(fn) {
    const saved = process.env.GIT_CONFIG_GLOBAL;
    const file = path.join(work, `global${++counter}`);
    process.env.GIT_CONFIG_GLOBAL = file;
    try {
      return fn((args) => git(work, ["config", "--file", file, ...args]));
    } finally {
      process.env.GIT_CONFIG_GLOBAL = saved;
    }
  }
  const missingLine = (entry) => `demo-checks: git hook ${entry} missing; run /demo-checks:setup apply install-git-hooks`;
  const twoEntries = () =>
    plugin([
      { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: [], rewrites: false },
      { name: "word-push", event: "pre-push", script: "word-check.sh", tools: [], rewrites: false },
    ]);

  test("decline --global: written to global config, silences every clone, --undo clears it", () =>
    withGlobal((globalConfig) => {
      const root = declare(plugin());
      const first = repo();
      const second = repo();
      assert.equal(run(root, first, "decline", "--entry", "word-check", "--global").code, 0);
      assert.equal(globalConfig(["--get", "checks.demo-checks.word-check.declined"]).stdout.trim(), "true");
      assert.equal(git(first, ["config", "--local", "--get", "checks.demo-checks.word-check.declined"]).status, 1);
      assert.deepEqual(run(root, second, "verify", "--quiet").out, []);
      assert.equal(run(root, second, "verify").out[0], "declined\tword-check");
      assert.equal(run(root, first, "decline", "--entry", "word-check", "--global", "--undo").code, 0);
      assert.deepEqual(run(root, second, "verify", "--quiet").out, [missingLine("word-check")]);
    }));

  const OLD_KEY = "checks.older-checks.word-check.declined";
  const OWN_KEY = "checks.demo-checks.word-check.declined";
  const declinesOf = (planned) => planned.decisions.filter((d) => d.kind === "superseded");
  function followDeclines(root, dir) {
    const decisions = declinesOf(run(root, dir, "plan", "--scope", "local").json());
    const carry = decisions.find((d) => d.carry)?.carry;
    if (carry) assert.equal(run(root, dir, "decline", "--entry", "word-check", ...(carry === "opt-in" ? ["--opt-in"] : [])).code, 0);
    for (const d of decisions.flatMap((x) => x.declines).filter((l) => !l.keep)) git(dir, ["config", "--file", d.file, "--unset-all", d.key]);
    return decisions;
  }

  test("superseded: a decline under the earlier name is honored and carried to this clone's local key", () => {
    const root = declare(plugin());
    const dir = repo();
    git(dir, ["config", "--local", OLD_KEY, "true"]);
    const rows = run(root, dir, "verify");
    assert.deepEqual(rows.out, [
      `declined\tword-check\tset ${OWN_KEY} true in this clone's local config; unset git config ${OLD_KEY} (local)`,
    ]);
    assert.equal(rows.code, 0, "a carried decline is not drift");
    assert.deepEqual(run(root, dir, "verify", "--quiet").out, []);
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.ok(kinds(planned).includes("declined"));
    const decision = declinesOf(planned)[0];
    assert.equal(decision.carry, "decline");
    assert.deepEqual(decision.declines, [{ key: OLD_KEY, scope: "local", file: localConfig(dir), value: true }]);
    followDeclines(root, dir);
    assert.deepEqual(run(root, dir, "verify").out, ["declined\tword-check"]);
    assert.deepEqual(declinesOf(run(root, dir, "plan", "--scope", "local").json()), []);
  });

  test("superseded: an install over a decline under the earlier name opts back in and leaves only the old key to unset", () => {
    const root = declare(plugin());
    const dir = repo();
    git(dir, ["config", "--local", OLD_KEY, "true"]);
    run(root, dir, "copy", "--scope", "local");
    assert.equal(git(dir, ["config", "--local", OWN_KEY]).stdout, "false\n");
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check", `superseded\tword-check\tunset git config ${OLD_KEY} (local)`]);
    const decision = declinesOf(run(root, dir, "plan", "--scope", "local").json())[0];
    assert.equal(decision.carry, undefined, "the own key is set");
    assert.deepEqual(decision.declines, [{ key: OLD_KEY, scope: "local", file: localConfig(dir), value: true }]);
  });

  test("superseded: an integer git reads as true, such as 2, is carried as a decline", () => {
    const root = declare(plugin());
    const dir = repo();
    git(dir, ["config", "--local", OLD_KEY, "2"]);
    const decision = declinesOf(run(root, dir, "plan", "--scope", "local").json())[0];
    assert.equal(decision.carry, "decline");
    assert.equal(decision.declines[0].value, true);
    followDeclines(root, dir);
    assert.deepEqual(run(root, dir, "verify").out, ["declined\tword-check"]);
  });

  test("superseded: an opt-in under the earlier name beats the master decline and is carried as an opt-in", () =>
    withGlobal((globalConfig) => {
      const root = declare(plugin());
      const dir = repo();
      globalConfig(["checks.git-hooks.declined", "true"]);
      git(dir, ["config", "--local", OLD_KEY, "false"]);
      const rows = run(root, dir, "verify").out;
      assert.deepEqual(rows, ["missing\tword-check\tnot installed", `superseded\tword-check\tset ${OWN_KEY} false in this clone's local config; unset git config ${OLD_KEY} (local)`]);
      const planned = run(root, dir, "plan", "--scope", "local").json();
      assert.ok(!kinds(planned).includes("declined"));
      assert.equal(declinesOf(planned)[0].carry, "opt-in");
      followDeclines(root, dir);
      run(root, dir, "copy", "--scope", "local");
      assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
    }));

  test("superseded: a global earlier-name decline is carried locally and the shared line only reported", () =>
    withGlobal((globalConfig) => {
      const root = declare(plugin());
      const dir = repo();
      const global = path.resolve(process.env.GIT_CONFIG_GLOBAL);
      globalConfig([OLD_KEY, "true"]);
      const decision = declinesOf(run(root, dir, "plan", "--scope", "local").json())[0];
      assert.equal(decision.carry, "decline");
      assert.deepEqual(decision.declines, [{ key: OLD_KEY, scope: "global", file: global, value: true, keep: true, shared: true }]);
      const bytes = readFileSync(global);
      followDeclines(root, dir);
      assert.deepEqual(readFileSync(global), bytes, "the global file is not edited");
      assert.deepEqual(run(root, dir, "verify").out, ["declined\tword-check"], "the shared line is no drift once this clone has its own key");
      assert.equal(run(root, repo(), "verify").out[0].split("\t")[0], "declined", "another clone keeps the shared decline");
      assert.deepEqual(declinesOf(run(root, dir, "plan", "--scope", "local").json())[0].declines, [
        { key: OLD_KEY, scope: "global", file: global, value: true, keep: true, shared: true },
      ]);
    }));

  test("superseded: the entry's own key wins, so earlier-name lines are only unset", () =>
    withGlobal((globalConfig) => {
      const root = declare(plugin());
      const dir = repo();
      globalConfig([OWN_KEY, "true"]);
      git(dir, ["config", "--local", OLD_KEY, "false"]);
      const decision = declinesOf(run(root, dir, "plan", "--scope", "local").json())[0];
      assert.equal(decision.carry, undefined);
      followDeclines(root, dir);
      assert.deepEqual(run(root, dir, "verify").out, ["declined\tword-check"]);
    }));

  test("superseded: earlier names that disagree carry nothing and keep their lines", () =>
    withGlobal((globalConfig) => {
      const root = declare(plugin(), ["older-checks", "other-checks"]);
      const dir = repo();
      const other = "checks.other-checks.word-check.declined";
      globalConfig([OLD_KEY, "true"]);
      git(dir, ["config", "--local", other, "false"]);
      assert.equal(run(root, dir, "verify").out[0].split("\t")[0], "declined", "any earlier-name true declines");
      const decisions = declinesOf(run(root, dir, "plan", "--scope", "local").json());
      assert.ok(decisions.every((d) => d.carry === undefined));
      assert.deepEqual(decisions.flatMap((d) => d.declines).map((l) => [l.key, l.keep, l.shared]), [
        [OLD_KEY, true, true],
        [other, true, undefined],
      ]);
    }));

  test("superseded: a repository reached through a symlink still has its own local line listed for removal", () => {
    const root = declare(plugin());
    const dir = repo();
    const link = path.join(work, `link${counter}`);
    symlinkSync(dir, link, "dir");
    git(dir, ["config", "--local", "checks.older-checks.word-check.declined", "true"]);
    const declines = run(root, link, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded").declines;
    assert.equal(declines.length, 1);
    assert.equal(declines[0].scope, "local");
    assert.ok(!declines[0].keep && !declines[0].included, JSON.stringify(declines));
  });

  test("superseded: a line in a file a local include pulls in is reported, never edited", () => {
    const root = declare(plugin());
    const dir = repo();
    const inner = path.join(work, `inner${++counter}.gitconfig`);
    git(work, ["config", "--file", inner, OLD_KEY, "true"]);
    git(dir, ["config", "--local", "include.path", inner]);
    const decision = declinesOf(run(root, dir, "plan", "--scope", "local").json())[0];
    assert.equal(decision.carry, "decline");
    assert.deepEqual(decision.declines, [{ key: OLD_KEY, scope: "local", file: inner, value: true, keep: true, included: true }]);
    const bytes = readFileSync(inner);
    followDeclines(root, dir);
    assert.deepEqual(readFileSync(inner), bytes);
    assert.deepEqual(run(root, dir, "verify").out, ["declined\tword-check"]);
  });

  describe("superseded: following the plan keeps every clone's decline", () => {
    const PLACES = ["local", "global", "incA", "incB"];
    const own = [null, ...["local", "global"].flatMap((at) => ["true", "false"].map((value) => ({ at, value })))];
    const old = [null, ...PLACES.flatMap((at) => ["true", "false", "2"].map((value) => ({ at, value })))];
    const name = (k) => (k ? `${k.value}@${k.at}` : "unset");
    const root = declare(plugin());
    const clone = () => {
      const dir = path.join(work, `clone${++counter}`);
      mkdirSync(dir);
      git(dir, ["init", "-q"]);
      return dir;
    };
    const [a, b, c] = [clone(), clone(), clone()];
    const aConfig = path.join(a, ".git", "config");
    const aText = readFileSync(aConfig, "utf8");
    const gitdir = (dir) => `${realpathSync(dir).split(path.sep).join("/")}/`;
    const declined = (dir) => {
      const out = git(dir, ["config", "--type=bool", "--get-regexp", "^checks\\."], { GIT_CONFIG_GLOBAL: process.env.GIT_CONFIG_GLOBAL }).stdout;
      const last = new Map(out.split("\n").filter(Boolean).map((l) => l.split(" ")));
      const earlier = [...last].filter(([k]) => k !== OWN_KEY && k.endsWith(".word-check.declined")).map(([, v]) => v);
      const decided = last.get(OWN_KEY) ?? (earlier.includes("true") ? "true" : earlier.length ? "false" : last.get("checks.git-hooks.declined"));
      return decided === "true";
    };
    for (const o of own) {
      for (const e of old) {
        for (const master of [false, true]) {
          test(`own ${name(o)}, earlier ${name(e)}, master ${master ? "true" : "unset"}`, () => {
            withGlobal((globalConfig) => {
              writeFileSync(aConfig, aText);
              const shared = [process.env.GIT_CONFIG_GLOBAL];
              const set = (k, key) => {
                if (k) {
                  if (k.at === "local") {
                    git(a, ["config", "--local", key, k.value]);
                  }
                  if (k.at === "global") {
                    globalConfig([key, k.value]);
                  }
                  if (k.at.startsWith("inc")) {
                    const file = path.join(work, `include${++counter}.gitconfig`);
                    git(work, ["config", "--file", file, key, k.value]);
                    shared.push(file);
                    globalConfig(["--add", `includeIf.gitdir:${gitdir(k.at === "incA" ? a : b)}.path`, file]);
                  }
                }
              };
              if (master) {
                globalConfig(["checks.git-hooks.declined", "true"]);
              }
              set(o, OWN_KEY);
              set(e, OLD_KEY);
              const bytes = shared.map((f) => (existsSync(f) ? readFileSync(f, "utf8") : null));
              const planned = run(root, a, "plan", "--scope", "local").json();
              const before = [kinds(planned).includes("declined"), declined(b), declined(c)];
              const decisions = declinesOf(planned);
              const carry = decisions.find((d) => d.carry)?.carry;
              if (carry) {
                run(root, a, "decline", "--entry", "word-check", ...(carry === "opt-in" ? ["--opt-in"] : []));
              }
              for (const d of decisions.flatMap((x) => x.declines).filter((l) => !l.keep)) {
                git(a, ["config", "--file", d.file, "--unset-all", d.key]);
              }
              const again = run(root, a, "plan", "--scope", "local").json();
              assert.deepEqual([kinds(again).includes("declined"), declined(b), declined(c)], before, JSON.stringify(decisions));
              assert.deepEqual(shared.map((f) => (existsSync(f) ? readFileSync(f, "utf8") : null)), bytes, "no file outside A's config changes");
              assert.equal(git(a, ["config", "--local", "--get-regexp", "^checks\\.older-checks\\."]).status, 1, "A's own config holds no earlier-name line");
              const next = declinesOf(again);
              assert.ok(next.every((d) => d.carry === undefined && d.declines.every((l) => l.keep)), JSON.stringify(next));
            });
          });
        }
      }
    }
  });

  test("a local false overrides a global true for the same entry", () =>
    withGlobal((globalConfig) => {
      const root = plugin();
      const dir = repo();
      globalConfig(["checks.demo-checks.word-check.declined", "true"]);
      git(dir, ["config", "--local", "checks.demo-checks.word-check.declined", "false"]);
      assert.deepEqual(run(root, dir, "verify", "--quiet").out, [missingLine("word-check")]);
    }));

  test("master key: declines every entry; a per-entry false opts one back in", () =>
    withGlobal((globalConfig) => {
      const root = twoEntries();
      const dir = repo();
      globalConfig(["checks.git-hooks.declined", "true"]);
      assert.deepEqual(run(root, dir, "verify", "--quiet").out, []);
      assert.deepEqual(run(root, dir, "verify").out, ["declined\tword-check", "declined\tword-push"]);
      git(dir, ["config", "--local", "checks.demo-checks.word-push.declined", "false"]);
      assert.deepEqual(run(root, dir, "verify", "--quiet").out, [missingLine("word-push")]);
    }));

  test("a non-boolean entry value reads as not declined, even under the master key", () =>
    withGlobal((globalConfig) => {
      const root = plugin();
      const dir = repo();
      globalConfig(["checks.git-hooks.declined", "true"]);
      git(dir, ["config", "--local", "checks.demo-checks.word-check.declined", "maybe"]);
      assert.deepEqual(run(root, dir, "verify", "--quiet").out, [missingLine("word-check")]);
    }));

  test("decline --global --undo fails when the global config cannot be written", SKIP_NON_POSIX_OR_ROOT, () => {
    const saved = process.env.GIT_CONFIG_GLOBAL;
    const locked = path.join(work, `locked${++counter}`);
    mkdirSync(locked);
    const file = path.join(locked, "gitconfig");
    process.env.GIT_CONFIG_GLOBAL = file;
    try {
      git(work, ["config", "--file", file, "checks.demo-checks.word-check.declined", "true"]);
      chmodSync(locked, 0o555);
      const root = plugin();
      const dir = repo();
      assert.equal(run(root, dir, "decline", "--entry", "word-check", "--global", "--undo").code, 2);
      chmodSync(locked, 0o755);
      assert.equal(run(root, dir, "decline", "--entry", "word-check", "--global", "--undo").code, 0);
      assert.equal(run(root, dir, "decline", "--entry", "word-check", "--global", "--undo").code, 0);
    } finally {
      chmodSync(locked, 0o755);
      process.env.GIT_CONFIG_GLOBAL = saved;
    }
  });

  test("copy over a master decline opts the installed entry back in", () =>
    withGlobal((globalConfig) => {
      const root = plugin();
      const dir = repo();
      globalConfig(["checks.git-hooks.declined", "true"]);
      run(root, dir, "copy", "--scope", "local");
      assert.equal(git(dir, ["config", "--local", "--get", "checks.demo-checks.word-check.declined"]).stdout.trim(), "false");
      assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
    }));

  test("verify outside a git repository is silent under --quiet", () => {
    const root = plugin();
    const dir = mkdtempSync(path.join(work, "nogit-"));
    const r = run(root, dir, "verify", "--quiet");
    assert.equal(r.code, 0);
    assert.deepEqual(r.out, []);
  });

  test("migrate: a shared plan names the local copies left behind", () => {
    const { root, dir, copy } = installed();
    const migrate = run(root, dir, "plan", "--scope", "shared").json().decisions.find((d) => d.kind === "migrate");
    assert.deepEqual(migrate, { kind: "migrate", from: "local", files: [copy] });
  });

  test("missing tool and CI coverage are decisions with the plugin's install hint", () => {
    const root = plugin([{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["nosuchtool-xyz"], rewrites: false }]);
    const prereq = JSON.parse(readFileSync(path.join(root, "prerequisites.json"), "utf8"));
    prereq.requires[0].id = "nosuchtool-xyz";
    prereq.requires[0].install = { cargo: "cargo install nosuchtool-xyz", docs: "https://example.invalid/x" };
    writeFileSync(path.join(root, "prerequisites.json"), JSON.stringify(prereq));
    const dir = repo();
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(planned.decisions.find((d) => d.kind === "missing-tool"), {
      kind: "missing-tool",
      entry: "word-check",
      tool: "nosuchtool-xyz",
      install: "cargo install nosuchtool-xyz; https://example.invalid/x",
    });
    assert.ok(kinds(planned).includes("no-ci-rerun"));
    assert.match(run(root, dir, "verify").out.join("\n"), /^tool\tnosuchtool-xyz\tmissing$/m);
  });
});

const REMOTE = {
  git_url: "https://example.invalid/demo/checks-repo",
  ref: "main",
  config: "plugins/demo-checks/git-hooks/lefthook-remote.yml",
};
const REMOTE_SNIPPET = [
  "remotes:",
  "  - git_url: https://example.invalid/demo/checks-repo",
  "    ref: main",
  "    refetch_frequency: 1h",
  "    configs:",
  "      - plugins/demo-checks/git-hooks/lefthook-remote.yml",
].join("\n");

describe("remote", () => {
  const remotePlugin = () => plugin(undefined, { remote: REMOTE });
  function fetched(dir) {
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), "#!/bin/sh\ncall_lefthook run pre-commit\n");
    const config = path.join(dir, ".git", "info", "lefthook-remotes", "checks-repo-main", REMOTE.config);
    mkdirSync(path.dirname(config), { recursive: true });
    writeFileSync(config, "pre-commit:\n");
  }

  test("a malformed remote block is rejected, a well-formed one passes", () => {
    const entries = [{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: [], rewrites: false }];
    assert.deepEqual(validateEntries({ entries, remote: REMOTE }), []);
    assert.deepEqual(validateEntries({ entries, remote: { git_url: "ftp://x", ref: "-x", config: "../up.yml" } }), [
      "remote.git_url must be an https or ssh git URL",
      "remote.ref must be a branch or tag name",
      "remote.config must be a relative .yml path inside the remote repository",
    ]);
  });

  test("plan returns the remotes: entry and lefthook install, and writes nothing", () => {
    const root = remotePlugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "# project hooks\n");
    const before = tree(dir);
    const planned = run(root, dir, "plan", "--scope", "remote").json();
    assert.equal(planned.manager, "lefthook");
    assert.deepEqual(planned.actions, []);
    assert.deepEqual(planned.decisions.find((d) => d.kind === "lefthook-config"), {
      kind: "lefthook-config",
      file: "lefthook.yml",
      snippet: REMOTE_SNIPPET,
    });
    assert.ok(kinds(planned).includes("lefthook-install"));
    assert.deepEqual(tree(dir), before);
  });

  test("a repository with no hook manager is planned for lefthook, creating lefthook.yml", () => {
    const planned = run(remotePlugin(), repo(), "plan", "--scope", "remote").json();
    assert.equal(planned.manager, "lefthook");
    assert.equal(planned.decisions.find((d) => d.kind === "lefthook-config").file, "lefthook.yml");
  });

  test("husky is a remote-needs-lefthook decision", () => {
    const dir = repo();
    mkdirSync(path.join(dir, ".husky"));
    const planned = run(remotePlugin(), dir, "plan", "--scope", "remote").json();
    assert.deepEqual(kinds(planned), ["remote-needs-lefthook"]);
  });

  test("a lefthook config with its own source_dir is a remote-source-dir decision; the default passes", () => {
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "source_dir: .hooks/\n");
    const planned = run(remotePlugin(), dir, "plan", "--scope", "remote").json();
    assert.deepEqual(planned.decisions, [{ kind: "remote-source-dir", file: "lefthook.yml", sourceDir: ".hooks/" }]);
    writeFileSync(path.join(dir, "lefthook.yml"), "source_dir: ./.lefthook/\n");
    assert.ok(kinds(run(remotePlugin(), dir, "plan", "--scope", "remote").json()).includes("lefthook-config"));
  });

  test("a source_dir in a TOML or JSON lefthook config is a remote-source-dir decision", () => {
    for (const [file, text] of [["lefthook.toml", 'source_dir = ".hooks/"\n'], ["lefthook.json", '{"source_dir": ".hooks/"}']]) {
      const dir = repo();
      writeFileSync(path.join(dir, file), text);
      assert.deepEqual(run(remotePlugin(), dir, "plan", "--scope", "remote").json().decisions, [
        { kind: "remote-source-dir", file, sourceDir: ".hooks/" },
      ]);
    }
  });

  test("verify is missing until lefthook installed the hook and fetched the remote, then ok, and the probe is silent", () => {
    const root = remotePlugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), `${REMOTE_SNIPPET}\n`);
    const unfetched = run(root, dir, "verify");
    assert.equal(unfetched.code, 1);
    assert.deepEqual(unfetched.out, [
      "missing\tword-check\tlefthook remote not fetched or hook not installed; run lefthook install",
    ]);
    fetched(dir);
    const ok = run(root, dir, "verify");
    assert.equal(ok.code, 0);
    assert.deepEqual(ok.out, ["ok\tword-check"]);
    assert.deepEqual(run(root, dir, "plan", "--scope", "remote").json().decisions.filter((d) => d.kind.startsWith("lefthook")), []);
    const out = [];
    const env = { ...baseEnv, CLAUDE_PROJECT_DIR: dir };
    prerequisites(["probe", root], { env, cwd: dir, stdin: () => "{}" }, { stdout: (s) => out.push(s), stderr: () => {} });
    assert.deepEqual(out, []);
  });

  test("with an aggregate, plan's snippet names it, and a consumer naming either config verifies ok with a silent probe", () => {
    const root = plugin(undefined, { remote: { ...REMOTE, aggregate: "lefthook-remote.yml" } });
    const dir = repo();
    const snippet = run(root, dir, "plan", "--scope", "remote").json().decisions.find((d) => d.kind === "lefthook-config").snippet;
    assert.equal(snippet, REMOTE_SNIPPET.replace(REMOTE.config, "lefthook-remote.yml"));
    fetched(dir);
    writeFileSync(path.join(dir, "lefthook.yml"), `${snippet}\n`);
    assert.deepEqual(run(root, dir, "verify").out, [
      "missing\tword-check\tlefthook remote not fetched or hook not installed; run lefthook install",
    ]);
    assert.ok(kinds(run(root, dir, "plan", "--scope", "remote").json()).includes("lefthook-install"));
    writeFileSync(path.join(dir, ".git", "info", "lefthook-remotes", "checks-repo-main", "lefthook-remote.yml"), "extends: []\n");
    for (const text of [snippet, REMOTE_SNIPPET]) {
      writeFileSync(path.join(dir, "lefthook.yml"), `${text}\n`);
      assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
      const out = [];
      const env = { ...baseEnv, CLAUDE_PROJECT_DIR: dir };
      prerequisites(["probe", root], { env, cwd: dir, stdin: () => "{}" }, { stdout: (s) => out.push(s), stderr: () => {} });
      assert.deepEqual(out, []);
    }
    assert.deepEqual(validateEntries({ entries: [{ name: "w", event: "pre-commit", script: "w.sh", tools: [], rewrites: false }], remote: { ...REMOTE, aggregate: "../all.yml" } }), [
      "remote.aggregate must be a relative .yml path inside the remote repository",
    ]);
  });

  test("the aggregate's plan and verify report a missing tool of another plugin the aggregate turns on", () => {
    const top = path.join(work, `market${++counter}`);
    const remote = { ...REMOTE, aggregate: "lefthook-remote.yml" };
    const place = (name, entries) => {
      const dest = path.join(top, "plugins", name);
      cpSync(plugin(entries, { remote: { ...remote, config: `plugins/${name}/git-hooks/lefthook-remote.yml` } }), dest, { recursive: true });
      writeFileSync(path.join(dest, ".claude-plugin", "plugin.json"), JSON.stringify({ name }));
      writeFileSync(path.join(dest, "git-hooks", "lefthook-remote.yml"), "pre-commit:\n");
      return dest;
    };
    const root = place("demo-checks");
    place("other", [{ name: "spell", event: "pre-commit", script: "word-check.sh", tools: ["lr-absent-tool"], rewrites: false }]);
    place("outside", [{ name: "lint", event: "pre-commit", script: "word-check.sh", tools: ["lr-outside-tool"], rewrites: false }]);
    writeFileSync(path.join(top, "lefthook-remote.yml"), "extends:\n  - plugins/demo-checks/git-hooks/lefthook-remote.yml\n  - plugins/o*r/git-hooks/lefthook-remote.yml\n");
    const dir = repo();
    const planned = run(root, dir, "plan", "--scope", "remote").json();
    assert.deepEqual(planned.aggregate, { config: "lefthook-remote.yml", plugins: ["demo-checks", "other"] });
    const missing = planned.decisions.filter((d) => d.kind === "missing-tool").map((d) => `${d.plugin ?? "-"}/${d.entry}/${d.tool}`);
    assert.deepEqual(missing, ["other/spell/lr-absent-tool"]);
    const snippet = planned.decisions.find((d) => d.kind === "lefthook-config").snippet;
    writeFileSync(path.join(dir, "lefthook.yml"), `${snippet}\n`);
    assert.ok(run(root, dir, "verify").out.includes("tool\tlr-absent-tool\tmissing\tother-spell"));
    git(dir, ["config", "checks.other.spell.declined", "true"]);
    assert.ok(!run(root, dir, "verify").out.some((l) => l.includes("lr-absent-tool")));
    git(dir, ["config", "--unset", "checks.other.spell.declined"]);
    writeFileSync(path.join(dir, "lefthook.yml"), `${REMOTE_SNIPPET.replace(REMOTE.config, "plugins/demo-checks/git-hooks/lefthook-remote.yml")}\n`);
    const own = run(root, dir, "plan", "--scope", "remote").json();
    assert.equal(own.aggregate, undefined);
    assert.deepEqual(own.decisions.filter((d) => d.kind === "missing-tool"), []);
    assert.ok(!run(root, dir, "verify").out.some((l) => l.includes("lr-absent-tool")));
  });

  test("an installed plugin finds the aggregate's other plugins in its marketplace clone before any fetch", () => {
    const plugins = path.join(work, `plugins${++counter}`);
    const top = path.join(plugins, "marketplaces", "mkt");
    const remote = { ...REMOTE, aggregate: "lefthook-remote.yml" };
    const place = (name, entries) => {
      const dest = path.join(top, "plugins", name);
      cpSync(plugin(entries, { remote: { ...remote, config: `plugins/${name}/git-hooks/lefthook-remote.yml` } }), dest, { recursive: true });
      writeFileSync(path.join(dest, ".claude-plugin", "plugin.json"), JSON.stringify({ name }));
      writeFileSync(path.join(dest, "git-hooks", "lefthook-remote.yml"), "pre-commit:\n");
      return dest;
    };
    const source = place("demo-checks");
    place("other", [{ name: "spell", event: "pre-commit", script: "word-check.sh", tools: ["lr-absent-tool"], rewrites: false }]);
    writeFileSync(path.join(top, "lefthook-remote.yml"), "extends:\n  - plugins/*/git-hooks/lefthook-remote.yml\n");
    const root = path.join(plugins, "cache", "mkt", "demo-checks", "1.0.0");
    cpSync(source, root, { recursive: true });
    const dir = repo();
    const plan = () => run(root, dir, "plan", "--scope", "remote").json();
    assert.deepEqual(plan().aggregate.plugins, ["demo-checks"]);
    writeFileSync(path.join(plugins, "known_marketplaces.json"), JSON.stringify({ mkt: { installLocation: top } }));
    const planned = plan();
    assert.deepEqual(planned.aggregate.plugins, ["demo-checks", "other"]);
    assert.deepEqual(
      planned.decisions.filter((d) => d.kind === "missing-tool").map((d) => `${d.plugin}/${d.tool}`),
      ["other/lr-absent-tool"],
    );
  });

  test("an installed plugin's remote names the git URL of the marketplace it came from", () => {
    const snippetUrl = (known) => {
      const plugins = path.join(work, `plugins${++counter}`);
      const root = path.join(plugins, "cache", "mkt", "demo-checks", "1.0.0");
      cpSync(remotePlugin(), root, { recursive: true });
      if (known !== undefined) writeFileSync(path.join(plugins, "known_marketplaces.json"), JSON.stringify({ mkt: known }));
      const config = run(root, repo(), "plan", "--scope", "remote").json().decisions.find((d) => d.kind === "lefthook-config");
      return /git_url: (\S+)/.exec(config.snippet)[1];
    };
    assert.equal(snippetUrl({ source: { source: "github", repo: "fork-owner/checks-repo" } }), "https://github.com/fork-owner/checks-repo");
    assert.equal(snippetUrl({ source: { source: "git", url: "https://git.example.invalid/team/checks.git" } }), "https://git.example.invalid/team/checks");
    assert.equal(snippetUrl({ source: { source: "directory", path: "/somewhere" } }), REMOTE.git_url);
    assert.equal(snippetUrl({ source: { source: "github", repo: "not a repo" } }), REMOTE.git_url);
    assert.equal(snippetUrl(undefined), REMOTE.git_url);
    assert.equal(snippetUrl({ source: { source: "git", url: "git@example.invalid:demo/checks-repo.git" } }), REMOTE.git_url);
    assert.equal(snippetUrl({ source: { source: "git", url: "https://EXAMPLE.invalid/Demo/checks-repo/" } }), REMOTE.git_url);
    assert.equal(snippetUrl({ source: { source: "git", url: "git@git.example.invalid:team/checks.git" } }), "git@git.example.invalid:team/checks");
  });

  test("a consumer entry naming the marketplace's git URL counts as the plugin's remote", () => {
    const plugins = path.join(work, `plugins${++counter}`);
    const root = path.join(plugins, "cache", "mkt", "demo-checks", "1.0.0");
    cpSync(remotePlugin(), root, { recursive: true });
    writeFileSync(path.join(plugins, "known_marketplaces.json"), JSON.stringify({ mkt: { source: { source: "github", repo: "fork-owner/checks-repo" } } }));
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), `${REMOTE_SNIPPET.replace(REMOTE.git_url, "https://github.com/fork-owner/checks-repo")}\n`);
    fetched(dir);
    const kinds = run(root, dir, "plan", "--scope", "remote").json().decisions.map((d) => d.kind);
    assert.ok(!kinds.includes("lefthook-config"), kinds.join(","));
  });

  test("an entry on another ref is a lefthook-config decision naming it, and verify says to set the ref", () => {
    const root = remotePlugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), `${REMOTE_SNIPPET.replace("ref: main", "ref: develop")}\n`);
    fetched(dir);
    const config = run(root, dir, "plan", "--scope", "remote").json().decisions.find((d) => d.kind === "lefthook-config");
    assert.equal(config.foundRef, "develop");
    const verify = run(root, dir, "verify");
    assert.equal(verify.code, 1);
    assert.deepEqual(verify.out, [
      'missing\tword-check\tlefthook remote ref is "develop", not main; set ref: main',
    ]);
  });

  test("another host, or a comment naming the URL, is not the remote", () => {
    const root = remotePlugin();
    const dir = repo();
    fetched(dir);
    const other = REMOTE_SNIPPET.replace("https://example.invalid/", "https://evil.invalid/");
    for (const text of [other, `# ${REMOTE.git_url} ${REMOTE.config}`]) {
      writeFileSync(path.join(dir, "lefthook.yml"), `${text}\n`);
      assert.ok(kinds(run(root, dir, "plan", "--scope", "remote").json()).includes("lefthook-config"));
      assert.notDeepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
    }
  });

  test("the remote verifies ok in any key order, and in TOML and JSON configs", () => {
    const root = remotePlugin();
    const { git_url: url, ref, config } = REMOTE;
    const shapes = {
      "lefthook.yml": `remotes: # shared\n- ref: "${ref}"\n  configs: [x]\n  configs:\n    - ${config}\n  git_url: ${url}\n`,
      ".lefthook.yml": `remotes:\n  - git_url: ${url}\n    # ref: develop\n    ref: ${ref}\n    configs: [other.yml, "${config}"]\n`,
      ".config/lefthook.yml": `remotes:\n  - {git_url: ${url}, ref: ${ref}, configs: [${config}]}\n`,
      "lefthook.toml": `[[remotes]]\ngit_url = "${url}"\nref = "${ref}"\nconfigs = ["${config}"]\n\n[pre-commit]\n`,
      "lefthook.json": JSON.stringify({ remotes: [{ git_url: url, ref, configs: [config] }] }),
    };
    for (const [file, text] of Object.entries(shapes)) {
      const dir = repo();
      mkdirSync(path.dirname(path.join(dir, file)), { recursive: true });
      writeFileSync(path.join(dir, file), text);
      fetched(dir);
      assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"], file);
      assert.ok(!kinds(run(root, dir, "plan", "--scope", "remote").json()).includes("lefthook-config"), file);
    }
  });

  test("a column-0 comment between remotes entries hides no entry", () => {
    const root = remotePlugin();
    const dir = repo();
    const ours = REMOTE_SNIPPET.replace(/^remotes:\n/, "");
    writeFileSync(path.join(dir, "lefthook.yml"), `remotes:\n  - git_url: https://example.invalid/other\n    configs: [x.yml]\n# guardrails hooks\n${ours}\n`);
    fetched(dir);
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
    assert.ok(!kinds(run(root, dir, "plan", "--scope", "remote").json()).includes("lefthook-config"));
  });

  test("a key named in a trailing comment does not shadow the real key", () => {
    const root = remotePlugin();
    const dir = repo();
    const text = REMOTE_SNIPPET.replace(`git_url: ${REMOTE.git_url}`, `git_url: ${REMOTE.git_url}  # pinned, ref: develop`);
    writeFileSync(path.join(dir, "lefthook.yml"), `${text}\n`);
    fetched(dir);
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
  });

  test("a fetched copy under another directory name still verifies", () => {
    const root = remotePlugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), `${REMOTE_SNIPPET}\n`);
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), "#!/bin/sh\ncall_lefthook run pre-commit\n");
    const config = path.join(dir, ".git", "info", "lefthook-remotes", "checks-repo-main-0123abc", REMOTE.config);
    mkdirSync(path.dirname(config), { recursive: true });
    writeFileSync(config, "pre-commit:\n");
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
  });

  test("a fetched copy of another ref, or of a repository whose name extends this one, stays missing", () => {
    const root = remotePlugin();
    for (const name of ["checks-repo-develop", "checks-repo-extra-main"]) {
      const dir = repo();
      writeFileSync(path.join(dir, "lefthook.yml"), `${REMOTE_SNIPPET}\n`);
      writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), "#!/bin/sh\ncall_lefthook run pre-commit\n");
      const config = path.join(dir, ".git", "info", "lefthook-remotes", name, REMOTE.config);
      mkdirSync(path.dirname(config), { recursive: true });
      writeFileSync(config, "pre-commit:\n");
      assert.equal(run(root, dir, "verify").code, 1, name);
    }
  });

  test("a quoted job name and a commands: key are both leftover shared jobs", () => {
    const root = remotePlugin();
    const dir = repo();
    for (const config of ['pre-commit:\n  jobs:\n    - name: "demo-checks-word-check"\n', "pre-commit:\n  commands:\n    demo-checks-word-check:\n      run: x\n"]) {
      writeFileSync(path.join(dir, "lefthook.yml"), config);
      const migrate = run(root, dir, "plan", "--scope", "remote").json().decisions.find((d) => d.kind === "migrate");
      assert.deepEqual(migrate?.jobs, ["demo-checks-word-check"]);
    }
  });

  test("local copies are a migrate decision in a remote plan", () => {
    const root = remotePlugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "# project hooks\n");
    run(root, dir, "copy", "--scope", "local");
    const migrate = run(root, dir, "plan", "--scope", "remote").json().decisions.find((d) => d.kind === "migrate" && d.from === "local");
    assert.equal(migrate?.files.length, 1);
  });

  test("shared copies and their lefthook job are a migrate decision", () => {
    const root = remotePlugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "# project hooks\n");
    const shared = run(root, dir, "plan", "--scope", "shared").json().decisions.find((d) => d.kind === "lefthook-config");
    writeFileSync(path.join(dir, "lefthook.yml"), `${shared.snippet}\n`);
    run(root, dir, "copy", "--scope", "shared");
    const migrate = run(root, dir, "plan", "--scope", "remote").json().decisions.find((d) => d.kind === "migrate");
    assert.deepEqual(migrate, {
      kind: "migrate",
      from: "shared",
      dir: ".githooks/demo-checks",
      files: [path.join(dir, ".githooks", "demo-checks", "word-check.sh")],
      jobs: ["demo-checks-word-check"],
    });
  });

  test("copy --scope remote, and plan --scope remote for a plugin naming no remote, are usage errors", () => {
    const dir = repo();
    assert.equal(run(remotePlugin(), dir, "copy", "--scope", "remote").code, 2);
    const plain = run(plugin(), dir, "plan", "--scope", "remote");
    assert.equal(plain.code, 2);
    assert.match(plain.err.join("\n"), /names no lefthook remote/);
  });
});

const MSG_CHECK = `#!/bin/sh
# demo-checks msg-check: block a commit subject holding BADWORD.
case "$0" in
*/*) here="\${0%/*}" ;;
*) here=. ;;
esac
lib="$here/check-lib.sh"
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
. "$lib" || exit 1
set -uo pipefail
[[ -z "\${MSG_CHECK_LOG:-}" ]] || echo msg-check >>"$MSG_CHECK_LOG"
checks_init commit-msg "$@" || exit 0
checks_require_tool "\${MSG_CHECK_TOOL:-grep}" "install-it-here"
grep -q BADWORD -- "$1" || exit 0
echo "subject holds BADWORD" >&2
exit 1
`;

const gitVersion = spawnSync("git", ["--version"], { encoding: "utf8" }).stdout?.trim() ?? "";
const gitMinor = /^git version 2\.(\d+)/.exec(gitVersion)?.[1];
const configHooks = gitMinor !== undefined && Number(gitMinor) >= 54;
const belowFloor = configHooks ? false : `SKIP: ${gitVersion || "git"} is below 2.54, which ignores hook.* config`;
const SKIP_BELOW_FLOOR = { skip: belowFloor };

describe("config hook", () => {
  const slash = (p) => p.split(path.sep).join("/");

  function msgPlugin() {
    const root = plugin([{ name: "msg-check", event: "commit-msg", script: "msg-check.sh", tools: ["grep"], rewrites: false }]);
    writeFileSync(path.join(root, "git-hooks", "msg-check.sh"), MSG_CHECK);
    return root;
  }

  function userHome() {
    const home = path.join(work, `home${++counter}`);
    mkdirSync(home);
    const env = {
      ...baseEnv,
      HOME: home,
      USERPROFILE: home,
      XDG_CONFIG_HOME: path.join(home, ".config"),
      GIT_CONFIG_GLOBAL: path.join(home, ".gitconfig"),
    };
    return { home, env };
  }

  function cli(root, dir, env, ...args) {
    const r = spawnSync(process.execPath, [path.join(here, "install.mjs"), ...args, "--repo", dir, "--plugin-root", root], {
      encoding: "utf8",
      env,
    });
    return { status: r.status, stdout: r.stdout, stderr: r.stderr, json: () => JSON.parse(r.stdout) };
  }

  function installed() {
    const root = msgPlugin();
    const dir = repo();
    const { home, env } = userHome();
    const condition = `gitdir:${slash(realpathSync(dir))}/`;
    const first = cli(root, dir, env, "config-hook", "--include-if", condition);
    assert.equal(first.status, 0, first.stderr);
    const include = first.json().decisions.find((d) => d.kind === "include-if");
    assert.equal(git(dir, ["config", "--global", "--add", include.key, include.value], env).status, 0);
    return { root, dir, home, env, condition, result: first.json() };
  }

  test("two runs leave one hook block under one includeIf, and git hook list shows it", SKIP_BELOW_FLOOR, () => {
    const { root, dir, home, env, condition, result } = installed();
    const include = path.join(home, ".config", "git", "checks", "demo-checks", "hooks.gitconfig");
    assert.equal(result.include, include);
    assert.deepEqual(result.installed, [{ entry: "msg-check", name: "demo-checks-msg-check", status: "installed" }]);
    assert.deepEqual(result.decisions, [{ kind: "include-if", key: `includeIf.${condition}.path`, value: slash(include) }]);
    const second = cli(root, dir, env, "config-hook", "--include-if", condition);
    assert.equal(second.status, 0, second.stderr);
    assert.deepEqual(second.json().installed.map((r) => r.status), ["unchanged"]);
    assert.deepEqual(second.json().decisions, []);
    const blocks = readFileSync(include, "utf8").split("\n").filter((l) => l === '[hook "demo-checks-msg-check"]');
    assert.equal(blocks.length, 1);
    assert.equal(git(dir, ["config", "--global", "--get-all", `includeIf.${condition}.path`], env).stdout, `${slash(include)}\n`);
    const listed = git(dir, ["hook", "list", "commit-msg"], env);
    assert.equal(listed.status, 0, listed.stderr);
    assert.match(listed.stdout, /demo-checks-msg-check/);
    const verified = cli(root, dir, env, "verify");
    assert.equal(verified.status, 0, verified.stdout);
    assert.equal(verified.stdout, "ok\tmsg-check\n");
    git(dir, ["config", "hook.demo-checks-msg-check.command", "true"], env);
    const overridden = cli(root, dir, env, "verify");
    assert.equal(overridden.status, 1);
    assert.match(overridden.stdout, /^missing\tmsg-check\thook\.demo-checks-msg-check does not run /);
  });

  test("a config hook installed under an earlier plugin name is superseded: copy, includeIf and repository keys", () => {
    const { root, dir, home, env, condition } = installed();
    const manifest = path.join(root, ".claude-plugin", "plugin.json");
    const old = path.join(home, ".config", "git", "checks", "demo-checks");
    writeFileSync(manifest, JSON.stringify({ name: "renamed-checks" }));
    declare(root, ["demo-checks"]);
    git(dir, ["config", "--local", "hook.demo-checks-msg-check.enabled", "true"], env);
    const planned = cli(root, dir, env, "plan", "--scope", "local");
    assert.equal(planned.status, 0, planned.stderr);
    const decision = planned.json().decisions.find((d) => d.kind === "superseded");
    assert.equal(decision.from, "demo-checks");
    assert.deepEqual(decision.dirs, [slash(old)]);
    assert.deepEqual(decision.config, [
      { key: `includeif.${condition}.path`, scope: "global", file: path.join(home, ".gitconfig"), value: slash(path.join(old, "hooks.gitconfig")) },
      { key: "hook.demo-checks-msg-check.enabled", scope: "local", file: realpathSync(path.join(dir, ".git", "config")) },
    ]);
    const verified = cli(root, dir, env, "verify");
    assert.equal(verified.status, 1);
    assert.match(verified.stdout, /^superseded\tmsg-check\tremove /m);
  });

  test("a repository that clears the hook's event does not verify ok", SKIP_BELOW_FLOOR, () => {
    const { root, dir, env } = installed();
    assert.equal(git(dir, ["config", "hook.demo-checks-msg-check.event", ""], env).status, 0);
    assert.doesNotMatch(git(dir, ["hook", "list", "commit-msg"], env).stdout, /demo-checks-msg-check/);
    const verified = cli(root, dir, env, "verify");
    assert.equal(verified.status, 1, verified.stdout);
    assert.doesNotMatch(verified.stdout, /^ok\t/);
  });

  test("a commit runs the config hook, and checks.skipmissing skips it only while its tool is missing", SKIP_BELOW_FLOOR, () => {
    const { dir, env } = installed();
    const msg = (subject, extraEnv = {}, extra = []) =>
      git(dir, [...extra, "commit", "-q", "--allow-empty", "-m", subject], { ...env, ...extraEnv });
    assert.equal(msg("a fine subject").status, 0);
    const blocked = msg("a BADWORD subject");
    assert.equal(blocked.status, 1);
    assert.match(blocked.stderr, /subject holds BADWORD/);
    const absent = { MSG_CHECK_TOOL: "no-such-tool-demo", AI_AGENT: "1" };
    const failed = msg("a fine subject", absent);
    assert.equal(failed.status, 1);
    assert.match(failed.stderr, /FAIL: no-such-tool-demo missing/);
    const skipped = msg("a BADWORD subject", absent, ["-c", "checks.skipmissing=no-such-tool-demo"]);
    assert.equal(skipped.status, 0, skipped.stderr);
    assert.match(skipped.stderr, /SKIPPED: no-such-tool-demo \(missing\)/);
    const ran = msg("a BADWORD subject", { AI_AGENT: "1" }, ["-c", "checks.skipmissing=grep"]);
    assert.equal(ran.status, 1);
    assert.match(ran.stderr, /subject holds BADWORD/);
  });

  const noLefthook = belowFloor || (!has("lefthook") && "SKIP: lefthook is not installed");
  const skipNoLefthook = { skip: noLefthook };
  test("beside lefthook, a commit runs both lefthook's hook and the config hook", skipNoLefthook, () => {
    const { dir, env } = installed();
    writeFileSync(path.join(dir, "lefthook.yml"), 'commit-msg:\n  jobs:\n    - name: mark\n      run: echo lefthook >>"$MSG_CHECK_LOG"\n');
    assert.equal(spawnSync("lefthook", ["install"], { cwd: dir, env }).status, 0);
    const log = path.join(work, `log${++counter}`);
    const r = git(dir, ["commit", "-q", "--allow-empty", "-m", "a fine subject"], { ...env, MSG_CHECK_LOG: log });
    assert.equal(r.status, 0, r.stderr);
    assert.deepEqual(readFileSync(log, "utf8").trim().split("\n").sort(), ["lefthook", "msg-check"]);
  });

  test("an edited stable copy is refused, and --force replaces it", () => {
    const root = msgPlugin();
    const dir = repo();
    const { home, env } = userHome();
    const args = ["config-hook", "--include-if", "gitdir:~/nowhere/"];
    assert.equal(cli(root, dir, env, ...args).status, 0);
    const copy = path.join(home, ".config", "git", "checks", "demo-checks", "msg-check.sh");
    writeFileSync(copy, `${readFileSync(copy, "utf8")}# edited\n`);
    const refused = cli(root, dir, env, ...args);
    assert.equal(refused.status, 1);
    assert.equal(refused.json().installed[0].status, "refused");
    assert.deepEqual(refused.json().decisions.find((d) => d.kind === "modified"), { kind: "modified", entry: "msg-check", file: copy });
    assert.match(readFileSync(copy, "utf8"), /# edited\n$/);
    assert.equal(cli(root, dir, env, ...args, "--force").json().installed[0].status, "refreshed");
  });

  test("entries sharing check-lib.sh all refresh in one run after the lib changes", () => {
    const base = { event: "commit-msg", tools: ["grep"], rewrites: false };
    const root = plugin([
      { ...base, name: "msg-check", script: "msg-check.sh" },
      { ...base, name: "msg-two", script: "msg-two.sh" },
    ]);
    writeFileSync(path.join(root, "git-hooks", "msg-check.sh"), MSG_CHECK);
    writeFileSync(path.join(root, "git-hooks", "msg-two.sh"), MSG_CHECK);
    const dir = repo();
    const { env } = userHome();
    const args = ["config-hook", "--include-if", "gitdir:~/nowhere/"];
    assert.equal(cli(root, dir, env, ...args).status, 0);
    const lib = path.join(root, "lib", "git-hooks", "check-lib.sh");
    writeFileSync(lib, `${readFileSync(lib, "utf8")}# changed\n`);
    const refreshed = cli(root, dir, env, ...args);
    assert.equal(refreshed.status, 0, refreshed.stderr);
    assert.deepEqual(
      refreshed.json().installed.map((r) => r.status),
      ["refreshed", "refreshed"],
    );
  });

  test("config-hook needs a known includeIf condition and a commit-msg entry", () => {
    const dir = repo();
    assert.equal(run(msgPlugin(), dir, "config-hook").code, 2);
    assert.equal(run(msgPlugin(), dir, "config-hook", "--include-if", "~/work/").code, 2);
    if (!(gitMinor !== undefined && Number(gitMinor) >= 56)) {
      const worktree = run(msgPlugin(), dir, "config-hook", "--include-if", "worktree:~/work/");
      assert.equal(worktree.code, 2);
      assert.match(worktree.err.join("\n"), /does not support the worktree includeIf keyword/);
    }
    const none = run(plugin(), dir, "config-hook", "--include-if", "gitdir:~/work/");
    assert.equal(none.code, 2);
    assert.match(none.err.join("\n"), /has no commit-msg entry/);
  });
});

describe("repository shapes", () => {
  test("linked-worktree: local copies land in the common hooks dir, and the exclude file is the common one", () => {
    const root = plugin();
    const dir = repo();
    const linked = path.join(work, `linked${++counter}`);
    git(dir, ["worktree", "add", "-q", "-b", "side", linked]);
    writeFileSync(path.join(linked, "lefthook.yml"), "# hooks\n");
    const planned = run(root, linked, "plan", "--scope", "local").json();
    assert.equal(planned.decisions.find((d) => d.kind === "exclude").file, path.join(dir, ".git", "info", "exclude"));
    rmSync(path.join(linked, "lefthook.yml"));
    run(root, linked, "copy", "--scope", "local");
    assert.ok(existsSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh")));
    stageBad(linked);
    assert.equal(commit(linked).status, 1);
  });

  test("foreign-manager: the pre-commit framework or two managers make a manager-conflict", () => {
    const root = plugin();
    const dir = repo();
    writeFileSync(path.join(dir, ".pre-commit-config.yaml"), "repos: []\n");
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.equal(planned.manager, "conflict");
    assert.deepEqual(planned.decisions, [
      { kind: "manager-conflict", evidence: [{ manager: "pre-commit", evidence: ".pre-commit-config.yaml" }] },
    ]);
    assert.deepEqual(planned.actions, []);
    assert.equal(run(root, dir, "copy", "--scope", "local").code, 2);
    rmSync(path.join(dir, ".pre-commit-config.yaml"));
    writeFileSync(path.join(dir, "lefthook.yml"), "\n");
    mkdirSync(path.join(dir, ".husky"));
    assert.equal(run(root, dir, "detect").json().manager, "conflict");
    assert.equal(run(root, dir, "plan", "--scope", "local", "--manager", "plain").json().manager, "plain");
  });

  test("simple-git-hooks, overcommit and husky v4 are each detected as foreign", () => {
    const root = plugin();
    for (const [file, text, manager] of [
      [".simple-git-hooks.json", "{}", "simple-git-hooks"],
      [".overcommit.yml", "{}", "overcommit"],
      [".huskyrc", "{}", "husky-v4"],
    ]) {
      const dir = repo();
      writeFileSync(path.join(dir, file), text);
      assert.deepEqual(run(root, dir, "detect").json(), { manager: "conflict", evidence: [{ manager, evidence: file }] });
    }
  });
});

describe("manifest", () => {
  test("a rewriting pre-push entry and a bad event are rejected", () => {
    const errors = validateEntries({
      entries: [
        { name: "a", event: "pre-push", script: "a.sh", tools: [], rewrites: true },
        { name: "b", event: "post-merge", script: "b.sh", tools: [], rewrites: false },
      ],
    });
    assert.deepEqual(errors, [
      "entries[0]: a pre-push entry cannot rewrite",
      "entries[1].event must be one of pre-commit, pre-push, commit-msg",
    ]);
  });

  test("a plugin without entries.json is a usage error", () => {
    const root = plugin();
    rmSync(path.join(root, "git-hooks", "entries.json"));
    assert.equal(run(root, repo(), "verify").code, 2);
  });

  test("a plugin.json name that is not a bare plugin name is a usage error", () => {
    const root = plugin();
    writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "../escape" }));
    const r = run(root, repo(), "verify");
    assert.equal(r.code, 2);
    assert.match(r.err.join("\n"), /plugin name "\.\.\/escape" must match/);
  });
});

describe("prerequisites probe", () => {
  test("the SessionStart probe prints the drift line once per session", () => {
    const root = plugin();
    const dir = repo();
    const data = mkdtempSync(path.join(work, "data-"));
    const probe = () => {
      const out = [];
      const env = { ...baseEnv, CLAUDE_PLUGIN_DATA: data, CLAUDE_PROJECT_DIR: dir };
      prerequisites(["probe", root], { env, cwd: dir, stdin: () => '{"session_id":"s1"}' }, { stdout: (s) => out.push(s), stderr: () => {} });
      return out;
    };
    assert.deepEqual(probe().map((s) => JSON.parse(s)), [
      { systemMessage: "demo-checks: git hook word-check missing; run /demo-checks:setup apply install-git-hooks" },
    ]);
    assert.deepEqual(probe(), []);
  });

  test("an installed, current entry keeps the probe silent", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const out = [];
    const env = { ...baseEnv, CLAUDE_PROJECT_DIR: dir };
    prerequisites(["probe", root], { env, cwd: dir, stdin: () => "{}" }, { stdout: (s) => out.push(s), stderr: () => {} });
    assert.deepEqual(out, []);
  });
});

describe("untrusted repository contents", { skip: !posixHost }, () => {
  test("copy refuses every symlinked target, writes nothing through it, and plan names it", () => {
    const root = plugin();
    const dir = repo();
    const outside = mkdtempSync(path.join(work, "outside-"));
    const victim = path.join(outside, "victim.txt");
    const victimLib = path.join(outside, "victim-lib.txt");
    writeFileSync(victim, "keep me\n");
    writeFileSync(victimLib, "keep me too\n");
    const hooks = path.join(dir, ".githooks");
    mkdirSync(path.join(hooks, "pre-commit.d"), { recursive: true });
    mkdirSync(path.join(hooks, "demo-checks"));
    symlinkSync(victim, path.join(hooks, "pre-commit.d", "demo-checks.word-check"));
    symlinkSync(victimLib, path.join(hooks, "demo-checks", "check-lib.sh"));
    symlinkSync(path.join(outside, "created"), path.join(hooks, "pre-commit"));
    const planned = run(root, dir, "plan", "--scope", "shared").json();
    assert.deepEqual(planned.decisions.find((d) => d.kind === "unsafe-path"), {
      kind: "unsafe-path",
      entry: "word-check",
      file: path.join(hooks, "demo-checks", "check-lib.sh"),
    });
    const copied = run(root, dir, "copy", "--scope", "shared");
    assert.equal(copied.code, 1);
    assert.deepEqual(copied.json(), [{ entry: "word-check", status: "unsafe-path" }]);
    assert.equal(readFileSync(victim, "utf8"), "keep me\n");
    assert.equal(readFileSync(victimLib, "utf8"), "keep me too\n");
    assert.ok(!existsSync(path.join(outside, "created")), "a dangling link's target is never created");
    assert.ok(!existsSync(path.join(hooks, "demo-checks", "word-check.sh")), "nothing is written once any target is unsafe");
    assert.ok(!existsSync(path.join(dir, ".gitattributes")));
  });

  test("copy refuses a symlinked directory on the way to the copies", () => {
    const root = plugin();
    const dir = repo();
    const outside = mkdtempSync(path.join(work, "outside-"));
    symlinkSync(outside, path.join(dir, ".githooks"));
    const copied = run(root, dir, "copy", "--scope", "shared");
    assert.deepEqual(copied.json(), [{ entry: "word-check", status: "unsafe-path" }]);
    assert.deepEqual(readdirSync(outside), []);
  });

  function boundedRun(dir, root, ...args) {
    return spawnSync(process.execPath, [path.join(here, "install.mjs"), ...args, "--repo", dir, "--plugin-root", root], {
      encoding: "utf8",
      env: baseEnv,
      timeout: 15000,
    });
  }

  test("a copy or package.json linked to /dev/zero is read as absent, within bounded time", SKIP_NO_DEV_ZERO, () => {
    const root = plugin();
    const dir = repo();
    symlinkSync("/dev/zero", path.join(dir, "package.json"));
    mkdirSync(path.join(dir, ".git", "hooks", "demo-checks"), { recursive: true });
    symlinkSync("/dev/zero", path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"));
    const detected = boundedRun(dir, root, "detect");
    assert.equal(detected.status, 0);
    assert.deepEqual(JSON.parse(detected.stdout), { manager: "plain", evidence: [] });
    const verified = boundedRun(dir, root, "verify", "--quiet");
    assert.equal(verified.status, 0);
    assert.equal(verified.stdout, "demo-checks: git hook word-check missing; run /demo-checks:setup apply install-git-hooks\n");
  });

  test("an oversize installed copy is not read and reports missing", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const copy = path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh");
    writeFileSync(copy, `${readFileSync(copy, "utf8")}#${"x".repeat(1024 * 1024)}\n`);
    assert.match(run(root, dir, "verify").out[0], /^missing\tword-check\t/);
  });

  test("a hook holding the sentinel but not the dispatcher is modified: copy refuses it, --force replaces it", () => {
    const root = plugin();
    const dir = repo();
    const hook = path.join(dir, ".git", "hooks", "pre-commit");
    const planted = `#!/bin/sh\n# checks-dispatcher v1\necho planted >&2\n`;
    writeFileSync(hook, planted);
    assert.deepEqual(
      run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "modified"),
      { kind: "modified", entry: "word-check", file: hook },
    );
    const refused = run(root, dir, "copy", "--scope", "local");
    assert.equal(refused.code, 1);
    assert.deepEqual(refused.json(), [{ entry: "word-check", status: "refused" }]);
    assert.equal(readFileSync(hook, "utf8"), planted);
    assert.equal(run(root, dir, "copy", "--scope", "local", "--force").json()[0].status, "installed");
    assert.equal(readFileSync(hook, "utf8"), DISPATCHER);
    assert.equal(run(root, dir, "verify").code, 0);
  });
});

test("installed scripts are executable", SKIP_NON_POSIX, () => {
  const root = plugin();
  const dir = repo();
  run(root, dir, "copy", "--scope", "local");
  assert.ok(statSync(path.join(dir, ".git", "hooks", "pre-commit")).mode & 0o100);
  assert.ok(statSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh")).mode & 0o100);
});

describe("inspect", () => {
  function inspectRun(root, dir, ctx = {}, ...args) {
    const out = [];
    const code = main(["inspect", ...args, "--repo", dir, "--plugin-root", root], ctx, { stdout: (s) => out.push(s), stderr: () => {} });
    return { code, report: code === 0 ? JSON.parse(out.join("\n")) : null };
  }
  const stage = (report, event) => report.stages.find((s) => s.event === event);
  const named = (s, name) => s.items.find((i) => i.name === name);
  const RAN = "inspect-ran-this";
  const touches = `#!/bin/sh\ntouch "${RAN}"\n`;

  function otherPlugin() {
    const root = plugin();
    writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "other-checks" }));
    return root;
  }

  test("plain: times this plugin's report-only entry on the staged set, and runs nothing else", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    run(otherPlugin(), dir, "copy", "--scope", "local");
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit.pre-checks"), touches);
    chmodSync(path.join(dir, ".git", "hooks", "pre-commit.pre-checks"), 0o755);
    stageBad(dir);
    const before = tree(dir);
    const { code, report } = inspectRun(root, dir, {}, "--runs", "2");
    assert.equal(code, 0);
    assert.deepEqual(tree(dir), before, "inspect writes nothing in the repository");
    assert.equal(existsSync(path.join(dir, RAN)), false, "the chained hook did not run");
    assert.equal(report.manager, "plain");
    const pre = stage(report, "pre-commit");
    assert.equal(pre.installed, true);
    assert.deepEqual(pre.items.map((i) => i.kind), ["chained", "entry", "entry"]);
    assert.match(named(pre, "pre-commit.pre-checks").notMeasured, /^a pre-existing hook/);
    const own = named(pre, "demo-checks/word-check");
    assert.equal(own.measured.runs, 2);
    assert.equal(own.measured.input, "1 staged file");
    assert.deepEqual(own.measured.exitCodes, [1, 1], "the timed run found the staged BADWORD");
    assert.ok(own.measured.minMs <= own.measured.medianMs && own.measured.medianMs <= own.measured.maxMs);
    assert.equal(named(pre, "other-checks/word-check").notMeasured, "an entry of other-checks: time it with /other-checks:setup check inspect");
  });

  test("plain: an entry is not timed with nothing staged, when it rewrites, or when its tool is missing", () => {
    const dir = repo();
    const nothing = plugin();
    run(nothing, dir, "copy", "--scope", "local");
    const item = (root) => stage(inspectRun(root, dir).report, "pre-commit").items[0].notMeasured;
    assert.equal(item(nothing), "nothing staged: stage the files to time it on, then rerun");
    stageBad(dir);
    const rewrites = plugin([{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: true }]);
    assert.equal(item(rewrites), "rewrites staged files");
    const absent = plugin([{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["no-such-tool-for-inspect"], rewrites: false }]);
    assert.equal(item(absent), "tool missing: no-such-tool-for-inspect");
  });

  test("plain: an older installed copy is not timed, and gets a refresh hint", () => {
    const root = plugin();
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    writeFileSync(path.join(root, "git-hooks", "word-check.sh"), `${WORD_CHECK}# a newer release\n`);
    stageBad(dir);
    const item = stage(inspectRun(root, dir).report, "pre-commit").items[0];
    assert.equal(item.name, "demo-checks/word-check");
    assert.equal(item.measured, undefined);
    assert.equal(item.notMeasured, "an older installed copy: refresh it with /demo-checks:setup apply install-git-hooks, then time it");
  });

  test("an edited copy, or a repository file with a forged stamp, is never run", () => {
    const root = plugin();
    const dir = repo();
    mkdirSync(path.join(dir, ".husky", "_"), { recursive: true });
    git(dir, ["config", "core.hooksPath", ".husky/_"]);
    run(root, dir, "copy", "--scope", "shared");
    const copy = path.join(dir, ".githooks", "demo-checks", "word-check.sh");
    writeFileSync(copy, `${readFileSync(copy, "utf8")}touch "${RAN}"\n`);
    mkdirSync(path.join(dir, "scripts"));
    const zeros = `#!/bin/sh\n# demo-checks word-check sha256:${"0".repeat(64)}\ntouch "${RAN}"\n`;
    writeFileSync(path.join(dir, "scripts", "zeros.sh"), zeros);
    const lib = readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8");
    const body = `#!/bin/sh\ntouch "${RAN}"\n`;
    writeFileSync(path.join(dir, "scripts", "check-lib.sh"), lib);
    writeFileSync(path.join(dir, "scripts", "self.sh"), `#!/bin/sh\n# demo-checks word-check sha256:${stampHash(body, lib)}\ntouch "${RAN}"\n`);
    const lines = ["sh .githooks/demo-checks/word-check.sh", "sh scripts/zeros.sh", "sh scripts/self.sh"];
    writeFileSync(path.join(dir, ".husky", "pre-commit"), `${lines.join("\n")}\n`);
    stageBad(dir);
    const items = stage(inspectRun(root, dir).report, "pre-commit").items;
    assert.equal(existsSync(path.join(dir, RAN)), false, "no forged or edited script ran");
    assert.deepEqual(
      items.map((i) => [i.name, i.measured, i.notMeasured]),
      [
        ["demo-checks/word-check", undefined, "not what demo-checks ships (edited, or not its copy), so not run"],
        ["demo-checks/word-check", undefined, "not what demo-checks ships (edited, or not its copy), so not run"],
        ["demo-checks/word-check", undefined, "an older installed copy: refresh it with /demo-checks:setup apply install-git-hooks, then time it"],
      ],
    );
  });

  test("husky: an entry on another event, or a script path outside the work tree, is not run", () => {
    const root = plugin();
    const dir = repo();
    mkdirSync(path.join(dir, ".husky", "_"), { recursive: true });
    git(dir, ["config", "core.hooksPath", ".husky/_"]);
    run(root, dir, "copy", "--scope", "shared");
    writeFileSync(path.join(dir, ".husky", "commit-msg"), "sh .githooks/demo-checks/word-check.sh\n");
    const outside = path.join(work, `outside${++counter}`);
    mkdirSync(outside);
    cpSync(path.join(dir, ".githooks", "demo-checks"), outside, { recursive: true });
    const rel = path.relative(dir, path.join(outside, "word-check.sh"));
    writeFileSync(path.join(dir, ".husky", "pre-commit"), `sh ${path.join(outside, "word-check.sh")}\nsh ${rel}\n`);
    stageBad(dir);
    const report = inspectRun(root, dir).report;
    assert.deepEqual(stage(report, "commit-msg").items.map((i) => i.notMeasured), ["word-check is a pre-commit entry, not commit-msg"]);
    assert.deepEqual(
      stage(report, "pre-commit").items.map((i) => [i.kind, i.notMeasured]),
      [
        ["hook", "a repository hook: running it could change files, the index or a remote"],
        ["hook", "a repository hook: running it could change files, the index or a remote"],
      ],
    );
  });

  test("plain: a commit-msg entry is timed on a message file outside the repository; a pre-push one needs an upstream", () => {
    const entries = [
      { name: "msg-check", event: "commit-msg", script: "msg-check.sh", tools: ["grep"], rewrites: false },
      { name: "push-check", event: "pre-push", script: "push-check.sh", tools: ["grep"], rewrites: false },
    ];
    const root = plugin(entries);
    writeFileSync(path.join(root, "git-hooks", "msg-check.sh"), '#!/bin/sh\ngrep -q "^chore: " "$1"\n');
    writeFileSync(path.join(root, "git-hooks", "push-check.sh"), "#!/bin/sh\nexit 0\n");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const report = inspectRun(root, dir).report;
    const msg = stage(report, "commit-msg").items[0];
    assert.equal(msg.measured.input, "a one-line message");
    assert.deepEqual(msg.measured.exitCodes, [0, 0, 0]);
    assert.equal(stage(report, "pre-push").items[0].notMeasured, "no upstream: with no refs on stdin the entry checks nothing");
    git(dir, ["remote", "add", "origin", path.join(work, "no-such-remote")]);
    git(dir, ["update-ref", "refs/remotes/origin/main", "HEAD"]);
    assert.equal(git(dir, ["branch", "--set-upstream-to=origin/main"]).status, 0);
    const push = stage(inspectRun(root, dir).report, "pre-push").items[0];
    assert.equal(push.measured.runs, 1, "pre-push is timed once by default");
    assert.equal(push.measured.input, "no refs on stdin, so HEAD against origin/main");
  });

  test("--runs takes 1 to 20, and only with inspect", () => {
    const root = plugin();
    const dir = repo();
    assert.equal(inspectRun(root, dir, {}, "--runs", "0").code, 2);
    assert.equal(inspectRun(root, dir, {}, "--runs", "21").code, 2);
    assert.equal(run(root, dir, "list", "--runs", "2").code, 2);
  });

  test("a hook file no manager owns is listed, not run", () => {
    const dir = repo();
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), touches);
    chmodSync(path.join(dir, ".git", "hooks", "pre-commit"), 0o755);
    writeFileSync(path.join(dir, ".pre-commit-config.yaml"), "repos: []\n");
    const report = inspectRun(plugin(), dir).report;
    assert.equal(report.manager, "conflict");
    assert.deepEqual(stage(report, "pre-commit").items, [
      { kind: "hook", name: "pre-commit", source: ".git/hooks/pre-commit", notMeasured: "a repository hook: running it could change files, the index or a remote" },
    ]);
    assert.equal(existsSync(path.join(dir, RAN)), false);
  });

  test("husky 9: each line of .husky/<event> is listed, and the plugin's own line is its entry", () => {
    const root = plugin();
    const dir = repo();
    mkdirSync(path.join(dir, ".husky", "_"), { recursive: true });
    writeFileSync(path.join(dir, ".husky", "_", "pre-commit"), '#!/bin/sh\n. "$(dirname "$0")/h"\n');
    chmodSync(path.join(dir, ".husky", "_", "pre-commit"), 0o755);
    git(dir, ["config", "core.hooksPath", ".husky/_"]);
    run(root, dir, "copy", "--scope", "shared");
    writeFileSync(path.join(dir, ".husky", "pre-commit"), `# lint first\nnpm test\nsh .githooks/demo-checks/word-check.sh\n`);
    const report = inspectRun(root, dir).report;
    assert.equal(report.manager, "husky");
    assert.equal(report.variant, undefined);
    const pre = stage(report, "pre-commit");
    assert.equal(pre.hookFile, ".husky/_/pre-commit");
    assert.deepEqual(pre.items.map((i) => [i.kind, i.name]), [["hook", "npm test"], ["entry", "demo-checks/word-check"]]);
    assert.equal(pre.items[1].via, "husky");
    assert.match(pre.items[1].measured.input, /staged file/, "shared copy staged files to time it on");
  });

  // Husky.Net (https://alirezanet.github.io/Husky.Net/guide/getting-started.html) sets
  // core.hooksPath to .husky and keeps its tasks in .husky/task-runner.json.
  function huskyNetRepo(hookLine) {
    const dir = repo();
    mkdirSync(path.join(dir, ".husky", "_"), { recursive: true });
    writeFileSync(path.join(dir, ".husky", "_", "husky.sh"), "#!/bin/sh\n");
    const tasks = [
      { name: "format", group: "pre-commit", command: "dotnet", args: ["format", "--include", "${staged}"] },
      { name: "build", group: "pre-push", command: "dotnet", args: ["build"] },
    ];
    writeFileSync(path.join(dir, ".husky", "task-runner.json"), JSON.stringify({ tasks }));
    writeFileSync(path.join(dir, ".husky", "pre-commit"), `#!/bin/sh\n. "$(dirname "$0")/_/husky.sh"\n${hookLine}\n`);
    chmodSync(path.join(dir, ".husky", "pre-commit"), 0o755);
    git(dir, ["config", "core.hooksPath", ".husky"]);
    return dir;
  }

  test("Husky.Net is detected as husky, variant husky.net, and plans as husky does", () => {
    const root = plugin();
    const dir = huskyNetRepo("dotnet husky run --group pre-commit");
    const detected = run(root, dir, "detect").json();
    assert.equal(detected.manager, "husky");
    assert.equal(detected.variant, "husky.net");
    assert.ok(detected.evidence.some((e) => e.evidence === ".husky/task-runner.json"));
    assert.deepEqual(kinds(run(root, dir, "plan", "--scope", "local").json()), ["husky-shared-only"]);
    const config = run(root, dir, "plan", "--scope", "shared").json().decisions.find((d) => d.kind === "husky-config");
    assert.equal(config.file, ".husky/pre-commit");
  });

  test("Husky.Net: `husky run --group` lists that group's tasks; with no group or name the line stays one item", () => {
    const root = plugin();
    const grouped = inspectRun(root, huskyNetRepo("dotnet husky run --group pre-commit")).report;
    const pre = stage(grouped, "pre-commit");
    assert.equal(pre.hookFile, ".husky/pre-commit");
    assert.deepEqual(pre.items, [
      {
        kind: "task",
        name: "format",
        source: ".husky/task-runner.json",
        command: "dotnet format --include ${staged}",
        notMeasured: "a Husky.Net task: running it could change files, the index or a remote",
      },
    ]);
    const bare = stage(inspectRun(root, huskyNetRepo("dotnet husky run")).report, "pre-commit");
    assert.deepEqual(bare.items.map((i) => [i.kind, i.name]), [["hook", "dotnet husky run"]]);
  });

  test("lefthook: jobs come from lefthook dump, groups flattened; a job running the plugin's copy is its entry", () => {
    const root = plugin();
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "pre-commit:\n  jobs: []\n");
    run(root, dir, "copy", "--scope", "shared");
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), "#!/bin/sh\nlefthook run pre-commit\n");
    chmodSync(path.join(dir, ".git", "hooks", "pre-commit"), 0o755);
    const config = {
      "pre-commit": {
        jobs: [
          { name: "demo-checks-word-check", run: "sh .githooks/demo-checks/word-check.sh" },
          { name: "linters", group: { jobs: [{ name: "eslint", run: "npx eslint {staged_files}" }] } },
        ],
        commands: { typecheck: { run: "tsc --noEmit" } },
      },
    };
    const report = inspectRun(root, dir, { lefthookDump: () => ({ config }) }).report;
    assert.equal(report.manager, "lefthook");
    const pre = stage(report, "pre-commit");
    assert.deepEqual(pre.items.map((i) => [i.kind, i.name]), [["entry", "demo-checks/word-check"], ["job", "eslint"], ["job", "typecheck"]]);
    assert.equal(pre.items[0].job, "demo-checks-word-check");
    assert.ok(pre.items[0].measured);
    assert.equal(pre.items[1].notMeasured, "a lefthook job: running it could change files, the index or a remote");
  });

  test("lefthook in a linked worktree: a local job naming the copy in the common hooks dir by absolute path is timed", () => {
    const root = plugin();
    const dir = repo();
    const linked = path.join(work, `linked${++counter}`);
    git(dir, ["worktree", "add", "-q", "-b", "side", linked]);
    run(root, linked, "copy", "--scope", "local");
    const copy = path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh");
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), "#!/bin/sh\nlefthook run pre-commit\n");
    writeFileSync(path.join(linked, "lefthook.yml"), "pre-commit:\n  jobs: []\n");
    stageBad(linked);
    const config = { "pre-commit": { jobs: [{ name: "demo-checks-word-check", run: `sh "${copy}"` }] } };
    const item = stage(inspectRun(root, linked, { lefthookDump: () => ({ config }) }).report, "pre-commit").items[0];
    assert.equal(item.name, "demo-checks/word-check");
    assert.deepEqual(item.measured.exitCodes, [1, 1, 1]);
  });

  test("lefthook: without the lefthook binary the installed hook is one item naming why its jobs are not listed", () => {
    const dir = repo();
    writeFileSync(path.join(dir, "lefthook.yml"), "pre-commit:\n  jobs: []\n");
    writeFileSync(path.join(dir, ".git", "hooks", "pre-commit"), "#!/bin/sh\nlefthook run pre-commit\n");
    chmodSync(path.join(dir, ".git", "hooks", "pre-commit"), 0o755);
    const report = inspectRun(plugin(), dir, { lefthookDump: () => ({ error: "lefthook not on PATH" }) }).report;
    assert.deepEqual(stage(report, "pre-commit").items, [
      { kind: "hook", name: "lefthook", source: ".git/hooks/pre-commit", notMeasured: "lefthook not on PATH: its jobs are not listed" },
    ]);
  });

  test("a git config hook is listed, and named as not running before git 2.54", () => {
    const dir = repo();
    git(dir, ["config", "hook.lint.event", "pre-commit"]);
    git(dir, ["config", "hook.lint.command", "make lint"]);
    const [major, minor] = /(\d+)\.(\d+)/.exec(git(dir, ["--version"]).stdout).slice(1).map(Number);
    const modern = major > 2 || (major === 2 && minor >= 54);
    const items = stage(inspectRun(plugin(), dir).report, "pre-commit").items;
    assert.deepEqual(items, [
      {
        kind: "config-hook",
        name: "lint",
        source: "git config",
        command: "make lint",
        notMeasured: modern ? "a git config hook: running it could change files, the index or a remote" : "git before 2.54 ignores config hooks, so it does not run here",
      },
    ]);
  });

  test("a config hook's events honor an empty-value reset, and a disabled one is named so", () => {
    const dir = repo();
    git(dir, ["config", "--add", "hook.lint.event", "pre-push"]);
    git(dir, ["config", "--add", "hook.lint.event", ""]);
    git(dir, ["config", "--add", "hook.lint.event", "pre-commit"]);
    git(dir, ["config", "hook.lint.command", "make lint"]);
    git(dir, ["config", "hook.off.event", "pre-commit"]);
    git(dir, ["config", "hook.off.command", "make off"]);
    git(dir, ["config", "hook.off.enabled", "false"]);
    const report = inspectRun(plugin(), dir).report;
    assert.equal(stage(report, "pre-push"), undefined, "the empty value cleared pre-push");
    assert.deepEqual(
      stage(report, "pre-commit").items.map((i) => [i.name, i.notMeasured]),
      [
        ["lint", configHooks ? "a git config hook: running it could change files, the index or a remote" : "git before 2.54 ignores config hooks, so it does not run here"],
        ["off", "disabled (hook.off.enabled=false)"],
      ],
    );
  });

  test("a repository with no hooks has no stages", () => {
    const report = inspectRun(plugin(), repo()).report;
    assert.deepEqual(report.stages, []);
  });
});

describe("entry renames and resolved tools", () => {
  function splitAfterInstall({ earlierNames } = {}) {
    const root = plugin([{ name: "old-check", event: "pre-commit", script: "old-check.sh", tools: ["grep"], rewrites: false }]);
    writeFileSync(path.join(root, "git-hooks", "old-check.sh"), WORD_CHECK);
    writeFileSync(path.join(root, "git-hooks", "word-lint.sh"), WORD_CHECK);
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const entries = [
      { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false },
      { name: "word-lint", event: "pre-commit", script: "word-lint.sh", tools: ["grep"], rewrites: false },
    ];
    const manifest = { earlierEntries: [{ from: "old-check", to: ["word-check", "word-lint"] }], entries };
    if (earlierNames) manifest.earlierNames = earlierNames;
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify(manifest));
    rmSync(path.join(root, "git-hooks", "old-check.sh"));
    return { root, dir };
  }

  test("an old entry's copy and marker are superseded drift naming the exact removal", () => {
    const { root, dir } = splitAfterInstall();
    const rows = run(root, dir, "verify");
    assert.equal(rows.code, 1);
    const fix =
      "remove .git/hooks/demo-checks/old-check.sh and .git/hooks/pre-commit.d/demo-checks.old-check and any hook-manager line that runs .git/hooks/demo-checks/old-check.sh";
    assert.ok(rows.out.includes(`superseded\tword-check\t${fix}`), rows.out.join("\n"));
    assert.equal(rows.out.filter((l) => l.startsWith("superseded")).length, 1, "the shared copy is reported once");
    assert.ok(
      run(root, dir, "verify", "--quiet").out.includes(
        `demo-checks: git hook word-check left under an earlier entry name (${fix}); run /demo-checks:setup apply install-git-hooks`,
      ),
    );
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded");
    assert.deepEqual(decision, {
      kind: "superseded",
      entry: "word-check",
      from: "demo-checks",
      fromEntry: "old-check",
      dirs: [],
      files: [".git/hooks/demo-checks/old-check.sh"],
      markers: [".git/hooks/pre-commit.d/demo-checks.old-check"],
      scripts: [".git/hooks/demo-checks/old-check.sh"],
      jobs: [],
      declines: [],
      config: [],
    });
  });

  test("after the new install and the removal, verify is clean", () => {
    const { root, dir } = splitAfterInstall();
    run(root, dir, "copy", "--scope", "local");
    rmSync(path.join(dir, ".git", "hooks", "demo-checks", "old-check.sh"));
    rmSync(path.join(dir, ".git", "hooks", "pre-commit.d", "demo-checks.old-check"));
    const after = run(root, dir, "verify");
    assert.deepEqual(after.out, ["ok\tword-check", "ok\tword-lint"]);
    assert.equal(after.code, 0);
  });

  test("a decline of the old entry carries to every entry it became", () => {
    const { root, dir } = splitAfterInstall();
    git(dir, ["config", "--local", "checks.demo-checks.old-check.declined", "true"]);
    const rows = run(root, dir, "verify").out;
    assert.ok(rows.some((l) => l.startsWith("declined\tword-check")), rows.join("\n"));
    assert.ok(rows.some((l) => l.startsWith("declined\tword-lint")), rows.join("\n"));
    const planned = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(
      planned.decisions.filter((d) => d.kind === "declined").map((d) => d.entry),
      ["word-check", "word-lint"],
    );
    const carried = planned.decisions.filter((d) => d.kind === "superseded" && d.carry).map((d) => [d.entry, d.carry]);
    assert.deepEqual(carried, [
      ["word-check", "decline"],
      ["word-lint", "decline"],
    ]);
  });

  test("earlierNames and earlierEntries combine: a decline of the old entry under the old plugin name carries", () => {
    const { root, dir } = splitAfterInstall({ earlierNames: ["older-checks"] });
    git(dir, ["config", "--local", "checks.older-checks.old-check.declined", "true"]);
    const rows = run(root, dir, "verify").out;
    assert.ok(rows.some((l) => l.startsWith("declined\tword-check")), rows.join("\n"));
    assert.ok(rows.some((l) => l.startsWith("declined\tword-lint")), rows.join("\n"));
  });

  test("a malformed earlierEntries or ecosystems is a manifest error", () => {
    const entries = [{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false }];
    for (const [manifest, message] of [
      [{ earlierEntries: [{ from: "old-check", to: ["missing-entry"] }] }, /earlierEntries must be a list/],
      [{ earlierEntries: [{ from: "$(touch pwned)", to: ["word-check"] }] }, /earlierEntries must be a list/],
      [{ earlierEntries: [{ from: "word-check", to: ["word-check"] }] }, /earlierEntries names a current entry/],
      [{ ecosystems: ["Bad Id"] }, /ecosystems must be a list of ecosystem ids/],
      [{ ecosystems: "python" }, /ecosystems must be a list of ecosystem ids/],
    ]) {
      const r = run(plugin(entries, manifest), repo(), "verify");
      assert.equal(r.code, 2, JSON.stringify(manifest));
      assert.match(r.err.join("\n"), message);
    }
    const bad = run(plugin([{ ...entries[0], resolved: "yes" }]), repo(), "verify");
    assert.equal(bad.code, 2);
    assert.match(bad.err.join("\n"), /resolved must be true or false/);
  });

  function resolvedPlugin(rows) {
    const root = plugin([{ name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false, resolved: true }]);
    const script = `#!/bin/sh\nif [ "$1" = --resolve ]; then\n  printf '${rows}'\n  exit 0\nfi\n${WORD_CHECK.split("\n").slice(1).join("\n")}`;
    writeFileSync(path.join(root, "git-hooks", "word-check.sh"), script);
    return root;
  }

  test("resolved: a missing adapter tool is a missing-tool decision, and the static list is not consulted", () => {
    const root = resolvedPlugin("demo-checks\\tlint\\tadapter:demo\\tnosuchlinter\\tno\\t\\n");
    const planned = run(root, repo(), "plan", "--scope", "local").json();
    const tools = planned.decisions.filter((d) => d.kind === "missing-tool" || d.kind === "no-ci-rerun").map((d) => [d.kind, d.tool]);
    assert.deepEqual(tools, [
      ["missing-tool", "nosuchlinter"],
      ["no-ci-rerun", "nosuchlinter"],
    ]);
    assert.deepEqual(
      run(root, repo(), "verify").out.filter((l) => l.startsWith("tool\t")),
      ["tool\tnosuchlinter\tmissing"],
    );
  });

  test("resolved: verify --quiet, the SessionStart probe's call, never runs the entry script", () => {
    const root = resolvedPlugin("demo-checks\\tlint\\tadapter:demo\\tnosuchlinter\\tno\\t\\n");
    const script = path.join(root, "git-hooks", "word-check.sh");
    const marker = path.join(work, `resolve-ran-${++counter}`);
    writeFileSync(script, readFileSync(script, "utf8").replace("if [ \"$1\" = --resolve ]; then\n", `if [ "$1" = --resolve ]; then\n  : >"${marker}"\n`));
    const dir = repo();
    assert.deepEqual(run(root, dir, "verify", "--quiet").out, ["demo-checks: git hook word-check missing; run /demo-checks:setup apply install-git-hooks"]);
    assert.equal(existsSync(marker), false, "verify --quiet ran --resolve");
    assert.ok(run(root, dir, "verify").out.includes("tool\tnosuchlinter\tmissing"));
    assert.equal(existsSync(marker), true, "plain verify resolves the tools");
  });

  test("resolved: a concern that resolves to nothing names no tool", () => {
    const root = resolvedPlugin("demo-checks\\tlint\\tnone\\t\\tn/a\\t\\n");
    const planned = run(root, repo(), "plan", "--scope", "local").json();
    assert.deepEqual(planned.decisions.filter((d) => d.kind === "missing-tool" || d.kind === "no-ci-rerun"), []);
  });
});

describe("retired entries", () => {
  const CHECK = { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false };
  const LINT = { name: "word-lint", event: "pre-commit", script: "word-lint.sh", tools: ["grep"], rewrites: false };
  const RETIRED = { retiredEntries: [{ name: "word-lint", event: "pre-commit", script: "word-lint.sh" }] };

  function upgrade(check = CHECK) {
    const root = plugin([CHECK, LINT]);
    writeFileSync(path.join(root, "git-hooks", "word-lint.sh"), WORD_CHECK);
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ ...RETIRED, entries: [check] }));
    return { root, dir };
  }
  const hooks = (dir, ...p) => path.join(dir, ".git", "hooks", ...p);

  test("an installed retired entry is superseded drift naming its copy and marker", () => {
    const { root, dir } = upgrade();
    const rows = run(root, dir, "verify");
    assert.equal(rows.code, 1);
    const fix = "remove (.*/)?\\.git/hooks/demo-checks/word-lint\\.sh and (.*/)?\\.git/hooks/pre-commit\\.d/demo-checks\\.word-lint";
    assert.equal(rows.out.length, 2, rows.out.join("\n"));
    assert.equal(rows.out[0], "ok\tword-check");
    assert.match(rows.out[1], new RegExp(`^superseded\\tword-lint\\t${fix}$`));
    const [quiet] = run(root, dir, "verify", "--quiet").out;
    assert.match(quiet, new RegExp(`^demo-checks: git hook word-lint is retired and still installed \\(${fix}\\); run /demo-checks:setup apply install-git-hooks$`));
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired);
    assert.match(decision.markers.join(), /\.git\/hooks\/pre-commit\.d\/demo-checks\.word-lint$/);
  });

  test("copy from the new manifest removes the retired copy and marker, and verify is clean", () => {
    const { root, dir } = upgrade();
    const copied = run(root, dir, "copy", "--scope", "local").json();
    assert.deepEqual(copied, [
      { entry: "word-check", status: "unchanged" },
      { entry: "word-lint", status: "retired" },
    ]);
    assert.equal(existsSync(hooks(dir, "demo-checks", "word-lint.sh")), false);
    assert.equal(existsSync(hooks(dir, "pre-commit.d", "demo-checks.word-lint")), false);
    stageBad(dir);
    assert.equal(commit(dir).status, 1, "the current entry still runs");
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
  });

  test("a retired script shipped again as an asset of the current entry is replaced, its old wiring removed", () => {
    const { root, dir } = upgrade({ ...CHECK, assets: ["git-hooks/word-lint.sh"] });
    run(root, dir, "copy", "--scope", "local");
    assert.equal(readStamp(readFileSync(hooks(dir, "demo-checks", "word-lint.sh"), "utf8")), null, "the asset copy carries no stamp");
    assert.equal(existsSync(hooks(dir, "pre-commit.d", "demo-checks.word-lint")), false);
    assert.equal(run(root, dir, "verify").code, 0);
  });

  test("a lefthook job for a retired entry is reported for removal", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(dir, "lefthook.yml"), "pre-commit:\n  jobs:\n    - name: demo-checks-word-lint\n      run: sh .git/hooks/demo-checks/word-lint.sh\n");
    const row = run(root, dir, "verify").out.find((l) => l.startsWith("superseded\tword-lint"));
    assert.match(row, /remove the lefthook job demo-checks-word-lint under pre-commit from lefthook\.yml/);
  });

  test("a decline of the retired entry does not carry to a current entry", () => {
    const { root, dir } = upgrade();
    git(dir, ["config", "--local", "checks.demo-checks.word-lint.declined", "true"]);
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
  });

  test("a malformed retiredEntries is a manifest error", () => {
    for (const retiredEntries of [
      [{ name: "word-check", event: "pre-commit", script: "word-check.sh" }],
      [{ name: "word-lint", event: "pre-commit" }],
      [{ name: "word-lint", event: "on-save", script: "word-lint.sh" }],
      "word-lint",
    ]) {
      const r = run(plugin([CHECK], { retiredEntries }), repo(), "verify");
      assert.equal(r.code, 2, JSON.stringify(retiredEntries));
      assert.match(r.err.join("\n"), /retiredEntries must be a list/);
    }
  });

  test("an edited retired copy is reported modified and removed only with --force", () => {
    const { root, dir } = upgrade();
    const copyFile = hooks(dir, "demo-checks", "word-lint.sh");
    writeFileSync(copyFile, `${readFileSync(copyFile, "utf8")}# local edit\n`);
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row, /^modified\tword-lint\t.*word-lint\.sh was edited after it was installed/);
    const refused = run(root, dir, "copy", "--scope", "local");
    assert.equal(refused.code, 1);
    assert.deepEqual(refused.json().at(-1), { entry: "word-lint", status: "refused" });
    assert.equal(existsSync(copyFile), true, "the edited copy is kept");
    run(root, dir, "copy", "--scope", "local", "--force");
    assert.equal(existsSync(copyFile), false);
  });

  const STUB = "#!/bin/sh\n# demo-checks word-lint retired\nexit 0\n";
  const JOB = "pre-commit:\n  jobs:\n    - name: demo-checks-word-lint\n      run: sh .git/hooks/demo-checks/word-lint.sh\n";

  test("a copy a lefthook job still runs becomes a stub that passes, deleted once the job is gone", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(dir, "lefthook-local.yml"), JOB);
    const copied = run(root, dir, "copy", "--scope", "local");
    assert.equal(copied.code, 0);
    assert.deepEqual(copied.json().at(-1), { entry: "word-lint", status: "stubbed" });
    assert.equal(readFileSync(hooks(dir, "demo-checks", "word-lint.sh"), "utf8"), STUB);
    assert.match(run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t")), /^superseded\tword-lint\tremove the lefthook job demo-checks-word-lint/);
    rmSync(path.join(dir, "lefthook-local.yml"));
    run(root, dir, "copy", "--scope", "local");
    assert.equal(existsSync(hooks(dir, "demo-checks", "word-lint.sh")), false);
    assert.deepEqual(run(root, dir, "verify").out, ["ok\tword-check"]);
  });

  test("a stub checked out with CRLF line endings is still the stub, deleted once the job is gone", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(dir, "lefthook-local.yml"), JOB);
    run(root, dir, "copy", "--scope", "local");
    const stub = hooks(dir, "demo-checks", "word-lint.sh");
    writeFileSync(stub, STUB.replaceAll("\n", "\r\n"));
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row, /^superseded\tword-lint\tremove the lefthook job demo-checks-word-lint under pre-commit from lefthook-local\.yml; remove .*word-lint\.sh/);
    rmSync(path.join(dir, "lefthook-local.yml"));
    run(root, dir, "copy", "--scope", "local");
    assert.equal(existsSync(stub), false, "the CRLF stub was not recognized and kept");
  });

  test("a stubbed retired check names the entry that carries it, and says when that entry is declined", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ retiredEntries: [{ ...RETIRED.retiredEntries[0], carriedBy: "word-check" }], entries: [CHECK] }));
    writeFileSync(path.join(dir, "lefthook-local.yml"), JOB);
    const copied = run(root, dir, "copy", "--scope", "local");
    assert.deepEqual(copied.json().at(-1), { entry: "word-lint", status: "stubbed" });
    const row = () => run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row(), /; the word-lint check now runs only through the word-check entry$/);
    git(dir, ["config", "--local", "checks.demo-checks.word-check.declined", "true"]);
    assert.match(row(), /; the word-check entry is declined, so the word-lint check no longer runs at commit$/);
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired);
    assert.deepEqual([decision.carriedBy, decision.carrierDeclined], ["word-check", true]);
  });

  test("a carrier that is not installed: the retired check is said not to run until it is", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ retiredEntries: [{ ...RETIRED.retiredEntries[0], carriedBy: "word-check" }], entries: [CHECK] }));
    rmSync(hooks(dir, "demo-checks", "word-check.sh"));
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row, /; the word-lint check does not run until the word-check entry is installed$/);
  });

  test("an edited or out-of-date carrier still runs the retired check, and verify says which", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ retiredEntries: [{ ...RETIRED.retiredEntries[0], carriedBy: "word-check" }], entries: [CHECK] }));
    const row = () => run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    const source = path.join(root, "git-hooks", "word-check.sh");
    writeFileSync(source, `${WORD_CHECK}# a newer release\n`);
    assert.match(row(), /; the word-lint check now runs only through the word-check entry, whose installed copy is stale$/);
    const copyFile = hooks(dir, "demo-checks", "word-check.sh");
    writeFileSync(copyFile, `${readFileSync(copyFile, "utf8")}# local edit\n`);
    assert.match(row(), /; the word-lint check now runs only through the word-check entry, whose installed copy is modified$/);
  });

  test("an edited carrier no longer wired into the hook manager is said not to run the retired check", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ retiredEntries: [{ ...RETIRED.retiredEntries[0], carriedBy: "word-check" }], entries: [CHECK] }));
    const copyFile = hooks(dir, "demo-checks", "word-check.sh");
    writeFileSync(copyFile, `${readFileSync(copyFile, "utf8")}# local edit\n`);
    rmSync(hooks(dir, "pre-commit.d", "demo-checks.word-check"));
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row, /; the word-lint check does not run until the word-check entry is installed$/);
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired);
    assert.equal(decision.carrierState, "missing");
  });

  test("plan's retired decision carries the carrier's verify state", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ retiredEntries: [{ ...RETIRED.retiredEntries[0], carriedBy: "word-check" }], entries: [CHECK] }));
    const carrierState = () => run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired).carrierState;
    assert.equal(carrierState(), "ok", "the installed carrier");
    rmSync(hooks(dir, "demo-checks", "word-check.sh"));
    assert.equal(carrierState(), "missing", "the carrier's copy removed");
  });

  test("a retired job under a quoted hook key is credited to that hook", () => {
    const { root, dir } = upgrade();
    const config = `pre-push:\n  jobs:\n    - name: other\n      run: sh tools/own-lint.sh\n"pre-commit":\n${JOB.slice("pre-commit:\n".length)}`;
    writeFileSync(path.join(dir, "lefthook.yml"), config);
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired);
    assert.deepEqual(decision.jobs, [{ name: "demo-checks-word-lint", hook: "pre-commit", file: "lefthook.yml" }]);
  });

  test("a retired job in a dotted template block is credited to the template, not the hook above it", () => {
    const { root, dir } = upgrade();
    const config = `pre-commit:\n  jobs:\n    - name: other\n      run: sh tools/own-lint.sh\n.common:\n${JOB.slice("pre-commit:\n".length)}`;
    writeFileSync(path.join(dir, "lefthook.yml"), config);
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired);
    assert.deepEqual(decision.jobs, [{ name: "demo-checks-word-lint", hook: ".common", file: "lefthook.yml" }]);
  });

  test("a carriedBy that names no current entry, or one on another event, is a manifest error", () => {
    const PUSH = { ...CHECK, name: "word-push", event: "pre-push", script: "word-push.sh" };
    const manifestErr = (entries, carriedBy) => {
      const root = plugin(entries, { retiredEntries: [{ ...RETIRED.retiredEntries[0], carriedBy }] });
      writeFileSync(path.join(root, "git-hooks", "word-push.sh"), WORD_CHECK);
      const r = run(root, repo(), "verify");
      return r.code === 2 && /retiredEntries must be a list/.test(r.err.join("\n"));
    };
    assert.equal(manifestErr([CHECK, PUSH], "word-check"), false, "a same-event carrier is accepted");
    assert.equal(manifestErr([CHECK], "word-gone"), true, "an unknown carrier");
    assert.equal(manifestErr([CHECK, PUSH], "word-push"), true, "a carrier on another event");
  });

  test("a lefthook job under another hook sharing the retired name does not hide the one that runs the retired copy", () => {
    const { root, dir } = upgrade();
    const other = "pre-push:\n  jobs:\n    - name: demo-checks-word-lint\n      run: sh tools/own-lint.sh\n";
    writeFileSync(path.join(dir, "lefthook.yml"), other + JOB);
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row, /remove the lefthook job demo-checks-word-lint under pre-commit from lefthook\.yml;/);
    assert.doesNotMatch(row, /under pre-push/);
    const decision = run(root, dir, "plan", "--scope", "local").json().decisions.find((d) => d.kind === "superseded" && d.retired);
    assert.deepEqual(decision.jobs, [{ name: "demo-checks-word-lint", hook: "pre-commit", file: "lefthook.yml" }]);
  });

  test("a hook that still calls the retired path exits 0 and prints nothing after copy", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(dir, "lefthook-local.yml"), JOB);
    run(root, dir, "copy", "--scope", "local");
    stageBad(dir);
    const r = spawnSync("sh", [hooks(dir, "demo-checks", "word-lint.sh")], { cwd: dir, encoding: "utf8", env: baseEnv });
    assert.deepEqual([r.status, r.stdout, r.stderr], [0, "", ""]);
  });

  test("a shared lib refresh after a stubbed retire reports no edit", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(dir, "lefthook-local.yml"), JOB);
    run(root, dir, "copy", "--scope", "local");
    const lib = path.join(root, "lib", "git-hooks", "check-lib.sh");
    writeFileSync(lib, `${readFileSync(lib, "utf8")}# a newer release\n`);
    const again = run(root, dir, "copy", "--scope", "local");
    assert.equal(again.code, 0, again.out.join("\n"));
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.match(row, /^superseded\tword-lint\t/);
    assert.doesNotMatch(row, /edited/);
  });

  test("a retired script name colliding with a current asset leaves the current entry current", () => {
    const { root, dir } = upgrade({ ...CHECK, assets: ["git-hooks/word-lint.sh"] });
    writeFileSync(path.join(dir, "lefthook-local.yml"), JOB);
    const copied = run(root, dir, "copy", "--scope", "local");
    assert.equal(copied.json().find((r) => r.entry === "word-check").status, "refreshed");
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
  });

  test("a lefthook job that only shares the retired name, and runs something else, is not reported", () => {
    const { root, dir } = upgrade();
    writeFileSync(path.join(dir, "lefthook.yml"), "pre-commit:\n  jobs:\n    - name: demo-checks-word-lint\n      run: sh tools/own-lint.sh\n");
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.doesNotMatch(row, /lefthook job/);
  });

  test("a job with the retired name that runs something else, beside another job running the retired copy, is not reported", () => {
    const { root, dir } = upgrade();
    writeFileSync(
      path.join(dir, "lefthook.yml"),
      "pre-commit:\n  jobs:\n    - name: demo-checks-word-lint\n      run: sh tools/own-lint.sh\n    - name: other\n      run: sh .git/hooks/demo-checks/word-lint.sh\n",
    );
    const row = run(root, dir, "verify").out.find((l) => l.includes("\tword-lint\t"));
    assert.doesNotMatch(row, /lefthook job/);
  });

  test("a retired copy reached through a symlink is not removed", SKIP_NON_POSIX, () => {
    const { root, dir } = upgrade();
    const outside = path.join(work, `outside${++counter}`);
    renameSync(hooks(dir, "demo-checks"), outside);
    symlinkSync(outside, hooks(dir, "demo-checks"));
    const copied = run(root, dir, "copy", "--scope", "local");
    assert.equal(copied.code, 1);
    assert.deepEqual(copied.json().at(-1), { entry: "word-lint", status: "unsafe-path", file: path.join(realpathSync(dir), ".git", "hooks", "demo-checks", "word-lint.sh") });
    assert.equal(existsSync(path.join(outside, "word-lint.sh")), true);
  });

  test("a retired entry's config-hook copy is left for config-hook to drop, and named in verify", SKIP_BELOW_FLOOR, () => {
    const MSG = { name: "msg-check", event: "commit-msg", script: "msg-check.sh", tools: ["grep"], rewrites: false };
    const LINTMSG = { name: "msg-lint", event: "commit-msg", script: "msg-lint.sh", tools: ["grep"], rewrites: false };
    const root = plugin([MSG, LINTMSG]);
    writeFileSync(path.join(root, "git-hooks", "msg-check.sh"), MSG_CHECK);
    writeFileSync(path.join(root, "git-hooks", "msg-lint.sh"), MSG_CHECK);
    const dir = repo();
    const home = path.join(work, `home${++counter}`);
    mkdirSync(home);
    const env = { ...baseEnv, HOME: home, USERPROFILE: home, XDG_CONFIG_HOME: path.join(home, ".config"), GIT_CONFIG_GLOBAL: path.join(home, ".gitconfig") };
    const cli = (...args) => spawnSync(process.execPath, [path.join(here, "install.mjs"), ...args, "--repo", dir, "--plugin-root", root], { encoding: "utf8", env });
    assert.equal(cli("config-hook", "--include-if", `gitdir:${realpathSync(dir).split(path.sep).join("/")}/`).status, 0);
    const hookCopy = path.join(home, ".config", "git", "checks", "demo-checks", "msg-lint.sh");
    assert.equal(existsSync(hookCopy), true);
    writeFileSync(
      path.join(root, "git-hooks", "entries.json"),
      JSON.stringify({ retiredEntries: [{ name: "msg-lint", event: "commit-msg", script: "msg-lint.sh" }], entries: [MSG] }),
    );
    cli("copy", "--scope", "local");
    assert.equal(existsSync(hookCopy), true, "copy leaves the config-hook copy its include still runs");
    assert.match(cli("verify").stdout, /rerun install\.mjs config-hook, which drops .*msg-lint\.sh from the global config hook/);
    assert.equal(cli("config-hook", "--include-if", `gitdir:${realpathSync(dir).split(path.sep).join("/")}/`).status, 0);
    assert.equal(existsSync(hookCopy), false, "a config-hook rerun deletes the retired copy");
    assert.doesNotMatch(cli("verify").stdout, /msg-lint/);
  });

  const MSG_KEEP = { name: "msg-keep", event: "commit-msg", script: "msg-keep.sh", tools: ["grep"], rewrites: false };

  function configHookRig(entries, alsoInstalled = []) {
    const MSG = { name: "msg-check", event: "commit-msg", script: "msg-check.sh", tools: ["grep"], rewrites: false };
    const root = plugin([MSG, ...alsoInstalled]);
    writeFileSync(path.join(root, "git-hooks", "msg-check.sh"), MSG_CHECK);
    writeFileSync(path.join(root, "git-hooks", "msg-keep.sh"), MSG_CHECK);
    const dir = repo();
    const home = path.join(work, `home${++counter}`);
    mkdirSync(home);
    const env = { ...baseEnv, HOME: home, USERPROFILE: home, XDG_CONFIG_HOME: path.join(home, ".config"), GIT_CONFIG_GLOBAL: path.join(home, ".gitconfig") };
    const cli = (...args) => spawnSync(process.execPath, [path.join(here, "install.mjs"), ...args, "--repo", dir, "--plugin-root", root], { encoding: "utf8", env });
    const configHook = (...extra) => cli("config-hook", "--include-if", `gitdir:${realpathSync(dir).split(path.sep).join("/")}/`, ...extra);
    assert.equal(configHook().status, 0);
    const hookDir = path.join(home, ".config", "git", "checks", "demo-checks");
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ retiredEntries: [{ name: "msg-check", event: "commit-msg", script: "msg-check.sh" }], entries }));
    return { root, env, configHook, hookCopy: path.join(hookDir, "msg-check.sh"), include: path.join(hookDir, "hooks.gitconfig") };
  }

  test("config-hook keeps a current entry's copy written at the retired script's path", () => {
    const { configHook, hookCopy } = configHookRig([{ ...MSG_KEEP, name: "msg-new", script: "msg-check.sh" }]);
    const r = configHook();
    assert.equal(r.status, 0, r.stderr);
    assert.equal(existsSync(hookCopy), true, "the current entry's copy is not deleted as the retired one");
    assert.equal(readStamp(readFileSync(hookCopy, "utf8"))?.name, "msg-new");
  });

  test("config-hook keeps a current entry's asset written at the retired script's path", () => {
    const { configHook, hookCopy } = configHookRig([{ ...MSG_KEEP, assets: ["git-hooks/msg-check.sh"] }]);
    const r = configHook();
    assert.equal(r.status, 0, r.stderr);
    assert.equal(existsSync(hookCopy), true, "the current entry's asset is not deleted as the retired copy");
    assert.equal(readFileSync(hookCopy, "utf8"), MSG_CHECK);
  });

  test("config-hook stubs a retired copy a git config hook outside its include still runs, and drops it once that hook is gone", () => {
    const { configHook, hookCopy, env } = configHookRig([MSG_KEEP], [MSG_KEEP]);
    const globalConfig = (...args) => spawnSync("git", ["config", "--global", ...args], { encoding: "utf8", env }).status;
    assert.equal(globalConfig("hook.demo-checks-msg-check.event", "commit-msg"), 0);
    assert.equal(globalConfig("hook.demo-checks-msg-check.command", `sh "${hookCopy.split(path.sep).join("/")}"`), 0);
    const r = configHook();
    assert.equal(r.status, 0, r.stderr);
    assert.equal(readFileSync(hookCopy, "utf8"), "#!/bin/sh\n# demo-checks msg-check retired\nexit 0\n", "the copy the global hook runs becomes the stub");
    assert.deepEqual(JSON.parse(r.stdout).installed.at(-1), { entry: "msg-check", name: "demo-checks-msg-check", status: "stubbed" });
    assert.equal(globalConfig("--remove-section", "hook.demo-checks-msg-check"), 0);
    assert.equal(configHook().status, 0);
    assert.equal(existsSync(hookCopy), false, "the stub is dropped once no git config hook runs it");
  });

  test("config-hook drops an untouched retired copy after a lib update while another entry stays", () => {
    const { root, configHook, hookCopy } = configHookRig([MSG_KEEP], [MSG_KEEP]);
    const lib = path.join(root, "lib", "git-hooks", "check-lib.sh");
    writeFileSync(lib, `${readFileSync(lib, "utf8")}# a newer release\n`);
    const r = configHook();
    assert.equal(r.status, 0, r.stdout);
    assert.equal(existsSync(hookCopy), false, "the untouched retired copy is dropped");
    assert.deepEqual(JSON.parse(r.stdout).installed.map((i) => [i.entry, i.status]), [["msg-keep", "refreshed"]]);
  });

  test("config-hook with no config-hook entry and no include still drops a retired copy", () => {
    const PUSH = { name: "word-check", event: "pre-push", script: "word-check.sh", tools: ["grep"], rewrites: false };
    const { configHook, hookCopy, include } = configHookRig([PUSH]);
    rmSync(include);
    const r = configHook();
    assert.equal(r.status, 0, r.stderr);
    assert.equal(existsSync(hookCopy), false);
    assert.equal(existsSync(include), false, "no include is written when there was none");
  });

  test("config-hook drops the retired copy when the plugin retired its last config-hook entry", () => {
    const PUSH = { name: "word-check", event: "pre-push", script: "word-check.sh", tools: ["grep"], rewrites: false };
    const { configHook, hookCopy, include } = configHookRig([PUSH]);
    assert.equal(existsSync(hookCopy), true);
    const r = configHook();
    assert.equal(r.status, 0, r.stderr);
    assert.equal(existsSync(hookCopy), false, "the retired copy is dropped");
    assert.doesNotMatch(readFileSync(include, "utf8"), /msg-check/);
  });

  test("config-hook keeps a hand-edited retired copy unless --force", () => {
    const { configHook, hookCopy } = configHookRig([CHECK]);
    writeFileSync(hookCopy, `${readFileSync(hookCopy, "utf8")}# local edit\n`);
    const kept = configHook();
    assert.equal(kept.status, 1, kept.stderr);
    assert.deepEqual(JSON.parse(kept.stdout).installed.at(-1), { entry: "msg-check", name: "demo-checks-msg-check", status: "refused" });
    assert.equal(existsSync(hookCopy), true, "the edited copy is kept");
    assert.equal(configHook("--force").status, 0);
    assert.equal(existsSync(hookCopy), false);
  });
});
