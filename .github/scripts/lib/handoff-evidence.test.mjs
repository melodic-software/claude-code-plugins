// test-scope: .github/workflows/*.yml
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { test } from "node:test";
import { WAIT_BUDGET_SECONDS } from "../../actions/log-api-budget/rate-guard.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";

const SCRIPT = fileURLToPath(new URL("./handoff-evidence.sh", import.meta.url));
const FIRST = "repos/o/r/actions/runs/7/jobs?filter=latest&per_page=100";
const SECOND = "https://api.github.com/repositories/9/actions/runs/7/jobs?filter=latest&per_page=100&page=2";

const answer = (status, headers = {}, body) =>
  [`HTTP/2.0 ${status}`, ...Object.entries(headers).map(([name, value]) => `${name}: ${value}`), "", body === undefined ? "" : JSON.stringify(body)].join("\r\n");
const listing = (...jobs) => ({ total_count: jobs.length, jobs });

const BROKER = { name: "Fix Docs / Check Broker", conclusion: "success", steps: [] };
const UNLISTED = { name: "Fix Docs / Report", conclusion: "success", steps: [] };
const POSTED = { name: "Fix Docs / Report", conclusion: "success", steps: [{ name: "Post the check run", conclusion: "success" }] };

function run(answers, delays = "0 0 0", { calls = "fix-docs", draw, runnerTemp, env = {}, facts = ["posted"], marker = false } = {}) {
  const dir = tempDir("handoff-evidence-");
  try {
    const bin = join(dir, "bin");
    mkdirSync(bin);
    answers.forEach(([text, code], index) => {
      writeFileSync(join(dir, `answer-${index + 1}`), text);
      writeFileSync(join(dir, `status-${index + 1}`), String(code));
    });
    writeFileSync(
      join(bin, "gh"),
      "#!/usr/bin/env bash\n" +
        `n=$(($(cat "${dir}/calls" 2>/dev/null || echo 0) + 1))\necho "$n" >"${dir}/calls"\n` +
        `printf '%s\\n' "$*" >>"${dir}/args"\ncat "${dir}/answer-$n" 2>/dev/null\n` +
        `exit "$(cat "${dir}/status-$n" 2>/dev/null || echo 1)"\n`,
    );
    chmodSync(join(bin, "gh"), 0o755);
    writeFileSync(
      join(bin, "node"),
      `#!/usr/bin/env bash\n[[ $* != *createRateLimitLatch* ]] || echo latch >>"${dir}/latches"\nexec "${process.execPath}" "$@"\n`,
    );
    chmodSync(join(bin, "node"), 0o755);
    if (draw !== undefined) {
      writeFileSync(
        join(bin, "shuf"),
        `#!/usr/bin/env bash\nprintf '%s\\n' "$2" >>"${dir}/ranges"\ntop=\${2#*-}\necho "$((top < ${draw} ? top : ${draw}))"\n`,
      );
      writeFileSync(join(bin, "sleep"), `#!/usr/bin/env bash\nprintf '%s\\n' "$1" >>"${dir}/sleeps"\n`);
      chmodSync(join(bin, "shuf"), 0o755);
      chmodSync(join(bin, "sleep"), 0o755);
    }
    const output = join(dir, "output");
    writeFileSync(output, "");
    const result = spawnSync("bash", [SCRIPT, ...facts], {
      encoding: "utf8",
      env: {
        ...process.env,
        PATH: `${bin}:${process.env.PATH}`,
        RUNNER_TEMP: runnerTemp === true ? dir : "",
        GH_TOKEN: "t",
        GITHUB_REPOSITORY: "o/r",
        GITHUB_RUN_ID: "7",
        GITHUB_OUTPUT: output,
        CALLS: calls,
        ...(delays === null ? { HANDOFF_EVIDENCE_DELAYS: undefined } : { HANDOFF_EVIDENCE_DELAYS: delays }),
        ...(marker ? { LANE_HOLD_MARKER: join(dir, "lane-hold", "pr-refine") } : {}),
        ...env,
      },
    });
    const read = (name) => (existsSync(join(dir, name)) ? readFileSync(join(dir, name), "utf8") : "");
    const lines = (name) => read(name).split("\n").filter(Boolean);
    return { status: result.status, stdout: result.stdout, stderr: result.stderr, output: read("output"), args: lines("args"), ranges: lines("ranges"), sleeps: lines("sleeps").map(Number), latches: lines("latches").length, marker: read("lane-hold/pr-refine") };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("a repeated read sends the page's ETag, and a 304 gives back the body that ETag came with", () => {
  const out = run([
    [answer("200 OK", { Etag: '"e1"' }, listing(UNLISTED)), 0],
    [answer("304 Not Modified", { Etag: '"e1"' }), 1],
    [answer("200 OK", { Etag: '"e2"' }, listing(POSTED)), 0],
  ]);
  assert.equal(out.status, 0, out.stdout + out.stderr);
  assert.deepEqual(out.args, [`api -i ${FIRST}`, `api -i ${FIRST} -H If-None-Match: "e1"`, `api -i ${FIRST} -H If-None-Match: "e1"`]);
  assert.match(out.stdout, /^Read 1: missing: Fix Docs \/ Report has no steps listed; reading again in 0s$/m);
  assert.match(out.stdout, /^Read 2: missing: Fix Docs \/ Report has no steps listed; reading again in 0s$/m, "the 304 kept the stored body");
  assert.match(out.stdout, /^handoff evidence: posted=true \(3 reads\)$/m);
  assert.equal(out.output, "posted=true\n");
});

test("a call skipped whole reads posted false at once, and its subscription call's posted check answers for the round", () => {
  const skipped = { name: "Address Feedback", conclusion: "skipped", steps: [] };
  const subscription = { name: "Address Feedback Subscription / Report", conclusion: "success", steps: [{ name: "Post the check run", conclusion: "success" }] };
  const alone = run([[answer("200 OK", {}, listing(skipped)), 0]], "0 0 0", { calls: "address-feedback" });
  assert.equal(alone.status, 0, alone.stdout + alone.stderr);
  assert.equal(alone.output, "posted=false\n");
  assert.equal(alone.args.length, 1, "one read");
  const both = run([[answer("200 OK", {}, listing(skipped, subscription)), 0]], "0 0 0", { calls: "address-feedback address-feedback-subscription" });
  assert.equal(both.status, 0, both.stdout + both.stderr);
  assert.equal(both.output, "posted=true\n");
});

test("a run started before the rename is read by its job ids", () => {
  const out = run([[answer("200 OK", {}, listing({ ...POSTED, name: "fix-docs / report" })), 0]]);
  assert.equal(out.status, 0, out.stdout + out.stderr);
  assert.equal(out.output, "posted=true\n");
});

test("the broker jobs are read under their current and earlier names and ids", () => {
  const ask = [{ name: "Ask the broker whether the lane may run", conclusion: "success" }];
  for (const [check, allow] of [
    ["Fix Docs / Broker Check", "Fix Docs / Broker Allowed"],
    ["fix-docs / broker-check", "fix-docs / broker-allowed"],
    ["Fix Docs / Check Broker", "Fix Docs / Record Broker Allow"],
    ["fix-docs / check-broker", "fix-docs / record-broker-allow"],
  ]) {
    const allowed = run([[answer("200 OK", {}, listing({ name: allow, conclusion: "success", steps: [] })), 0]], "0", { facts: ["allowed"] });
    assert.equal(allowed.output, "allowed=true\n", `${allow}: ${allowed.stdout}`);
    const checked = run([[answer("200 OK", {}, listing({ name: check, conclusion: "success", steps: ask })), 0]], "0", { facts: ["allowed"] });
    assert.equal(checked.output, "allowed=true\n", `${check}: ${checked.stdout}`);
  }
  const other = run([[answer("200 OK", {}, listing({ name: "Fix Docs / Check Brokers", conclusion: "success", steps: ask })), 0]], "0", { facts: ["allowed"] });
  assert.equal(other.output, "allowed=false\n", "a job of another name is no broker check");
});

test("every call a workflow names is read under that job's display name", () => {
  const dir = new URL("../../workflows/", import.meta.url);
  for (const file of ["pr-refine.yml", "pr-unblock.yml", "work-resolve-issue.yml"]) {
    const text = readFileSync(new URL(file, dir), "utf8");
    const calls = new Set([...text.matchAll(/^ +CALLS: ([\w -]+)$/gm)].flatMap((match) => match[1].split(" ")));
    assert.ok(calls.size > 0, file);
    for (const call of calls) {
      const display = new RegExp(`^ {2}${call}:\\n {4}name: (.+)$`, "m").exec(text)?.[1];
      assert.ok(display, `${file} has no named ${call} job`);
      const out = run([[answer("200 OK", {}, listing({ ...POSTED, name: `${display} / Report` })), 0]], "0", { calls: call });
      assert.equal(out.output, "posted=true\n", `${file} ${call}: ${out.stdout}`);
    }
  }
});

test("each page of the listing is read through its Link and keeps its own ETag", () => {
  const next = `<${SECOND}>; rel="next", <${SECOND}>; rel="last"`;
  const prev = `<https://api.github.com/repositories/9/actions/runs/7/jobs?filter=latest&per_page=100&page=1>; rel="prev"`;
  const out = run([
    [answer("200 OK", { Etag: '"p1"', Link: next }, listing(BROKER)), 0],
    [answer("200 OK", { Etag: '"p2"', Link: prev }, listing(UNLISTED)), 0],
    [answer("304 Not Modified", { Etag: '"p1"' }), 1],
    [answer("200 OK", { Etag: '"p3"', Link: prev }, listing(POSTED)), 0],
  ]);
  assert.equal(out.status, 0, out.stdout + out.stderr);
  assert.deepEqual(out.args, [`api -i ${FIRST}`, `api -i ${SECOND}`, `api -i ${FIRST} -H If-None-Match: "p1"`, `api -i ${SECOND} -H If-None-Match: "p2"`]);
  assert.equal(out.output, "posted=true\n");
});

test("a page that came with no ETag is read again unconditionally, and one answered other than 200 or 304 is a failed read", () => {
  const out = run([
    [answer("200 OK", {}, listing(UNLISTED)), 0],
    [answer("502 Bad Gateway", {}, { message: "Server Error" }), 1],
    [answer("200 OK", { Etag: '"e1"' }, listing(POSTED)), 0],
  ]);
  assert.equal(out.status, 0, out.stdout + out.stderr);
  assert.deepEqual(out.args, [`api -i ${FIRST}`, `api -i ${FIRST}`, `api -i ${FIRST}`]);
  assert.match(out.stdout, /^Read 2: the jobs read failed; reading again in 0s$/m);
  assert.equal(out.output, "posted=true\n");
});

test("a 200 whose body was cut off or is empty is a failed read, not a listing of no jobs, and its ETag is not kept", () => {
  const out = run([
    [answer("200 OK", { Etag: '"e1"' }), 1],
    [answer("200 OK", { Etag: '"e2"' }), 0],
    [answer("200 OK", { Etag: '"e3"' }, listing(POSTED)), 0],
  ]);
  assert.equal(out.status, 0, out.stdout + out.stderr);
  assert.deepEqual(out.args, [`api -i ${FIRST}`, `api -i ${FIRST}`, `api -i ${FIRST}`]);
  assert.match(out.stdout, /^Read 1: the jobs read failed; reading again in 0s$/m);
  assert.match(out.stdout, /^Read 2: the jobs read failed; reading again in 0s$/m);
  assert.equal(out.output, "posted=true\n");
});

test("a listing still unread after the last delay fails with no output, outside pr-refine's fix-docs calls", () => {
  const failed = answer("502 Bad Gateway", {}, { message: "Server Error" });
  const out = run([[failed, 1], [failed, 1]], "0", { calls: "fix-ci" });
  assert.equal(out.status, 1);
  assert.equal(out.args.length, 2);
  assert.match(out.stdout, /^::error::handoff evidence for fix-ci still missing after 2 reads: the jobs read failed$/m);
  assert.equal(out.output, "");
});

const UNSETTLED = Array.from({ length: 20 }, () => [answer("200 OK", {}, listing(UNLISTED)), 0]);

test("each wait is a random draw from 0 to its cap, and reads go on at the last cap until the waits fill the window", () => {
  const top = run(UNSETTLED, null, { draw: 1000 });
  assert.deepEqual(top.ranges, ["0-15", "0-30", "0-60", "0-90", "0-120"]);
  assert.deepEqual(top.sleeps, [15, 30, 60, 90, 120], "the draw is what is slept");
  assert.equal(top.args.length, 6, "the caps' sum is reached: one read and five more");
  const mid = run(UNSETTLED, null, { draw: 40 });
  assert.deepEqual(mid.sleeps, [15, 30, 40, 40, 40, 40, 40, 40, 40]);
  assert.deepEqual(mid.ranges.slice(5), ["0-120", "0-120", "0-120", "0-120"]);
  assert.equal(mid.args.length, 10);
});

test("draws that never fill the window stop at twelve reads", () => {
  const out = run(UNSETTLED, null, { draw: 0 });
  assert.equal(out.args.length, 12);
  assert.deepEqual(out.sleeps, Array(11).fill(0));
});

const BROKEN = [answer("502 Bad Gateway", {}, { message: "Server Error" }), 1];

test("pr-refine's fix-docs calls hold green with a notice after three failed reads, and write no output", () => {
  for (const calls of ["fix-docs", "fix-docs-subscription"]) {
    const out = run([BROKEN, BROKEN, BROKEN, BROKEN, BROKEN], "0 0 0 0 0", { calls });
    assert.equal(out.status, 0, calls);
    assert.equal(out.args.length, 3, calls);
    assert.match(out.stdout, new RegExp(`^::notice title=Handoff evidence hold::handoff evidence for ${calls} still missing after 3 reads: the jobs read failed; no fallback starts, and the next dispatcher tick sends the PR again$`, "m"));
    assert.doesNotMatch(out.stdout, /::error::/);
    assert.equal(out.output, "");
  }
});

test("a hold job's held read writes its lane-hold marker; a read that settles or fails closed writes none", () => {
  const held = run([BROKEN, BROKEN, BROKEN], "0 0 0", { marker: true });
  assert.equal(held.status, 0);
  assert.equal(held.marker, "pr-refine 7\n", "the marker names the lane and the run");
  const settled = run([[answer("200 OK", {}, listing(POSTED)), 0]], "0", { marker: true });
  assert.equal(settled.output, "posted=true\n");
  assert.equal(settled.marker, "", "a settled read holds nothing");
  const closed = run([BROKEN, BROKEN], "0", { calls: "fix-ci", marker: true });
  assert.equal(closed.status, 1);
  assert.equal(closed.marker, "", "a red read is no hold");
});

test("a listing that stays unsettled is no failed read: fix-docs reads on through every wait, and the opt-in ends it as the lag notice", () => {
  const out = run(UNSETTLED.slice(0, 6), "0 0 0 0 0", { env: { HANDOFF_EVIDENCE_LAG: "notice" } });
  assert.equal(out.status, 0);
  assert.equal(out.args.length, 6);
  assert.match(out.stdout, /^::notice::.*after 6 reads: missing: Fix Docs \/ Report has no steps listed; the outputs stay empty$/m);
  assert.equal(out.output, "");
});

test("a fix-docs call whose lag and failed reads mix ends on what its last read found", () => {
  const LAG = UNSETTLED[0];
  const env = { HANDOFF_EVIDENCE_LAG: "notice" };
  const lagLast = run([LAG, BROKEN, LAG], "0 0", { env });
  assert.equal(lagLast.status, 0);
  assert.match(lagLast.stdout, /^::notice::.*after 3 reads: missing: .*; the outputs stay empty$/m);
  assert.doesNotMatch(lagLast.stdout, /Handoff evidence hold/);
  const failLast = run([LAG, BROKEN, LAG, BROKEN], "0 0 0", { env });
  assert.equal(failLast.status, 0);
  assert.match(failLast.stdout, /^::notice title=Handoff evidence hold::.*after 4 reads: the jobs read failed;/m);
  const counted = run([BROKEN, LAG, BROKEN, LAG, BROKEN, LAG], "0 0 0 0 0 0", { env });
  assert.equal(counted.args.length, 5, "the third failed read ends it, with lag reads between");
  assert.match(counted.stdout, /^::notice title=Handoff evidence hold::.*after 5 reads: the jobs read failed;/m);
  for (const out of [lagLast, failLast, counted]) {
    assert.doesNotMatch(out.stdout, /::error::/);
    assert.equal(out.output, "");
  }
  const noOptIn = run([BROKEN, LAG], "0");
  assert.equal(noOptIn.status, 1, "a last read that got the listing needs the opt-in");
  assert.match(noOptIn.stdout, /^::error::.*after 2 reads: missing: /m);
  const settled = run([LAG, BROKEN, [answer("200 OK", {}, listing(POSTED)), 0]], "0 0", { env });
  assert.equal(settled.output, "posted=true\n");
});

test("every other caller still fails closed after six failed reads, a list of calls holding fix-docs included", () => {
  for (const calls of ["fix-ci", "resolve-issue", "fix-docs fix-ci", "fix-docs-rung-up"]) {
    const out = run(Array(8).fill(BROKEN), "0 0 0 0 0 0 0", { calls });
    assert.equal(out.status, 1, calls);
    assert.equal(out.args.length, 6, calls);
    assert.match(out.stdout, /^::error::handoff evidence for /m);
    assert.doesNotMatch(out.stdout, /::notice/);
  }
});

test("a rate limit holds fix-docs under the gh wrapper: one request, a notice and no error; another call still gets the error", () => {
  const reset = Math.floor(Date.now() / 1000) + 900;
  const limited = [answer("403 Forbidden", { "X-Ratelimit-Limit": 1000, "X-Ratelimit-Remaining": 0, "X-Ratelimit-Reset": reset, "X-Ratelimit-Resource": "core" }, { message: "API rate limit exceeded for installation ID 1." }), 1];
  const held = run([limited], "0 0 0 0 0", { runnerTemp: true });
  assert.equal(held.status, 0, held.stdout + held.stderr);
  assert.equal(held.args.length, 1, "the stop refuses every later read");
  assert.match(held.stderr, /^::notice::.*hit GitHub's core API rate limit/m);
  assert.doesNotMatch(held.stdout + held.stderr, /::error::/);
  const other = run([limited], "0 0 0 0 0", { calls: "fix-ci", runnerTemp: true });
  assert.equal(other.status, 1);
  assert.equal(other.args.length, 1);
  assert.match(other.stderr, /^::error::.*hit GitHub's core API rate limit/m);
  assert.match(other.stdout, /^::error::handoff evidence for fix-ci still missing after \d+ reads: the jobs read failed: GitHub's core API rate limit holds until /m, "the error names the rate limit");
});

const limitedUntil = (reset) => [
  answer("403 Forbidden", { "X-Ratelimit-Limit": 1000, "X-Ratelimit-Remaining": 0, "X-Ratelimit-Reset": reset, "X-Ratelimit-Resource": "core" }, { message: "API rate limit exceeded for installation ID 1." }),
  1,
];
const LANE_POSTED = { name: "Resolve Issue Subscription / Report", conclusion: "success", steps: [{ name: "Post the check run", conclusion: "success" }] };

test("with API_BUDGET_WAIT_SECONDS set, a read the rate limit refused waits for the reset and reads again", () => {
  const reset = Math.floor(Date.now() / 1000) + 2;
  const out = run([limitedUntil(reset), [answer("200 OK", {}, listing(LANE_POSTED)), 0]], "0 0 0 0 0", {
    calls: "resolve-issue-subscription",
    runnerTemp: true,
    env: { API_BUDGET_WAIT_SECONDS: String(WAIT_BUDGET_SECONDS.workResolveIssue) },
  });
  assert.equal(out.status, 0, out.stdout + out.stderr);
  assert.equal(out.args.length, 2, "one refused read, one after the reset");
  assert.match(out.stdout, /^::notice::GET \/repos\/o\/r\/actions\/runs\/7\/jobs waits \d+s for GitHub's rate limit to reset/m);
  assert.equal(out.output, "posted=true\n");
});

test("with API_BUDGET_WAIT_SECONDS set, a reset past the wait budget but inside the reads' window keeps reading on the delays", () => {
  const out = run([limitedUntil(Math.floor(Date.now() / 1000) + 90)], "60 60", {
    calls: "resolve-issue-subscription",
    runnerTemp: true,
    draw: 0,
    env: { API_BUDGET_WAIT_SECONDS: "60" },
  });
  assert.doesNotMatch(out.stdout, /waits \d+s/, "90 s is past the guard's 60 s budget");
  assert.match(out.stdout, /^Read 1: the jobs read failed: GitHub's core API rate limit holds until \S+; reading again in 0s$/m);
  assert.match(out.stdout, /^Read 2: /m);
  assert.ok(out.latches >= 2, `a wait that did not happen is not spent, so read 2 tries it again (${out.latches} tries)`);
});

test("with API_BUDGET_WAIT_SECONDS set, a reset past the wait budget ends the reads at once and names the rate limit", () => {
  const out = run([limitedUntil(Math.floor(Date.now() / 1000) + 3000)], "0 0 0 0 0", {
    calls: "resolve-issue-subscription",
    runnerTemp: true,
    env: { API_BUDGET_WAIT_SECONDS: String(WAIT_BUDGET_SECONDS.workResolveIssue) },
  });
  assert.equal(out.status, 1);
  assert.equal(out.args.length, 1);
  assert.doesNotMatch(out.stdout, /waits \d+s/);
  assert.match(out.stdout, /^::error::handoff evidence for resolve-issue-subscription still missing after 1 reads: the jobs read failed: GitHub's core API rate limit holds until /m);
  assert.doesNotMatch(out.stdout, /^Read 2/m, "no read follows the refusal");
  assert.equal(out.output, "");
});

const lagged = () => [
  [answer("200 OK", {}, listing(UNLISTED)), 0],
  [answer("200 OK", {}, listing(UNLISTED)), 0],
];
function refineJobEnv(name) {
  const blocks = readFileSync(new URL("../../workflows/pr-refine.yml", import.meta.url), "utf8").split(/^(?=  [\w-]+:$)/m);
  const value = /^ {6}HANDOFF_EVIDENCE_LAG: (\S+)$/m.exec(blocks.find((block) => block.startsWith(`  ${name}:`)))?.[1];
  return value ? { HANDOFF_EVIDENCE_LAG: value } : {};
}

test("only the fix-docs handoff jobs and the upload-key-credit-markers jobs name HANDOFF_EVIDENCE_LAG", () => {
  const dir = new URL("../../workflows/", import.meta.url);
  const text = (file) => readFileSync(new URL(file, dir), "utf8");
  const files = readdirSync(dir).filter((file) => /\.ya?ml$/.test(file) && text(file).includes("HANDOFF_EVIDENCE_LAG"));
  const unblockKeyed = ["pr-unblock-address-feedback.yml", "pr-unblock-fix-ci.yml", "pr-unblock-resolve-conflicts.yml", "pr-unblock-review-dependency.yml"];
  assert.deepEqual(files, ["intake-triage.yml", "pr-refine.yml", ...unblockKeyed, "pr-unblock.yml", "work-resolve-issue.yml"]);
  const jobsNaming = (file) =>
    text(file).split(/^(?=  [\w-]+:$)/m).filter((block) => block.includes("HANDOFF_EVIDENCE_LAG")).map((block) => /^ {2}([\w-]+):$/m.exec(block)?.[1]);
  assert.deepEqual(jobsNaming("pr-refine.yml"), ["fix-docs-handoff", "upload-key-credit-markers", "fix-docs-subscription-handoff"]);
  for (const file of ["pr-unblock.yml", ...unblockKeyed]) assert.deepEqual(jobsNaming(file), ["upload-key-credit-markers"], file);
  assert.deepEqual(jobsNaming("work-resolve-issue.yml"), ["upload-key-credit-markers"]);
  assert.deepEqual(jobsNaming("intake-triage.yml"), ["upload-key-credit-markers"]);
});

test("a fact still unsettled in a listing that was read fails with no output by default", () => {
  const out = run(lagged(), "0");
  assert.equal(out.status, 1);
  assert.match(out.stdout, /^::error::handoff evidence for fix-docs still missing after 2 reads: missing: Fix Docs \/ Report has no steps listed$/m);
  assert.equal(out.output, "");
});

for (const name of ["fix-docs-handoff", "fix-docs-subscription-handoff"]) {
  test(`${name}: a listing that lags past the last read ends as a notice with no output`, () => {
    const out = run(lagged(), "0", { env: refineJobEnv(name) });
    assert.equal(out.status, 0, out.stdout + out.stderr);
    assert.match(out.stdout, /^::notice::handoff evidence for fix-docs still missing after 2 reads: missing: Fix Docs \/ Report has no steps listed; the outputs stay empty$/m);
    assert.doesNotMatch(out.stdout, /::error::/);
    assert.equal(out.output, "", "an empty output starts no later leg");
  });

  test(`${name}: a read that failed fails under the opt-in outside the fix-docs calls and holds on them; a fact the script does not know still fails`, () => {
    const env = refineJobEnv(name);
    const failed = answer("403 Forbidden", {}, { message: "Resource not accessible by integration" });
    const unread = run([[failed, 1], [failed, 1]], "0", { env, calls: "fix-ci" });
    assert.equal(unread.status, 1);
    assert.match(unread.stdout, /^::error::handoff evidence for fix-ci still missing after 2 reads: the jobs read failed$/m);
    assert.equal(unread.output, "");
    const notJson = [answer("200 OK", {}).replace(/\r\n$/, "\r\n[1]"), 0];
    const unparsed = run([notJson, notJson], "0", { env, calls: "fix-ci" });
    assert.equal(unparsed.status, 1);
    assert.equal(unparsed.output, "");
    for (const answers of [[[failed, 1], [failed, 1]], [notJson, notJson]]) {
      const held = run(answers, "0", { env });
      assert.equal(held.status, 0);
      assert.match(held.stdout, /^::notice title=Handoff evidence hold::handoff evidence for fix-docs still missing after 2 reads: the jobs read failed;/m);
      assert.equal(held.output, "");
    }
    const usage = run([], "0", { env, facts: ["nonsense"] });
    assert.equal(usage.status, 2);
    assert.match(usage.stdout, /^::error::unknown handoff fact: nonsense$/m);
  });
}
