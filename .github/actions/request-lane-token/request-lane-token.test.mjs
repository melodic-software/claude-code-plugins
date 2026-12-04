import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { after, before, test } from "node:test";
import { tempDir } from "../../../lib/test-tmp.mjs";

const ACTION = new URL("./action.yml", import.meta.url);
const REPO_ID = "1277265216";

function runScript() {
  const lines = readFileSync(ACTION, "utf8").split("\n");
  const start = lines.findIndex((line) => /^\s+run: \|$/.test(line));
  assert.notEqual(start, -1, "action.yml has a run: | block");
  const keyIndent = lines[start].search(/\S/);
  const body = [];
  for (const line of lines.slice(start + 1)) {
    if (line.trim() !== "" && line.search(/\S/) <= keyIndent) break;
    body.push(line);
  }
  const indent = Math.min(...body.filter((l) => l.trim()).map((l) => l.search(/\S/)));
  return body.map((l) => l.slice(indent)).join("\n");
}

const FAKE_CURL = `#!/usr/bin/env bash
stdin=$(cat)
out="" data="" write="" dump="" url=""
while [ $# -gt 0 ]; do
  case "$1" in
    https://*) url=$1 ;;
    -o) out=$2; shift ;;
    -D) dump=$2; shift ;;
    -w) write=1; shift ;;
    --data-binary) data=$2; shift ;;
  esac
  shift
done
if [ -n "$data" ]; then
  printf '%s\\n' "$stdin" >>"$AUTH_LOG"
  printf '%s' "$data" >"$BODY_LOG"
  n=$(($(wc -l <"$AUTH_LOG")))
  [ -e "$ANSWERS/$n.status" ] || n=$(ls "$ANSWERS" | grep -c '\\.status$')
  cat "$ANSWERS/$n.json" >"$out"
  if [ -n "$dump" ]; then cat "$ANSWERS/$n.headers" >"$dump"; fi
  cat "$ANSWERS/$n.status"
elif [[ $url == */compare/* ]]; then
  printf '%s %s\\n' "$url" "$stdin" >>"$COMPARE_LOG"
  [ -e "$COMPARE" ] || exit 22
  cat "$COMPARE" >"$out"
elif [ -n "$write" ]; then
  printf 204
else
  echo x >>"$OIDC_LOG"
  printf '{"value":"oidc-token-%s"}' "$(($(wc -l <"$OIDC_LOG")))"
fi
`;

const FAKE_SLEEP = `#!/usr/bin/env bash
printf '%s\\n' "$1" >>"$SLEEP_LOG"
`;

let root;
let bin;

before(() => {
  root = tempDir("request-lane-token-");
  bin = path.join(root, "bin");
  mkdirSync(bin);
  writeFileSync(path.join(bin, "curl"), FAKE_CURL);
  chmodSync(path.join(bin, "curl"), 0o755);
  writeFileSync(path.join(bin, "sleep"), FAKE_SLEEP);
  chmodSync(path.join(bin, "sleep"), 0o755);
});

after(() => rmSync(root, { recursive: true, force: true }));

function request({ compare, ...inputs }, ...answers) {
  const dir = mkdtempSync(path.join(root, "run-"));
  const files = Object.fromEntries(["output", "summary"].map((name) => [name, path.join(dir, name)]));
  writeFileSync(files.output, "");
  writeFileSync(files.summary, "");
  const answersDir = path.join(dir, "answers");
  mkdirSync(answersDir);
  const logs = Object.fromEntries(["auth", "oidc", "sleep", "compare"].map((name) => [name, path.join(dir, `${name}.log`)]));
  for (const log of Object.values(logs)) writeFileSync(log, "");
  const env = {
    MODE: "token",
    BROKER_URL: "https://broker.example.net/api/token",
    AUDIENCE: "melodic-lanes-token-broker",
    LANE: "pr-unblock",
    ACTIVITY: "resolve-conflicts",
    PR_NUMBER: "42",
    ISSUE_NUMBER: "",
    DISPATCHER_RUN_ID: "",
    EFFECT: "mutate-branch",
    CONTENTS: "write",
    PULL_REQUESTS: "read",
    ISSUES: "read",
    ACTIONS: "",
    ACTIONS_VARIABLES: "",
    SUPERSEDED_OK: "false",
    PR_WORKFLOW_CHANGE_OK: "false",
    HEAD_SHA: "",
    DEFAULT_BRANCH: "",
    API_TOKEN: "",
    ...inputs,
  };
  const mint = {
    token: "ghs_lane",
    expires_at: "2026-10-11T13:00:00Z",
    mint_id: "5550001-1",
    effect: env.EFFECT,
    permissions: {
      contents: env.CONTENTS,
      pull_requests: env.PULL_REQUESTS,
      issues: env.ISSUES,
      ...(env.ACTIONS ? { actions: env.ACTIONS } : {}),
      ...(env.ACTIONS_VARIABLES ? { actions_variables: env.ACTIONS_VARIABLES } : {}),
    },
    lane: env.LANE,
    activity: env.ACTIVITY,
    repository_ids: [Number(REPO_ID)],
  };
  (answers.length ? answers : [{}]).forEach((answer, i) => {
    const base = path.join(answersDir, String(i + 1));
    writeFileSync(`${base}.status`, answer.status ?? "200");
    writeFileSync(`${base}.json`, JSON.stringify(answer.body ?? { ...mint, ...answer.mint }));
    writeFileSync(`${base}.headers`, answer.headers ?? "HTTP/2 200\r\ncontent-type: application/json\r\n\r\n");
  });
  const compareFile = path.join(dir, "compare.json");
  if (compare !== undefined) writeFileSync(compareFile, JSON.stringify(compare));
  const bodyLog = path.join(dir, "body.json");
  const result = spawnSync("bash", ["-e", "-c", runScript()], {
    encoding: "utf8",
    env: {
      PATH: `${bin}:${process.env.PATH}`,
      ...env,
      ACTIONS_ID_TOKEN_REQUEST_URL: "https://oidc.example.net/token?api-version=2.0",
      ACTIONS_ID_TOKEN_REQUEST_TOKEN: "request-token",
      GITHUB_API_URL: "https://api.github.com",
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      GITHUB_REPOSITORY_ID: REPO_ID,
      GITHUB_OUTPUT: files.output,
      GITHUB_STEP_SUMMARY: files.summary,
      RUNNER_TEMP: dir,
      BODY_LOG: bodyLog,
      AUTH_LOG: logs.auth,
      OIDC_LOG: logs.oidc,
      SLEEP_LOG: logs.sleep,
      COMPARE_LOG: logs.compare,
      COMPARE: compareFile,
      ANSWERS: answersDir,
    },
  });
  const lines = (log) => readFileSync(log, "utf8").split("\n").filter(Boolean);
  return {
    status: result.status,
    stdout: result.stdout,
    body: existsSync(bodyLog) ? readFileSync(bodyLog, "utf8") : null,
    output: readFileSync(files.output, "utf8"),
    summary: readFileSync(files.summary, "utf8"),
    auth: lines(logs.auth),
    compares: lines(logs.compare),
    sleeps: lines(logs.sleep).map(Number),
  };
}

