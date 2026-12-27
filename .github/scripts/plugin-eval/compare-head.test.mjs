// test-scope: .github/actions/log-api-budget/rate-guard.vectors.json .github/actions/log-api-budget/api-budget.bash scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { apiBudgetEnv } from "../lib/api-budget-library.mjs";
import { tempDir } from "../lib/github-test-helpers.mjs";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "compare-head.sh");
const PULL = JSON.parse(
  readFileSync(new URL("fixtures/captured-held-pull.json", import.meta.url), "utf8"),
);
const CAPTURED_HEADERS = readFileSync(
  new URL("fixtures/captured-pull-200.headers", import.meta.url),
  "utf8",
);
const CLI_VECTORS_URL = new URL(
  "../../actions/log-api-budget/rate-guard-cli.vectors.json",
  import.meta.url,
);
const VECTORS = {
  ...JSON.parse(
    readFileSync(
      new URL("../../actions/log-api-budget/rate-guard.vectors.json", import.meta.url),
      "utf8",
    ),
  ),
  ...(existsSync(CLI_VECTORS_URL) ? JSON.parse(readFileSync(CLI_VECTORS_URL, "utf8")) : {}),
};
const REPO = PULL.head.repo.full_name;
const HEAD = PULL.head.sha;
const API_BUDGET = await apiBudgetEnv();

const STATUS_TEXT = {
  200: "OK",
  403: "Forbidden",
  429: "Too Many Requests",
  502: "Bad Gateway",
  503: "Service Unavailable",
  504: "Gateway Timeout",
};

function formatGhApiResponse({ status = 200, headers = {}, body = "" }) {
  const [statusLine, ...rest] = CAPTURED_HEADERS.split("\n");
  const proto = statusLine.split(" ")[0];
  const overrides = new Map(
    Object.entries(headers).map(([k, v]) => [k.toLowerCase(), [k, String(v)]]),
  );
  const kept = [];
  for (const raw of rest) {
    const line = raw.replace(/\r$/, "");
    if (line === "") break;
    const colon = line.indexOf(":");
    if (colon === -1) continue;
    const key = line.slice(0, colon);
    const lower = key.toLowerCase();
    if (overrides.has(lower)) {
      const [, val] = overrides.get(lower);
      kept.push(`${key}: ${val}\r`);
      overrides.delete(lower);
    } else {
      kept.push(`${line}\r`);
    }
  }
  for (const [, [key, val]] of overrides) {
    kept.push(`${key}: ${val}\r`);
  }
  const payload = typeof body === "string" ? body : JSON.stringify(body);
  return `${proto} ${status} ${STATUS_TEXT[status] ?? ""}\n${kept.join("\n")}\n\r\n${payload}`;
}

function vectorByName(name) {
  const found = VECTORS.vectors.find((entry) => entry.name === name);
  assert.ok(found, `missing vector: ${name}`);
  return found.input;
}

function stderrByName(name) {
  const found = VECTORS.stderr.find((entry) => entry.name === name);
  assert.ok(found, `missing stderr vector: ${name}`);
  return found.text;
}

const BIN = tempDir("compare-head-");
const writeStub = (name, body) => writeFileSync(join(BIN, name), body, { mode: 0o755 });

writeStub(
  "gh",
  `#!/usr/bin/env bash
if [ -n "$STUB_SCRIPT" ]; then
  exec bash "$STUB_SCRIPT" "$@"
fi
[ -n "$STUB_FAIL" ] && exit 1
cat "$STUB_RESP_FILE"
`,
);

writeStub(
  "date",
  `#!/usr/bin/env bash
if [ -n "$STUB_CLOCK_FILE" ] && [ "$1" = +%s ]; then
  cat "$STUB_CLOCK_FILE"
  exit 0
fi
exec /usr/bin/date "$@"
`,
);

writeStub(
  "sleep",
  `#!/usr/bin/env bash
if [ -n "$STUB_CLOCK_FILE" ]; then
  now=$(<"$STUB_CLOCK_FILE")
  printf '%s\\n' "$((now + $1))" >"$STUB_CLOCK_FILE"
fi
if [ -n "$STUB_SLEEP_LOG" ]; then
  printf '%s\\n' "$*" >>"$STUB_SLEEP_LOG"
  exit 0
fi
if [ -n "$STUB_CLOCK_FILE" ]; then
  exit 0
fi
exec /bin/sleep "$@"
`,
);

const BASE_NOW = 2000000000;

