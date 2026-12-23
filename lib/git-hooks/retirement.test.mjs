import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { describe, test } from "node:test";
import { loadPlugin, readStamp, repoInfo } from "./install.mjs";
import { RENAMED_STEPS, RETIRED_STEPS, lefthookJobBlocks, leftovers, lineMentionsJob, matchesJobName } from "./retirement.mjs";
import {
  baseEnv,
  commit,
  git,
  here,
  MSG_CHECK,
  nextId,
  plugin,
  repo,
  run,
  SKIP_BELOW_FLOOR,
  SKIP_NON_POSIX,
  stageBad,
  WORD_CHECK,
  work,
} from "./test-helpers.mjs";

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
    const { decisions } = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(decisions.filter((d) => d.kind === "superseded-steps"), [{ kind: "superseded-steps", steps: RENAMED_STEPS }]);
    assert.deepEqual(decisions.find((d) => d.kind === "superseded"), {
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
    const marker = path.join(work, `resolve-ran-${nextId()}`);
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
    const { decisions } = run(root, dir, "plan", "--scope", "local").json();
    assert.deepEqual(decisions.filter((d) => d.kind === "superseded-steps"), [{ kind: "superseded-steps", retired: true, steps: RETIRED_STEPS }]);
    const decision = decisions.find((d) => d.kind === "superseded" && d.retired);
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
    const outside = path.join(work, `outside${nextId()}`);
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
    const home = path.join(work, `home${nextId()}`);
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
    const home = path.join(work, `home${nextId()}`);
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
    const globalConfig = (...args) => git(work, ["config", "--global", ...args], env).status;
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

describe("lefthook job matching and blocks", () => {
  const JOB = "demo-checks-word-check";

  for (const [label, val, expected] of [
    ["unquoted exact", JOB, true],
    ["double-quoted exact", `"${JOB}"`, true],
    ["single-quoted exact", `'${JOB}'`, true],
    ["mismatched quotes", `"${JOB}'`, false],
    ["prefix mismatch", `${JOB}-extra`, false],
    ["other job", "other-job", false],
  ]) {
    test(`matchesJobName: ${label}`, () => {
      assert.equal(matchesJobName(val, JOB), expected);
    });
  }

  for (const [label, line, expected] of [
    ["keyed job", `    ${JOB}:`, true],
    ["top-level key is not a job", `${JOB}:`, false],
    ["list unquoted", `    - name: ${JOB}`, true],
    ["list double-quoted", `    - name: "${JOB}"`, true],
    ["list single-quoted", `    - name: '${JOB}'`, true],
    ["nested name unquoted", `      name: ${JOB}`, true],
    ["nested name double-quoted", `      name: "${JOB}"`, true],
    ["nested name single-quoted", `      name: '${JOB}'`, true],
    ["inline flow mapping", `    - { run: sh x.sh, name: "${JOB}" }`, false],
    ["unrelated line", "      run: sh .githooks/demo-checks/word-check.sh", false],
  ]) {
    test(`lineMentionsJob: ${label}`, () => {
      assert.equal(lineMentionsJob(line, JOB), expected);
    });
  }

  for (const [label, yaml, expectedHook, expectedSub] of [
    [
      "keyed commands job",
      `pre-commit:\n  commands:\n    ${JOB}:\n      run: sh .githooks/demo-checks/word-check.sh\n    other:\n      run: echo ok\n`,
      "pre-commit",
      `    ${JOB}:\n      run: sh .githooks/demo-checks/word-check.sh`,
    ],
    [
      "list - name unquoted",
      `pre-commit:\n  jobs:\n    - name: ${JOB}\n      run: sh .githooks/demo-checks/word-check.sh\n    - name: other\n      run: echo ok\n`,
      "pre-commit",
      `    - name: ${JOB}\n      run: sh .githooks/demo-checks/word-check.sh`,
    ],
    [
      "list - name double-quoted",
      `pre-commit:\n  jobs:\n    - name: "${JOB}"\n      run: sh .githooks/demo-checks/word-check.sh\n`,
      "pre-commit",
      `    - name: "${JOB}"`,
    ],
    [
      "list - name single-quoted",
      `pre-push:\n  jobs:\n    - name: '${JOB}'\n      run: sh .githooks/demo-checks/word-check.sh\n`,
      "pre-push",
      `    - name: '${JOB}'`,
    ],
    [
      "nested name after run key",
      `pre-commit:\n  jobs:\n    - run: sh .githooks/demo-checks/word-check.sh\n      name: "${JOB}"\n    - name: other\n      run: echo ok\n`,
      "pre-commit",
      `    - run: sh .githooks/demo-checks/word-check.sh\n      name: "${JOB}"`,
    ],
  ]) {
    test(`lefthookJobBlocks: ${label}`, () => {
      const blocks = lefthookJobBlocks(yaml, JOB);
      assert.equal(blocks.length, 1);
      assert.equal(blocks[0].hook, expectedHook);
      assert.ok(blocks[0].text.includes(expectedSub), blocks[0].text);
      assert.ok(!blocks[0].text.includes("echo ok"), blocks[0].text);
    });
  }

  for (const [label, jobLine] of [
    ["unquoted name", "    - name: old-checks-word-check"],
    ["double-quoted name", '    - name: "old-checks-word-check"'],
    ["single-quoted name", "    - name: 'old-checks-word-check'"],
    ["keyed job", "    old-checks-word-check:"],
    ["nested name", "    - run: sh .githooks/old-checks/word-check.sh\n      name: 'old-checks-word-check'"],
  ]) {
    test(`leftovers detects earlier-name lefthook job (${label})`, () => {
      const root = plugin();
      const manifest = JSON.parse(readFileSync(path.join(root, "git-hooks", "entries.json"), "utf8"));
      manifest.earlierNames = ["old-checks"];
      writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify(manifest));
      const dir = repo();
      writeFileSync(
        path.join(dir, "lefthook.yml"),
        `pre-commit:\n  jobs:\n${jobLine}\n      run: sh .githooks/old-checks/word-check.sh\n`,
      );
      const found = leftovers(repoInfo(dir), loadPlugin(root));
      assert.equal(found.length, 1);
      assert.deepEqual(found[0].jobs, [{ name: "old-checks-word-check", file: "lefthook.yml" }]);
    });
  }
});
