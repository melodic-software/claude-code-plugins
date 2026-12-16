import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "compare-head.sh");
const BIN = mkdtempSync(join(tmpdir(), "compare-head-"));
after(() => rmSync(BIN, { recursive: true, force: true }));

writeFileSync(
  join(BIN, "gh"),
  `#!/usr/bin/env bash
if [ -n "$STUB_SCRIPT" ]; then
  exec bash "$STUB_SCRIPT" "$@"
fi
[ -n "$STUB_FAIL" ] && exit 1
printf 'HTTP/2 200\\r\\ncontent-type: application/json\\r\\n\\r\\n%s\\n' "$STUB_JSON"
`,
);
chmodSync(join(BIN, "gh"), 0o755);

writeFileSync(
  join(BIN, "sleep"),
  `#!/usr/bin/env bash
if [ -n "$STUB_SLEEP_LOG" ]; then
  printf '%s\\n' "$*" >>"$STUB_SLEEP_LOG"
  exit 0
fi
exec /bin/sleep "$@"
`,
);
chmodSync(join(BIN, "sleep"), 0o755);

const PULL = JSON.parse(readFileSync(new URL("fixtures/captured-held-pull.json", import.meta.url), "utf8"));
const REPO = PULL.head.repo.full_name;
const HEAD = PULL.head.sha;

function makePull(overrides = {}) {
  return JSON.stringify({
    ...PULL,
    ...overrides,
    head: { ...PULL.head, ...(overrides.head ?? {}) },
    base: { ...PULL.base, ...(overrides.base ?? {}) },
  });
}

function runScript(extra = {}) {
  return spawnSync("bash", [SCRIPT], {
    encoding: "utf8",
    env: {
      PATH: `${BIN}:${process.env.PATH}`,
      GITHUB_REPOSITORY: REPO,
      PR: "7",
      HEAD_SHA: HEAD,
      DEFAULT_BRANCH: PULL.base.ref,
      STUB_JSON: JSON.stringify(PULL),
      ...extra,
    },
  });
}

test("an open pull request from this repository into the default branch at the dispatched head stands", () => {
  const res = runScript();
  assert.equal(res.status, 0, res.stdout + res.stderr);
  assert.match(res.stdout, new RegExp(`pull request #7 stands at ${HEAD}`));
});

test("a head that moved, a closed pull request, a fork, another base, or a failed read does not stand", () => {
  assert.equal(runScript({ STUB_JSON: makePull({ head: { sha: "b".repeat(40) } }) }).status, 1);
  assert.equal(runScript({ STUB_JSON: makePull({ state: "closed" }) }).status, 1);
  assert.equal(runScript({ STUB_JSON: makePull({ head: { repo: { full_name: "someone/fork" } } }) }).status, 1);
  assert.equal(runScript({ STUB_JSON: makePull({ base: { ref: "release" } }) }).status, 1);
  assert.equal(runScript({ STUB_FAIL: "1" }).status, 1);
  assert.equal(runScript({ HEAD_SHA: "short" }).status, 1);
  assert.equal(runScript({ MAX_WAIT_SECONDS: "bad" }).status, 1);
});

test("with REQUIRE_HOLD a pull request stands only while the do-not-merge label holds it", () => {
  const label = PULL.labels.find(({ name }) => name === "do-not-merge");
  const status = (labels, extra = {}) => runScript({ STUB_JSON: makePull({ labels }), ...extra }).status;
  assert.equal(status(PULL.labels, { REQUIRE_HOLD: "true" }), 0);
  assert.equal(status([{ ...label, name: "needs-human" }, label], { REQUIRE_HOLD: "true" }), 0);
  assert.equal(status([], { REQUIRE_HOLD: "true" }), 1);
  assert.equal(status([{ ...label, name: "needs-human" }, { ...label, name: "do-not-merge-later" }], { REQUIRE_HOLD: "true" }), 1);
  assert.equal(status([]), 0, "the record step's head check does not read the hold");
});