function initClock(work, now = BASE_NOW) {
  const clockFile = join(work, "clock");
  writeFileSync(clockFile, `${now}\n`);
  return clockFile;
}

function makePull(overrides = {}) {
  return {
    ...PULL,
    ...overrides,
    head: { ...PULL.head, ...(overrides.head ?? {}) },
    base: { ...PULL.base, ...(overrides.base ?? {}) },
  };
}

function runScript(extra = {}, pullBody = PULL) {
  const respFile = join(BIN, `resp-${Math.random().toString(36).slice(2)}.http`);
  writeFileSync(respFile, formatGhApiResponse({ status: 200, body: pullBody }));
  try {
    return spawnSync("bash", [SCRIPT], {
      encoding: "utf8",
      env: {
        PATH: `${BIN}:${process.env.PATH}`,
        GITHUB_REPOSITORY: REPO,
        PR: "7",
        HEAD_SHA: HEAD,
        DEFAULT_BRANCH: PULL.base.ref,
        STUB_RESP_FILE: respFile,
        ...extra,
      },
    });
  } finally {
    rmSync(respFile, { force: true });
  }
}

function writeAttemptStub(work, attempts) {
  const countFile = join(work, "count");
  const stub = join(work, "gh-stub.sh");
  const branches = attempts.map((attempt, index) => {
    const outFile = join(work, `attempt-${index + 1}.http`);
    const errFile = join(work, `attempt-${index + 1}.err`);
    writeFileSync(outFile, attempt.stdout);
    writeFileSync(errFile, attempt.stderr ? `${attempt.stderr}\n` : "");
    return `if [ "$n" -eq ${index + 1} ]; then
  cat "${outFile}"
  cat "${errFile}" >&2
  exit ${attempt.exitCode}
fi`;
  });
  writeFileSync(
    stub,
    `#!/usr/bin/env bash
n=0
[ -f "${countFile}" ] && n=$(<"${countFile}")
n=$((n + 1))
printf '%s' "$n" >"${countFile}"
${branches.join("\n")}
exit 2
`,
  );
  return { stub, countFile };
}

function runAttempts(work, attempts, env) {
  const { stub, countFile } = writeAttemptStub(work, attempts);
  const sleepLog = join(work, "sleep.log");
  const res = runScript({
    STUB_SCRIPT: stub,
    STUB_CLOCK_FILE: initClock(work),
    STUB_SLEEP_LOG: sleepLog,
    ...env,
  });
  return { res, countFile, sleepLog };
}

function primaryLimit(reset, stderrName) {
  const primary = vectorByName(
    "primary 403: remaining 0 stops the resource until x-ratelimit-reset",
  );
  return {
    stdout: formatGhApiResponse({
      status: primary.status,
      headers: { ...primary.headers, "x-ratelimit-reset": String(reset) },
      body: primary.body,
    }),
    stderr: stderrByName(stderrName),
    exitCode: 1,
  };
}

function recovered(reset) {
  return {
    stdout: formatGhApiResponse({
      status: 200,
      headers: { "x-ratelimit-remaining": "4999", "x-ratelimit-reset": String(reset + 3600) },
      body: PULL,
    }),
    stderr: "",
    exitCode: 0,
  };
}

test("an open pull request from this repository into the default branch at the dispatched head stands", () => {
  const res = runScript();
  assert.equal(res.status, 0, res.stdout + res.stderr);
  assert.match(res.stdout, new RegExp(`pull request #7 stands at ${HEAD}`));
});

test("a head that moved, a closed pull request, a fork, another base, or a failed read does not stand", () => {
  assert.equal(runScript({}, makePull({ head: { sha: "b".repeat(40) } })).status, 1);
  assert.equal(runScript({}, makePull({ state: "closed" })).status, 1);
  assert.equal(
    runScript({}, makePull({ head: { repo: { full_name: "someone/fork" } } })).status,
    1,
  );
  assert.equal(runScript({}, makePull({ base: { ref: "release" } })).status, 1);
  assert.equal(runScript({ STUB_FAIL: "1" }).status, 1);
  assert.equal(runScript({ HEAD_SHA: "short" }).status, 1);
  assert.equal(runScript({ MAX_WAIT_SECONDS: "bad" }).status, 1);
});