const GITHUB_UNAVAILABLE = {
  status: "503",
  body: { error: "unavailable", reason: "github-unavailable", detail: "GET /repos/melodic-software/claude-code-plugins failed with status 403" },
};
const ISSUE_LANE = { LANE: "work-resolve-issue", ACTIVITY: "resolve-issue", PR_NUMBER: "", ISSUE_NUMBER: "77" };
const BACKOFF = [20, 40];
const JITTER = 20;
const BUDGET = 60;

function assertBackoff(sleeps, count) {
  assert.equal(sleeps.length, count, `sleeps: ${sleeps}`);
  sleeps.forEach((s, i) => {
    assert.ok(s >= 0 && s <= BACKOFF[i], `sleep ${i + 1} is ${s}`);
  });
  assert.ok(sleeps.reduce((a, b) => a + b, 0) <= BUDGET);
}

test("a 503 github-unavailable is retried after backoff, with a fresh OIDC token, until the mint", () => {
  const run = request(ISSUE_LANE, GITHUB_UNAVAILABLE, GITHUB_UNAVAILABLE, {});
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.auth.length, 3);
  assert.deepEqual(run.auth, ["Authorization: Bearer oidc-token-1", "Authorization: Bearer oidc-token-2", "Authorization: Bearer oidc-token-3"]);
  assertBackoff(run.sleeps, 2);
  assert.match(run.output, /^mint-id=5550001-1$/m);
  assert.doesNotMatch(run.stdout, /::error::/);
});

test("a 503 github-unavailable on every attempt fails red after three requests", () => {
  const run = request(ISSUE_LANE, GITHUB_UNAVAILABLE);
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 3);
  assertBackoff(run.sleeps, 2);
  assert.equal(
    run.output,
    "failure-reason=lane-token-denied: the broker answered 503 with reason github-unavailable: GET /repos/melodic-software/claude-code-plugins failed with status 403\n",
  );
});

test("a Retry-After header longer than the backoff sets the wait", () => {
  const run = request(ISSUE_LANE, { ...GITHUB_UNAVAILABLE, headers: "HTTP/2 503\r\nRetry-After: 45\r\n\r\n" }, {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.sleeps, [45]);
});

test("a Retry-After with a leading zero is read as decimal seconds", () => {
  const run = request(ISSUE_LANE, { ...GITHUB_UNAVAILABLE, headers: "HTTP/2 503\r\nRetry-After: 045\r\n\r\n" }, {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.sleeps, [45]);
});

test("a Retry-After past the 1-minute budget fails red at once", () => {
  const run = request(ISSUE_LANE, { ...GITHUB_UNAVAILABLE, headers: "HTTP/2 503\r\nretry-after: 61\r\n\r\n" }, {});
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 1);
  assert.deepEqual(run.sleeps, []);
  assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered 503 with reason github-unavailable/m);
});

const rateLimited = (retryAfter) => ({
  status: "503",
  body: {
    error: "unavailable",
    reason: "github-rate-limited",
    detail: "GET /repos/melodic-software/claude-code-plugins failed with status 403",
    limit: "secondary",
    resource: "core",
    retry_after: retryAfter,
  },
  headers: `HTTP/2 503\r\nRetry-After: ${retryAfter}\r\ncontent-type: application/json\r\n\r\n`,
});

test("a 503 github-rate-limited waits its Retry-After plus jitter, not the backoff ladder", () => {
  const run = request(ISSUE_LANE, rateLimited(30), {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.auth, ["Authorization: Bearer oidc-token-1", "Authorization: Bearer oidc-token-2"]);
  assert.equal(run.sleeps.length, 1);
  assert.ok(run.sleeps[0] >= 30 && run.sleeps[0] <= 30 + JITTER, `sleep is ${run.sleeps[0]}`);
  assert.match(run.output, /^mint-id=5550001-1$/m);
});

test("a 503 github-rate-limited on every attempt fails red after three requests, its waits within the budget", () => {
  const run = request(ISSUE_LANE, rateLimited(20));
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 3);
  assert.equal(run.sleeps.length, 2);
  assert.ok(run.sleeps.every((s) => s >= 20), `sleeps: ${run.sleeps}`);
  assert.ok(run.sleeps.reduce((a, b) => a + b, 0) <= BUDGET, `sleeps: ${run.sleeps}`);
  assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered 503 with reason github-rate-limited: GET \/repos/m);
});

test("a 503 github-rate-limited with no Retry-After waits a minute", () => {
  const run = request(ISSUE_LANE, { ...rateLimited(30), headers: "HTTP/2 503\r\n\r\n" }, {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.sleeps, [60]);
});

test("a second github-rate-limited answer whose wait would pass the budget is not waited", () => {
  const run = request(ISSUE_LANE, { ...rateLimited(30), headers: "HTTP/2 503\r\n\r\n" }, rateLimited(1), {});
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 2);
  assert.deepEqual(run.sleeps, [60]);
  assert.match(run.output, /reason github-rate-limited: .*, past the 1-minute retry budget$/m);
});

test("a github-rate-limited wait that ends inside the 1-minute budget is taken, its jitter cut to fit", () => {
  const run = request(ISSUE_LANE, rateLimited(50), {});
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.sleeps.length, 1);
  assert.ok(run.sleeps[0] >= 50 && run.sleeps[0] <= BUDGET, `sleep is ${run.sleeps[0]}`);
});

