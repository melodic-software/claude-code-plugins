// test-scope: .github/workflows/*.yml
// test-scope: .github/scripts/pr-unblock/check-pr-head.sh .github/scripts/pr-run-activity-read/report-pr-head.sh plugins/guardrails/hooks/fixtures/pr-verify-fail-run-artifacts.json
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { chmodSync, copyFileSync, existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import zlib from "node:zlib";
import { test } from "node:test";
import { readingLine, recordReading, routeOf } from "./api-budget.mjs";
import { apiLimits, createRateLimitLatch, FALLBACK_NOTE, PLACEHOLDERS, poolOf, REST_PATH_WORDS, routeOk } from "./rate-guard.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";
import { workflowText } from "../../scripts/lib/workflow-text.mjs";

const ROOT = process.getuid?.() === 0;
const LIB = new URL("./api-budget.bash", import.meta.url).pathname;
const ACTION = readFileSync(new URL("./action.yml", import.meta.url), "utf8");
const CI = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");

const RUNNER = {
  GITHUB_WORKFLOW_REF: "melodic-software/claude-code-plugins/.github/workflows/pr-require-checks.yml@refs/pull/9/merge",
  GITHUB_JOB: "ci-status",
  GITHUB_RUN_ID: "39931677333",
  GITHUB_RUN_ATTEMPT: "2",
};
const WHERE = "workflow=.github/workflows/pr-require-checks.yml job=ci-status run=39931677333 attempt=2";
const NOTICE = "::notice title=api-budget::";
const READ = 'f=$(mktemp -p "$RUNNER_TEMP"); cat >"$f"; api_budget_read';

const head = ({ status = 200, used, reset = 1792748042, resource = "core" }) =>
  `HTTP/2.0 ${status} OK\nContent-Type: application/json\r\nX-Ratelimit-Limit: 5000\r\n` +
  `X-Ratelimit-Remaining: ${5000 - used}\r\nX-Ratelimit-Reset: ${reset}\r\nX-Ratelimit-Resource: ${resource}\r\n` +
  `X-Ratelimit-Used: ${used}\r\n\r\n`;

function withDir(fn) {
  const dir = tempDir("api-budget-");
  try {
    return fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function bash(dir, script, { input = "", env = {}, path = process.env.PATH } = {}) {
  const result = spawnSync("bash", ["-c", `. "${LIB}"\n${script}`], {
    input,
    encoding: "utf8",
    env: { PATH: path, RUNNER_TEMP: dir, TMPDIR: dir, ...RUNNER, ...env },
  });
  return { stdout: result.stdout, stderr: result.stderr, status: result.status, signal: result.signal };
}

const state = (dir, token) => readFileSync(join(dir, "api-budget", token), "utf8");

const readEach = (dir, token, ...blocks) => blocks.forEach((input) => bash(dir, `${READ} ${token} "$f" >/dev/null`, { input }));

test("api_budget_read reads only the leading header block and passes the body through unchanged", () =>
  withDir((dir) => {
    const body = "keep1\nHTTP/1.1 200 x\nflagged()\n\nafter\n";
    const out = bash(dir, `${READ} github-token "$f"`, { input: head({ used: 120 }) + body });
    assert.equal(out.stdout, body);
    assert.equal(state(dir, "github-token"), "200 5000 4880 120 1792748042 core other\n");
    assert.equal(bash(dir, `${READ} lanes-app "$f"`, { input: "[1]\n" }).stdout, "[1]\n");
    assert.equal(existsSync(join(dir, "api-budget", "lanes-app")), false);
    assert.equal(bash(dir, `${READ} x "$f"`, { input: `${head({ used: 1 })}{"a":1}` }).stdout, '{"a":1}');
  }));

test("api_budget_emit writes the last reading of each resource, core last", () =>
  withDir((dir) => {
    readEach(dir, "lanes-app", head({ used: 10 }), head({ used: 4, resource: "graphql" }), head({ used: 12 }), head({ used: 9, resource: "graphql" }));
    const lines = bash(dir, "api_budget_emit lanes-app").stdout.split("\n").filter(Boolean);
    assert.deepEqual(
      lines.map((line) => line.slice(line.indexOf(" used="))),
      [" used=9 reset=1792748042 resource=graphql cost=5", " used=12 reset=1792748042 resource=core cost=2"],
    );
  }));

test("the gh wrapper keeps stdout, stderr and the exit status, and reads the headers", () =>
  withDir((dir) => {
    writeFileSync(
      join(dir, "gh"),
      `#!/usr/bin/env bash\n[[ $1 == api && $2 == -i && $3 == route ]] || { echo "args: $*" >&2; exit 9; }\n` +
        `printf '${head({ status: 403, used: 5000 }).replace(/\r/g, "\\r").replace(/\n/g, "\\n")}{"message":"rate limit"}'\n` +
        `echo 'gh: rate limit (HTTP 403)' >&2\nexit 1\n`,
    );
    chmodSync(join(dir, "gh"), 0o755);
    const out = bash(dir, 'api_budget_wrap_gh github-token\nbody=$(gh api route --jq .) || echo "exit=$?"\necho "$body"', {
      path: `${dir}:${process.env.PATH}`,
    });
    assert.equal(out.stdout, 'exit=1\n{"message":"rate limit"}\n');
    assert.match(out.stderr, /^gh: rate limit \(HTTP 403\)\n::error::'gh api route --jq \.' hit GitHub's core API rate limit/);
    assert.equal(state(dir, "github-token"), "403 5000 0 5000 1792748042 core {x}\n");
    rmSync(join(dir, "api-budget", "stop"), { force: true });
    for (const args of ["pr view 1", "api route --paginate --jq .", "api --silent route"]) {
      const plain = bash(dir, `api_budget_wrap_gh github-token\ngh ${args}`, { path: `${dir}:${process.env.PATH}` });
      assert.equal(plain.stderr, `args: ${args}\n`);
      assert.equal(plain.status, 9);
    }
  }));

test("api_budget_emit writes the hub line for each reset's last reading, cost since the first with the same reset", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 13 }), head({ used: 100, reset: 1792748100 }), head({ used: 328, reset: 1792748100 }));
    assert.equal(
      bash(dir, "api_budget_emit github-token").stdout,
      `${NOTICE}token=github-token ${WHERE} limit=5000 remaining=4987 used=13 reset=1792748042 resource=core cost=na\n` +
        `${NOTICE}token=github-token ${WHERE} limit=5000 remaining=4672 used=328 reset=1792748100 resource=core cost=228\n`,
    );
  }));

test("api_budget_emit writes cost=na for a reset with one reading", () =>
  withDir((dir) => {
    readEach(dir, "lanes-app", head({ used: 900 }), head({ used: 3, reset: 1792751642 }));
    assert.equal(
      bash(dir, "api_budget_emit lanes-app").stdout,
      `${NOTICE}token=lanes-app ${WHERE} limit=5000 remaining=4100 used=900 reset=1792748042 resource=core cost=na\n` +
        `${NOTICE}token=lanes-app ${WHERE} limit=5000 remaining=4997 used=3 reset=1792751642 resource=core cost=na\n`,
    );
  }));

test("api_budget_emit shows both core counters of one token, the job's latest core reading last", () =>
  withDir((dir) => {
    const [A, B] = [1792748042, 1792748500];
    readEach(
      dir,
      "github-token",
      head({ used: 3800, reset: B }),
      head({ used: 1200, reset: A }),
      head({ used: 7, reset: A, resource: "graphql" }),
      head({ used: 3805, reset: B }),
      head({ used: 1210, reset: A }),
    );
    const out = bash(dir, `lines=$(api_budget_emit github-token); printf "%s\\n" "$lines"; echo "last cost \${lines##*cost=}"`).stdout;
    assert.deepEqual(
      out
        .split("\n")
        .filter(Boolean)
        .map((line) => (line.startsWith(NOTICE) ? line.slice(line.indexOf(" used=")) : line)),
      [
        ` used=7 reset=${A} resource=graphql cost=na`,
        ` used=3805 reset=${B} resource=core cost=5`,
        ` used=1210 reset=${A} resource=core cost=10`,
        "last cost 10",
      ],
    );
  }));

test("api_budget_emit keeps a refused reading that is not its counter's last, and does not repeat one that is", () =>
  withDir((dir) => {
    const [A, B] = [1792748042, 1792748500];
    readEach(
      dir,
      "github-token",
      head({ status: 403, used: 5000, reset: A }),
      head({ used: 3900, reset: B }),
      head({ status: 403, used: 3950, reset: B }),
      head({ used: 3960, reset: B }),
    );
    assert.deepEqual(
      bash(dir, "api_budget_emit github-token")
        .stdout.split("\n")
        .filter(Boolean)
        .map((line) => line.slice(line.indexOf(" used="))),
      [` used=3950 reset=${B} resource=core cost=50`, ` used=5000 reset=${A} resource=core cost=na`, ` used=3960 reset=${B} resource=core cost=60`],
    );
  }));

test("api_budget_emit writes a line for each refused reading and then the last", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 1000 }), head({ status: 403, used: 1066 }), head({ status: 429, used: 1066 }), head({ used: 1070 }));
    const lines = bash(dir, "api_budget_emit github-token").stdout.split("\n").filter(Boolean);
    assert.deepEqual(
      lines.map((line) => line.slice(line.indexOf(" used="))),
      [
        " used=1066 reset=1792748042 resource=core cost=66",
        " used=1066 reset=1792748042 resource=core cost=66",
        " used=1070 reset=1792748042 resource=core cost=70",
      ],
    );
  }));

test("api_budget_emit names unset runner fields na and skips a token with no reading", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 7 }));
    const env = { GITHUB_WORKFLOW_REF: "", GITHUB_JOB: "", GITHUB_RUN_ID: "", GITHUB_RUN_ATTEMPT: "" };
    assert.equal(
      bash(dir, "api_budget_emit lanes-app github-token", { env }).stdout,
      `${NOTICE}token=github-token workflow=na job=na run=na attempt=na limit=5000 remaining=4993 used=7 reset=1792748042 resource=core cost=na\n`,
    );
  }));

test("recordReading appends the same line shape, na for a missing or malformed value, and needs a token name", () =>
  withDir((dir) => {
    const headers = new Headers({ "x-ratelimit-limit": "5000", "x-ratelimit-used": "12", "x-ratelimit-resource": "Core!" });
    assert.equal(readingLine(304, headers), "304 5000 na 12 na na other\n");
    recordReading({ token: "github-token", dir, status: 200, headers });
    recordReading({ token: "", dir, status: 200, headers });
    assert.equal(state(dir, "github-token"), "200 5000 na 12 na na other\n");
    assert.equal(existsSync(join(dir, "api-budget", "lanes-app")), false);
  }));

const PAT = ["ghp", "abcdefghijklmnopqrstuvwxyz0123456789"].join("_");
const ROUTES = [
  ...JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8")).routes.map(({ url, route, absent }) => [url, route, absent]),
  [`search/issues?q=repo:o/r+is:open&access_token=${PAT}`, "search/issues", [PAT, "access_token", "is:open"]],
  [`repos/o/r/contents/.github/${PAT}`, "repos/{repo}/contents/{x}/{x}", [PAT, ".github"]],
  [`user/${PAT}`, "user/{x}", [PAT]],
];

test("routeOf and the shell's api_route template each request path alike, leaking nothing", () =>
  withDir((dir) => {
    const shell = bash(dir, `while IFS= read -r u; do api_budget_route api "$u"; done`, { input: `${ROUTES.map(([url]) => url).join("\n")}\n` });
    const fromShell = shell.stdout.split("\n").slice(0, -1);
    const fromNode = ROUTES.map(([url]) => routeOf(url));
    assert.deepEqual(fromShell, ROUTES.map(([, route]) => route), shell.stderr);
    assert.deepEqual(fromNode, ROUTES.map(([, route]) => route));
    ROUTES.forEach(([url, , names], i) => {
      for (const out of [fromShell[i], fromNode[i]]) {
        for (const name of names) assert.ok(!out.includes(name), `${url} -> ${out} carries ${name}`);
        assert.ok(routeOk(out), `${url} -> ${out}`);
      }
    });
    assert.equal(bash(dir, "api_budget_route api -X PATCH -H 'Accept: x' --jq .id repos/o/r/issues/3 -f body=hi").stdout, "repos/{repo}/issues/{n}\n");
    assert.equal(bash(dir, "api_budget_route api --method=POST -fquery='query { viewer { login } }' graphql").stdout, "graphql\n");
    assert.equal(bash(dir, "api_budget_route pr view 1").stdout, "other\n");
  }));

test("api-budget.bash names a fallback stop as rate-guard.mjs's FALLBACK_NOTE", () =>
  withDir((dir) => assert.equal(bash(dir, 'printf %s "$API_BUDGET_FALLBACK_NOTE"').stdout, FALLBACK_NOTE)));