test("with REQUIRE_HOLD a pull request stands while draft or while the do-not-merge label holds it", () => {
  const label = PULL.labels.find(({ name }) => name === "do-not-merge");
  const status = (overrides = {}, extra = {}) => runScript(extra, makePull(overrides)).status;
  assert.equal(status({ labels: PULL.labels }, { REQUIRE_HOLD: "true" }), 0);
  assert.equal(
    status({ labels: [{ ...label, name: "needs-human" }, label] }, { REQUIRE_HOLD: "true" }),
    0,
  );
  assert.equal(
    status({ draft: true, labels: [] }, { REQUIRE_HOLD: "true" }),
    0,
    "a draft pull request needs no redundant do-not-merge label",
  );
  assert.equal(status({ draft: false, labels: [] }, { REQUIRE_HOLD: "true" }), 1);
  assert.equal(status({ labels: [] }, { REQUIRE_HOLD: "true" }), 1);
  assert.equal(
    status(
      {
        draft: false,
        labels: [
          { ...label, name: "needs-human" },
          { ...label, name: "do-not-merge-later" },
        ],
      },
      { REQUIRE_HOLD: "true" },
    ),
    1,
  );
  assert.equal(
    status({ draft: false, labels: [] }),
    0,
    "the record step's head check does not read the hold",
  );
});

test("a rate-limited head read whose reset fits inside MAX_WAIT_SECONDS waits and retries once", () => {
  const reset = BASE_NOW + 12;
  const resetIso = new Date(reset * 1000).toISOString().replace(".000Z", "Z");
  const { res, countFile, sleepLog } = runAttempts(
    tempDir("compare-head-wait-"),
    [primaryLimit(reset, "gh: a primary limit"), recovered(reset)],
    { MAX_WAIT_SECONDS: "60" },
  );
  assert.equal(res.status, 0, res.stdout + res.stderr);
  assert.equal(readFileSync(countFile, "utf8"), "2");
  assert.match(
    res.stdout,
    new RegExp(
      `::notice::pull request #7 head read hit GitHub's rate limit; waiting 13s until ${resetIso} before retrying once`,
    ),
  );
  assert.equal(readFileSync(sleepLog, "utf8").trim(), "13");
});

test("a rate-limited head read whose reset exceeds MAX_WAIT_SECONDS fails immediately naming the reset time", () => {
  const reset = BASE_NOW + 900;
  const resetIso = new Date(reset * 1000).toISOString().replace(".000Z", "Z");
  const { res, sleepLog } = runAttempts(
    tempDir("compare-head-exceed-"),
    [
      primaryLimit(
        reset,
        "gh: a primary limit with GitHub's support and terms text (run 39906176584)",
      ),
    ],
    { MAX_WAIT_SECONDS: "180" },
  );
  assert.equal(res.status, 1);
  assert.equal(existsSync(sleepLog), false, "must not sleep when reset exceeds MAX_WAIT_SECONDS");
  assert.match(
    res.stdout,
    new RegExp(
      `::error::pull request #7 head read hit GitHub's rate limit; resets at ${resetIso} \\(in 901s, exceeding the 180s wait budget\\)`,
    ),
  );
});

test("a secondary rate limit with retry-after waits once and fails naming the reset time if the retry is still limited", () => {
  const secondary = vectorByName(
    "secondary 403 with retry-after stops every pool for retry-after seconds",
  );
  const attempt = {
    stdout: formatGhApiResponse({
      status: secondary.status,
      headers: { ...secondary.headers, "retry-after": "15" },
      body: secondary.body,
    }),
    stderr: stderrByName("gh: a secondary limit"),
    exitCode: 1,
  };
  const { res, countFile, sleepLog } = runAttempts(
    tempDir("compare-head-retry-"),
    [attempt, attempt],
    { MAX_WAIT_SECONDS: "60" },
  );
  assert.equal(res.status, 1);
  assert.equal(readFileSync(countFile, "utf8"), "2", "retries once and never loops");
  assert.equal(readFileSync(sleepLog, "utf8").trim(), "16");
  assert.match(
    res.stdout,
    /::error::pull request #7 head read still hit GitHub's rate limit after waiting; resets at \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z/,
  );
});

test("a secondary rate limit with no retry-after does not confuse the primary reset header for its reset time", () => {
  const reset = BASE_NOW + 10;
  const secondary = vectorByName(
    "secondary 403 with retry-after stops every pool for retry-after seconds",
  );
  const { "retry-after": _dropped, ...headersWithoutRetryAfter } = secondary.headers;
  const { res, sleepLog } = runAttempts(
    tempDir("compare-head-no-ra-"),
    [
      {
        stdout: formatGhApiResponse({
          status: secondary.status,
          headers: { ...headersWithoutRetryAfter, "x-ratelimit-reset": String(reset) },
          body: secondary.body,
        }),
        stderr: stderrByName("gh: a secondary limit"),
        exitCode: 1,
      },
    ],
    { MAX_WAIT_SECONDS: "60" },
  );
  assert.equal(res.status, 1);
  assert.equal(existsSync(sleepLog), false);
  assert.match(
    res.stdout,
    /::error::pull request #7 head read hit GitHub's rate limit with no reset time header/,
  );
});