test("a github-rate-limited Retry-After past the 1-minute budget fails at once, naming the limit and its reset", () => {
  const before = Math.floor(Date.now() / 1000);
  const run = request(ISSUE_LANE, rateLimited(BUDGET + 1), {});
  const afterRun = Math.ceil(Date.now() / 1000);
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 1);
  assert.deepEqual(run.sleeps, []);
  const match =
    /^failure-reason=lane-token-denied: the broker answered 503 with reason github-rate-limited: GET \/repos\/melodic-software\/claude-code-plugins failed with status 403; GitHub's secondary rate limit \(core\) resets at (\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ), past the 1-minute retry budget$/m.exec(
      run.output,
    );
  assert.ok(match, run.output);
  const reset = Date.parse(match[1]) / 1000;
  assert.ok(reset >= before + BUDGET + 1 && reset <= afterRun + BUDGET + 1, `reset ${match[1]}`);
});

test("with rate-limit-hold-ok, a github-rate-limited Retry-After past the budget holds green with a notice and no token", () => {
  const run = request({ ...ISSUE_LANE, RATE_LIMIT_HOLD_OK: "true" }, rateLimited(BUDGET + 1), {});
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.auth.length, 1, "one broker request, no resend");
  assert.deepEqual(run.sleeps, [], "no wait past the budget is taken");
  assert.equal(run.output, "skip-reason=rate-limited\n", "skip-reason set, no token or failure-reason");
  assert.match(
    run.stdout,
    /^::notice title=Lane token hold::lane-token-held: the broker answered 503 github-rate-limited after its retries; GitHub's secondary rate limit \(core\) resets at \S+, past the 1-minute retry budget; this run takes no token/m,
  );
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.match(run.summary, /^- lane-token-held: /m);
});

test("with rate-limit-hold-ok, github-rate-limited on all three requests holds green after waits within the budget", () => {
  const run = request({ ...ISSUE_LANE, RATE_LIMIT_HOLD_OK: "true" }, rateLimited(20));
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.auth.length, 3);
  assert.ok(run.sleeps.reduce((a, b) => a + b, 0) <= BUDGET, `sleeps: ${run.sleeps}`);
  assert.equal(run.output, "skip-reason=rate-limited\n");
});

test("without rate-limit-hold-ok, the same rate limit past the budget still fails red", () => {
  const run = request(ISSUE_LANE, rateLimited(BUDGET + 1), {});
  assert.equal(run.status, 1);
  assert.match(run.stdout, /^::error::lane-token-denied: /m);
  assert.doesNotMatch(run.output, /skip-reason/);
});

test("with rate-limit-hold-ok, github-unavailable and mint-unavailable still fail red", () => {
  for (const answer of [GITHUB_UNAVAILABLE, { status: "503", body: { reason: "mint-unavailable", detail: "d" } }]) {
    const run = request({ ...ISSUE_LANE, RATE_LIMIT_HOLD_OK: "true" }, answer);
    assert.equal(run.status, 1, `${answer.body.reason}: ${run.stdout}`);
    assert.doesNotMatch(run.output, /skip-reason/);
  }
});

test("check mode with rate-limit-hold-ok holds a rate limit past the budget with no allow", () => {
  const run = request({ ...CHECK, RATE_LIMIT_HOLD_OK: "true" }, rateLimited(BUDGET + 1));
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.output, "skip-reason=rate-limited\n");
});

test("a rate-limit-hold-ok other than true or false fails before the broker request", () => {
  const run = request({ ...ISSUE_LANE, RATE_LIMIT_HOLD_OK: "yes" }, rateLimited(BUDGET + 1));
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 0);
  assert.match(run.stdout, /::error::rate-limit-hold-ok must be true or false/);
});

test("a 503 mint-unavailable is not retried and fails red saying it is final", () => {
  const run = request(ISSUE_LANE, { status: "503", body: { error: "unavailable", reason: "mint-unavailable", detail: "d" } }, {});
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 1);
  assert.deepEqual(run.sleeps, []);
  assert.match(
    run.output,
    /^failure-reason=lane-token-denied: the broker answered 503 with reason mint-unavailable: d; final: the broker had reserved this job's one mint, so no retry can mint it$/m,
  );
});

test("an already-minted after a retried github-unavailable fails red naming both", () => {
  const run = request(ISSUE_LANE, GITHUB_UNAVAILABLE, { status: "403", body: { error: "denied", reason: "already-minted", detail: "check run 1 already received its mint" } });
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 2);
  assert.match(
    run.output,
    /^failure-reason=lane-token-denied: the broker answered 403 with reason already-minted: check run 1 already received its mint, after 503 with reason github-unavailable: GET \/repos/m,
  );
});

for (const [status, reason] of [
  ["503", "store-unavailable"],
  ["503", "key-unavailable"],
  ["403", "github-unavailable"],
  ["403", "workflow-modified"],
  ["403", "untrusted-actor"],
  ["403", "lane-mismatch"],
  ["500", "internal"],
]) {
  test(`a ${status} ${reason} is not retried`, () => {
    const run = request(ISSUE_LANE, { status, body: { reason, detail: "d" } }, {});
    assert.equal(run.status, 1);
    assert.equal(run.auth.length, 1);
    assert.deepEqual(run.sleeps, []);
    assert.match(run.output, new RegExp(`^failure-reason=lane-token-denied: the broker answered ${status} with reason ${reason}: d$`, "m"));
  });
}

test("check mode retries a 503 github-unavailable too", () => {
  const run = request(
    { MODE: "check", EFFECT: "", CONTENTS: "", PULL_REQUESTS: "", ISSUES: "", PR_NUMBER: "" },
    GITHUB_UNAVAILABLE,
    { body: { decision: "allow", lane: "pr-unblock", activity: "resolve-conflicts" } },
  );
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.auth.length, 2);
  assertBackoff(run.sleeps, 1);
});

const SUPERSEDED = {
  status: "403",
  body: { reason: "workflow-modified", detail: ".github/workflows/pr-merge.yml differs from refs/heads/main" },
};
const MERGE = { LANE: "pr-merge", ACTIVITY: "merge-pr", PR_NUMBER: "", EFFECT: "merge-pr", CONTENTS: "write", PULL_REQUESTS: "write" };

