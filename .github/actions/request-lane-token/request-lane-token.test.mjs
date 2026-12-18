import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { after, before, test } from "node:test";
import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";

const ACTION = new URL("./action.yml", import.meta.url);
const SCRIPT = new URL("./request-lane-token.sh", import.meta.url);
const REPO_ID = "1277265216";

function runScript() {
  const action = readFileSync(ACTION, "utf8");
  assert.match(action, /\n {6}run: bash "\$GITHUB_ACTION_PATH\/request-lane-token\.sh"\n/);
  return readFileSync(SCRIPT, "utf8");
}

const FAKE_CURL = `#!/usr/bin/env bash
stdin=$(cat)
out="" data="" write="" dump=""
while [ $# -gt 0 ]; do
  case "$1" in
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

function request(inputs, ...answers) {
  const dir = mkdtempSync(path.join(root, "run-"));
  const files = Object.fromEntries(["output", "summary"].map((name) => [name, path.join(dir, name)]));
  writeFileSync(files.output, "");
  writeFileSync(files.summary, "");
  const answersDir = path.join(dir, "answers");
  mkdirSync(answersDir);
  const logs = Object.fromEntries(["auth", "oidc", "sleep"].map((name) => [name, path.join(dir, `${name}.log`)]));
  for (const log of Object.values(logs)) writeFileSync(log, "");
  const env = {
    BROKER_URL: "https://broker.example.net/api/token",
    AUDIENCE: "melodic-lanes-token-broker",
    LANE: "on-tidy-code",
    ACTIVITY: "push-tidy-branch",
    EFFECT: "mutate-branch",
    CONTENTS: "write",
    PULL_REQUESTS: "read",
    ISSUES: "read",
    ACTIONS: "",
    ACTIONS_VARIABLES: "",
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
  const bodyLog = path.join(dir, "body.json");
  const result = spawnSync("bash", ["-e", "-c", runScript()], {
    encoding: "utf8",
    env: {
      PATH: `${bin}:${process.env.PATH}`,
      ...env,
      ACTIONS_ID_TOKEN_REQUEST_URL: "https://oidc.example.net/token?api-version=2.0",
      ACTIONS_ID_TOKEN_REQUEST_TOKEN: "request-token",
      GITHUB_API_URL: "https://api.github.com",
      GITHUB_REPOSITORY_ID: REPO_ID,
      GITHUB_OUTPUT: files.output,
      GITHUB_STEP_SUMMARY: files.summary,
      RUNNER_TEMP: dir,
      BODY_LOG: bodyLog,
      AUTH_LOG: logs.auth,
      OIDC_LOG: logs.oidc,
      SLEEP_LOG: logs.sleep,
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
    sleeps: lines(logs.sleep).map(Number),
  };
}

const GITHUB_UNAVAILABLE = {
  status: "503",
  body: { error: "unavailable", reason: "github-unavailable", detail: "GET /repos/melodic-software/claude-code-plugins failed with status 403" },
};
const NO_PR_LANE = { LANE: "on-tidy-code", ACTIVITY: "push-tidy-branch" };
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
  const run = request(NO_PR_LANE, GITHUB_UNAVAILABLE, GITHUB_UNAVAILABLE, {});
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.auth.length, 3);
  assert.deepEqual(run.auth, ["Authorization: Bearer oidc-token-1", "Authorization: Bearer oidc-token-2", "Authorization: Bearer oidc-token-3"]);
  assertBackoff(run.sleeps, 2);
  assert.match(run.output, /^mint-id=5550001-1$/m);
  assert.doesNotMatch(run.stdout, /::error::/);
});

test("a 503 github-unavailable on every attempt fails red after three requests", () => {
  const run = request(NO_PR_LANE, GITHUB_UNAVAILABLE);
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 3);
  assertBackoff(run.sleeps, 2);
  assert.equal(
    run.output,
    "failure-reason=lane-token-denied: the broker answered 503 with reason github-unavailable: GET /repos/melodic-software/claude-code-plugins failed with status 403\n",
  );
});

test("a Retry-After header longer than the backoff sets the wait", () => {
  const run = request(NO_PR_LANE, { ...GITHUB_UNAVAILABLE, headers: "HTTP/2 503\r\nRetry-After: 45\r\n\r\n" }, {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.sleeps, [45]);
});

test("a Retry-After with a leading zero is read as decimal seconds", () => {
  const run = request(NO_PR_LANE, { ...GITHUB_UNAVAILABLE, headers: "HTTP/2 503\r\nRetry-After: 045\r\n\r\n" }, {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.sleeps, [45]);
});

test("a Retry-After past the 1-minute budget fails red at once", () => {
  const run = request(NO_PR_LANE, { ...GITHUB_UNAVAILABLE, headers: "HTTP/2 503\r\nretry-after: 61\r\n\r\n" }, {});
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
  const run = request(NO_PR_LANE, rateLimited(30), {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.auth, ["Authorization: Bearer oidc-token-1", "Authorization: Bearer oidc-token-2"]);
  assert.equal(run.sleeps.length, 1);
  assert.ok(run.sleeps[0] >= 30 && run.sleeps[0] <= 30 + JITTER, `sleep is ${run.sleeps[0]}`);
  assert.match(run.output, /^mint-id=5550001-1$/m);
});

test("a 503 github-rate-limited on every attempt fails red after three requests, its waits within the budget", () => {
  const run = request(NO_PR_LANE, rateLimited(20));
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 3);
  assert.equal(run.sleeps.length, 2);
  assert.ok(run.sleeps.every((s) => s >= 20), `sleeps: ${run.sleeps}`);
  assert.ok(run.sleeps.reduce((a, b) => a + b, 0) <= BUDGET, `sleeps: ${run.sleeps}`);
  assert.match(run.output, /^failure-reason=lane-token-denied: the broker answered 503 with reason github-rate-limited: GET \/repos/m);
});

test("a 503 github-rate-limited with no Retry-After waits a minute", () => {
  const run = request(NO_PR_LANE, { ...rateLimited(30), headers: "HTTP/2 503\r\n\r\n" }, {});
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(run.sleeps, [60]);
});

test("a second github-rate-limited answer whose wait would pass the budget is not waited", () => {
  const run = request(NO_PR_LANE, { ...rateLimited(30), headers: "HTTP/2 503\r\n\r\n" }, rateLimited(1), {});
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 2);
  assert.deepEqual(run.sleeps, [60]);
  assert.match(run.output, /reason github-rate-limited: .*, past the 1-minute retry budget$/m);
});

test("a github-rate-limited wait that ends inside the 1-minute budget is taken, its jitter cut to fit", () => {
  const run = request(NO_PR_LANE, rateLimited(50), {});
  assert.equal(run.status, 0, run.stdout);
  assert.equal(run.sleeps.length, 1);
  assert.ok(run.sleeps[0] >= 50 && run.sleeps[0] <= BUDGET, `sleep is ${run.sleeps[0]}`);
});

test("a github-rate-limited Retry-After past the 1-minute budget fails at once, naming the limit and its reset", () => {
  const before = Math.floor(Date.now() / 1000);
  const run = request(NO_PR_LANE, rateLimited(BUDGET + 1), {});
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

test("a 503 mint-unavailable is not retried and fails red saying it is final", () => {
  const run = request(NO_PR_LANE, { status: "503", body: { error: "unavailable", reason: "mint-unavailable", detail: "d" } }, {});
  assert.equal(run.status, 1);
  assert.equal(run.auth.length, 1);
  assert.deepEqual(run.sleeps, []);
  assert.match(
    run.output,
    /^failure-reason=lane-token-denied: the broker answered 503 with reason mint-unavailable: d; final: the broker had reserved this job's one mint, so no retry can mint it$/m,
  );
});

test("an already-minted after a retried github-unavailable fails red naming both", () => {
  const run = request(NO_PR_LANE, GITHUB_UNAVAILABLE, { status: "403", body: { error: "denied", reason: "already-minted", detail: "check run 1 already received its mint" } });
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
    const run = request(NO_PR_LANE, { status, body: { reason, detail: "d" } }, {});
    assert.equal(run.status, 1);
    assert.equal(run.auth.length, 1);
    assert.deepEqual(run.sleeps, []);
    assert.match(run.output, new RegExp(`^failure-reason=lane-token-denied: the broker answered ${status} with reason ${reason}: d$`, "m"));
  });
}

const KILLED = {
  status: "403",
  body: { reason: "kill-switch", detail: 'not-true: the repository AUTOMATION_LANES_REPO_ENABLED is set and not exactly "true"' },
};
const KILLED_ERROR =
  'lane-token-denied: the broker answered 403 with reason kill-switch: not-true: the repository AUTOMATION_LANES_REPO_ENABLED is set and not exactly "true"';

test("with kill-switch-ok, a 403 kill-switch ends green with a notice, skip-reason kill-switch and no token", () => {
  const run = request({ ...NO_PR_LANE, KILL_SWITCH_OK: "true" }, KILLED);
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.stdout, /^::notice::lane-token-stopped: the broker refused the token because a lanes kill switch is on/m);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.output, "skip-reason=kill-switch\n");
  assert.equal(run.auth.length, 1);
});

test("with kill-switch-ok, any other denial reason still fails red", () => {
  const run = request({ ...NO_PR_LANE, KILL_SWITCH_OK: "true" }, { status: "403", body: { reason: "already-minted" } });
  assert.equal(run.status, 1);
  assert.equal(run.output, "failure-reason=lane-token-denied: the broker answered 403 with reason already-minted\n");
});

test("with kill-switch-ok, a kill-switch reason on a status other than 403 still fails red", () => {
  const run = request({ ...NO_PR_LANE, KILL_SWITCH_OK: "true" }, { ...KILLED, status: "500" });
  assert.equal(run.status, 1);
  assert.doesNotMatch(run.output, /skip-reason/);
});

test("without kill-switch-ok, a 403 kill-switch still fails red as it did in run 40747727299", () => {
  const run = request(NO_PR_LANE, KILLED);
  assert.equal(run.status, 1);
  assert.match(run.stdout, new RegExp(`^::error::${KILLED_ERROR.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}$`, "m"));
  assert.equal(run.output, `failure-reason=${KILLED_ERROR}\n`);
});

test("with kill-switch-ok, an allow still mints the token unchanged", () => {
  const run = request({ ...NO_PR_LANE, KILL_SWITCH_OK: "true" });
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.output, /^token=ghs_lane$/m);
  assert.match(run.output, /^mint-id=5550001-1$/m);
  assert.doesNotMatch(run.output, /skip-reason/);
});

test("a kill-switch-ok other than true or false fails before the broker request", () => {
  const run = request({ ...NO_PR_LANE, KILL_SWITCH_OK: "yes" }, KILLED);
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::kill-switch-ok must be true or false/);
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

test("a standard lane body carries lane and activity only", () => {
  const run = request({ LANE: "measure-skill-edit", ACTIVITY: "publish-skill-edit-pr" });
  assert.equal(run.status, 0, run.stdout);
  assert.deepEqual(JSON.parse(run.body), { lane: "measure-skill-edit", activity: "publish-skill-edit-pr" });
});

const RELEASE_LANE = { LANE: "upstream-apply-changelog", ACTIVITY: "apply-changelog-branches" };

test("a release is sent as release, a string", () => {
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

const ACTIONS_GRANT = { LANE: "on-tidy-code", ACTIVITY: "push-tidy-branch", EFFECT: "merge", CONTENTS: "write", PULL_REQUESTS: "write", ISSUES: "write" };
const grantedWith = (permissions) => ({
  token: "ghs_lane",
  expires_at: "2026-10-11T13:00:00Z",
  mint_id: "5550001-1",
  effect: "merge",
  permissions: { contents: "write", pull_requests: "write", issues: "write", ...permissions },
  lane: "on-tidy-code",
  activity: "push-tidy-branch",
  repository_ids: [Number(REPO_ID)],
});

test("a resolved actions read grant the broker matches mints the token", () => {
  const run = request({ ...ACTIONS_GRANT, ACTIONS: "read" });
  assert.equal(run.status, 0, run.stdout);
  assert.match(run.output, /^token=ghs_lane$/m);
});

test("a broker grant whose actions differs from the resolved grant fails red as effect-mismatch", () => {
  for (const [resolved, granted] of [["read", {}], ["", { actions: "read" }], ["read", { actions: "write" }]]) {
    const run = request({ ...ACTIONS_GRANT, ACTIONS: resolved }, { body: grantedWith(granted) });
    assert.equal(run.status, 1, `${resolved} vs ${JSON.stringify(granted)}`);
    assert.match(run.stdout, /::error::effect-mismatch: /);
    assert.doesNotMatch(run.output, /^token=/m);
  }
});

test("an actions grant other than read or empty fails before the broker request", () => {
  const run = request({ ...ACTIONS_GRANT, ACTIONS: "write" });
  assert.equal(run.status, 1);
  assert.match(run.stdout, /::error::the resolved grant's actions must be read or empty/);
  assert.equal(run.body, null);
});

const LEVEL = { LANE: "work-unblock", ACTIVITY: "publish-lane-level", EFFECT: "mutate-variable", CONTENTS: "read", PULL_REQUESTS: "read", ISSUES: "read" };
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

test("OPTIONS_JSON populates grant, release, and kill-switch-ok when dedicated env vars are empty", () => {
  const optionsJson = JSON.stringify({
    effect: "pull-request-write",
    contents: "read",
    "pull-requests": "write",
    issues: "write",
    actions: "read",
    "actions-variables": "write",
    release: "2.1.300",
    "kill-switch-ok": true,
  });
  const emptyGrantEnv = {
    EFFECT: "",
    CONTENTS: "",
    PULL_REQUESTS: "",
    ISSUES: "",
    ACTIONS: "",
    ACTIONS_VARIABLES: "",
    OPTIONS_JSON: optionsJson,
  };
  const ok = request(emptyGrantEnv, {
    mint: {
      effect: "pull-request-write",
      permissions: {
        contents: "read",
        pull_requests: "write",
        issues: "write",
        actions: "read",
        actions_variables: "write",
      },
    },
  });
  assert.equal(ok.status, 0, ok.stdout + ok.stderr);
  assert.deepEqual(JSON.parse(ok.body), { lane: "on-tidy-code", activity: "push-tidy-branch", release: "2.1.300" });
  assert.match(ok.output, /^token=ghs_lane$/m);

  const mismatched = request(emptyGrantEnv, {
    mint: {
      effect: "pull-request-write",
      permissions: {
        contents: "write",
        pull_requests: "write",
        issues: "write",
        actions: "read",
        actions_variables: "write",
      },
    },
  });
  assert.equal(mismatched.status, 1, mismatched.stdout + mismatched.stderr);

  const ks = request(emptyGrantEnv, { status: "403", body: { reason: "kill-switch" } });
  assert.equal(ks.status, 0, ks.stdout + ks.stderr);
  assert.match(ks.output, /^skip-reason=kill-switch$/m);

  for (const bad of ["not-json", "[]", '"str"']) {
    const failed = request({ ...emptyGrantEnv, OPTIONS_JSON: bad });
    assert.equal(failed.status, 1, bad);
    assert.match(failed.stdout, /::error::options-json must be a JSON object/);
  }
});