test("gh guard: a refusal on a stop rate-guard.mjs guessed names it a fallback", async () => {
  const dir = tempDir("api-budget-");
  try {
    const stopFile = join(dir, "api-budget", "stop");
    const options = { log: () => {}, fail: () => {}, limits: () => ({}), stopFile };
    const refused = async (status, headers) => {
      rmSync(join(dir, "api-budget"), { recursive: true, force: true });
      await createRateLimitLatch(options).guard(async () => new Response(JSON.stringify({ message: "API rate limit exceeded for installation ID 1." }), { status, headers }))("https://api.github.com/repos/o/r");
      const at = new Date(Number(readFileSync(stopFile, "utf8").split(" ")[1]) * 1000).toISOString().replace(".000Z", "Z");
      return { at, out: guarded(dir, ["200 4000 - {}"], "gh api repos/o/r/pulls/2 >/dev/null || true") };
    };
    const guess = await refused(403, {});
    assert.equal(guess.out.stderr, `::error::'gh api repos/o/r/pulls/2' was not sent: GitHub's core API rate limit holds until ${guess.at} (${FALLBACK_NOTE})\n`);
    const timed = await refused(403, { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(Math.floor(Date.now() / 1000) + 600), "x-ratelimit-resource": "core" });
    assert.equal(timed.out.stderr, `::error::'gh api repos/o/r/pulls/2' was not sent: GitHub's core API rate limit holds until ${timed.at}\n`);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("api-budget.bash's route word list is rate-guard.mjs's REST_PATH_WORDS", () =>
  withDir((dir) => {
    const keys = bash(dir, `awk "$API_BUDGET_ROUTE"' BEGIN { api_words(); for (k in API_WORD) print k }'`);
    assert.deepEqual(keys.stdout.split("\n").filter(Boolean).sort(), [...REST_PATH_WORDS, ...PLACEHOLDERS].sort(), keys.stderr);
    const placeholders = bash(dir, `awk "$API_BUDGET_ROUTE"' BEGIN { api_words(); for (k in API_WORD) if (k ~ /^[{]/) print k }'`);
    assert.deepEqual(placeholders.stdout.split("\n").filter(Boolean).sort(), [...PLACEHOLDERS].sort());
  }));

test("both writers append the route last, and every reader keeps its fields", () =>
  withDir((dir) => {
    const headers = new Headers({ "x-ratelimit-limit": "5000", "x-ratelimit-remaining": "4990", "x-ratelimit-used": "10", "x-ratelimit-reset": "1792748042", "x-ratelimit-resource": "core" });
    assert.equal(readingLine(200, headers, "repos/{repo}/pulls/{n}"), "200 5000 4990 10 1792748042 core repos/{repo}/pulls/{n}\n");
    assert.equal(readingLine(200, headers, "repos/o/r?token=x"), "200 5000 4990 10 1792748042 core other\n");
    recordReading({ token: "github-token", dir, status: 200, headers, route: routeOf("https://api.github.com/repos/o/r/pulls/9") });
    bash(dir, `${READ} github-token "$f" 'repos/{repo}/issues/{n}/comments' >/dev/null`, { input: head({ used: 11 }) });
    bash(dir, `${READ} github-token "$f" 'repos/o/r?x=1' >/dev/null`, { input: head({ used: 12 }) });
    assert.equal(
      state(dir, "github-token"),
      "200 5000 4990 10 1792748042 core repos/{repo}/pulls/{n}\n" +
        "200 5000 4989 11 1792748042 core repos/{repo}/issues/{n}/comments\n" +
        "200 5000 4988 12 1792748042 core other\n",
    );
    assert.match(bash(dir, "api_budget_emit github-token").stdout, /used=12 reset=1792748042 resource=core cost=2\n$/);
  }));

const routeLines = (dir, rows) => {
  mkdirSync(join(dir, "api-budget"), { recursive: true });
  writeFileSync(join(dir, "api-budget", "github-token"), rows.flatMap(([n, line]) => Array(n).fill(`${line}\n`)).join(""));
};

test("api_budget_emit_routes counts N by route, most first, 304s left out, a line with no route as other", () =>
  withDir((dir) => {
    routeLines(dir, [
      [3, "200 5000 1 2 3 core repos/{repo}/issues/{n}/comments"],
      [2, "304 5000 1 2 3 core repos/{repo}/issues/{n}/comments"],
      [2, "request graphql"],
      [2, "request repos/{repo}/pulls/{n}"],
      [1, "200 5000 1 2 3 core"],
      [1, "request"],
      [1, "200 5000 1 2 3 core repos/{repo}/x?y=ghp_1"],
    ]);
    assert.equal(
      bash(dir, "api_budget_emit_routes github-token").stdout,
      "::notice title=api-routes::github-token other=3 repos/{repo}/issues/{n}/comments=3 graphql=2 repos/{repo}/pulls/{n}=2 rest=0\n",
    );
    assert.equal(bash(dir, "api_budget_emit_calls github-token").stdout, "::notice title=api-calls::github-token=10 not-modified=2 graphql=2 core-by-reset=3:5 core-unread=3\n");
    assert.equal(bash(dir, "api_budget_emit_routes lanes-app").stdout, "::notice title=api-routes::lanes-app rest=0\n");
  }));

const splitSum = (line) => {
  const by = / core-by-reset=(\S+)/.exec(line)?.[1] ?? "";
  const unread = Number(/ core-unread=(\d+)/.exec(line)?.[1]);
  return by.split(",").filter(Boolean).reduce((sum, pair) => sum + Number(pair.split(":")[1]), unread);
};

test("api_budget_emit_calls splits the REST requests by core reset, ascending, and counts the rest as core-unread", () =>
  withDir((dir) => {
    routeLines(dir, [
      [3, "200 15000 14000 1000 1792748222 core repos/{repo}/issues/{n}"],
      [2, "200 5000 4990 10 1792748042 core repos/{repo}/pulls/{n}"],
      [1, "403 5000 0 5000 1792748042 core repos/{repo}/pulls/{n}"],
      [1, "304 5000 4990 10 1792748042 core repos/{repo}/pulls/{n}"],
      [2, "request repos/{repo}/actions/artifacts/{n}/{x}"],
      [1, "200 na na na na na repos/{repo}"],
      [1, "200 30 29 1 1792748100 search search/{x}"],
      [1, "200 5000 4000 1000 1792748300 graphql graphql"],
      [1, "request graphql"],
    ]);
    const line = bash(dir, "api_budget_emit_calls github-token").stdout;
    assert.equal(line, "::notice title=api-calls::github-token=12 not-modified=1 graphql=2 core-by-reset=1792748042:3,1792748222:3 core-unread=4\n");
    assert.equal(splitSum(line), 12 - 2, "the split covers N less the GraphQL requests");
    writeFileSync(join(dir, "api-budget", "lanes-app"), "request graphql\n");
    assert.equal(bash(dir, "api_budget_emit_calls lanes-app").stdout, "::notice title=api-calls::lanes-app=1 not-modified=0 graphql=1 core-unread=0\n", "no core reset, no core-by-reset");
  }));

test("api_budget_emit_calls counts two core counters 3 minutes apart and header-less requests from both writers", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 10 }), head({ used: 11 }), head({ used: 1, reset: 1792748222 }), "HTTP/2.0 200 OK\r\nContent-Type: application/json\r\n\r\n{}");
    const headers = new Headers({ "x-ratelimit-limit": "15000", "x-ratelimit-remaining": "14990", "x-ratelimit-used": "10", "x-ratelimit-reset": "1792748222", "x-ratelimit-resource": "core" });
    recordReading({ token: "github-token", dir, status: 200, headers, route: "repos/{repo}/pulls/{n}" });
    recordReading({ token: "github-token", dir, status: 200, headers, route: "repos/{repo}/pulls/{n}" });
    recordReading({ token: "github-token", dir, status: 200, headers: new Headers(), route: "repos/{repo}/pulls/{n}" });
    const line = bash(dir, "api_budget_emit_calls github-token").stdout;
    assert.equal(line, "::notice title=api-calls::github-token=7 not-modified=0 graphql=0 core-by-reset=1792748042:2,1792748222:3 core-unread=2\n");
    assert.equal(splitSum(line), 7);
  }));

test("api_budget_emit_routes names at most 15 routes in at most 1000 bytes and sums the rest", () =>
  withDir((dir) => {
    const words = [...REST_PATH_WORDS].filter((w) => w.length <= 9 && !["api", "v3", "graphql"].includes(w)).slice(0, 20).sort();
    routeLines(dir, words.map((w, i) => [30 - i, `request repos/{repo}/${w}`]));
    const line = bash(dir, "api_budget_emit_routes github-token").stdout;
    const shown = words.slice(0, 15).map((w, i) => `repos/{repo}/${w}=${30 - i}`);
    assert.equal(line, `::notice title=api-routes::github-token ${shown.join(" ")} rest=${15 + 14 + 13 + 12 + 11}\n`);
    const long = (w) => `repos/{repo}/pending_deployments/requested_reviewers/rerun-failed-jobs/${w}`;
    routeLines(dir, words.map((w, i) => [30 - i, `request ${long(w)}`]));
    const capped = bash(dir, "api_budget_emit_routes github-token").stdout;
    assert.ok(Buffer.byteLength(capped) <= 1001, `${Buffer.byteLength(capped)} bytes`);
    const named = [...capped.matchAll(/ (\S+)=(\d+)/g)].filter(([, route]) => route !== "rest");
    assert.ok(named.length < 15 && named.length > 0);
    assert.deepEqual(named.map(([, route]) => route), words.slice(0, named.length).map(long));
    const total = words.reduce((sum, _, i) => sum + 30 - i, 0);
    assert.equal(named.reduce((sum, [, , n]) => sum + Number(n), 0) + Number(/ rest=(\d+)\n$/.exec(capped)[1]), total);
  }));

test("the action emits each named token, the call count as an api-calls notice the hub reads (0 with no reading), the summary and the calls and costs outputs, and reads no /rate_limit", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 13 }), head({ used: 41 }), head({ status: 304, used: 41 }));
    const run = /\n {6}run: \|\n([\s\S]*)$/.exec(ACTION)[1].replace(/^ {8}/gm, "");
    writeFileSync(join(dir, "summary"), "");
    writeFileSync(join(dir, "output"), "");
    const out = execFileSync("bash", ["-c", run], {
      encoding: "utf8",
      env: {
        PATH: process.env.PATH,
        ...RUNNER,
        RUNNER_TEMP: dir,
        TMPDIR: dir,
        GITHUB_ACTION_PATH: new URL(".", import.meta.url).pathname,
        GITHUB_STEP_SUMMARY: join(dir, "summary"),
        GITHUB_OUTPUT: join(dir, "output"),
        TOKENS: "lanes-app\ngithub-token",
      },
    });
    assert.equal(
      out,
      "::notice title=api-calls::lanes-app=0 not-modified=0 graphql=0\n" +
        "::notice title=api-calls::github-token=2 not-modified=1 graphql=0 core-by-reset=1792748042:2 core-unread=0\n" +
        "::notice title=api-routes::lanes-app rest=0\n::notice title=api-routes::github-token other=2 rest=0\n" +
        `${NOTICE}token=github-token ${WHERE} limit=5000 remaining=4959 used=41 reset=1792748042 resource=core cost=28\n`,
    );
    assert.equal(
      readFileSync(join(dir, "summary"), "utf8"),
      "api-calls lanes-app=0 not-modified=0 graphql=0\n" +
        "api-calls github-token=2 not-modified=1 graphql=0 core-by-reset=1792748042:2 core-unread=0\n" +
        "api-routes lanes-app rest=0\napi-routes github-token other=2 rest=0\n" +
        `api-budget: token=github-token ${WHERE} limit=5000 remaining=4959 used=41 reset=1792748042 resource=core cost=28\ngithub-token-cost=28\n`,
    );
    assert.equal(readFileSync(join(dir, "output"), "utf8"), "calls=lanes-app-calls=0 github-token-calls=2\ncosts=github-token-cost=28\n");
    writeFileSync(join(dir, "output"), "");
    execFileSync("bash", ["-c", run], {
      encoding: "utf8",
      env: { PATH: process.env.PATH, ...RUNNER, RUNNER_TEMP: "", TMPDIR: dir, GITHUB_ACTION_PATH: new URL(".", import.meta.url).pathname, GITHUB_STEP_SUMMARY: join(dir, "summary"), GITHUB_OUTPUT: join(dir, "output"), TOKENS: "github-token" },
    });
    assert.equal(readFileSync(join(dir, "output"), "utf8"), "calls=github-token-calls=unknown\n");
    assert.doesNotMatch(ACTION + readFileSync(LIB, "utf8"), /gh api[^\n]*rate_limit/);
  }));

const STOP = "::notice title=api-stop::";
const stopFiles = (dir, files) => {
  mkdirSync(join(dir, "api-budget"), { recursive: true });
  for (const [name, text] of Object.entries(files)) {
    writeFileSync(join(dir, "api-budget", name), text);
  }
};