test("with superseded-ok, a 403 workflow-modified ends green with a warning and no token", () => {
  const run = request({ ...MERGE, SUPERSEDED_OK: "true" }, SUPERSEDED);
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.stdout, /^::warning::lane-token-superseded: pr-merge\.yml changed on the default branch/m);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.output, "");
});

test("with superseded-ok, any other denial reason still fails red", () => {
  const run = request({ ...MERGE, SUPERSEDED_OK: "true" }, { status: "403", body: { reason: "already-minted" } });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::lane-token-denied: the broker answered 403 with reason already-minted/);
  assert.equal(run.output, "failure-reason=lane-token-denied: the broker answered 403 with reason already-minted\n");
});

test("without superseded-ok, a 403 workflow-modified still fails red", () => {
  const run = request(MERGE, SUPERSEDED);
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::lane-token-denied: the broker answered 403 with reason workflow-modified: \.github\/workflows\/pr-merge\.yml differs/);
  assert.equal(
    run.output,
    "failure-reason=lane-token-denied: the broker answered 403 with reason workflow-modified: .github/workflows/pr-merge.yml differs from refs/heads/main\n",
  );
});

const KILLED = {
  status: "403",
  body: { reason: "kill-switch", detail: 'not-false: the repository CLAUDE_LANES_REPO_DISABLED is set and not exactly "false"' },
};
const KILLED_ERROR =
  'lane-token-denied: the broker answered 403 with reason kill-switch: not-false: the repository CLAUDE_LANES_REPO_DISABLED is set and not exactly "false"';

test("with kill-switch-ok, a 403 kill-switch ends green with a notice, skip-reason kill-switch and no token", () => {
  const run = request({ ...MERGE, KILL_SWITCH_OK: "true" }, KILLED);
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.stdout, /^::notice::lane-token-stopped: the broker refused the token because a lanes kill switch is on/m);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.output, "skip-reason=kill-switch\n");
  assert.equal(run.auth.length, 1);
});

test("with kill-switch-ok, any other denial reason still fails red", () => {
  const run = request({ ...MERGE, KILL_SWITCH_OK: "true" }, { status: "403", body: { reason: "already-minted" } });
  assert.equal(run.status, 1);
  assert.equal(run.output, "failure-reason=lane-token-denied: the broker answered 403 with reason already-minted\n");
});

test("with kill-switch-ok, a kill-switch reason on a status other than 403 still fails red", () => {
  const run = request({ ...MERGE, KILL_SWITCH_OK: "true" }, { ...KILLED, status: "500" });
  assert.equal(run.status, 1);
  assert.doesNotMatch(run.output, /skip-reason/);
});

test("without kill-switch-ok, a 403 kill-switch still fails red as it did in run 40747727299", () => {
  const run = request(MERGE, KILLED);
  assert.equal(run.status, 1);
  assert.match(run.stdout, new RegExp(`^::error::${KILLED_ERROR.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}$`, "m"));
  assert.equal(run.output, `failure-reason=${KILLED_ERROR}\n`);
});

test("with kill-switch-ok, an allow still mints the token unchanged", () => {
  const run = request({ ...MERGE, KILL_SWITCH_OK: "true" });
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.output, /^token=ghs_lane$/m);
  assert.match(run.output, /^mint-id=5550001-1$/m);
  assert.doesNotMatch(run.output, /skip-reason/);
});

const ARM = { LANE: "pr-merge", ACTIVITY: "enable-auto-merge", PR_NUMBER: "19963", EFFECT: "merge-pr", CONTENTS: "write", PULL_REQUESTS: "write" };
const notEligible = (detail) => ({ status: "403", body: { reason: "pr-not-eligible", detail } });
const NOT_OPEN = notEligible("pull request 19963 is not open");

test("with pr-not-open-ok, a 403 pr-not-eligible for this run's PR not being open ends green with skip-reason pr-not-open, as runs 46236506280 and five others should have", () => {
  const run = request({ ...ARM, PR_NOT_OPEN_OK: "true" }, NOT_OPEN);
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.stdout, /^::notice::lane-token-pr-closed: the broker refused the token because pull request 19963 is not open/m);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.output, "skip-reason=pr-not-open\n");
});

test("with pr-not-open-ok, any other pr-not-eligible detail, another PR's number, or another reason still fails red", () => {
  for (const answer of [
    notEligible("pull request 19963 does not target main"),
    notEligible("pull request 19963 is not open from a branch of this repository"),
    notEligible("pull request 1996 is not open"),
    { status: "403", body: { reason: "pr-not-eligible" } },
    { status: "403", body: { reason: "untrusted-actor", detail: "pull request 19963 is not open" } },
    { ...NOT_OPEN, status: "500" },
  ]) {
    const run = request({ ...ARM, PR_NOT_OPEN_OK: "true" }, answer);
    assert.equal(run.status, 1, JSON.stringify(answer));
    assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered /m, JSON.stringify(answer));
    assert.doesNotMatch(run.output, /skip-reason/, JSON.stringify(answer));
  }
});

test("with pr-not-open-ok but no pr-number, a not-open refusal still fails red", () => {
  const run = request({ ...ARM, PR_NUMBER: "", PR_NOT_OPEN_OK: "true" }, NOT_OPEN);
  assert.equal(run.status, 1);
  assert.doesNotMatch(run.output, /skip-reason/);
});

test("without pr-not-open-ok, a 403 pr-not-eligible not-open refusal still fails red", () => {
  const run = request(ARM, NOT_OPEN);
  assert.equal(run.status, 1);
  assert.equal(run.output, "failure-reason=lane-token-denied: the broker answered 403 with reason pr-not-eligible: pull request 19963 is not open\n");
});

test("a pr-not-open-ok other than true or false fails before the broker request", () => {
  const run = request({ ...ARM, PR_NOT_OPEN_OK: "yes" }, NOT_OPEN);
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::pr-not-open-ok must be true or false/);
  assert.equal(run.body, null);
});