test("with api-budget.bash active via RUNNER_TEMP, waiting past x-ratelimit-reset clears the stop and lets the retry succeed", () => {
  const work = tempDir("compare-head-budget-");
  const reset = BASE_NOW + 12;
  const { res, countFile, sleepLog } = runAttempts(
    work,
    [primaryLimit(reset, "gh: a primary limit"), recovered(reset)],
    { RUNNER_TEMP: work, ...API_BUDGET, MAX_WAIT_SECONDS: "60" },
  );
  assert.equal(res.status, 0, res.stdout + res.stderr);
  assert.equal(readFileSync(countFile, "utf8"), "2");
  assert.equal(readFileSync(sleepLog, "utf8").trim(), "13");
  assert.match(res.stdout, new RegExp(`pull request #7 stands at ${HEAD}`));
});

test("transient HTTP 502/503/504 head reads retry up to twice with backoff and succeed when GitHub recovers", () => {
  const { res, countFile, sleepLog } = runAttempts(
    tempDir("compare-head-504-ok-"),
    [
      {
        stdout: formatGhApiResponse({ status: 504, body: "<html>504</html>" }),
        stderr: "gh: 504 Gateway Timeout",
        exitCode: 1,
      },
      {
        stdout: formatGhApiResponse({ status: 502, body: "<html>502</html>" }),
        stderr: "gh: 502 Bad Gateway",
        exitCode: 1,
      },
      { stdout: formatGhApiResponse({ status: 200, body: PULL }), stderr: "", exitCode: 0 },
    ],
    { MAX_WAIT_SECONDS: "60" },
  );
  assert.equal(res.status, 0, res.stdout + res.stderr);
  assert.equal(readFileSync(countFile, "utf8"), "3");
  assert.deepEqual(readFileSync(sleepLog, "utf8").trim().split("\n"), ["5", "15"]);
  assert.match(res.stdout, /transient HTTP 504; waiting 5s before retry 1\/2/);
  assert.match(res.stdout, /transient HTTP 502; waiting 15s before retry 2\/2/);
});

test("persistent HTTP 504 head reads stop after 2 retries and never retry beyond MAX_WAIT_SECONDS", () => {
  const fail504 = {
    stdout: formatGhApiResponse({ status: 504, body: "504" }),
    stderr: "gh: 504",
    exitCode: 1,
  };
  const { res, countFile } = runAttempts(
    tempDir("compare-head-504-fail-"),
    [fail504, fail504, fail504],
    { MAX_WAIT_SECONDS: "60" },
  );
  assert.equal(res.status, 1);
  assert.equal(readFileSync(countFile, "utf8"), "3");
  assert.match(res.stdout, /::error::pull request #7 did not read/);

  const tight = runAttempts(tempDir("compare-head-504-tight-"), [fail504, fail504], {
    MAX_WAIT_SECONDS: "3",
  });
  assert.equal(tight.res.status, 1);
  assert.equal(readFileSync(tight.countFile, "utf8"), "1");
  assert.equal(existsSync(tight.sleepLog), false);
});

test("transient 5xx sleep counts toward MAX_WAIT_SECONDS when followed by a rate-limited 429 response", () => {
  const secondary = vectorByName(
    "secondary 403 with retry-after stops every pool for retry-after seconds",
  );
  const { res, countFile, sleepLog } = runAttempts(
    tempDir("compare-head-504-429-"),
    [
      { stdout: formatGhApiResponse({ status: 504, body: "504" }), stderr: "gh: 504", exitCode: 1 },
      {
        stdout: formatGhApiResponse({
          status: 429,
          headers: { ...secondary.headers, "retry-after": "12" },
          body: secondary.body,
        }),
        stderr: "gh: HTTP 429",
        exitCode: 1,
      },
    ],
    { MAX_WAIT_SECONDS: "15" },
  );
  assert.equal(res.status, 1);
  assert.equal(readFileSync(countFile, "utf8"), "2");
  assert.equal(readFileSync(sleepLog, "utf8").trim(), "5");
  assert.match(res.stdout, /exceeding the 15s wait budget/);
});