test("api_budget_emit_stops names each stopped pool's latest reset and its cause in one notice, by pool name", () =>
  withDir((dir) => {
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, "", "no stop file writes no notice");
    stopFiles(dir, { stop: "core 1795041000\ncore 1795045611\ngraphql 1795045000\n", cause: "core 1795045611 limit\ngraphql 1795045000 limit\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1795045611 limit; graphql 1795045000 limit\n`);
    stopFiles(dir, { stop: "core 1000000000\n", cause: "core 1000000000 limit\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1000000000 limit\n`, "a stop past its reset is still named");
  }));

test("api_budget_emit_stops calls a stop a server error hold only when every cause of it is one, and a rate limit otherwise", () =>
  withDir((dir) => {
    stopFiles(dir, { stop: "* 1795045611\n", cause: "* 1795045611 server-503\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}* 1795045611 server-503\n`);
    stopFiles(dir, { stop: "* 1795045611\n", cause: "* 1795045611 server-503\n* 1795045611 limit\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}* 1795045611 limit\n`, "a limit beside the hold is a rate limit");
    stopFiles(dir, { stop: "* 1795045611\n", cause: "* 1795040000 server-503\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}* 1795045611 limit\n`, "a stop no cause line names is a rate limit");
    stopFiles(dir, { stop: "core 1795045611\n", cause: "" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1795045611 limit\n`);
  }));

test("api_budget_emit_stops marks a time no header gave as guessed, from the shell's guessed file or Node's fallback file", () =>
  withDir((dir) => {
    stopFiles(dir, { stop: "* 1795045611\ncore 1795045000\n", guessed: "* 1795045611\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}* 1795045611 limit guessed; core 1795045000 limit\n`);
    rmSync(join(dir, "api-budget", "guessed"));
    stopFiles(dir, { stop: "core 1795045611\n", fallback: "core 1795045611\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1795045611 limit guessed\n`);
    stopFiles(dir, { stop: "core 1795045611\n", fallback: "core 1795040000\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1795045611 limit\n`, "a guess for another reset marks nothing");
    stopFiles(dir, { stop: "core 1795045611\n", guessed: "graphql 17950", fallback: "core 1795045611\n" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1795045611 limit guessed\n`, "a partial guessed line leaves the fallback's first line whole");
  }));

test("api_budget_emit_stops takes only whole stop lines, as the guard reads the stop file", () =>
  withDir((dir) => {
    stopFiles(dir, { stop: "core 1795045611\ncore soon\nCORE 1795049999\ncore 1795049999999\ngraphql 17950" });
    assert.equal(bash(dir, "api_budget_emit_stops").stdout, `${STOP}core 1795045611 limit\n`);
  }));

test("a stop the gh wrapper records for a refused call is the stop api_budget_emit_stops names", () =>
  withDir((dir) => {
    const reset = Math.floor(Date.now() / 1000) + 600;
    const refused = `HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Limit: 5000\r\nX-Ratelimit-Remaining: 0\r\nX-Ratelimit-Reset: ${reset}\r\nX-Ratelimit-Resource: core\r\n\r\n{"message":"API rate limit exceeded for installation."}`;
    writeFileSync(join(dir, "refused"), refused);
    const out = bash(dir, 'api_budget_observe "$RUNNER_TEMP/refused" core "gh api x" 2>/dev/null; api_budget_emit_stops');
    assert.equal(out.stdout, `${STOP}core ${reset} limit\n`);
  }));

test("the action writes the api-stop notice first, and to the summary", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 13 }));
    stopFiles(dir, { stop: "core 1795045611\n", cause: "core 1795045611 limit\n" });
    const run = /\n {6}run: \|\n([\s\S]*)$/.exec(ACTION)[1].replace(/^ {8}/gm, "");
    writeFileSync(join(dir, "summary"), "");
    writeFileSync(join(dir, "output"), "");
    const out = execFileSync("bash", ["-c", run], {
      encoding: "utf8",
      env: { PATH: process.env.PATH, ...RUNNER, RUNNER_TEMP: dir, TMPDIR: dir, GITHUB_ACTION_PATH: new URL(".", import.meta.url).pathname, GITHUB_STEP_SUMMARY: join(dir, "summary"), GITHUB_OUTPUT: join(dir, "output"), TOKENS: "github-token" },
    });
    assert.equal(out.split("\n")[0], `${STOP}core 1795045611 limit`);
    assert.equal(readFileSync(join(dir, "summary"), "utf8").split("\n")[0], "api-stop core 1795045611 limit");
  }));

test("ci-status's log step and mark-lanes' exit trap write the api-stop notice first", () =>
  withDir((dir) => {
    stopFiles(dir, { stop: "core 1795045611\n", cause: "core 1795045611 limit\n" });
    const env = { PATH: process.env.PATH, ...RUNNER, RUNNER_TEMP: dir, TMPDIR: dir, API_BUDGET_SH: readFileSync(LIB, "utf8") };
    const log = /\n {10}(\[ -z "\$\{API_BUDGET_SH:-\}" \] \|\| \{[^\n]*\})\n/.exec(CI.slice(CI.indexOf("\n  ci-status:\n")));
    assert.ok(log, "ci-status's log step emits in one block");
    assert.equal(execFileSync("bash", ["-c", log[1]], { encoding: "utf8", env }).split("\n")[0], `${STOP}core 1795045611 limit`);
    const trap = /\n {10}trap '([^'\n]*api_budget_emit_routes github-token)' EXIT\n/.exec(CI);
    assert.ok(trap, "mark-lanes emits from its exit trap");
    assert.equal(execFileSync("bash", ["-c", `eval "$API_BUDGET_SH"\n${trap[1]}`], { encoding: "utf8", env }).split("\n")[0], `${STOP}core 1795045611 limit`);
  }));

test("outside names the job-token steps no counted client sees in an api-uncounted notice after api-calls, skipping a bad name", () =>
  withDir((dir) => {
    const run = /\n {6}run: \|\n([\s\S]*)$/.exec(ACTION)[1].replace(/^ {8}/gm, "");
    writeFileSync(join(dir, "summary"), "");
    writeFileSync(join(dir, "output"), "");
    const out = execFileSync("bash", ["-c", run], {
      encoding: "utf8",
      env: {
        PATH: process.env.PATH,
        ...RUNNER,
        RUNNER_TEMP: dir,
        TMPDIR: dir,
        GITHUB_ACTION_PATH: new URL(".", import.meta.url).pathname,
        GITHUB_STEP_SUMMARY: join(dir, "summary"),
        GITHUB_OUTPUT: join(dir, "output"),
        TOKENS: "github-token",
        OUTSIDE: "detect-changes:pulls/files\nbad;name check-managed-files",
      },
    });
    assert.equal(
      out,
      "::notice title=api-calls::github-token=0 not-modified=0 graphql=0\n" +
        "::warning::api-budget: skipped an outside step name with other characters\n" +
        "::notice title=api-uncounted::github-token detect-changes:pulls/files check-managed-files\n" +
        "::notice title=api-routes::github-token rest=0\n",
    );
    assert.match(readFileSync(join(dir, "summary"), "utf8"), /^api-uncounted github-token detect-changes:pulls\/files check-managed-files$/m);
  }));

test("ci-status ends with the same api-budget and api-calls notices the action writes", () =>
  withDir((dir) => {
    readEach(dir, "github-token", head({ used: 13 }), head({ used: 41 }), head({ status: 304, used: 41 }));
    const start = CI.indexOf("\n  ci-status:\n");
    const next = CI.slice(start + 1).search(/\n {2}[a-z][a-z0-9-]*:/);
    const job = CI.slice(start, next < 0 ? undefined : start + 1 + next);
    assert.equal(job.match(/api_budget_emit github-token;/g)?.length, 1, "ci-status emits its notices once");
    const last = job.split(/\n {6}- name: /).at(-1).replace(/(\n *(#[^\n]*)?)+$/, "");
    assert.match(last, /^Log the API budget at the end\n {8}if: always\(\)\n/, "ci-status ends with the log step");
    const block = /\n {10}(\[ -z "\$\{API_BUDGET_SH:-\}" \] \|\| \{[^\n]*api_budget_emit github-token;[^\n]*\}\n?)$/.exec(last);
    assert.ok(block, "the log step emits its notices in one block");
    const out = execFileSync("bash", ["-c", block[1]], {
      encoding: "utf8",
      env: { PATH: process.env.PATH, ...RUNNER, RUNNER_TEMP: dir, TMPDIR: dir, API_BUDGET_SH: readFileSync(LIB, "utf8") },
    });
    assert.equal(
      out,
      `${NOTICE}token=github-token ${WHERE} limit=5000 remaining=4959 used=41 reset=1792748042 resource=core cost=28\n` +
        "::notice title=api-calls::github-token=2 not-modified=1 graphql=0 core-by-reset=1792748042:2 core-unread=0\n" +
        "::notice title=api-routes::github-token other=2 rest=0\n",
    );
    rmSync(join(dir, "api-budget"), { recursive: true });
    assert.equal(
      execFileSync("bash", ["-c", block[1]], { encoding: "utf8", env: { PATH: process.env.PATH, RUNNER_TEMP: dir, TMPDIR: dir, API_BUDGET_SH: readFileSync(LIB, "utf8") } }),
      "::notice title=api-calls::github-token=0 not-modified=0 graphql=0\n::notice title=api-routes::github-token rest=0\n",
    );
  }));

test("api_budget_classify decides every rate-guard vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  const floor = apiLimits({ resolvedPath: "" })["github-token"]["read-floor"];
  assert.ok(vectors.vectors.length > 0, "rate-guard.vectors.json holds vectors");
  for (const vector of vectors.vectors) {
    const input = { ...vector.input, now: vectors.vector_now * 1000, pool: poolOf(vector.input.url), floor };
    const out = withDir((dir) => bash(dir, 'jq -c "$API_BUDGET_CLASSIFY"', { input: JSON.stringify(input) }));
    assert.deepEqual(JSON.parse(out.stdout), vector.expect, `${vector.name}: ${out.stderr}`);
  }
});

test("api_budget's server error predicate decides every rate-guard vector's server_error", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  assert.deepEqual(new Set(vectors.vectors.filter((v) => "server_error" in v).map((v) => v.server_error)), new Set([true, false]));
  for (const vector of vectors.vectors) {
    const out = withDir((dir) => bash(dir, 'jq -c "$API_BUDGET_SERVER_ERROR"', { input: JSON.stringify(vector.input) }));
    assert.equal(JSON.parse(out.stdout), vector.server_error ?? false, `${vector.name}: ${out.stderr}`);
  }
});

function stubGh(dir) {
  writeFileSync(
    join(dir, "gh"),
    `#!/usr/bin/env bash
echo "$*" >>"$RUNNER_TEMP/calls"
n=$(wc -l <"$RUNNER_TEMP/calls")
read -r status remaining after body <<<"$(sed -n "\${n}p" "$RUNNER_TEMP/answers")"
case $status in
  ok) echo "$remaining $after $body"; exit 0 ;;
  fail) echo "$remaining $after $body" >&2; exit 1 ;;
esac
printf 'HTTP/2.0 %s X\\r\\nX-Ratelimit-Limit: 5000\\r\\nX-Ratelimit-Remaining: %s\\r\\nX-Ratelimit-Reset: %s\\r\\nX-Ratelimit-Resource: core\\r\\n' "$status" "$remaining" $(($(date +%s) + 3600))
[[ $after == - ]] || printf 'Retry-After: %s\\r\\n' "$after"
printf '\\r\\n%s\\n' "$body"
[[ $status == 200 ]]
`,
  );
  chmodSync(join(dir, "gh"), 0o755);
}

function guarded(dir, answers, script, env = {}) {
  stubGh(dir);
  writeFileSync(join(dir, "answers"), `${answers.join("\n")}\n`);
  writeFileSync(join(dir, "calls"), "");
  const out = bash(dir, `api_budget_wrap_gh github-token\n${script}`, { path: `${dir}:${process.env.PATH}`, env });
  return { ...out, calls: readFileSync(join(dir, "calls"), "utf8").split("\n").filter(Boolean) };
}

test("gh guard: a limited response sends no second call to its pool, and the error names the reset", () =>
  withDir((dir) => {
    const out = guarded(
      dir,
      ['403 0 - {"message":"API rate limit exceeded for installation ID 1."}', "200 4000 - {}", "200 4000 - {}"],
      'gh api repos/o/r/pulls/1 >/dev/null || echo "first=$?"\n' +
        'gh api repos/o/r/pulls/2 >/dev/null || echo "second=$?"\n' +
        "gh pr view 1 || echo \"pr=$?\"\n" +
        'gh api graphql -f query=x >/dev/null && echo "graphql=sent"',
    );
    assert.equal(out.stdout, "first=1\nsecond=1\npr=1\ngraphql=sent\n");
    assert.deepEqual(out.calls, ["api -i repos/o/r/pulls/1", "api -i graphql -f query=x"]);
    const reset = new Date(Number(readFileSync(join(dir, "api-budget", "stop"), "utf8").split(" ")[1]) * 1000).toISOString().replace(".000Z", "Z");
    assert.match(out.stderr, new RegExp(`::error::'gh api repos/o/r/pulls/1' hit GitHub's core API rate limit: no call to it before ${reset}`));
    assert.match(out.stderr, new RegExp(`::error::'gh api repos/o/r/pulls/2' was not sent: GitHub's core API rate limit holds until ${reset}`));
    assert.doesNotMatch(out.stderr, /::notice::/);
  }));

test("gh guard: when the caller holds, a rate limit is a notice, not an error, and each call still returns 1", () =>
  withDir((dir) => {
    const out = guarded(
      dir,
      ['403 0 - {"message":"API rate limit exceeded for installation ID 1."}', "200 4000 - {}"],
      'gh api repos/o/r/pulls/1 >/dev/null || echo "first=$?"\ngh api repos/o/r/pulls/2 >/dev/null || echo "second=$?"',
      { API_BUDGET_HOLD: "1" },
    );
    assert.equal(out.stdout, "first=1\nsecond=1\n");
    assert.deepEqual(out.calls, ["api -i repos/o/r/pulls/1"]);
    assert.match(out.stderr, /::notice::'gh api repos\/o\/r\/pulls\/1' hit GitHub's core API rate limit: no call to it before /);
    assert.match(out.stderr, /::notice::'gh api repos\/o\/r\/pulls\/2' was not sent: GitHub's core API rate limit holds until /);
    assert.doesNotMatch(out.stderr, /::error::/);
  }));

test("gh guard: retry-after stops every pool until it ends, and an ended stop lets calls go", () =>
  withDir((dir) => {
    const out = guarded(dir, ['403 4000 120 {"message":"You have exceeded a secondary rate limit."}', "200 4000 - {}"], 'gh api repos/o/r >/dev/null; gh api graphql -f query=x || echo "refused=$?"');
    assert.equal(out.stdout, "refused=1\n");
    assert.equal(out.calls.length, 1);
    const [pool, until] = readFileSync(join(dir, "api-budget", "stop"), "utf8").trim().split(" ");
    assert.equal(pool, "*");
    assert.ok(Math.abs(Number(until) - (Math.floor(Date.now() / 1000) + 120)) <= 5);
    writeFileSync(join(dir, "api-budget", "stop"), `* ${Math.floor(Date.now() / 1000) - 1}\n`);
    assert.equal(guarded(dir, ["200 4000 - {}"], "gh api repos/o/r").calls.length, 1);
  }));

test("gh guard: a 5xx with retry-after alone holds every pool for it, as a server error", () => {
  for (const status of [502, 503, 504]) {
    withDir((dir) => {
      const out = guarded(dir, [`${status} 4000 120 <html>unavailable</html>`, "200 4000 - {}"], 'gh api repos/o/r/pulls/1 >/dev/null || echo "first=$?"\ngh api graphql -f query=x >/dev/null || echo "second=$?"');
      assert.equal(out.stdout, "first=1\nsecond=1\n");
      assert.equal(out.calls.length, 1);
      const [pool, wait] = stopFor(dir);
      assert.equal(pool, "*");
      assert.ok(Math.abs(wait - 120) <= 5, String(wait));
      const until = Number(readFileSync(join(dir, "api-budget", "stop"), "utf8").trim().split(" ")[1]);
      const when = new Date(until * 1000).toISOString().replace(".000Z", "Z");
      assert.equal(readFileSync(join(dir, "api-budget", "cause"), "utf8"), `* ${until} server-${status}\n`);
      assert.equal(
        out.stderr,
        `::error title=GitHub server error::'gh api repos/o/r/pulls/1' got a GitHub server error, HTTP ${status} with a Retry-After: no call to it before ${when} (retry-after); the call returns 1\n` +
          `::error title=GitHub server error::'gh api graphql -f query=x' was not sent: GitHub answered HTTP ${status} with a Retry-After; no call to it before ${when}\n`,
      );
    });
  }
});

test("gh guard: a held server error is a notice under its own title when the caller holds", () =>
  withDir((dir) => {
    const out = guarded(dir, ["503 4000 120 {}"], "gh api repos/o/r >/dev/null; gh api repos/o/r >/dev/null", { API_BUDGET_HOLD: "1" });
    const lines = out.stderr.trim().split("\n");
    assert.equal(lines.length, 2);
    assert.ok(lines.every((line) => line.startsWith("::notice title=GitHub server error::")), out.stderr);
  }));

test("gh guard: a limit signal beside a 5xx's retry-after, or a 403 or 429 with one, stays a rate limit", () => {
  const cases = [
    ["503 with remaining 0", "503 0 5 {}", "repos/o/r"],
    ["503 naming a secondary limit", '503 4000 120 {"message":"You have exceeded a secondary rate limit."}', "repos/o/r"],
    ["503 naming a primary limit", '503 4000 120 {"message":"API rate limit exceeded for installation ID 1."}', "repos/o/r"],
    ["graphql 502 with RATE_LIMITED", '502 4000 120 {"errors":[{"type":"RATE_LIMITED","message":"API rate limit exceeded"}]}', "graphql -f query=x"],
    ["403 with retry-after", "403 4000 120 {}", "repos/o/r"],
    ["429 with retry-after", "429 4000 120 {}", "repos/o/r"],
  ];
  for (const [name, answer, args] of cases) {
    withDir((dir) => {
      const out = guarded(dir, [answer], `gh api ${args} >/dev/null; gh api repos/o/r/pulls/2 >/dev/null`);
      assert.match(out.stderr, new RegExp(`^::error::'gh api ${args}' hit GitHub's API rate limit: no call to it before \\S+ \\((retry-after|x-ratelimit-reset)\\); the call returns 1$`, "m"), name);
      assert.match(out.stderr, /^::error::'gh api repos\/o\/r\/pulls\/2' was not sent: GitHub's core API rate limit holds until /m, name);
      assert.doesNotMatch(out.stderr, /server error/, name);
      assert.match(readFileSync(join(dir, "api-budget", "cause"), "utf8"), /^\* \d+ limit\n$/, name);
    });
  }
});

test("gh guard: a 5xx without retry-after holds nothing", () =>
  withDir((dir) => {
    const out = guarded(dir, ["503 4000 - {}", "200 4000 - {}"], 'gh api repos/o/r >/dev/null || echo "first=$?"\ngh api repos/o/r >/dev/null && echo "second=sent"');
    assert.equal(out.stdout, "first=1\nsecond=sent\n");
    assert.equal(out.stderr, "");
    assert.equal(existsSync(join(dir, "api-budget", "stop")), false);
  }));

const stopFor = (dir) => {
  const [pool, until] = readFileSync(join(dir, "api-budget", "stop"), "utf8").trim().split(" ");
  return [pool, Number(until) - Math.floor(Date.now() / 1000)];
};

test("gh guard: a paginated call that fails on a primary limit stops every pool for an hour, not a minute", () =>
  withDir((dir) => {
    const out = guarded(dir, ["fail gh: API rate limit exceeded for installation. (HTTP 403)"], 'gh api repos/o/r/pulls --paginate || true\ngh api repos/o/r || echo "refused=$?"');
    assert.equal(out.stdout, "refused=1\n");
    assert.equal(out.calls.length, 1);
    const at = new Date(Number(readFileSync(join(dir, "api-budget", "stop"), "utf8").split(" ")[1]) * 1000).toISOString().replace(".000Z", "Z");
    assert.ok(out.stderr.includes(`no call to it before ${at} (${FALLBACK_NOTE}); the call returns 1\n`), out.stderr);
    assert.ok(out.stderr.includes(`::error::'gh api repos/o/r' was not sent: GitHub's core API rate limit holds until ${at} (${FALLBACK_NOTE})\n`), out.stderr);
    const [pool, left] = stopFor(dir);
    assert.equal(pool, "*");
    assert.ok(left >= 3595 && left <= 3600, `stopped for ${left}s`);
    const later = Math.floor(Date.now() / 1000) + 120;
    const shifted = guarded(dir, ["ok never"], `date() { echo ${later}; }\ngh api repos/o/r/pulls --paginate || echo "refused=$?"`);
    assert.equal(shifted.stdout, "refused=1\n");
    assert.equal(shifted.calls.length, 0);
  }));

test("gh guard: a paginated secondary or abuse-detection limit waits the minute; a 429 an hour", () =>
  withDir((dir) => {
    for (const [text, seconds] of [
      ["gh: You have exceeded a secondary rate limit. (HTTP 403)", 60],
      ["gh: You have triggered an abuse detection mechanism. (HTTP 403)", 60],
      ["gh: Too Many Requests (HTTP 429)", 3600],
    ]) {
      rmSync(join(dir, "api-budget"), { recursive: true, force: true });
      const out = guarded(dir, [`fail ${text}`], "gh api repos/o/r/pulls --paginate || true");
      const [pool, left] = stopFor(dir);
      assert.equal(pool, "*", text);
      assert.ok(left >= seconds - 5 && left <= seconds, `${text}: stopped for ${left}s`);
      assert.match(out.stderr, /::error::/, text);
    }
  }));

test("gh guard: a paginated primary limit holds to the reset of the one open window in earlier readings of its route, else the hour", () =>
  withDir((dir) => {
    const now = Math.floor(Date.now() / 1000);
    const primary = "fail gh: API rate limit exceeded for installation ID 1. (HTTP 403)";
    for (const [readings, seconds, label] of [
      [[`200 5000 12 4988 ${now + 900} core repos/{repo}/pulls`, "request repos/o/r/pulls", `200 5000 10 4990 ${now + 900} core repos/{repo}/pulls`], 900, "one open core window"],
      [[`200 5000 12 4988 ${now + 900} core repos/{repo}/pulls`, `200 5000 9 4991 ${now + 1800} core repos/{repo}/pulls`], 3600, "two open core windows"],
      [[`200 5000 12 4988 ${now - 10} core repos/{repo}/pulls`], 3600, "a window already past"],
      [["200 5000 12 4988 na core repos/{repo}/pulls"], 3600, "an unparsable reset"],
      [[`200 5000 12 4988 ${now + 900} graphql graphql`], 3600, "an open window of another pool"],
      [[`200 5000 12 4988 ${now + 900} core repos/{repo}`], 3600, "an open core window read on another route, maybe another counter"],
      [[], 3600, "no readings"],
    ]) {
      rmSync(join(dir, "api-budget"), { recursive: true, force: true });
      mkdirSync(join(dir, "api-budget"), { recursive: true });
      if (readings.length) writeFileSync(join(dir, "api-budget", "github-token"), `${readings.join("\n")}\n`);
      const out = guarded(dir, [primary], "gh api repos/o/r/pulls --paginate || true\ngh api repos/o/r/pulls/2 >/dev/null || true");
      const [pool, left] = stopFor(dir);
      assert.equal(pool, "*", label);
      assert.ok(left >= seconds - 5 && left <= seconds, `${label}: stopped for ${left}s`);
      assert.ok(out.stderr.includes(seconds === 900 ? "(x-ratelimit-reset of an earlier reading)" : `(${FALLBACK_NOTE})`), label);
      assert.equal(readFileSync(join(dir, "api-budget", "guessed"), "utf8"), readFileSync(join(dir, "api-budget", "stop"), "utf8"), label);
      const at = new Date(Number(readFileSync(join(dir, "api-budget", "stop"), "utf8").split(" ")[1]) * 1000).toISOString().replace(".000Z", "Z");
      const refusal = `::error::'gh api repos/o/r/pulls/2' was not sent: GitHub's core API rate limit holds until ${at}`;
      assert.ok(out.stderr.includes(seconds === 900 ? `${refusal}\n` : `${refusal} (${FALLBACK_NOTE})\n`), `${label}: ${out.stderr}`);
      assert.equal(existsSync(join(dir, "api-budget", "fallback")), seconds !== 900, label);
    }
    rmSync(join(dir, "api-budget"), { recursive: true, force: true });
    mkdirSync(join(dir, "api-budget"), { recursive: true });
    writeFileSync(join(dir, "api-budget", "github-token"), `200 5000 12 4988 ${now + 900} core repos/o/r\n`);
    guarded(dir, ["fail gh: You have exceeded a secondary rate limit. (HTTP 403)"], "gh api repos/o/r/pulls --paginate || true");
    const [, left] = stopFor(dir);
    assert.ok(left >= 55 && left <= 60, `secondary: stopped for ${left}s`);
  }));

test("gh guard: a 200 that spends the last request keeps its body and status 0, and stops the pool", () =>
  withDir((dir) => {
    const out = guarded(
      dir,
      ['200 0 - {"ok":1}', "200 4000 - {}"],
      'body=$(gh api repos/o/r) && echo "rc=0"\necho "$body"\ngh api repos/o/r/pulls >/dev/null || echo "next=$?"',
    );
    assert.equal(out.stdout, 'rc=0\n{"ok":1}\nnext=1\n');
    assert.equal(out.calls.length, 1);
    assert.match(state(dir, "github-token"), /^200 5000 0 /);
    assert.match(out.stderr, /; its answer stands, and later calls to it are refused$/m);
    assert.equal(stopFor(dir)[0], "core");
  }));

test("gh guard: a POST answered 200 with remaining 0 returns 0, so no caller resends the write", () =>
  withDir((dir) => {
    for (const flag of ["", "-i "]) {
      rmSync(join(dir, "api-budget"), { recursive: true, force: true });
      const out = guarded(dir, ['200 0 - {"id":1}'], `gh api ${flag}-X POST repos/o/r/issues/1/comments -f body=x >/dev/null && echo sent`);
      assert.equal(out.stdout, "sent\n", flag);
      assert.equal(out.calls.length, 1, flag);
    }
  }));

test("gh guard: a refused answer still returns 1 on both paths", () =>
  withDir((dir) => {
    for (const flag of ["", "-i "]) {
      rmSync(join(dir, "api-budget"), { recursive: true, force: true });
      const out = guarded(dir, ['403 0 - {"message":"API rate limit exceeded"}'], `gh api ${flag}repos/o/r >/dev/null || echo "rc=$?"`);
      assert.equal(out.stdout, "rc=1\n", flag);
      assert.match(out.stderr, /; the call returns 1$/m, flag);
    }
  }));

test("gh guard: a -i call is counted in api-calls, and a 304 as not-modified", () =>
  withDir((dir) => {
    const out = guarded(
      dir,
      ["200 4000 - {}", "304 4000 - "],
      'gh api -i repos/o/r >/dev/null\ngh api -i -H "If-None-Match: x" repos/o/r >/dev/null || true\napi_budget_emit_calls github-token',
    );
    assert.equal(out.calls.length, 2);
    assert.match(out.stdout, /^::notice title=api-calls::github-token=1 not-modified=1 graphql=0 core-by-reset=\d+:1 core-unread=0\n$/);
  }));

function scriptedGh(dir, lines) {
  writeFileSync(
    join(dir, "gh"),
    `#!/usr/bin/env bash
echo "$*" >>"$RUNNER_TEMP/calls"
rc=0
while IFS= read -r line; do
  text=\${line:2}
  case \${line:0:1} in
    o) printf '%s\\n' "$text" ;;
    e) printf '%s\\n' "$text" >&2 ;;
    n) printf '%s' "$text" >&2 ;;
    d) [[ \${GH_DEBUG:-} != 1 ]] || printf '%s\\n' "$text" >&2 ;;
    x) rc=$text ;;
  esac
done <"$RUNNER_TEMP/script"
exit "$rc"
`,
  );
  chmodSync(join(dir, "gh"), 0o755);
  writeFileSync(join(dir, "script"), lines.map((line) => `${line}\n`).join(""));
  writeFileSync(join(dir, "calls"), "");
}

const request = (url) => [
  "d * Request at 2026-10-28 17:14:16.342958108 +0000 UTC m=+0.118696845",
  `d * Request to ${url}`,
  "d * Request took 353.479902ms",
];
const LABELS = "https://api.github.com/repositories/1277265216/labels?per_page=20";

function wrappedAndBare(dir, lines, args) {
  scriptedGh(dir, lines);
  const path = `${dir}:${process.env.PATH}`;
  const wrapped = bash(dir, `api_budget_wrap_gh github-token\ngh ${args}\necho "rc=$?"\napi_budget_emit_calls github-token`, { path });
  rmSync(join(dir, "api-budget"), { recursive: true, force: true });
  const bare = bash(dir, `command gh ${args}\necho "rc=$?"`, { path });
  return { wrapped, bare };
}

test("gh guard: a paginated call of three pages counts three requests, with stdout and stderr as gh wrote them", () =>
  withDir((dir) => {
    const { wrapped, bare } = wrappedAndBare(
      dir,
      [...request("https://api.github.com/repos/o/r/labels?per_page=20"), "o 20", ...request(`${LABELS}&page=2`), "o 20", ...request(`${LABELS}&page=3`), "o 9"],
      "api --paginate repos/o/r/labels --jq length",
    );
    assert.equal(wrapped.stdout, "20\n20\n9\nrc=0\n::notice title=api-calls::github-token=3 not-modified=0 graphql=0 core-unread=3\n");
    assert.equal(bare.stdout, "20\n20\n9\nrc=0\n");
    assert.equal(wrapped.stderr, "");
    assert.equal(bash(dir, "api_budget_emit github-token").stdout, "");
  }));

test("gh guard: a call that is not gh api counts its requests and drops the git lines debug adds", () =>
  withDir((dir) => {
    const { wrapped, bare } = wrappedAndBare(
      dir,
      [
        "d [git remote -v]",
        "d [git config --get-regexp ^remote\\..*\\.gh-resolved$]",
        ...request("https://api.github.com/repos/o/r/actions/runs?exclude_pull_requests=true&per_page=1"),
        ...request("https://api.github.com/repos/o/r/actions/workflows?page=1&per_page=100"),
        "o []",
      ],
      "run list --limit 1 --json databaseId",
    );
    assert.equal(wrapped.stdout, "[]\nrc=0\n::notice title=api-calls::github-token=2 not-modified=0 graphql=0 core-unread=2\n");
    assert.equal(wrapped.stderr, bare.stderr);
  }));

test("gh guard: a failing call keeps gh's stderr byte for byte and its status", () =>
  withDir((dir) => {
    const { wrapped, bare } = wrappedAndBare(
      dir,
      [
        "d * Request at 2026-10-28 17:23:22.386063392 +0000 UTC m=+0.074866727",
        "d * Request to https://api.github.com/rate_limit",
        "d * proxyconnect tcp: dial tcp 127.0.0.1:9: connect: connection refused",
        "d * Request took 293.912µs",
        'e Get "https://api.github.com/rate_limit": proxyconnect tcp: dial tcp 127.0.0.1:9: connect: connection refused',
        "e error connecting to api.github.com",
        "d lookup api.github.com: no such host",
        "e check your internet connection or https://githubstatus.com",
        "e * a line of gh's own, outside any request",
        "e ",
        "n gh: Not Found (HTTP 404)",
        "x 1",
      ],
      "pr view 7",
    );
    assert.equal(bare.stderr.endsWith("gh: Not Found (HTTP 404)"), true);
    assert.equal(wrapped.stderr, bare.stderr);
    assert.equal(wrapped.stdout, "rc=1\n::notice title=api-calls::github-token=1 not-modified=0 graphql=0 core-unread=1\n");
  }));

test("gh guard: a header-read call counts each request once, a 304 still as not-modified, and a download host not at all", () =>
  withDir((dir) => {
    const head304 = "o HTTP/2.0 304 Not Modified";
    let out = wrappedAndBare(dir, [...request("https://api.github.com/repos/o/r"), head304, "o ", "x 1"], 'api -i -H "If-None-Match: x" repos/o/r').wrapped;
    assert.equal(out.stdout.split("\n").at(-2), "::notice title=api-calls::github-token=0 not-modified=1 graphql=0 core-unread=0");
    out = wrappedAndBare(dir, [...request("https://api.github.com/repos/o/old"), ...request("https://api.github.com/repositories/1"), "o HTTP/2.0 200 OK", "o ", "o {}"], "api repos/o/old").wrapped;
    assert.equal(out.stdout, "{}\nrc=0\n::notice title=api-calls::github-token=2 not-modified=0 graphql=0 core-unread=2\n");
    out = wrappedAndBare(
      dir,
      [...request("https://api.github.com/repos/o/r/actions/runs/1/logs"), ...request("https://results-receiver.actions.githubusercontent.com/x")],
      "run view 1 --log",
    ).wrapped;
    assert.equal(out.stdout, "rc=0\n::notice title=api-calls::github-token=1 not-modified=0 graphql=0 core-unread=1\n");
  }));

test("gh guard: a GraphQL request is counted among the requests and again as graphql, from a request line or a reading", () =>
  withDir((dir) => {
    let out = wrappedAndBare(dir, [...request("https://api.github.com/graphql"), ...request("https://api.github.com/repos/o/r/pulls/7"), "o {}"], "pr view 7 --json number").wrapped;
    assert.equal(out.stdout, "{}\nrc=0\n::notice title=api-calls::github-token=2 not-modified=0 graphql=1 core-unread=1\n");
    out = wrappedAndBare(
      dir,
      [...request("https://api.github.com/graphql"), "o HTTP/2.0 200 OK", "o X-Ratelimit-Resource: graphql", "o ", "o {}"],
      "api graphql -f query=x",
    ).wrapped;
    assert.equal(out.stdout, "{}\nrc=0\n::notice title=api-calls::github-token=1 not-modified=0 graphql=1 core-unread=0\n");
  }));

test("gh guard: a stop-file line whose reset is not a number stops nothing", () =>
  withDir((dir) => {
    mkdirSync(join(dir, "api-budget"), { recursive: true });
    writeFileSync(join(dir, "api-budget", "stop"), "core 99999999999x\n* abc\ncore 1e12\n");
    const out = guarded(dir, ["200 4000 - {}"], 'until=$(api_budget_stop_until core); echo "until=$until"\ngh api repos/o/r >/dev/null && echo sent');
    assert.equal(out.stdout, "until=\nsent\n");
    assert.equal(out.calls.length, 1);
  }));

test("gh guard: a stop it cannot record ends the step after one call, naming the pool", { skip: ROOT && "root writes past any file mode" }, () =>
  withDir((dir) => {
    const main = "gh api repos/o/r >/dev/null || true\ngh api repos/o/r/pulls >/dev/null || true\ngh api graphql -f query=x >/dev/null || true\necho reached";
    const sub = "x=$(gh api repos/o/r) || true\ny=$(gh api repos/o/r/pulls) || true\ngh api graphql -f query=x >/dev/null || true\necho reached";
    const retry = "sleep() { :; }\nx=$(for a in 1 2 3; do y=$(gh api repos/o/r) && break; sleep 5; done) || true\necho reached";
    const held = 'err=$(mktemp)\nx=$(gh api repos/o/r 2>"$err") || true\ncat "$err" >&2\ngh api repos/o/r/pulls >/dev/null || true\necho reached';
    const unwritable = {
      "a read-only api-budget directory": () => {
        mkdirSync(join(dir, "api-budget"));
        chmodSync(join(dir, "api-budget"), 0o555);
      },
      "a read-only stop file": () => {
        mkdirSync(join(dir, "api-budget"));
        writeFileSync(join(dir, "api-budget", "stop"), "");
        chmodSync(join(dir, "api-budget", "stop"), 0o444);
      },
    };
    for (const [how, make] of Object.entries(unwritable)) {
      for (const [shell, script] of Object.entries({ main, sub, retry, "held-stderr": held })) {
        unlock(dir);
        make();
        const out = guarded(dir, ['403 0 - {"message":"API rate limit exceeded"}', "200 4000 - {}", "200 4000 - {}"], script);
        const label = `${how}, ${shell} shell`;
        const { stderr } = out;
        assert.equal(out.calls.length, 1, label);
        assert.notEqual(out.status, 0, label);
        assert.doesNotMatch(out.stdout, /reached/, label);
        assert.match(stderr, /::error::'gh api repos\/o\/r' hit GitHub's core API rate limit[^\n]*\n(?:.*\n)*::error::GitHub's core API stop could not be recorded/, label);
        assert.equal(stderr.match(/::error::/g)?.length, 2, `${label}: ${stderr}`);
      }
    }
    unlock(dir);
  }));

function unlock(dir) {
  const budget = join(dir, "api-budget");
  if (existsSync(budget)) {
    chmodSync(budget, 0o755);
  }
  rmSync(budget, { recursive: true, force: true });
}

const POOL_URLS = {
  core: "https://api.github.com/repos/o/r",
  graphql: "https://api.github.com/graphql",
  search: "https://api.github.com/search/issues?q=x",
  code_search: "https://api.github.com/search/code?q=x",
};

function readBoth(dir, now) {
  const script = `date() { echo ${now}; }\nfor p in ${Object.keys(POOL_URLS).join(" ")}; do echo "$p $(api_budget_stop_until "$p")"; done`;
  const shell = Object.fromEntries(
    bash(dir, script)
      .stdout.trim()
      .split("\n")
      .map((line) => line.split(" "))
      .map(([pool, at]) => [pool, at ? Number(at) : null]),
  );
  const latch = createRateLimitLatch({ now: () => now * 1000, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: join(dir, "api-budget", "stop") });
  const node = Object.fromEntries(Object.entries(POOL_URLS).map(([pool, url]) => [pool, latch.until(url)]));
  return { shell, node };
}

test("the stop file reads the same in the shell and in Node: every stop_files vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  assert.ok(vectors.stop_files.length > 0, "rate-guard.vectors.json holds stop_files vectors");
  for (const vector of vectors.stop_files) {
    withDir((dir) => {
      mkdirSync(join(dir, "api-budget"));
      writeFileSync(join(dir, "api-budget", "stop"), vector.text);
      const { shell, node } = readBoth(dir, vectors.vector_now);
      assert.deepEqual(shell, vector.until, `shell: ${vector.name}`);
      assert.deepEqual(node, vector.until, `node: ${vector.name}`);
    });
  }
});

test("the cause file reads the same in the shell and in Node: every stop_causes vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  assert.ok(vectors.stop_causes.length > 0, "rate-guard.vectors.json holds stop_causes vectors");
  for (const vector of vectors.stop_causes) {
    withDir((dir) => {
      mkdirSync(join(dir, "api-budget"));
      writeFileSync(join(dir, "api-budget", "stop"), vector.stop);
      if (vector.cause !== null) {
        writeFileSync(join(dir, "api-budget", "cause"), vector.cause);
      }
      const out = bash(dir, `date() { echo ${vectors.vector_now}; }\nfor p in core graphql; do echo "$p $(api_budget_server_status "$p" "$(api_budget_stop_until "$p")")"; done`);
      const shell = Object.fromEntries(
        out.stdout
          .trim()
          .split("\n")
          .map((line) => line.split(" "))
          .map(([pool, status]) => [pool, status ? Number(status) : null]),
      );
      assert.deepEqual(shell, vector.server, `shell: ${vector.name}: ${out.stderr}`);
      const latch = createRateLimitLatch({ now: () => vectors.vector_now * 1000, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: join(dir, "api-budget", "stop") });
      assert.deepEqual({ core: latch.serverStatus(POOL_URLS.core), graphql: latch.serverStatus(POOL_URLS.graphql) }, vector.server, `node: ${vector.name}`);
    });
  }
});

test("the stop file reads the same in the shell and in Node: every stop_file_errors vector", () => {
  const vectors = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8"));
  for (const vector of vectors.stop_file_errors) {
    if (vector.error === "EACCES" && ROOT) {
      continue;
    }
    withDir((dir) => {
      const budget = join(dir, "api-budget");
      const stop = join(budget, "stop");
      if (vector.layout === "api-budget-is-file") {
        writeFileSync(budget, "");
      } else {
        mkdirSync(budget);
      }
      if (vector.layout === "stop-unreadable") {
        writeFileSync(stop, "core 1792751600\n");
        chmodSync(stop, 0o000);
      } else if (vector.layout === "stop-is-directory") {
        mkdirSync(stop);
      } else if (vector.layout === "api-budget-unsearchable") {
        writeFileSync(stop, "core 1792751600\n");
        chmodSync(budget, 0o600);
      }
      const lines = [];
      const latch = createRateLimitLatch({ now: () => vectors.vector_now * 1000, log: (line) => lines.push(line), fail: () => {}, limits: () => ({}), stopFile: stop });
      const node = Object.fromEntries(Object.entries(POOL_URLS).map(([pool, url]) => [pool, latch.until(url)]));
      const out = bash(dir, `date() { echo ${vectors.vector_now}; }\nfor p in ${Object.keys(POOL_URLS).join(" ")}; do echo "$p $(api_budget_stop_until "$p")"; done`);
      const shell = Object.fromEntries(
        out.stdout
          .trim()
          .split("\n")
          .map((line) => line.split(" "))
          .map(([pool, at]) => [pool, at ? Number(at) : null]),
      );
      assert.deepEqual(shell, vector.until, `shell: ${vector.name}`);
      assert.deepEqual(node, vector.until, `node: ${vector.name}`);
      const named = `the rate guard's stop file ${stop} cannot be read`;
      const shellErrors = out.stderr.split("\n").filter((line) => line.startsWith("::error::"));
      const nodeErrors = lines.filter((line) => line.startsWith("::error::"));
      if (vector.error === "ENOENT") {
        assert.deepEqual([shellErrors, nodeErrors], [[], []], vector.name);
      } else {
        assert.ok(shellErrors.length === 4 && shellErrors.every((line) => line.includes(named)), `shell: ${vector.name}: ${out.stderr}`);
        assert.ok(nodeErrors.length === 1 && nodeErrors[0].includes(named), `node: ${vector.name}: ${lines}`);
      }
      if (vector.layout === "api-budget-unsearchable") {
        chmodSync(budget, 0o755);
      }
    });
  }
});

test("the stop file reads the same in the shell and in Node: the stops each writer leaves", async () => {
  const now = JSON.parse(readFileSync(new URL("./rate-guard.vectors.json", import.meta.url), "utf8")).vector_now;
  const until = { core: now + 3600, graphql: now + 60, search: now + 60, code_search: now + 60 };
  withDir((dir) => {
    bash(dir, `api_budget_stop core ${now + 3600} x-ratelimit-reset one || :\napi_budget_stop '*' ${now + 60} retry-after two || :`);
    assert.deepEqual(readBoth(dir, now), { shell: until, node: until });
  });
  const dir = tempDir("api-budget-");
  try {
    const answers = [
      new Response("{}", { status: 403, headers: { "x-ratelimit-remaining": "0", "x-ratelimit-reset": String(now + 3600), "x-ratelimit-resource": "core" } }),
      new Response('{"message":"You have exceeded a secondary rate limit."}', { status: 403, headers: { "retry-after": "60" } }),
    ];
    const options = { now: () => now * 1000, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: join(dir, "api-budget", "stop") };
    await createRateLimitLatch(options).observe(POOL_URLS.core, answers[0]);
    await createRateLimitLatch(options).observe(POOL_URLS.graphql, answers[1]);
    assert.deepEqual(readBoth(dir, now), { shell: until, node: until });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("gh guard: a 403 Resource not accessible is passed on as before, with no stop", () =>
  withDir((dir) => {
    const out = guarded(dir, ['403 4000 - {"message":"Resource not accessible by integration"}', "200 4000 - {}"], 'gh api repos/o/r >/dev/null || echo "first=$?"\ngh api repos/o/r >/dev/null && echo "second=sent"');
    assert.equal(out.stdout, "first=1\nsecond=sent\n");
    assert.equal(out.calls.length, 2);
    assert.equal(out.stderr, "");
    assert.equal(existsSync(join(dir, "api-budget", "stop")), false);
  }));

test("gh guard: under the read floor it warns once and keeps sending", () =>
  withDir((dir) => {
    const out = guarded(dir, ["200 450 - {}", "200 449 - {}"], "gh api repos/o/r >/dev/null; gh api repos/o/r >/dev/null", { API_BUDGET_READ_FLOOR: "0.1" });
    assert.equal(out.calls.length, 2);
    assert.equal(out.stderr.match(/::warning::/g)?.length, 1);
    assert.match(out.stderr, /reads continue\n/);
    assert.equal(out.status, 0);
  }));

test("api_budget_is_content judges a gh call as rate-guard.mjs's isContentWrite judges its request", () => {
  const writes = [
    "api -X POST repos/o/r/issues/7/comments -f body=x",
    "api repos/o/r/issues/7/labels -f labels[]=x",
    "api --method PATCH /repos/o/r/issues/7 -f state=closed",
    "api repos/o/r/pulls/7/comments/9/replies --input body.json",
    "api graphql -f query=mutation{x}",
    "api graphql -f 'query=mutation($id:ID!){x}' -F id=5",
    "api graphql -f 'query=mutation($id: ID!) { disablePullRequestAutoMerge(input: {pullRequestId: $id}) { clientMutationId } }' -f id=PR_x",
    "api -F id=5 graphql -f query=mutation{x}",
    "api graphql -fquery=mutation{x}",
    "api -XPATCH repos/o/r/issues/7",
    "api --method=PATCH repos/o/r/issues/7",
    "api repos/o/r/issues/7/labels --field=labels[]=x",
    'api -H "Accept: x" repos/o/r/issues/7/comments -f body=x',
    "api --hostname h repos/o/r/issues/7/comments -f body=x",
    "api -p x repos/o/r/issues/7/comments -f body=x",
    "api -X=POST repos/o/r/issues/7/comments",
    "issue comment 7 --body x",
    "pr edit 7 --add-label x",
  ];
  const others = [
    "api repos/o/r/issues/7/comments",
    "api -X DELETE repos/o/r/issues/7/labels/x",
    "api -X POST repos/o/r/statuses/abc -f state=success",
    "api graphql -f query=query{viewer{login}}",
    "api graphql -f 'query=query($id:ID!){node(id:$id){id}}' -F id=5",
    "api --method=GET repos/o/r/issues/7/comments -f per_page=1",
    "pr view 7",
  ];
  const judge = (args) => withDir((dir) => bash(dir, `api_budget_is_content ${args}`)).status === 0;
  for (const args of writes) {
    assert.equal(judge(args), true, args);
  }
  for (const args of others) {
    assert.equal(judge(args), false, args);
  }
});

test("the gh wrapper counts a content write, and the action emits the count and the busiest minute", () =>
  withDir((dir) => {
    guarded(dir, ["201 4000 - {}", "200 4000 - {}", "201 4000 - {}"], 'gh api -X POST repos/o/r/issues/7/comments -f body=x >/dev/null; gh api repos/o/r/issues/7 >/dev/null; gh api repos/o/r/issues/7/labels -f labels[]=y >/dev/null');
    assert.equal(readFileSync(join(dir, "api-budget", "content-creation"), "utf8").trim().split("\n").length, 2);
    writeFileSync(join(dir, "api-budget", "content-creation"), "1792748000\n1792748010\n1792748100\n");
    assert.equal(bash(dir, "api_budget_emit_content").stdout, `${NOTICE}content-creation ${WHERE} count=3 max-per-minute=2\n`);
    writeFileSync(join(dir, "api-budget", "content-creation"), "1792748040\n1792747000\n1792748039\n");
    assert.equal(bash(dir, "api_budget_emit_content").stdout, `${NOTICE}content-creation ${WHERE} count=3 max-per-minute=2\n`);
    rmSync(join(dir, "api-budget", "content-creation"));
    assert.equal(bash(dir, "api_budget_emit_content").stdout, "");
  }));

test("the action writes the content-creation notice after the counting lines", () =>
  withDir((dir) => {
    mkdirSync(join(dir, "api-budget"), { recursive: true });
    writeFileSync(join(dir, "api-budget", "content-creation"), "1792748000\n");
    const run = /\n {6}run: \|\n([\s\S]*)$/.exec(ACTION)[1].replace(/^ {8}/gm, "");
    writeFileSync(join(dir, "summary"), "");
    writeFileSync(join(dir, "output"), "");
    const out = execFileSync("bash", ["-c", run], {
      encoding: "utf8",
      env: {
        PATH: process.env.PATH,
        ...RUNNER,
        RUNNER_TEMP: dir,
        TMPDIR: dir,
        GITHUB_ACTION_PATH: new URL(".", import.meta.url).pathname,
        GITHUB_STEP_SUMMARY: join(dir, "summary"),
        GITHUB_OUTPUT: join(dir, "output"),
        TOKENS: "github-token",
      },
    });
    assert.equal(out, `::notice title=api-calls::github-token=0 not-modified=0 graphql=0\n::notice title=api-routes::github-token rest=0\n${NOTICE}content-creation ${WHERE} count=1 max-per-minute=1\n`);
    assert.equal(
      readFileSync(join(dir, "summary"), "utf8"),
      `api-calls github-token=0 not-modified=0 graphql=0\napi-routes github-token rest=0\napi-budget: content-creation ${WHERE} count=1 max-per-minute=1\n`,
    );
  }));

test("with two tokens, many counters and a content write, every counting line is among the step's first 10 notices", () =>
  withDir((dir) => {
    for (const token of ["lanes-app", "github-token"]) {
      readEach(dir, token, ...[1, 2, 3, 4, 5].map((i) => head({ used: i, reset: 1792748040 + i, resource: i % 2 ? "core" : "graphql" })));
    }
    writeFileSync(join(dir, "api-budget", "content-creation"), "1792748000\n");
    const run = /\n {6}run: \|\n([\s\S]*)$/.exec(ACTION)[1].replace(/^ {8}/gm, "");
    writeFileSync(join(dir, "summary"), "");
    writeFileSync(join(dir, "output"), "");
    const out = execFileSync("bash", ["-c", run], {
      encoding: "utf8",
      env: { PATH: process.env.PATH, ...RUNNER, RUNNER_TEMP: dir, TMPDIR: dir, GITHUB_ACTION_PATH: new URL(".", import.meta.url).pathname, GITHUB_STEP_SUMMARY: join(dir, "summary"), GITHUB_OUTPUT: join(dir, "output"), TOKENS: "lanes-app github-token" },
    });
    const notices = out.split("\n").filter((line) => line.startsWith("::notice "));
    assert.equal(notices.length, 15);
    const first = notices.slice(0, 10).join("\n");
    for (const token of ["lanes-app", "github-token"]) {
      assert.match(first, new RegExp(`title=api-calls::${token}=5 `));
      assert.match(first, new RegExp(`title=api-routes::${token} `));
    }
    assert.match(first, /content-creation/);
  }));

test("each heavy lane job names its API_BUDGET_TOKEN and ends with the log-api-budget step", () => {
  const jobs = {
    "intake-triage.yml": { "check-born-triaged": "github-token", "apply-verdict": ["lanes-app", "lanes-app github-token"], "elaborate-select": "github-token", "apply-elaboration": "lanes-app" },
    "work-resolve-issue.yml": { "check-admission": "github-token", "pick-slot": "github-token", "report-statuses": "github-token" },
    "pr-verify.yml": { "check-intent": "github-token", "check-intent-subscription": "github-token", "check-intent-fallback": "github-token" },
    "work-unblock.yml": { "label-unblocked": ["lanes-app", "lanes-app github-token"] },
    "pr-merge.yml": { "dispatch-post-merge-runs": "github-token" },
    "intake-reenter.yml": { reenter: "github-token" },
    "intake-label-outside-actor-activity.yml": { "label-outside-actor": "github-token" },
    "pr-dispatch-feedback.yml": { "post-verify-notes": "github-token", dispatch: "github-token", "rerun-ci-status": "github-token" },
    "post-merge-test-mutation.yml": { report: "github-token" },
    "pr-refine.yml": { "select-passes": "github-token" },
    "post-merge-file-demotion-issues.yml": { "file-demotion-issue": "github-token", "report-red-main": "github-token" },
    "pr-unblock-handoff.yml": { handoff: "github-token" },
    "pr-unblock-not-run.yml": { "not-run": "github-token" },
    "pr-unblock-select.yml": { select: "github-token" },
    "pr-unblock-subscription-handoff.yml": { handoff: "github-token" },
    "pr-unblock-resolve-conflicts.yml": { "check-conflict-scan-refusal": "github-token", "report-stop-status": "github-token" },
    "pr-unblock-fix-ci.yml": { "fix-ci-unreported": "github-token", "report-stop-status": "github-token" },
    ...Object.fromEntries(
      ["address-feedback", "review-dependency", "sync-shared-copies", "fix-test-scope"].map((activity) => [`pr-unblock-${activity}.yml`, { "report-stop-status": "github-token" }]),
    ),
    "pr-review-hosted.yml": { "check-kill-switch": "github-token" },
    "pr-review-security-hosted.yml": { "check-kill-switch": "github-token" },
    "pr-run-activity-read.yml": { "check-broker": "github-token", "check-issue-fields": "github-token", "generate-reuse-summary": "github-token", report: "github-token" },
    "pr-run-activity-write.yml": { report: "github-token" },
    "maintenance-tidy-code-upkeep.yml": {
      "select-areas": "github-token",
      scan: "github-token",
      "push-branches": ["lanes-app", "lanes-app github-token"],
      publish: ["lanes-app", "lanes-app github-token"],
    },
    "upstream-apply-changelog.yml": {
      "select-release": "github-token",
      scan: "github-token",
      "push-branches": ["lanes-app", "lanes-app github-token"],
      publish: ["lanes-app", "lanes-app github-token"],
    },
    "maintenance-measure-skill-edit.yml": {
      "check-inputs": "github-token",
      "generate-edit": "github-token",
      "push-branch": ["lanes-app", "lanes-app github-token"],
      publish: ["lanes-app", "lanes-app github-token"],
    },
  };
  for (const [file, tokens] of Object.entries(jobs)) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    for (const [job, names] of Object.entries(tokens)) {
      const [token, logged = token] = [names].flat();
      const block = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
      assert.match(block, new RegExp(`\\n {6,10}API_BUDGET_TOKEN: ${token}\\n`), `${file} ${job} names ${token}`);
      const steps = block.split(/\n {6}- name: /).filter((s) => !s.startsWith("Fail without a verdict\n"));
      const last = steps.at(-1).replace(/(\n *(#[^\n]*)?)+$/, "");
      const gate = file === "pr-run-activity-read.yml" && job === "check-issue-fields" ? " && steps\\.base\\.outcome == 'success'" : "";
      assert.match(last, new RegExp(`^Log the API budget[^\\n]*\\n {8}if: always\\(\\)${gate}\\n`), `${file} ${job} ends with the log step`);
      assert.match(last, /uses: \.\/\.base\/\.github\/actions\/log-api-budget /);
      assert.match(last, new RegExp(`\\n {10}tokens: ${logged}\\n?\\s*$`), `${file} ${job} logs ${logged}`);
    }
  }
});

test("each shell step in the file-demotion-issue job that calls gh wraps it first", () => {
  const text = readFileSync(new URL("../../workflows/post-merge-file-demotion-issues.yml", import.meta.url), "utf8");
  const block = /\n  file-demotion-issue:\n([\s\S]*?)(?=\n  [a-z0-9-]+:\n|$)/.exec(text)?.[1] ?? "";
  const wrap = "{ . .base/.github/actions/log-api-budget/api-budget.bash 2>/dev/null && api_budget_wrap_gh github-token; } || true";
  const calling = block.split(/\n {6}- name: /).filter((step) => /^ {10}[^#\n]*\bgh api\b/m.test(step));
  const filer = ".github/scripts/post-merge-demotion-alert/file-demotion-issue.sh";
  assert.ok(block.includes(`\n        run: bash .base/${filer}\n`), "the file-demotion-issue job runs the filing script");
  const script = readFileSync(new URL(`../../../${filer}`, import.meta.url), "utf8");
  assert.ok(calling.length >= 1, "the file-demotion-issue job's inline gh-calling steps are found");
  for (const step of calling) {
    const run = step.indexOf("        run: |\n");
    assert.ok(run > 0, `${step.split("\n")[0]} is a run step`);
    const at = step.indexOf(wrap);
    assert.ok(at > run && at < step.search(/^ {10}[^#\n]*\bgh api\b/m), `${step.split("\n")[0]} wraps gh before its first call`);
  }
  const selfWrap = '[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token';
  const at = script.indexOf(selfWrap);
  assert.ok(at > 0 && at < script.search(/^[^#\n]*\bgh api\b/m), `${filer} wraps gh before its first call`);
});

test("the PR-head scripts wrap gh before they source read-pr-head.bash and call read_pr_fields", () => {
  const wrap = "{ . .base/.github/actions/log-api-budget/api-budget.bash 2>/dev/null && api_budget_wrap_gh github-token; } || true";
  const helper = ". .base/.github/scripts/pr-unblock/read-pr-head.bash";
  for (const [caller, script] of [
    ["actions/select-pr-unblock-activity/action.yml", ".github/scripts/pr-unblock/check-pr-head.sh"],
    ["workflows/pr-run-activity-read.yml", ".github/scripts/pr-run-activity-read/report-pr-head.sh"],
  ]) {
    assert.ok(readFileSync(new URL(`../../${caller}`, import.meta.url), "utf8").includes(`run: bash .base/${script}`), `${caller} runs ${script}`);
    const text = readFileSync(new URL(`../../../${script}`, import.meta.url), "utf8");
    const at = text.indexOf(wrap);
    const sourced = text.indexOf(helper);
    const called = text.search(/^[^#\n]*\bread_pr_fields\b/m);
    assert.ok(at > 0, `${script} wraps gh with api_budget_wrap_gh`);
    assert.ok(sourced > at, `${script} sources read-pr-head.bash after the wrap`);
    assert.ok(called > sourced, `${script} calls read_pr_fields after sourcing it`);
  }
});

test("pr-review-main's report-review-counts job ends with its own api-calls notice in the emitter's shape", () =>
  withDir((dir) => {
    const text = readFileSync(new URL("../../workflows/pr-review-main.yml", import.meta.url), "utf8");
    const block = /\n  report-review-counts:\n([\s\S]*?)(?=\n  [a-z0-9-]+:\n|$)/.exec(text)?.[1] ?? "";
    const last = block.split(/\n {6}- name: /).at(-1);
    assert.match(last, /^Log the API calls at the end\n {8}if: always\(\)\n/);
    const run = /\n {8}run: \|\n((?: {10}[^\n]*\n?)+)/.exec(last)?.[1].replace(/^ {10}/gm, "");
    assert.ok(run, "the step has a run block");
    const lib = new URL("api-budget.bash", import.meta.url).pathname;
    const emitted = (count) => {
      if (count !== undefined) writeFileSync(join(dir, "pr-review-main-calls"), `${count}\n`);
      return execFileSync("bash", ["--noprofile", "--norc", "-eo", "pipefail", "-c", run], { encoding: "utf8", env: { PATH: process.env.PATH, RUNNER_TEMP: dir, TMPDIR: dir } });
    };
    const shape = execFileSync("bash", ["-c", `. "${lib}"; api_budget_emit_calls github-token`], { encoding: "utf8", env: { PATH: process.env.PATH, RUNNER_TEMP: dir, TMPDIR: dir } });
    assert.equal(emitted(), shape, "no count file is 0, as the emitter writes with no reading");
    assert.equal(emitted(2), shape.replace("github-token=0", "github-token=2"));
    assert.equal(emitted("2; rm"), shape, "anything but a count is 0");
    writeFileSync(join(dir, "pr-review-main-stop-calls"), "1\n");
    assert.equal(emitted("02"), shape.replace("github-token=0", "github-token=3"), "a count with a leading 0 is decimal");
  }));

const lastRun = (file, job, env, extra = {}) => {
  const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
  const block = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
  const last = block.split(/\n {6}- name: /).at(-1);
  assert.match(last, /^Log the API calls at the end\n {8}if: always\(\)\n/, `${file} ${job} ends with its notice step`);
  const run = /\n {8}run: \|\n((?: {10}[^\n]*\n?)+)/.exec(last)?.[1].replace(/^ {10}/gm, "");
  assert.ok(run, `${file} ${job}'s notice step has a run block`);
  return execFileSync("bash", ["--noprofile", "--norc", "-eo", "pipefail", "-c", run], { encoding: "utf8", env: { PATH: process.env.PATH, ...env, ...extra } });
};

test("intake-triage's dispatch jobs end with their own api-calls notice in the emitter's shape", () =>
  withDir((dir) => {
    const shape = execFileSync("bash", ["-c", `. "${LIB}"; api_budget_emit_calls github-token`], { encoding: "utf8", env: { PATH: process.env.PATH, RUNNER_TEMP: dir, TMPDIR: dir } });
    const env = { RUNNER_TEMP: dir, TMPDIR: dir };
    for (const job of ["dispatch-elaborated-triage", "triage-split-children"]) {
      rmSync(join(dir, "intake-dispatch-calls"), { force: true });
      assert.equal(lastRun("intake-triage.yml", job, env), shape, `${job}: no count file is 0`);
      writeFileSync(join(dir, "intake-dispatch-calls"), "3\n");
      assert.equal(lastRun("intake-triage.yml", job, env), shape.replace("github-token=0", "github-token=3"), job);
      writeFileSync(join(dir, "intake-dispatch-calls"), "x\n");
      assert.equal(lastRun("intake-triage.yml", job, env), shape, `${job}: anything but a count is 0`);
    }
    const text = readFileSync(new URL("../../workflows/intake-triage.yml", import.meta.url), "utf8");
    const bin = join(dir, "bin");
    mkdirSync(bin);
    for (const [job, step, extra, sent, gh] of [
      ["dispatch-elaborated-triage", "Triage the elaborated issue again", { ISSUE_NUMBER: "7" }, "1", "exit 0"],
      ["triage-split-children", "Triage each sub-issue", { CHILDREN: "4 5 6" }, "3", "exit 0"],
      ["triage-split-children", "Triage each sub-issue", { CHILDREN: "4 5 6" }, "1", "exit 1"],
    ]) {
      writeFileSync(join(bin, "gh"), `#!/bin/sh\n${gh}\n`);
      chmodSync(join(bin, "gh"), 0o755);
      rmSync(join(dir, "intake-dispatch-calls"), { force: true });
      const block = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
      const found = block.split(/\n {6}- name: /).find((s) => s.startsWith(`${step}\n`));
      const run = /\n {8}run: \|\n((?: {10}[^\n]*\n?|\n)+)/.exec(found)?.[1].replace(/^ {10}/gm, "");
      spawnSync("bash", ["--noprofile", "--norc", "-eo", "pipefail", "-c", run], { encoding: "utf8", env: { PATH: `${bin}:${process.env.PATH}`, RUNNER_TEMP: dir, GITHUB_REPOSITORY: "o/r", ...extra } });
      assert.equal(readFileSync(join(dir, "intake-dispatch-calls"), "utf8"), `${sent}\n`, `${job} with gh ${gh}`);
    }
  }));

test("pr-run-activity-read's scan job ends with its own api-calls notice in the emitter's shape", () =>
  withDir((dir) => {
    const env = { RUNNER_TEMP: dir, TMPDIR: dir };
    const shape = execFileSync("bash", ["-c", `. "${LIB}"; api_budget_emit_calls github-token`], { encoding: "utf8", env: { PATH: process.env.PATH, ...env } });
    const emitted = (stage, leak) => {
      for (const [file, count] of [["scan-stage-calls", stage], ["scan-leak-calls", leak]]) {
        rmSync(join(dir, file), { force: true });
        if (count !== undefined) writeFileSync(join(dir, file), `${count}\n`);
      }
      return lastRun("pr-run-activity-read.yml", "scan", env);
    };
    assert.equal(emitted(), shape, "no count file is 0, as the emitter writes with no reading");
    assert.equal(emitted(3), shape.replace("github-token=0", "github-token=3"), "a scan that stopped before its leak scan");
    assert.equal(emitted(3, 2), shape.replace("github-token=0", "github-token=5"));
    assert.equal(emitted("02", 2), shape.replace("github-token=0", "github-token=4"), "a count with a leading 0 is decimal");
    assert.equal(emitted("3; rm", 2), shape.replace("github-token=0", "github-token=2"), "anything but a count is 0");
  }));

test("each activity run job logs its budget right before the head checkout and never after it", () => {
  for (const file of ["pr-run-activity-read.yml", "pr-run-activity-write.yml"]) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    const jobs = text.slice(text.indexOf("\njobs:\n"));
    const block = /\n  run:\n([\s\S]*?)(?=\n  [a-z0-9-]+:\n|$)/.exec(jobs)?.[1] ?? "";
    const steps = block.split(/\n {6}- name: /);
    const checkout = steps.findIndex((s) => s.startsWith("Check out the PR head\n"));
    assert.ok(checkout > 0, `${file} run has a head checkout`);
    const log = steps[checkout - 1].replace(/(\n *(#[^\n]*)?)+$/, "");
    assert.match(
      log,
      /^Log the API budget before the head checkout\n {8}id: api-budget\n {8}if: always\(\)\n {8}continue-on-error: true\n {8}timeout-minutes: 1\n {8}uses: \.\/\.base\/\.github\/actions\/log-api-budget # zizmor: ignore\[self-repository\] see docs\/conventions\/pr-pipeline\/README\.md#zizmor-self-repository-ignores\n {8}with:\n {10}tokens: github-token\n {10}outside: >-\n/,
      `${file} run logs right before its head checkout`,
    );
    assert.ok(!steps.slice(checkout).some((s) => /log-api-budget/.test(s)), `${file} run loads no log action after its head checkout`);
  }
});

test("post-merge-test-mutation's check-range job ends with the log step, naming the range download", () => {
  const text = readFileSync(new URL("../../workflows/post-merge-test-mutation.yml", import.meta.url), "utf8");
  const block = /\n  check-range:\n([\s\S]*?)(?=\n  [a-z0-9-]+:\n|$)/.exec(text)?.[1] ?? "";
  assert.match(block, /\n {12}\/\.github\/actions\/log-api-budget\/\n/, "the sparse checkout holds the action");
  const last = block.split(/\n {6}- name: /).at(-1).replace(/(\n *(#[^\n]*)?)+$/, "");
  assert.equal(
    last,
    "Log the API budget at the end\n        if: always()\n        continue-on-error: true\n        timeout-minutes: 1\n" +
      "        uses: ./.base/.github/actions/log-api-budget # zizmor: ignore[self-repository] see docs/conventions/pr-pipeline/README.md#zizmor-self-repository-ignores\n        with:\n          tokens: github-token\n" +
      "          outside: ${{ steps.download-range.outcome != 'skipped' && 'download-range:actions/runs/artifacts' || '' }}",
  );
});

test("each job that holds the job token and calls no guarded client ends with the log-api-budget step", () => {
  const windows = ["select-tests-windows", ...["rename-1", "rename-2", "secrets", "guards", "hooks", "lib", "worktree"].map((s) => `test-windows-${s}`), "test-macos-planning-shared"];
  const jobs = {
    "pr-test-platforms.yml": Object.fromEntries(windows.map((job) => [job, "$/"])),
    "post-merge-detect-silent-revert.yml": { "detect-silent-revert": "$/" },
    "release-publish-plugins.yml": { merge: "./", build: "./" },
    "release-generate-dependabot-changelog-fragments.yml": { "generate-changelog-fragments": "./" },
    "pr-require-checks.yml": { "lint-repo": "$/", "lint-shell": "$/", "check-plugins": "$/", "check-skills": "$/" },
  };
  for (const [file, byJob] of Object.entries(jobs)) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    for (const [job, root] of Object.entries(byJob)) {
      const block = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
      const last = block.split(/\n {6}- name: /).at(-1).replace(/(\n *(#[^\n]*)?)+$/, "");
      assert.equal(
        last,
        `Log the API budget at the end\n        if: always()\n${file === "pr-require-checks.yml" ? "" : "        continue-on-error: true\n"}        timeout-minutes: 1\n` +
          `        uses: ${root}.github/actions/log-api-budget${root === "./" ? " # zizmor: ignore[self-repository] see docs/conventions/pr-pipeline/README.md#zizmor-self-repository-ignores" : ""}\n        with:\n          tokens: github-token`,
        `${file} ${job}`,
      );
    }
  }
});

test("gh guard: the floor is a share of the header limit: 4050 of 5000 reads on, 499 warns once, and only the header's remaining stops", () =>
  withDir((dir) => {
    const out = guarded(dir, ["200 4050 - {}", "200 499 - {}", "200 499 - {}"], "gh api repos/o/r >/dev/null; gh api repos/o/r >/dev/null; gh api repos/o/r >/dev/null", { API_BUDGET_READ_FLOOR: "0.1" });
    assert.equal(out.calls.length, 3);
    assert.equal(out.stderr, "::warning::GitHub's core API has under its read floor left; reads continue\n");
    assert.equal(out.status, 0);
    const over = withDir((fresh) => guarded(fresh, ["200 4050 - {}"], "gh api repos/o/r >/dev/null", { API_BUDGET_READ_FLOOR: "0.1" }));
    assert.equal(over.stderr, "", "950 used of 5000 does not warn");
  }));

test("ci-status sets the shell read floor to the read-floor default", () => {
  const floor = /\n {6}API_BUDGET_READ_FLOOR: "?([0-9.]+)"?\n/.exec(CI);
  assert.ok(floor, "ci-status sets API_BUDGET_READ_FLOOR");
  assert.equal(Number(floor[1]), apiLimits({ resolvedPath: "" })["github-token"]["read-floor"]);
});

test("every path list naming rate-guard.mjs also names rate-limits.json", () => {
  const dir = new URL("../../workflows/", import.meta.url);
  let lists = 0;
  for (const file of readdirSync(dir).filter((name) => name.endsWith(".yml"))) {
    const lines = readFileSync(new URL(file, dir), "utf8").split("\n");
    lines.forEach((line, at) => {
      const [, pad] = /^( +)\/?\.github\/actions\/log-api-budget\/rate-guard\.mjs$/.exec(line) ?? [];
      if (pad === undefined) return;
      const inList = (other) => other.startsWith(pad) && other[pad.length] !== " " && other.trim() !== "";
      let start = at;
      let end = at;
      while (start > 0 && inList(lines[start - 1])) start -= 1;
      while (end + 1 < lines.length && inList(lines[end + 1])) end += 1;
      lists += 1;
      assert.ok(
        lines.slice(start, end + 1).some((other) => /log-api-budget\/rate-limits\.json$/.test(other)),
        `${file}:${at + 1} lists rate-guard.mjs without rate-limits.json`,
      );
    });
  }
  assert.ok(lists >= 3, `found ${lists} lists naming rate-guard.mjs`);
});

test("ci-status and mark-lanes carry api-budget.bash less its full-line comments in their API_BUDGET_SH env", () => {
  const blocks = [...CI.matchAll(/\n( +)API_BUDGET_SH: \|\n((?:\1 {2}[^\n]*\n|\n)+)/g)];
  assert.deepEqual(
    blocks.map(([, pad]) => pad.length),
    [10, 6],
    "the mark-lanes step, then the ci-status job, set API_BUDGET_SH as a block scalar",
  );
  for (const [, pad, body] of blocks) {
    const carried = body.replace(new RegExp(`^${pad} {2}`, "gm"), "").replace(/\n+$/, "\n");
    assert.equal(carried, readFileSync(LIB, "utf8").replace(/^[ \t]*#.*\n/gm, ""));
  }
});

function markLanes(dir, fails) {
  const job = CI.slice(CI.indexOf("\n  mark-lanes:\n"), CI.indexOf("\n  select-tests:\n"));
  const body = /\n {8}run: \|\n((?: {10}[^\n]*\n)+)/.exec(job)[1].replace(/^ {10}/gm, "").replace(/sleep \$\(\(attempt \* 5\)\)/, ":");
  const answer = head({ used: 12 }).replace(/\r/g, "\\r").replace(/\n/g, "\\n");
  writeFileSync(
    join(dir, "gh"),
    `#!/usr/bin/env bash\nn=$(($(cat "${dir}/n" 2>/dev/null || echo 0) + 1)); echo "$n" >"${dir}/n"\n` +
      `[[ $1 == api && $2 == -i ]] || exit 9\n[ -z "\${GH_DEBUG:-}" ] || echo "* Request to https://api.github.com/x" >&2\n` +
      `printf '${answer}{}'\n((n > ${fails}))\n`,
  );
  chmodSync(join(dir, "gh"), 0o755);
  return spawnSync("bash", ["-e", "-c", body], {
    encoding: "utf8",
    env: { PATH: `${dir}:${process.env.PATH}`, ...RUNNER, RUNNER_TEMP: dir, TMPDIR: dir, API_BUDGET_SH: readFileSync(LIB, "utf8"), HEAD_SHA: "a", GITHUB_REPOSITORY: "o/r", GITHUB_SERVER_URL: "s", GH_TOKEN: "t" },
  });
}

test("mark-lanes counts its status write, and each retry of it", () =>
  withDir((dir) => {
    const once = markLanes(dir, 0);
    assert.equal(once.status, 0, once.stderr);
    assert.match(once.stdout, /^Marked ci-lanes pending on a\.$/m);
    assert.match(once.stdout, /used=12 reset=1792748042 resource=core cost=na\n/);
    assert.match(once.stdout, /^::notice title=api-calls::github-token=1 not-modified=0 graphql=0 core-by-reset=1792748042:1 core-unread=0$/m);
    rmSync(join(dir, "api-budget"), { recursive: true });
    rmSync(join(dir, "n"));
    const retried = markLanes(dir, 1);
    assert.equal(retried.status, 0, retried.stderr);
    assert.match(retried.stdout, /^::notice title=api-calls::github-token=2 not-modified=0 graphql=0 core-by-reset=1792748042:2 core-unread=0$/m);
  }));

test("mark-lanes still fails, and still reports its calls, when every attempt fails", () =>
  withDir((dir) => {
    const out = markLanes(dir, 3);
    assert.equal(out.status, 1);
    assert.match(out.stdout, /^::error::could not mark ci-lanes pending on a;/m);
    assert.match(out.stdout, /^::notice title=api-calls::github-token=3 not-modified=0 graphql=0 core-by-reset=1792748042:3 core-unread=0$/m);
  }));

test("ci-status emits the api-calls notice beside its api-budget notice", () => {
  assert.match(CI, /api_budget_emit github-token; api_budget_emit_calls github-token; /);
});

const FEEDBACK = new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url);

const jobText = (job) => workflowText(readFileSync(FEEDBACK, "utf8")).job(job);

test("pr-dispatch-feedback.yml: each job that calls the API ends by logging its github-token readings", () => {
  for (const job of ["post-verify-notes", "dispatch", "rerun-ci-status"]) {
    const steps = jobText(job).split("\n      - name: ");
    assert.equal(
      steps.at(-1).split("\n").filter((line, i) => i === 0 || line.startsWith("        ")).join("\n"),
      "Log the API budget at the end\n        if: always()\n        continue-on-error: true\n        timeout-minutes: 1\n" +
        "        uses: ./.base/.github/actions/log-api-budget # zizmor: ignore[self-repository] see docs/conventions/pr-pipeline/README.md#zizmor-self-repository-ignores\n        with:\n          tokens: github-token",
      job,
    );
  }
});

test("pr-dispatch-feedback.yml: the wrapper setup keeps the step's stderr for an unrecorded stop's errors", { skip: ROOT && "root writes past any file mode" }, () =>
  withDir((dir) => {
    const setups = readFileSync(FEEDBACK, "utf8")
      .split("\n")
      .filter((line) => line.includes("api_budget_wrap_gh github-token"))
      .map((line) => line.trim());
    assert.ok(setups.length > 0);
    mkdirSync(join(dir, ".base/.github/actions/log-api-budget"), { recursive: true });
    copyFileSync(LIB, join(dir, ".base/.github/actions/log-api-budget/api-budget.bash"));
    stubGh(dir);
    for (const setup of new Set(setups)) {
      writeFileSync(join(dir, "answers"), '403 0 - {"message":"API rate limit exceeded"}\n200 4000 - {}\n');
      writeFileSync(join(dir, "calls"), "");
      unlock(dir);
      mkdirSync(join(dir, "api-budget"));
      chmodSync(join(dir, "api-budget"), 0o555);
      const result = spawnSync("bash", ["-c", `${setup}\nx=$(gh api repos/o/r) || true\ngh api repos/o/r >/dev/null || true\necho reached`], {
        cwd: dir,
        encoding: "utf8",
        env: { PATH: `${dir}:${process.env.PATH}`, RUNNER_TEMP: dir, TMPDIR: dir },
      });
      assert.equal(readFileSync(join(dir, "calls"), "utf8").split("\n").filter(Boolean).length, 1, setup);
      assert.doesNotMatch(result.stdout, /reached/, setup);
      assert.match(result.stderr, /::error::'gh api repos\/o\/r' hit GitHub's core API rate limit[^\n]*\n(?:.*\n)*::error::GitHub's core API stop could not be recorded/, setup);
    }
    unlock(dir);
  }));

function storedZip(name, text, link = false) {
  const file = Buffer.from(name);
  const data = Buffer.from(text);
  const local = Buffer.alloc(30);
  local.writeUInt32LE(0x04034b50, 0);
  const central = Buffer.alloc(46);
  central.writeUInt32LE(0x02014b50, 0);
  central.writeUInt16LE(link ? 0x031e : 20, 4);
  if (link) central.writeUInt32LE(0o120777 * 0x10000, 38);
  for (const [header, at] of [
    [local, 4],
    [central, 6],
  ]) {
    header.writeUInt16LE(20, at);
    header.writeUInt16LE(0x21, at + 8);
    header.writeUInt32LE(zlib.crc32(data), at + 10);
    header.writeUInt32LE(data.length, at + 14);
    header.writeUInt32LE(data.length, at + 18);
    header.writeUInt16LE(file.length, at + 22);
  }
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(1, 8);
  end.writeUInt16LE(1, 10);
  end.writeUInt32LE(central.length + file.length, 12);
  end.writeUInt32LE(local.length + file.length + data.length, 16);
  return Buffer.concat([local, file, data, central, file, end]);
}

function downloadStep(dir, answers) {
  const steps = jobText("post-verify-notes").split("\n      - name: ");
  const body = (name) => /\n {8}run: \|\n((?: {10}[^\n]*\n|\n)+)/.exec(`${steps.find((text) => text.startsWith(name))}\n`)[1].replace(/^ {10}/gm, "");
  for (const sub of [".base/.github/actions/log-api-budget", "bin", "rt", "answers"]) {
    mkdirSync(join(dir, sub), { recursive: true });
  }
  copyFileSync(LIB, join(dir, ".base/.github/actions/log-api-budget/api-budget.bash"));
  const cases = Object.entries(answers).map(([route, answer], i) => {
    writeFileSync(join(dir, "answers", String(i)), Buffer.concat([Buffer.from(head({ used: 41 + i })), Buffer.from(answer)]));
    return `[[ $# == 3 && $1 == api && $2 == -i && $3 == '${route}' ]] && exec cat '${join(dir, "answers", String(i))}'\n`;
  });
  writeFileSync(join(dir, "bin/gh"), `#!/usr/bin/env bash\n${cases.join("")}echo "args: $*" >&2\nexit 9\n`);
  chmodSync(join(dir, "bin/gh"), 0o755);
  const env = { PATH: `${join(dir, "bin")}:${process.env.PATH}`, RUNNER_TEMP: join(dir, "rt"), TMPDIR: dir, GITHUB_REPOSITORY: "o/r" };
  writeFileSync(join(dir, "listed"), "");
  const listed = spawnSync("bash", ["-e", "-c", body("List the verdict")], { cwd: dir, encoding: "utf8", env: { ...env, RUN_ID: "77", GITHUB_OUTPUT: join(dir, "listed") } });
  const outputs = Object.fromEntries([...readFileSync(join(dir, "listed"), "utf8").matchAll(/^([a-z]+)=(.*)$/gm)].map((m) => [m[1], m[2]]));
  if (listed.status !== 0 || !outputs.name) return listed;
  return spawnSync("bash", ["-e", "-c", body("Download the verdict")], { cwd: dir, encoding: "utf8", env: { ...env, ARTIFACT_ID: outputs.id, NAME: outputs.name, GITHUB_OUTPUT: join(dir, "out") } });
}

const LISTING = "repos/o/r/actions/runs/77/artifacts?per_page=100";

test("pr-dispatch-feedback.yml: post-verify-notes keeps the reading of its artifact listing and decides as before", () =>
  withDir((dir) => {
    const result = downloadStep(dir, { [LISTING]: JSON.stringify({ artifacts: [{ id: 5, name: "pr-verify-data", expired: false }] }) });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stdout, "::notice::run 77 uploaded no verdict; nothing to post\n");
    assert.equal(state(join(dir, "rt"), "github-token"), "200 5000 4959 41 1792748042 core repos/{repo}/actions/runs/{n}/artifacts\n");
  }));

test("pr-dispatch-feedback.yml: post-verify-notes downloads the listed verdict by its id, with no second listing", () =>
  withDir((dir) => {
    const name = `pr-verify-42-${"a".repeat(40)}-pass`;
    const verdict = '{"verdict":"pass"}\n';
    const captured = JSON.parse(readFileSync(new URL("../../../plugins/guardrails/hooks/fixtures/pr-verify-fail-run-artifacts.json", import.meta.url), "utf8"));
    const listedVerdict = captured.artifacts.find((artifact) => /^pr-verify-[0-9]+-[0-9a-f]{40}-fail/.test(artifact.name));
    const others = captured.artifacts.filter((artifact) => artifact !== listedVerdict);
    const artifacts = [{ ...listedVerdict, id: 556, name, expired: true }, ...others, { ...listedVerdict, id: 555, name }];
    const listing = { ...captured, total_count: artifacts.length, artifacts };
    const result = downloadStep(dir, { [LISTING]: JSON.stringify(listing), "repos/o/r/actions/artifacts/555/zip": storedZip("verdict.json", verdict) });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(readFileSync(join(dir, "rt/verdict/verdict.json"), "utf8"), verdict);
    assert.equal(readFileSync(join(dir, "out"), "utf8"), `name=${name}\npr=42\nhead=${"a".repeat(40)}\n`, "the verdict, its pull request and its head");
    assert.equal(
      state(join(dir, "rt"), "github-token"),
      "200 5000 4959 41 1792748042 core repos/{repo}/actions/runs/{n}/artifacts\n200 5000 4958 42 1792748042 core repos/{repo}/actions/artifacts/{n}/{x}\n",
    );
  }));

test("pr-dispatch-feedback.yml: post-verify-notes writes a symlink verdict member as a regular file holding the link text", () =>
  withDir((dir) => {
    const name = `pr-verify-42-${"a".repeat(40)}-pass`;
    const secret = join(dir, "secret.txt");
    writeFileSync(secret, "SECRET\n");
    const listing = { artifacts: [{ id: 555, name, expired: false }] };
    const result = downloadStep(dir, { [LISTING]: JSON.stringify(listing), "repos/o/r/actions/artifacts/555/zip": storedZip("verdict.json", secret, true) });
    assert.equal(result.status, 0, result.stderr);
    const out = join(dir, "rt/verdict/verdict.json");
    assert.equal(lstatSync(out).isFile(), true);
    assert.equal(readFileSync(out, "utf8"), secret);
  }));

test("the gh wrapper routes each traced request by its URL", () =>
  withDir((dir) => {
    scriptedGh(dir, [
      ...request("https://api.github.com/repos/o/r/pulls?per_page=100&page=1"),
      ...request("https://api.github.com/repos/o/r/pulls?per_page=100&page=2"),
      ...request("https://api.github.com/graphql"),
    ]);
    const path = `${dir}:${process.env.PATH}`;
    bash(dir, "api_budget_wrap_gh github-token\ngh api --paginate 'repos/o/r/pulls?per_page=100' >/dev/null", { path });
    assert.equal(state(dir, "github-token"), "request repos/{repo}/pulls\nrequest repos/{repo}/pulls\nrequest graphql\n");
    const calls = bash(dir, "api_budget_emit_calls github-token").stdout;
    assert.equal(calls, "::notice title=api-calls::github-token=3 not-modified=0 graphql=1 core-unread=2\n");
  }));