const CHECK = { MODE: "check", EFFECT: "", CONTENTS: "", PULL_REQUESTS: "", ISSUES: "", PR_NUMBER: "" };
const CHECK_ALLOW = { body: { decision: "allow", lane: "pr-unblock", activity: "resolve-conflicts" } };

test("check mode with kill-switch-ok ends a 403 kill-switch green with skip-reason kill-switch and no allow", () => {
  const run = request({ ...CHECK, KILL_SWITCH_OK: "true" }, KILLED);
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.stdout, /^::notice::lane-check-stopped: the broker refused the check because a lanes kill switch is on, a designed stop;/m);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.output, "skip-reason=kill-switch\n");
  assert.equal(run.body, '{"lane":"pr-unblock","activity":"resolve-conflicts"}');
});

test("check mode with kill-switch-ok still fails red on any other denial", () => {
  for (const answer of [{ status: "403", body: { reason: "workflow-modified" } }, { ...KILLED, status: "500" }]) {
    const run = request({ ...CHECK, KILL_SWITCH_OK: "true" }, answer);
    assert.equal(run.status, 1, answer.status);
    assert.match(run.output, /^failure-reason=lane-check-denied: the broker answered /m, answer.status);
    assert.doesNotMatch(run.output, /skip-reason|allowed/, answer.status);
  }
});

test("check mode without kill-switch-ok still fails a 403 kill-switch red, as in run 41576258964", () => {
  const run = request(CHECK, KILLED);
  assert.equal(run.status, 1);
  assert.equal(run.output, `failure-reason=${KILLED_ERROR.replace("lane-token-denied", "lane-check-denied")}\n`);
});

test("check mode, with or without kill-switch-ok, sets allowed=true on an allow and no skip-reason", () => {
  for (const ok of ["true", "false"]) {
    const run = request({ ...CHECK, KILL_SWITCH_OK: ok }, CHECK_ALLOW);
    assert.equal(run.status, 0, run.stdout);
    assert.equal(run.output, "allowed=true\n", ok);
  }
});

test("a kill-switch-ok other than true or false fails before the broker request", () => {
  const run = request({ ...MERGE, KILL_SWITCH_OK: "yes" }, KILLED);
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::kill-switch-ok must be true or false/);
  assert.equal(run.body, null);
});

const HEAD = "a".repeat(40);
const REFINE_MODIFIED = {
  status: "403",
  body: { reason: "workflow-modified", detail: ".github/workflows/pr-refine.yml differs from refs/heads/main" },
};
const PR_CHANGE = {
  LANE: "pr-refine",
  ACTIVITY: "fix-docs",
  PR_WORKFLOW_CHANGE_OK: "true",
  HEAD_SHA: HEAD,
  DEFAULT_BRANCH: "main",
  API_TOKEN: "ghs_job",
};
const changes = (...files) => ({ status: "ahead", files });
const COMPARE_URL = `https://api.github.com/repos/melodic-software/claude-code-plugins/compare/main...${HEAD}`;

test("with pr-workflow-change-ok, a workflow-modified refusal of a file the PR changes skips green, naming the reason and file", () => {
  const run = request(
    { ...PR_CHANGE, compare: changes({ filename: "docs/a.md", status: "modified" }, { filename: ".github/workflows/pr-refine.yml", status: "modified" }) },
    REFINE_MODIFIED,
  );
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.output, "skip-reason=workflow-modified\n");
  assert.match(run.summary, /workflow-modified because this pull request changes \.github\/workflows\/pr-refine\.yml/);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.deepEqual(run.compares, [`${COMPARE_URL} Authorization: Bearer ghs_job`]);
});

test("with pr-workflow-change-ok, a PR that renamed the named file away also skips", () => {
  const run = request(
    { ...PR_CHANGE, compare: changes({ filename: ".github/workflows/pr-refine-old.yml", previous_filename: ".github/workflows/pr-refine.yml", status: "renamed" }) },
    REFINE_MODIFIED,
  );
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.output, /^skip-reason=workflow-modified$/m);
});

test("with pr-workflow-change-ok, a workflow-modified refusal of a file the PR does not change fails red", () => {
  const run = request({ ...PR_CHANGE, compare: changes({ filename: ".github/workflows/pr-merge.yml", status: "modified" }) }, REFINE_MODIFIED);
  assert.equal(run.status, 1);
  assert.equal(
    run.output,
    `failure-reason=lane-token-denied: the broker answered 403 with reason workflow-modified: .github/workflows/pr-refine.yml differs from refs/heads/main; not skipped: the pull request's diff at ${HEAD} does not change .github/workflows/pr-refine.yml\n`,
  );
  assert.equal(run.compares.length, 1);
});

test("with pr-workflow-change-ok, a compare that cannot be read fails red", () => {
  const run = request(PR_CHANGE, REFINE_MODIFIED);
  assert.equal(run.status, 1);
  assert.match(run.output, new RegExp(`; not skipped: the compare of main\\.\\.\\.${HEAD} could not be read\\n$`));
  assert.doesNotMatch(run.output, /^skip-reason=/m);
});

for (const [name, detail] of [
  ["no detail", undefined],
  ["a detail that names no workflow file", "the workflow file changed"],
  ["a path outside .github/workflows", "scripts/x.yml differs from refs/heads/main"],
  ["another branch", ".github/workflows/pr-refine.yml differs from refs/heads/release"],
  ["trailing text", ".github/workflows/pr-refine.yml differs from refs/heads/main; and more"],
]) {
  test(`with pr-workflow-change-ok, a workflow-modified refusal with ${name} fails red without a compare`, () => {
    const run = request(
      { ...PR_CHANGE, compare: changes({ filename: ".github/workflows/pr-refine.yml", status: "modified" }) },
      { status: "403", body: { reason: "workflow-modified", ...(detail === undefined ? {} : { detail }) } },
    );
    assert.equal(run.status, 1);
    assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered 403 with reason workflow-modified.*; not skipped: the refusal names no workflow file against refs\/heads\/main$/m);
    assert.deepEqual(run.compares, []);
  });
}

