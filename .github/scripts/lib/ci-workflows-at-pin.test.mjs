// test-scope: .github/workflows/_pr-run-checks.yml
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const MODULE = fileURLToPath(new URL("./ci-workflows-at-pin.mjs", import.meta.url));
const WORKFLOW = fileURLToPath(new URL("../../workflows/_pr-run-checks.yml", import.meta.url));
const PIN = /run-checks\.yml@(main)/.exec(readFileSync(WORKFLOW, "utf8"))[1];
const mainTip = () =>
  execFileSync(
    "git",
    ["ls-remote", "https://github.com/melodic-software/ci-workflows.git", "refs/heads/main"],
    { encoding: "utf8" },
  ).split("\t")[0];

test("a pinned file is read by git fetch into its own cache, whatever GIT_DIR the caller exports", () => {
  const dir = mkdtempSync(join(tmpdir(), "ci-workflows-at-pin-test-"));
  try {
    const caller = join(dir, "caller.git");
    execFileSync("git", ["init", "-q", "--bare", caller]);
    const out = spawnSync(
      process.execPath,
      [
        "--input-type=module",
        "-e",
        "const m = await import(process.argv[1]); process.stdout.write(await m.fetchAtPin(process.argv[2], '.github/actions/check-machine-paths/action.yml'));",
        MODULE,
        PIN,
      ],
      { encoding: "utf8", env: { ...process.env, GIT_DIR: caller, TMPDIR: dir } },
    );
    assert.equal(out.status, 0, out.stderr);
    assert.match(out.stdout, /^name: /m);
    assert.ok(
      readdirSync(join(dir, "ci-workflows-at-pin")).some(
        (sha) =>
          /^[0-9a-f]{40}$/.test(sha) && existsSync(join(dir, "ci-workflows-at-pin", sha, "ready")),
      ),
      "the commit's cache is written",
    );
    assert.equal(
      existsSync(join(caller, "shallow")),
      false,
      "the caller's repository gains no shallow file",
    );
    assert.equal(
      execFileSync("git", ["--git-dir", caller, "count-objects"], { encoding: "utf8" }).trim(),
      "0 objects, 0 kilobytes",
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("main is resolved to its tip's full sha before anything is cached, for the contract read too", () => {
  const dir = mkdtempSync(join(tmpdir(), "ci-workflows-at-pin-test-"));
  try {
    const before = mainTip();
    const out = spawnSync(
      process.execPath,
      [
        "--input-type=module",
        "-e",
        "const m = await import(process.argv[1]); process.stdout.write(JSON.stringify(Object.keys(await m.contractAtPin('main')).sort()));",
        MODULE,
      ],
      { encoding: "utf8", env: { ...process.env, TMPDIR: dir } },
    );
    assert.equal(out.status, 0, out.stderr);
    assert.deepEqual(JSON.parse(out.stdout), [
      "HANDOFF_REASONS",
      "handoffReason",
      "isCreditStop",
      "judgeLeg",
      "leg",
      "linesToMessages",
      "next",
      "start",
    ]);
    const tips = [before, mainTip()];
    const cached = readdirSync(join(dir, "ci-workflows-at-pin"));
    assert.ok(
      cached.some((name) => tips.includes(name)),
      `one of ${tips.join(", ")} in ${cached.join(", ")}`,
    );
    assert.ok(
      cached.every((name) => /^[0-9a-f]{40}$/.test(name)),
      cached.join(", "),
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an imported module can read the files beside it until the process ends", () => {
  const dir = mkdtempSync(join(tmpdir(), "ci-workflows-at-pin-test-"));
  try {
    const out = spawnSync(
      process.execPath,
      [
        "--input-type=module",
        "-e",
        "const m = await import(process.argv[1]); const { readCheckDefaults } = await m.importAtPin('main', '.github/actions/resolve-run-checks-options/check-defaults.ts', ['package.json', 'packages/automation-core', '.github/actions']); process.stdout.write(JSON.stringify(readCheckDefaults()));",
        MODULE,
      ],
      { encoding: "utf8", env: { ...process.env, TMPDIR: dir } },
    );
    assert.equal(out.status, 0, out.stderr);
    assert.ok(JSON.parse(out.stdout).runChecks, out.stdout);
    assert.deepEqual(
      readdirSync(dir),
      ["ci-workflows-at-pin"],
      "the module's folder is gone after the process",
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a git read that keeps failing is tried three times, 2 s then 4 s apart, and its last error is raised", {
  skip: process.platform === "win32",
}, () => {
  const dir = mkdtempSync(join(tmpdir(), "ci-workflows-at-pin-test-"));
  try {
    writeFileSync(
      join(dir, "git"),
      '#!/usr/bin/env bash\ncase " $* " in *" ls-remote "* | *" fetch "*) echo call >>"$CALLS"; echo "fatal: no route" >&2; exit 128 ;; esac\n',
      { mode: 0o755 },
    );
    const sha = "a".repeat(40);
    for (const [ref, what] of [
      ["main", "git ls-remote of ci-workflows main"],
      [sha, `git fetch of ci-workflows ${sha}`],
    ]) {
      const calls = join(dir, `calls-${ref}`);
      const out = spawnSync(
        process.execPath,
        [
          "--input-type=module",
          "-e",
          "const waits = []; Atomics.wait = (...args) => waits.push(args[3]); const m = await import(process.argv[1]); const error = await m.fetchAtPin(process.argv[2], 'README.md').catch((thrown) => thrown.message); process.stdout.write(JSON.stringify({ error, waits }));",
          MODULE,
          ref,
        ],
        {
          encoding: "utf8",
          env: {
            ...process.env,
            PATH: `${dir}${delimiter}${process.env.PATH}`,
            CALLS: calls,
            TMPDIR: dir,
          },
        },
      );
      assert.equal(out.status, 0, out.stderr);
      assert.deepEqual(JSON.parse(out.stdout), {
        error: `${what} failed: fatal: no route`,
        waits: [2000, 4000],
      });
      assert.equal(readFileSync(calls, "utf8"), "call\n".repeat(3));
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a ref that is neither main nor a full commit sha is refused before any fetch", async () => {
  const { fetchAtPin } = await import(MODULE);
  await assert.rejects(fetchAtPin("v1", "README.md"), /neither main nor a full commit sha/);
});