test("a rate-limited head read whose reset fits inside MAX_WAIT_SECONDS waits and retries once", () => {
  const work = mkdtempSync(join(tmpdir(), "compare-head-wait-"));
  try {
    const countFile = join(work, "count");
    const sleepLog = join(work, "sleep.log");
    const reset = Math.floor(Date.now() / 1000) + 12;
    const resetIso = new Date(reset * 1000).toISOString().replace(".000Z", "Z");
    const stub = join(work, "gh-stub.sh");
    writeFileSync(
      stub,
      `#!/usr/bin/env bash
n=0
[ -f "${countFile}" ] && n=$(<"${countFile}")
n=$((n + 1))
printf '%s' "$n" >"${countFile}"
if [ "$n" -eq 1 ]; then
  printf 'HTTP/2 403\\r\\nx-ratelimit-remaining: 0\\r\\nx-ratelimit-reset: ${reset}\\r\\n\\r\\n{"message":"API rate limit exceeded"}\\n'
  echo "gh: API rate limit exceeded (HTTP 403)" >&2
  exit 1
fi
printf 'HTTP/2 200\\r\\nx-ratelimit-remaining: 4999\\r\\n\\r\\n%s\\n' "$STUB_JSON"
`,
    );
    const res = runScript({ STUB_SCRIPT: stub, STUB_SLEEP_LOG: sleepLog, MAX_WAIT_SECONDS: "60" });
    assert.equal(res.status, 0, res.stdout + res.stderr);
    assert.equal(readFileSync(countFile, "utf8"), "2");
    assert.match(res.stdout, new RegExp(`::notice::pull request #7 head read hit GitHub's rate limit; waiting \\d+s until ${resetIso} before retrying once`));
    const slept = Number(readFileSync(sleepLog, "utf8").trim());
    assert.ok(slept >= 1 && slept <= 60, `unexpected sleep ${slept}`);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("a rate-limited head read whose reset exceeds MAX_WAIT_SECONDS fails immediately naming the reset time", () => {
  const work = mkdtempSync(join(tmpdir(), "compare-head-exceed-"));
  try {
    const sleepLog = join(work, "sleep.log");
    const reset = Math.floor(Date.now() / 1000) + 900;
    const resetIso = new Date(reset * 1000).toISOString().replace(".000Z", "Z");
    const stub = join(work, "gh-stub.sh");
    writeFileSync(
      stub,
      `#!/usr/bin/env bash
printf 'HTTP/2 403\\r\\nx-ratelimit-remaining: 0\\r\\nx-ratelimit-reset: ${reset}\\r\\n\\r\\n{"message":"API rate limit exceeded"}\\n'
echo "gh: API rate limit exceeded (HTTP 403)" >&2
exit 1
`,
    );
    const res = runScript({ STUB_SCRIPT: stub, STUB_SLEEP_LOG: sleepLog, MAX_WAIT_SECONDS: "180" });
    assert.equal(res.status, 1);
    assert.equal(existsSync(sleepLog), false, "must not sleep when reset exceeds MAX_WAIT_SECONDS");
    assert.match(res.stdout, new RegExp(`::error::pull request #7 head read hit GitHub's rate limit; resets at ${resetIso} \\(in \\d+s, exceeding the 180s wait budget\\)`));
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("a secondary rate limit with retry-after waits once and fails naming the reset time if the retry is still limited", () => {
  const work = mkdtempSync(join(tmpdir(), "compare-head-retry-"));
  try {
    const countFile = join(work, "count");
    const sleepLog = join(work, "sleep.log");
    const stub = join(work, "gh-stub.sh");
    writeFileSync(
      stub,
      `#!/usr/bin/env bash
n=0
[ -f "${countFile}" ] && n=$(<"${countFile}")
n=$((n + 1))
printf '%s' "$n" >"${countFile}"
printf 'HTTP/2 429\\r\\nx-ratelimit-remaining: 4500\\r\\nretry-after: 15\\r\\n\\r\\n{"message":"You have exceeded a secondary rate limit"}\\n'
echo "gh: You have exceeded a secondary rate limit (HTTP 429)" >&2
exit 1
`,
    );
    const res = runScript({ STUB_SCRIPT: stub, STUB_SLEEP_LOG: sleepLog, MAX_WAIT_SECONDS: "60" });
    assert.equal(res.status, 1);
    assert.equal(readFileSync(countFile, "utf8"), "2", "retries once and never loops");
    assert.equal(readFileSync(sleepLog, "utf8").trim(), "16");
    assert.match(res.stdout, /::error::pull request #7 head read still hit GitHub's rate limit after waiting; resets at \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z/);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("a secondary rate limit with no retry-after does not confuse the primary reset header for its reset time", () => {
  const work = mkdtempSync(join(tmpdir(), "compare-head-no-ra-"));
  try {
    const sleepLog = join(work, "sleep.log");
    const reset = Math.floor(Date.now() / 1000) + 10;
    const stub = join(work, "gh-stub.sh");
    writeFileSync(
      stub,
      `#!/usr/bin/env bash
printf 'HTTP/2 403\\r\\nx-ratelimit-remaining: 4500\\r\\nx-ratelimit-reset: ${reset}\\r\\n\\r\\n{"message":"You have exceeded a secondary rate limit"}\\n'
exit 1
`,
    );
    const res = runScript({ STUB_SCRIPT: stub, STUB_SLEEP_LOG: sleepLog, MAX_WAIT_SECONDS: "60" });
    assert.equal(res.status, 1);
    assert.equal(existsSync(sleepLog), false);
    assert.match(res.stdout, /::error::pull request #7 head read hit GitHub's rate limit with no reset time header/);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("with api-budget.bash active via RUNNER_TEMP, waiting past x-ratelimit-reset clears the stop and lets the retry succeed", () => {
  const work = mkdtempSync(join(tmpdir(), "compare-head-budget-"));
  try {
    const countFile = join(work, "count");
    const reset = Math.floor(Date.now() / 1000) + 1;
    const stub = join(work, "gh-stub.sh");
    writeFileSync(
      stub,
      `#!/usr/bin/env bash
n=0
[ -f "${countFile}" ] && n=$(<"${countFile}")
n=$((n + 1))
printf '%s' "$n" >"${countFile}"
if [ "$n" -eq 1 ]; then
  printf 'HTTP/2 403\\r\\nx-ratelimit-limit: 5000\\r\\nx-ratelimit-remaining: 0\\r\\nx-ratelimit-used: 5000\\r\\nx-ratelimit-reset: ${reset}\\r\\nx-ratelimit-resource: core\\r\\n\\r\\n{"message":"API rate limit exceeded"}\\n'
  exit 1
fi
printf 'HTTP/2 200\\r\\nx-ratelimit-limit: 5000\\r\\nx-ratelimit-remaining: 4999\\r\\nx-ratelimit-used: 1\\r\\nx-ratelimit-reset: $(( ${reset} + 3600 ))\\r\\nx-ratelimit-resource: core\\r\\n\\r\\n%s\\n' "$STUB_JSON"
`,
    );
    const res = runScript({ STUB_SCRIPT: stub, RUNNER_TEMP: work, MAX_WAIT_SECONDS: "10" });
    assert.equal(res.status, 0, res.stdout + res.stderr);
    assert.equal(readFileSync(countFile, "utf8"), "2");
    assert.match(res.stdout, new RegExp(`pull request #7 stands at ${HEAD}`));
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});