for (const [status, reason] of [
  ["403", "already-minted"],
  ["403", "untrusted-actor"],
  ["503", "workflow-modified"],
  ["403", "Workflow-Modified"],
]) {
  test(`with pr-workflow-change-ok, a ${status} ${reason} still fails red without a compare`, () => {
    const run = request(
      { ...PR_CHANGE, compare: changes({ filename: ".github/workflows/pr-refine.yml", status: "modified" }) },
      { status, body: { reason, detail: ".github/workflows/pr-refine.yml differs from refs/heads/main" } },
    );
    assert.equal(run.status, 1);
    assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered /m);
    assert.doesNotMatch(run.output, /^skip-reason=/m);
    assert.deepEqual(run.compares, []);
  });
}

test("a broker answer that is not JSON fails red even with pr-workflow-change-ok", () => {
  const run = request({ ...PR_CHANGE, compare: changes({ filename: ".github/workflows/pr-refine.yml" }) }, { status: "403", body: "not json" });
  assert.equal(run.status, 1);
  assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered 403 with reason unknown/m);
  assert.deepEqual(run.compares, []);
});

for (const [name, inputs] of [
  ["no head SHA", { HEAD_SHA: "" }],
  ["a short head SHA", { HEAD_SHA: "abc123" }],
  ["no default branch", { DEFAULT_BRANCH: "" }],
  ["no token", { API_TOKEN: "" }],
  ["no PR number", { PR_NUMBER: "", ISSUE_NUMBER: "77" }],
]) {
  test(`pr-workflow-change-ok with ${name} fails before the broker request`, () => {
    const run = request({ ...PR_CHANGE, ...inputs });
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::pr-workflow-change-ok needs token mode, a PR number, a head SHA, the default branch and a GitHub token/);
    assert.equal(run.body, null);
  });
}

test("a pr-workflow-change-ok other than true or false fails before the broker request", () => {
  const run = request({ PR_WORKFLOW_CHANGE_OK: "yes" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::pr-workflow-change-ok must be true or false/);
  assert.equal(run.body, null);
});

test("a superseded-ok other than true or false fails before the broker request", () => {
  const run = request({ SUPERSEDED_OK: "yes" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::superseded-ok must be true or false/);
  assert.equal(run.body, null);
});

test("a dispatcher run id is sent as dispatcher_run_id, an integer", () => {
  const run = request({ DISPATCHER_RUN_ID: "38155572048" });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), {
    lane: "pr-unblock",
    activity: "resolve-conflicts",
    pr_number: 42,
    dispatcher_run_id: 38155572048,
  });
  assert.match(run.output, /^mint-id=5550001-1$/m);
});

test("an expected upstream head rides with the dispatcher run id as expected_upstream_head, with no pushed_commit when nothing was pushed", () => {
  const head = "9".repeat(40);
  const run = request({ DISPATCHER_RUN_ID: "38155572048", EXPECTED_UPSTREAM_HEAD: head, PUSHED_COMMIT: "" });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), {
    lane: "pr-unblock",
    activity: "resolve-conflicts",
    pr_number: 42,
    dispatcher_run_id: 38155572048,
    expected_upstream_head: head,
  });
});

test("an expected upstream head without a dispatcher run id, or not a SHA, fails before the broker request", () => {
  for (const env of [{ EXPECTED_UPSTREAM_HEAD: "9".repeat(40) }, { DISPATCHER_RUN_ID: "38155572048", EXPECTED_UPSTREAM_HEAD: "main" }]) {
    const run = request(env);
    assert.notEqual(run.status, 0);
    assert.match(run.stdout, /::error::the expected upstream head must be a commit SHA and ride with a dispatcher run id/);
    assert.equal(run.body, null);
  }
});

test("a reply-job mint after a push sends the pushed commit as pushed_commit beside expected_upstream_head", () => {
  const head = "9".repeat(40);
  const pushed = "0123456789abcdef0123456789abcdef01234567";
  const run = request({ ACTIVITY: "address-feedback", DISPATCHER_RUN_ID: "38155572048", EXPECTED_UPSTREAM_HEAD: head, PUSHED_COMMIT: pushed });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), {
    lane: "pr-unblock",
    activity: "address-feedback",
    pr_number: 42,
    dispatcher_run_id: 38155572048,
    expected_upstream_head: head,
    pushed_commit: pushed,
  });
  assert.match(run.output, /^token=ghs_lane$/m);
});

for (const [name, env] of [
  ["without an expected upstream head", { DISPATCHER_RUN_ID: "38155572048", PUSHED_COMMIT: "a".repeat(40) }],
  ["in upper case", { DISPATCHER_RUN_ID: "38155572048", EXPECTED_UPSTREAM_HEAD: "9".repeat(40), PUSHED_COMMIT: "A".repeat(40) }],
  ["one character short", { DISPATCHER_RUN_ID: "38155572048", EXPECTED_UPSTREAM_HEAD: "9".repeat(40), PUSHED_COMMIT: "a".repeat(39) }],
  ["a branch name", { DISPATCHER_RUN_ID: "38155572048", EXPECTED_UPSTREAM_HEAD: "9".repeat(40), PUSHED_COMMIT: "main" }],
]) {
  test(`a pushed commit ${name} fails before the broker request`, () => {
    const run = request(env);
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::the pushed commit must be a commit SHA and ride with an expected upstream head/);
    assert.equal(run.body, null);
  });
}

test("check mode refuses a pushed commit before the broker request", () => {
  const run = request({ MODE: "check", EFFECT: "", CONTENTS: "", PULL_REQUESTS: "", ISSUES: "", PR_NUMBER: "", PUSHED_COMMIT: "a".repeat(40) });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::check mode takes no effect, grant, PR number, release, or dispatcher run id/);
  assert.equal(run.body, null);
});

test("a broker denial fails red and writes its reason as the failure-reason output", () => {
  const run = request(
    {},
    { status: "403", body: { reason: "workflow-modified", detail: "the workflow file changed" } },
  );
  assert.equal(run.status, 1);
  assert.match(
    run.output,
    /^failure-reason=lane-token-denied: the broker answered 403 with reason workflow-modified: the workflow file changed$/m,
  );
  assert.doesNotMatch(run.output, /^token=/m);
});

test("an empty dispatcher run id leaves the body as it was", () => {
  const run = request({ LANE: "pr-refine", ACTIVITY: "fix-docs" });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), { lane: "pr-refine", activity: "fix-docs", pr_number: 42 });
});

