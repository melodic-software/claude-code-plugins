// test-scope: .github/workflows/actions.lock .github/workflows/_pr-run-checks.yml
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { lockedCommit } from "./ci-workflows-at-pin.mjs";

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

test("a contract is read by git fetch into its own cache, whatever GIT_DIR the caller exports", () => {
  const dir = mkdtempSync(join(tmpdir(), "ci-workflows-at-pin-test-"));
  try {
    const caller = join(dir, "caller.git");
    execFileSync("git", ["init", "-q", "--bare", caller]);
    const out = spawnSync(
      process.execPath,
      [
        "--input-type=module",
        "-e",
        "const m = await import(process.argv[1]); const contract = await m.contractAtPin(process.argv[2]); process.stdout.write(typeof contract.leg);",
        MODULE,
        PIN,
      ],
      { encoding: "utf8", env: { ...process.env, GIT_DIR: caller, TMPDIR: dir } },
    );
    assert.equal(out.status, 0, out.stderr);
    assert.equal(out.stdout, "function");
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
        "const m = await import(process.argv[1]); await m.contractAtPin('main');",
        MODULE,
      ],
      { encoding: "utf8", env: { ...process.env, TMPDIR: dir } },
    );
    assert.equal(out.status, 0, out.stderr);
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
          "const waits = []; Atomics.wait = (...args) => waits.push(args[3]); const m = await import(process.argv[1]); const error = await m.contractAtPin(process.argv[2]).catch((thrown) => thrown.message); process.stdout.write(JSON.stringify({ error, waits }));",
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
  const { contractAtPin } = await import(MODULE);
  await assert.rejects(contractAtPin("v1"), /neither main nor a full commit sha/);
});

test("a lock file without a ci-workflows commit fails with the fix and what is not one", () => {
  const locked = (commit) =>
    `dependencies:\n    'melodic-software/ci-workflows@main':\n        ref: 'main'\n        commit: '${commit}'\n`;
  assert.equal(lockedCommit(locked(`sha1-${"a".repeat(40)}`)), "a".repeat(40));
  for (const lock of ["", locked("sha1-abc")]) {
    assert.throws(
      () => lockedCommit(lock),
      /^Error: \.github\/workflows\/actions\.lock names no commit .* Fix: run `git checkout origin\/main -- \.github\/workflows\/actions\.lock`, then `gh actions-lock --no-narrow --no-interactive`.* Not a fix: /,
    );
  }
});
