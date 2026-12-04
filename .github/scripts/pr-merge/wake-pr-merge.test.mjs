import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";

const SCRIPT = fileURLToPath(new URL("./wake-pr-merge.bash", import.meta.url));
const SAMPLE = JSON.parse(readFileSync(new URL("./fixtures/pull-read-sample.json", import.meta.url), "utf8"));
const APP = "5";
const OWNER = 153232337;
const HEAD = "b".repeat(40);
const DISPATCH = "workflow run pr-merge.yml -R o/r --ref main -f pr=7";
const DEQUEUE = `${DISPATCH} -f verdict=fail -f head=${HEAD}`;

function run(call, { pull, appId = APP, trusted, dispatchFails = false } = {}) {
  const dir = tempDir("wake-pr-merge-");
  try {
    mkdirSync(join(dir, "bin"));
    const list = join(dir, "trusted-actors.json");
    writeFileSync(list, JSON.stringify({ version: 1, actors: [{ id: OWNER, login: "owner", kind: "human" }, { id: 6, login: "helper[bot]", kind: "bot" }] }));
    if (pull) writeFileSync(join(dir, "pull.json"), JSON.stringify(pull));
    writeFileSync(
      join(dir, "bin", "gh"),
      [
        "#!/usr/bin/env bash",
        `printf '%s\\n' "$*" >>"${dir}/log"`,
        'if [ "$1" = api ]; then',
        `  [ -f "${dir}/pull.json" ] || exit 1`,
        `  exec jq -r "$4" "${dir}/pull.json"`,
        "fi",
        dispatchFails ? "exit 1" : "",
        "",
      ].join("\n"),
      { mode: 0o755 },
    );
    const result = spawnSync("bash", ["--noprofile", "--norc", "-c", `set -euo pipefail\n. '${SCRIPT}'\nrc=0\n${call} || rc=$?\necho "rc=$rc"`], {
      env: {
        PATH: `${join(dir, "bin")}:${process.env.PATH}`,
        GITHUB_REPOSITORY: "o/r",
        LANES_APP_ID: appId,
        TRUSTED_ACTORS_PATH: trusted ?? list,
        WAKE_TITLE: "test wake",
        WAKE_JOB: "wake-test",
      },
      encoding: "utf8",
    });
    assert.equal(result.status, 0, result.stderr);
    const log = existsSync(join(dir, "log")) ? readFileSync(join(dir, "log"), "utf8") : "";
    return { stdout: result.stdout, rc: Number(/^rc=(\d+)$/m.exec(result.stdout)[1]), calls: log.split("\n").filter(Boolean) };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const wake = (answer, { verdict = "", head = "", ...options } = {}) => run(`wake_pr_merge 7 '${answer}' '${verdict}' '${head}'`, options);

test("wake_pr_read reads author id and type, armed, held by do-not-merge, and draft from one pull request read", () => {
  const read = (pull) => run("wake_pr_read 7", { pull });
  const plain = read(SAMPLE);
  assert.equal(plain.stdout, `${OWNER} User false false null\nrc=0\n`);
  assert.match(plain.calls[0], /^api repos\/o\/r\/pulls\/7 --jq /);
  assert.equal(read({ ...SAMPLE, auto_merge: { merge_method: "squash" } }).stdout, `${OWNER} User true false null\nrc=0\n`);
  assert.equal(read({ ...SAMPLE, labels: [{ name: "lanes" }, { name: "do-not-merge" }] }).stdout, `${OWNER} User false true null\nrc=0\n`);
  assert.equal(read({ ...SAMPLE, draft: true }).stdout, `${OWNER} User false false true\nrc=0\n`);
  assert.equal(read(undefined).rc, 1, "a failed read fails");
});

test("a lanes App or trusted person pull request, unarmed and unheld, gets one dispatch", () => {
  for (const answer of [`${APP} Bot false false false`, `${APP} Bot false false true`, `${OWNER} User false false false`]) {
    const out = wake(answer);
    assert.equal(out.rc, 0, answer);
    assert.deepEqual(out.calls, [DISPATCH], answer);
    assert.match(out.stdout, /^::notice title=test wake::pr=7 pr-merge dispatched$/m, answer);
  }
  assert.match(wake(`${APP} Bot false false false`, { verdict: "pass" }).stdout, /^::notice title=test wake::pr=7 verdict=pass pr-merge dispatched$/m);
  const failed = wake(`${APP} Bot false false false`, { dispatchFails: true });
  assert.equal(failed.rc, 0, "a failed dispatch still counts as sent");
  assert.match(failed.stdout, /^::warning::wake-test: the pr-merge dispatch for #7 failed; its next scheduled run arms it$/m);
});

test("an author who is neither the lanes App nor a trusted person is not woken", () => {
  for (const answer of ["9 User false false false", "6 User false false false", "8 Bot false false false", `${OWNER} Bot false false false`]) {
    const out = wake(answer);
    assert.equal(out.rc, 1, answer);
    assert.deepEqual(out.calls, [], answer);
    assert.match(out.stdout, /^::notice title=test wake::pr=7 not a lanes App or trusted person pull request; nothing woken$/m, answer);
  }
});

test("a pull request already armed is not woken", () => {
  for (const answer of [`${APP} Bot true false false`, `${OWNER} User true false false`]) {
    const out = wake(answer);
    assert.deepEqual([out.rc, out.calls], [1, []], answer);
    assert.match(out.stdout, /^::notice title=test wake::pr=7 already armed; nothing woken$/m, answer);
  }
});

test("a pull request held by do-not-merge is not woken", () => {
  for (const answer of [`${APP} Bot false true false`, `${OWNER} User false true false`]) {
    const out = wake(answer);
    assert.deepEqual([out.rc, out.calls], [1, []], answer);
    assert.match(out.stdout, /^::notice title=test wake::pr=7 held \(do-not-merge\); nothing woken$/m, answer);
  }
});

test("a trusted person's draft waits for the sweep", () => {
  const out = wake(`${OWNER} User false false true`);
  assert.deepEqual([out.rc, out.calls], [1, []]);
  assert.match(out.stdout, /^::notice title=test wake::pr=7 a draft; nothing woken$/m);
});

test("a fail verdict dispatches the dequeue at the judged head, armed, held or a draft, and only with a judged head", () => {
  for (const answer of [`${APP} Bot true true true`, `${OWNER} User false true true`]) {
    const out = wake(answer, { verdict: "fail", head: HEAD });
    assert.deepEqual([out.rc, out.calls], [0, [DEQUEUE]], answer);
    assert.match(out.stdout, /^::notice title=test wake::pr=7 verdict=fail pr-merge dispatched to dequeue it$/m, answer);
  }
  assert.match(wake("9 User false false false", { verdict: "fail", head: HEAD }).stdout, /verdict=fail not a lanes App or trusted person pull request/);
  for (const head of ["", "null", "b".repeat(39), "B".repeat(40)]) {
    const out = wake(`${APP} Bot false false false`, { verdict: "fail", head });
    assert.deepEqual([out.rc, out.calls], [1, []], head);
    assert.match(out.stdout, /^::warning::wake-test: pr=7 verdict=fail the judging job named no judged head; nothing woken/m, head);
  }
  const failed = wake(`${APP} Bot false false false`, { verdict: "fail", head: HEAD, dispatchFails: true });
  assert.match(failed.stdout, /^::warning::wake-test: the pr-merge dequeue dispatch for #7 failed; ci-status still fails its merge group$/m);
});

test("an unread pull request, an unread trusted-actor list for a User, or no lanes App id fails closed", () => {
  for (const answer of ["", "5", " "]) {
    const out = wake(answer);
    assert.deepEqual([out.rc, out.calls], [1, []], JSON.stringify(answer));
    assert.match(out.stdout, /^::warning::wake-test: pr=7 pull request could not be read; nothing woken/m, JSON.stringify(answer));
  }
  const unread = { trusted: "/nonexistent/trusted-actors.json" };
  const user = wake(`${OWNER} User false false false`, unread);
  assert.deepEqual([user.rc, user.calls], [1, []]);
  assert.match(user.stdout, /^::warning::wake-test: pr=7 trusted-actor list could not be read; nothing woken/m);
  assert.deepEqual(wake(`${APP} Bot false false false`, unread).calls, [DISPATCH], "the lanes App needs no list");
  assert.match(wake("8 Bot false false false", unread).stdout, /not a lanes App or trusted person pull request/, "another Bot needs no list");
  for (const appId of ["", "x", "0"]) {
    const out = wake(`${APP} Bot false false false`, { appId, verdict: "pass" });
    assert.deepEqual([out.rc, out.calls], [1, []], appId);
    assert.match(out.stdout, /^::warning::wake-test: pr=7 verdict=pass AUTOMATION_LANES_APP_SENDER_ID is unset or invalid; nothing woken/m, appId);
  }
});