for (const value of ["0", "0123", "12a", "-5", "1 2", "1234567890123456"]) {
  test(`a malformed dispatcher run id (${JSON.stringify(value)}) fails red before the broker request`, () => {
    const run = request({ DISPATCHER_RUN_ID: value });
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::the dispatcher run id is malformed/);
    assert.equal(run.body, null);
  });
}

test("an issue number is sent as issue_number, an integer, with no pr_number", () => {
  const run = request({ LANE: "work-resolve-issue", ACTIVITY: "resolve-issue", PR_NUMBER: "", ISSUE_NUMBER: "77" });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), { lane: "work-resolve-issue", activity: "resolve-issue", issue_number: 77 });
  assert.match(run.output, /^mint-id=5550001-1$/m);
});

for (const value of ["0", "0123", "12a", "-5", "1 2", "12345678901"]) {
  test(`a malformed issue number (${JSON.stringify(value)}) fails red before the broker request`, () => {
    const run = request({ PR_NUMBER: "", ISSUE_NUMBER: value });
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::the issue number is malformed/);
    assert.equal(run.body, null);
  });
}

for (const [name, inputs] of [
  ["a PR number", { PR_NUMBER: "42" }],
  ["a dispatcher run id", { PR_NUMBER: "", DISPATCHER_RUN_ID: "38155572048" }],
]) {
  test(`an issue number with ${name} fails red before the broker request`, () => {
    const run = request({ ISSUE_NUMBER: "77", ...inputs });
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::an issue number goes without a PR number or dispatcher run id/);
    assert.equal(run.body, null);
  });
}

const INTAKE_CALLER = { CALLER_WORKFLOW_REF: "melodic-software/claude-code-plugins/.github/workflows/intake-triage.yml@refs/heads/main", CALLER_EVENT: "workflow_dispatch" };

test("check mode refuses an issue number from any caller but an intake-triage.yml dispatch on main", () => {
  for (const caller of [
    {},
    { ...INTAKE_CALLER, CALLER_EVENT: "issues" },
    { ...INTAKE_CALLER, CALLER_WORKFLOW_REF: "melodic-software/claude-code-plugins/.github/workflows/intake-triage.yml@refs/heads/feature" },
    { ...INTAKE_CALLER, CALLER_WORKFLOW_REF: "melodic-software/claude-code-plugins/.github/workflows/work-resolve-issue.yml@refs/heads/main" },
  ]) {
    const run = request({ ...CHECK, LANE: "intake-triage", ACTIVITY: "triage-issue", ISSUE_NUMBER: "77", ...caller });
    assert.equal(run.status, 1, JSON.stringify(caller));
    assert.match(run.stdout, /::error::check mode sends issue_number only from an intake-triage\.yml dispatch on refs\/heads\/main/);
    assert.equal(run.body, null);
  }
});

test("an intake-triage.yml dispatch's check sends lane, activity and issue_number as a JSON integer, and must send it", () => {
  const run = request({ ...CHECK, LANE: "intake-triage", ACTIVITY: "triage-issue", ISSUE_NUMBER: "77", ...INTAKE_CALLER }, { body: { decision: "allow", lane: "intake-triage", activity: "triage-issue" } });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), { lane: "intake-triage", activity: "triage-issue", issue_number: 77 });
  const missing = request({ ...CHECK, LANE: "intake-triage", ACTIVITY: "triage-issue", ISSUE_NUMBER: "", ...INTAKE_CALLER });
  assert.equal(missing.status, 1);
  assert.match(missing.stdout, /::error::an intake-triage\.yml check sends the dispatched issue number as issue_number/);
  assert.equal(missing.body, null);
});

test("any other caller's check sends only lane and activity", () => {
  const run = request({ ...CHECK, CALLER_WORKFLOW_REF: "melodic-software/claude-code-plugins/.github/workflows/pr-unblock-fix-ci.yml@refs/heads/main", CALLER_EVENT: "workflow_dispatch" }, CHECK_ALLOW);
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(Object.keys(JSON.parse(run.body)).sort(), ["activity", "lane"]);
});

const RELEASE_LANE = { LANE: "upstream-apply-changelog", ACTIVITY: "apply-changelog-branches", PR_NUMBER: "" };

test("a release is sent as release, a string, with no pr_number or issue_number", () => {
  const run = request({ ...RELEASE_LANE, RELEASE: "2.1.312" });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), { lane: "upstream-apply-changelog", activity: "apply-changelog-branches", release: "2.1.312" });
  assert.match(run.output, /^token=ghs_lane$/m);
});

for (const value of ["2.1", "2.1.312.1", "v2.1.312", "02.1.312", "2.01.312", "2.1.0312", "2.1.3a", "2.1.312 ", "12345.1.1", "1.1.1234567"]) {
  test(`a malformed release (${JSON.stringify(value)}) fails red before the broker request`, () => {
    const run = request({ ...RELEASE_LANE, RELEASE: value });
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::the release must be one MAJOR\.MINOR\.PATCH/);
    assert.equal(run.body, null);
  });
}

for (const [name, inputs] of [
  ["a PR number", { PR_NUMBER: "42" }],
  ["an issue number", { ISSUE_NUMBER: "77" }],
  ["a dispatcher run id", { DISPATCHER_RUN_ID: "38155572048" }],
]) {
  test(`a release with ${name} fails red before the broker request`, () => {
    const run = request({ ...RELEASE_LANE, RELEASE: "2.1.312", ...inputs });
    assert.equal(run.status, 1);
    assert.match(run.stdout, /::error::a release goes without a PR number, issue number or dispatcher run id/);
    assert.equal(run.body, null);
  });
}

test("check mode refuses a release before the broker request", () => {
  const run = request({ MODE: "check", EFFECT: "", CONTENTS: "", PULL_REQUESTS: "", ISSUES: "", PR_NUMBER: "", RELEASE: "2.1.312" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::check mode takes no effect, grant, PR number, release, or dispatcher run id/);
  assert.equal(run.body, null);
});

const PR_MERGE = { LANE: "pr-merge", ACTIVITY: "merge-pr", EFFECT: "merge", CONTENTS: "write", PULL_REQUESTS: "write", ISSUES: "write", PR_NUMBER: "" };
const grantedWith = (permissions) => ({
  token: "ghs_lane",
  expires_at: "2026-10-11T13:00:00Z",
  mint_id: "5550001-1",
  effect: "merge",
  permissions: { contents: "write", pull_requests: "write", issues: "write", ...permissions },
  lane: "pr-merge",
  activity: "merge-pr",
  repository_ids: [Number(REPO_ID)],
});

test("a resolved actions read grant the broker matches mints the token", () => {
  const run = request({ ...PR_MERGE, ACTIONS: "read" });
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.output, /^token=ghs_lane$/m);
});

test("a broker grant whose actions differs from the resolved grant fails red as effect-mismatch", () => {
  for (const [resolved, granted] of [["read", {}], ["", { actions: "read" }], ["read", { actions: "write" }]]) {
    const run = request({ ...PR_MERGE, ACTIONS: resolved }, { body: grantedWith(granted) });
    assert.equal(run.status, 1, `${resolved} vs ${JSON.stringify(granted)}`);
    assert.match(run.stdout, /::error::effect-mismatch: /);
    assert.doesNotMatch(run.output, /^token=/m);
  }
});

test("an actions grant other than read or empty fails before the broker request", () => {
  const run = request({ ...PR_MERGE, ACTIONS: "write" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::the resolved grant's actions must be read or empty/);
  assert.equal(run.body, null);
});

const LEVEL = { LANE: "work-unblock", ACTIVITY: "publish-lane-level", EFFECT: "mutate-variable", CONTENTS: "read", PULL_REQUESTS: "read", ISSUES: "read", PR_NUMBER: "" };
const levelGrant = (permissions) => ({
  token: "ghs_lane",
  expires_at: "2026-10-11T13:00:00Z",
  mint_id: "5550001-1",
  effect: "mutate-variable",
  permissions: { contents: "read", pull_requests: "read", issues: "read", ...permissions },
  lane: "work-unblock",
  activity: "publish-lane-level",
  repository_ids: [Number(REPO_ID)],
});

test("a resolved actions-variables write grant the broker matches mints the token", () => {
  const run = request({ ...LEVEL, ACTIONS_VARIABLES: "write" });
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.output, /^token=ghs_lane$/m);
});

test("a broker grant whose actions_variables differs from the resolved grant fails red as effect-mismatch", () => {
  for (const [resolved, granted] of [["write", {}], ["", { actions_variables: "write" }]]) {
    const run = request({ ...LEVEL, ACTIONS_VARIABLES: resolved }, { body: levelGrant(granted) });
    assert.equal(run.status, 1, `${resolved} vs ${JSON.stringify(granted)}`);
    assert.match(run.stdout, /::error::effect-mismatch: /);
    assert.doesNotMatch(run.output, /^token=/m);
  }
});

test("an actions-variables grant other than write or empty fails before the broker request", () => {
  const run = request({ ...LEVEL, ACTIONS_VARIABLES: "read" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::the resolved grant's actions-variables must be write or empty/);
  assert.equal(run.body, null);
});

const QUOTA = { rate_limit: { remaining: 494, limit: 5200, reset: 1792429200 } };
const QUOTA_NOTICE = "::notice title=api-budget::mint lanes-app core remaining=494 used=4706 limit=5200 reset=2026-10-19T17:00:00Z";

test("a mint carrying rate_limit writes a lanes-app api-budget notice and a summary line", () => {
  const run = request({}, { mint: QUOTA });
  assert.equal(run.status, 0, run.stdout);
  assert.ok(run.stdout.split("\n").includes(QUOTA_NOTICE), run.stdout);
  assert.match(run.summary, /^- Lanes App REST quota at mint: `494` of `5200` remaining, resets `2026-10-19T17:00:00Z`$/m);
  assert.match(run.output, /^token=ghs_lane$/m);
});

test("a mint without rate_limit passes and writes no quota notice", () => {
  const run = request({});
  assert.equal(run.status, 0, run.stdout);
  assert.doesNotMatch(run.stdout, /api-budget|lane-token-quota-unread/);
  assert.doesNotMatch(run.summary, /quota/);
  assert.match(run.output, /^token=ghs_lane$/m);
});

test("a malformed rate_limit warns, writes no notice, and still passes", () => {
  for (const rate_limit of [null, "5200", { remaining: 494, limit: 5200 }, { remaining: "494", limit: 5200, reset: 1 }, { remaining: 6000, limit: 5200, reset: 1 }, { remaining: 1.5, limit: 5200, reset: 1 }, { remaining: 0, limit: 0, reset: 1 }]) {
    const run = request({}, { mint: { rate_limit } });
    assert.equal(run.status, 0, `${JSON.stringify(rate_limit)}: ${run.stdout}`);
    assert.match(run.stdout, /::warning::lane-token-quota-unread: /, JSON.stringify(rate_limit));
    assert.doesNotMatch(run.stdout, /title=api-budget/);
    assert.match(run.output, /^token=ghs_lane$/m);
  }
});

test("check mode refuses an actions grant before the broker request", () => {
  const run = request({ MODE: "check", EFFECT: "", CONTENTS: "", PULL_REQUESTS: "", ISSUES: "", PR_NUMBER: "", ACTIONS: "read" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::check mode takes no effect, grant/);
  assert.equal(run.body, null);
});

test("check mode requires BROKER_URL to end in a /token path segment and rejects dispatcher or release inputs", () => {
  const base = { MODE: "check", EFFECT: "", CONTENTS: "", PULL_REQUESTS: "", ISSUES: "", PR_NUMBER: "", ISSUE_NUMBER: "" };
  for (const bad of ["https://token", "https://h.example", "https://h.example/api/xtoken"]) {
    const run = request({ ...base, BROKER_URL: bad });
    assert.equal(run.status, 1, bad);
    assert.match(run.stdout, /does not end in a \/token path segment/, bad);
    assert.equal(run.body, null);
  }
  for (const extra of [{ DISPATCHER_RUN_ID: "123" }, { RELEASE: "2.1.312" }]) {
    const run = request({ ...base, ...extra });
    assert.equal(run.status, 1, JSON.stringify(extra));
    assert.match(run.stdout, /check mode takes no effect, grant, PR number, release, or dispatcher run id/);
    assert.equal(run.body, null);
  }
});
