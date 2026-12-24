// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { repoUrl, tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { main, paceDecision, paceShare, previousRun } from "./pace.mjs";
import { apiLimits } from "./rate-guard.mjs";

const NOW = 1_800_000_000;

test("the pace share is a config value: rate-limits.json's github-token default, under limits.api", () => {
  assert.equal(apiLimits({ resolvedPath: "" })["github-token"].pace, 0.2);
  const dir = tempDir("pace-config-");
  const resolved = join(dir, "resolved.json");
  writeFileSync(resolved, JSON.stringify({ limits: { api: { "github-token": { pace: 0.35 } } } }));
  assert.equal(apiLimits({ resolvedPath: resolved })["github-token"].pace, 0.35);
  const schema = JSON.parse(
    readFileSync(repoUrl("docs/conventions/pr-pipeline/pr-pipeline.schema.json"), "utf8"),
  );
  assert.deepEqual(
    { ...schema.$defs["api-pool"].properties.pace, description: undefined },
    { ...schema.$defs["api-pool"].properties.breaker, description: undefined },
  );
});

test("a run is paced when the projected remaining at reset falls under the share", () => {
  const half = { limit: 5000, remaining: 3000, reset: NOW + 1800 };
  assert.deepEqual(paceDecision(half, 0.2, NOW), { paced: false, projected: 0.2 });
  assert.deepEqual(paceDecision({ ...half, remaining: 2900 }, 0.2, NOW), {
    paced: true,
    projected: 0.16,
  });
  assert.equal(
    paceDecision({ limit: 5000, remaining: 711, reset: NOW + 252 }, 0.2, NOW).paced,
    true,
  );
  assert.deepEqual(paceDecision({ limit: 5000, remaining: 4900, reset: NOW + 3000 }, 0.2, NOW), {
    paced: false,
    projected: 0.88,
  });
  assert.deepEqual(paceDecision({ limit: 1000, remaining: 100, reset: NOW + 1800 }, 0.2, NOW), {
    paced: true,
    projected: 0,
  });
});

test("the first minute projects nothing, so only the remaining itself can pace it", () => {
  assert.deepEqual(paceDecision({ limit: 5000, remaining: 4000, reset: NOW + 3590 }, 0.2, NOW), {
    paced: false,
    projected: 0.8,
  });
  assert.deepEqual(paceDecision({ limit: 5000, remaining: 900, reset: NOW + 3590 }, 0.2, NOW), {
    paced: true,
    projected: 0.18,
  });
});

test("a reading that cannot project, or a share of 0, never paces", () => {
  for (const reading of [
    {},
    { limit: 0, remaining: 0, reset: NOW + 60 },
    { limit: 5000, remaining: "na", reset: NOW + 60 },
    { limit: 5000, remaining: 100, reset: NOW - 10 },
    { limit: 5000, remaining: 6000, reset: NOW + 60 },
  ]) {
    assert.equal(paceDecision(reading, 0.2, NOW).paced, false, JSON.stringify(reading));
  }
  assert.equal(
    paceDecision({ limit: 5000, remaining: 10, reset: NOW + 1800 }, 0, NOW).paced,
    false,
  );
});

const HOT = {
  "x-ratelimit-limit": "5000",
  "x-ratelimit-remaining": "2900",
  "x-ratelimit-reset": String(NOW + 1800),
};
const COLD = {
  "x-ratelimit-limit": "5000",
  "x-ratelimit-remaining": "4900",
  "x-ratelimit-reset": String(NOW + 3000),
};
const WORK_STEP = "Do the sweep";
const minutesAgo = (minutes) => new Date((NOW - minutes * 60) * 1000).toISOString();
function github({ headers = HOT, runs = [], steps = {}, listStatus = 200, jobsStatus = 200 } = {}) {
  const urls = [];
  const fetchImpl = async (url) => {
    urls.push(url);
    const jobs = /\/actions\/runs\/([0-9]+)\/jobs\?filter=latest&per_page=100$/.exec(url);
    if (jobs) {
      const conclusion = steps[jobs[1]];
      const body = {
        jobs: [
          {
            name: "sweep",
            steps: [
              { name: "Set up job", conclusion: "success" },
              ...(conclusion === undefined ? [] : [{ name: WORK_STEP, conclusion }]),
            ],
          },
        ],
      };
      return new Response(JSON.stringify(body), { status: jobsStatus });
    }
    assert.equal(
      url,
      "https://api.github.com/repos/o/r/actions/workflows/lane.yml/runs?event=schedule&per_page=5",
    );
    return new Response(JSON.stringify({ workflow_runs: runs }), { status: listStatus, headers });
  };
  return { fetchImpl, urls };
}
const LANE = {
  GITHUB_RUN_ID: "9",
  GITHUB_WORKFLOW_REF: "o/r/.github/workflows/lane.yml@refs/heads/main",
  PACE_WORK_STEP: WORK_STEP,
};
const PAIR = [
  { id: 9, created_at: minutesAgo(1) },
  { id: 8, created_at: minutesAgo(61) },
];
const run = async (env, fetchImpl) => {
  const dir = tempDir("pace-");
  const output = join(dir, "output");
  writeFileSync(output, "");
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(line);
  try {
    await main(
      {
        GITHUB_TOKEN: "t",
        GITHUB_REPOSITORY: "o/r",
        GITHUB_OUTPUT: output,
        RUNNER_TEMP: dir,
        EVENT_NAME: "schedule",
        ...LANE,
        ...env,
      },
      { fetchImpl, now: () => NOW },
    );
  } finally {
    console.log = log;
  }
  return { output: readFileSync(output, "utf8"), lines };
};

test("a workflow's own pace share replaces pace for that workflow alone, and pace 0 turns it off too", () => {
  const limits = { pace: 0.2, "pace-pr-merge": 0.3 };
  assert.equal(paceShare(limits, "pr-merge.yml"), 0.3);
  assert.equal(paceShare(limits, "work-unblock.yml"), 0.2);
  assert.equal(paceShare({ ...limits, pace: 0 }, "pr-merge.yml"), 0);
  assert.equal(
    paceShare(apiLimits({ resolvedPath: "" })["github-token"], "pr-merge.yml"),
    0.3,
    "the shipped value",
  );
});

test("a window projected to 25% left paces pr-merge's sweep and no other lane", async () => {
  const headers = {
    "x-ratelimit-limit": "5000",
    "x-ratelimit-remaining": "3125",
    "x-ratelimit-reset": String(NOW + 1800),
  };
  for (const [file, expected] of [
    ["pr-merge.yml", "paced=true\n"],
    ["pr-unblock-dispatch.yml", "paced=false\n"],
  ]) {
    const fetchImpl = async (url) =>
      /\/jobs\?/.test(url)
        ? new Response(
            JSON.stringify({ jobs: [{ steps: [{ name: WORK_STEP, conclusion: "success" }] }] }),
          )
        : new Response(JSON.stringify({ workflow_runs: PAIR }), { headers });
    const got = await run(
      { GITHUB_WORKFLOW_REF: `o/r/.github/workflows/${file}@refs/heads/main` },
      fetchImpl,
    );
    assert.equal(
      got.output,
      expected,
      `${file}: 30 min in, 1875 used, 1875 more leaves 1250, 0.25, under pr-merge's 0.3 and over pace 0.2`,
    );
    assert.match(
      got.lines[0],
      new RegExp(`projected=0\\.25 pace=${file === "pr-merge.yml" ? "0\\.3" : "0\\.2"} `),
      file,
    );
  }
});

test("a hot tick after a scheduled run that did its work is paced, with a notice", async () => {
  const gh = github({ runs: PAIR, steps: { 8: "success" } });
  const got = await run({}, gh.fetchImpl);
  assert.equal(got.output, "paced=true\n");
  assert.deepEqual(got.lines, [
    "::notice title=api-pace::github-token projected=0.16 pace=0.2 paced=true; this tick skips its work, run 8 did the last",
  ]);
  assert.equal(gh.urls.length, 2, "the listing, then run 8's jobs");
  assert.match(gh.urls[1], /\/actions\/runs\/8\/jobs\?/);
});

test("a cold tick reads only the listing and runs", async () => {
  const gh = github({ headers: COLD, runs: PAIR, steps: { 8: "success" } });
  const got = await run({}, gh.fetchImpl);
  assert.equal(got.output, "paced=false\n");
  assert.deepEqual(got.lines, [
    "::notice title=api-pace::github-token projected=0.88 pace=0.2 paced=false",
  ]);
  assert.equal(gh.urls.length, 1, "no jobs read while the projection does not pace");
});

test("hot ticks alternate, paced and not, however the run numbers fall", async () => {
  const numbers = [12822, 12826, 12830, 12834, 12836, 12840, 12841, 12850];
  const runs = [];
  const steps = {};
  const pacedTicks = [];
  for (const [index, number] of numbers.entries()) {
    const id = 1000 + index;
    runs.unshift({ id, run_number: number, created_at: minutesAgo(numbers.length - index) });
    const gh = github({ runs: runs.slice(0, 3), steps });
    const paced =
      (await run({ GITHUB_RUN_ID: String(id), RUN_NUMBER: String(number) }, gh.fetchImpl))
        .output === "paced=true\n";
    steps[id] = paced ? "skipped" : "success";
    pacedTicks.push(paced);
  }
  assert.deepEqual(pacedTicks, [false, true, false, true, false, true, false, true]);
});

test("a previous scheduled run that did not finish its work, or none, keeps the tick running", async () => {
  const cases = [
    ["skipped", "run 8, the last scheduled one, shows no successful `Do the sweep`"],
    ["failure", "run 8, the last scheduled one, shows no successful `Do the sweep`"],
    [null, "run 8, the last scheduled one, shows no successful `Do the sweep`"],
    [undefined, "run 8, the last scheduled one, shows no successful `Do the sweep`"],
  ];
  for (const [conclusion, why] of cases) {
    const got = await run({}, github({ runs: PAIR, steps: { 8: conclusion } }).fetchImpl);
    assert.equal(got.output, "paced=false\n", String(conclusion));
    assert.deepEqual(got.lines, [
      `::notice title=api-pace::github-token projected=0.16 pace=0.2 paced=false; this tick runs: ${why}`,
    ]);
  }
  const alone = await run({}, github({ runs: [PAIR[0]] }).fetchImpl);
  assert.match(alone.lines[0], /paced=false; this tick runs: no earlier scheduled run$/);
  const newer = [{ id: 10, created_at: minutesAgo(0) }, ...PAIR];
  assert.equal(
    (await run({}, github({ runs: newer, steps: { 10: "success", 8: "skipped" } }).fetchImpl))
      .output,
    "paced=false\n",
  );
  const unnamed = await run(
    { PACE_WORK_STEP: "" },
    github({ runs: PAIR, steps: { 8: "success" } }).fetchImpl,
  );
  assert.match(unnamed.lines[0], /this tick runs: no PACE_WORK_STEP names this lane's work$/);
});

test("the previous scheduled run is found by run id, not by its creation time", async () => {
  const skewed = [
    { id: 8, created_at: minutesAgo(-60) },
    { id: 9, created_at: minutesAgo(1) },
    { id: 7, created_at: minutesAgo(30) },
  ];
  const gh = github({ runs: skewed, steps: { 8: "success", 7: "skipped" } });
  assert.equal((await run({}, gh.fetchImpl)).output, "paced=true\n");
  assert.match(gh.urls[1], /\/actions\/runs\/8\/jobs\?/);
  assert.equal(
    (await run({}, github({ runs: skewed, steps: { 8: "skipped", 7: "success" } }).fetchImpl))
      .output,
    "paced=false\n",
  );
  assert.equal(previousRun(skewed, "9")?.id, 8);
  assert.equal(previousRun(skewed, "7"), undefined, "no run below the lowest");
  assert.equal(
    previousRun([{ id: "8" }, { id: 7 }], "9")?.id,
    7,
    "an id that is no number is left out",
  );
  assert.equal(previousRun(skewed, ""), undefined, "no run id of its own");
});

test("any other event, an unreadable answer or a failed read is never paced", async () => {
  let calls = 0;
  const counting = async () => {
    calls += 1;
    return new Response("{}", { status: 200 });
  };
  for (const event of [
    "workflow_dispatch",
    "push",
    "pull_request",
    "pull_request_target",
    "merge_group",
    "issues",
    "workflow_run",
    "",
  ]) {
    assert.equal(
      (await run({ EVENT_NAME: event }, counting)).output,
      "paced=false\n",
      `event ${JSON.stringify(event)}`,
    );
  }
  assert.equal(calls, 0, "no read off a schedule tick");
  assert.equal((await run({}, counting)).output, "paced=false\n", "no headers");
  assert.equal(
    (await run({}, github({ runs: PAIR, steps: { 8: "success" }, listStatus: 502 }).fetchImpl))
      .output,
    "paced=false\n",
    "a failed listing",
  );
  const jobsDown = await run(
    {},
    github({ runs: PAIR, steps: { 8: "success" }, jobsStatus: 502 }).fetchImpl,
  );
  assert.equal(jobsDown.output, "paced=false\n", "a failed jobs read");
  assert.match(jobsDown.lines.join("\n"), /::warning::/);
  const noRef = await run(
    { GITHUB_WORKFLOW_REF: "" },
    github({ runs: PAIR, steps: { 8: "success" } }).fetchImpl,
  );
  assert.equal(noRef.output, "paced=false\n", "no workflow file to list");
  const throws = async () => {
    throw new Error("down");
  };
  const failed = await run({}, throws);
  assert.equal(failed.output, "paced=false\n");
  assert.match(failed.lines.join("\n"), /::warning::/);
});

const READ_RUN = `yq -o=json '{"limits": {"api": (.limits.api // {})}}' .base/docs/conventions/pr-pipeline.yaml >"$RUNNER_TEMP/pace-config.json"`;

test("pace: 0 in the base config turns the pacer off", async () => {
  const dir = tempDir("pace-off-");
  mkdirSync(join(dir, ".base/docs/conventions"), { recursive: true });
  const read = (yaml) => {
    writeFileSync(join(dir, ".base/docs/conventions/pr-pipeline.yaml"), yaml);
    const result = spawnSync("bash", ["--noprofile", "--norc", "-eo", "pipefail", "-c", READ_RUN], {
      cwd: dir,
      env: { PATH: process.env.PATH, RUNNER_TEMP: dir },
      encoding: "utf8",
    });
    assert.equal(result.status, 0, result.stderr);
    return join(dir, "pace-config.json");
  };
  const low = github({ runs: PAIR, steps: { 8: "success" } }).fetchImpl;
  const off = await run(
    { RESOLVED_CONFIG: read("limits:\n  api:\n    github-token:\n      pace: 0\n") },
    low,
  );
  assert.equal(off.output, "paced=false\n");
  assert.deepEqual(off.lines, []);
  assert.equal(
    (await run({ RESOLVED_CONFIG: read("limits:\n  wip-cap: 12\n") }, low)).output,
    "paced=true\n",
  );
  assert.equal(
    apiLimits({ resolvedPath: read("lanes: {}\n") })["github-token"].pace,
    0.2,
    "no limits section",
  );
});

test("an override of pace-pr-merge never reaches the pacer: that share is read from rate-limits.json alone", async () => {
  const resolved = join(tempDir("pace-override-"), "resolved.json");
  writeFileSync(
    resolved,
    JSON.stringify({ limits: { api: { "github-token": { "pace-pr-merge": 0.9 } } } }),
  );
  const headers = {
    "x-ratelimit-limit": "5000",
    "x-ratelimit-remaining": "4000",
    "x-ratelimit-reset": String(NOW + 1800),
  };
  const fetchImpl = async () => new Response(JSON.stringify({ workflow_runs: PAIR }), { headers });
  const got = await run(
    {
      RESOLVED_CONFIG: resolved,
      GITHUB_WORKFLOW_REF: "o/r/.github/workflows/pr-merge.yml@refs/heads/main",
    },
    fetchImpl,
  );
  assert.equal(got.output, "paced=false\n");
  assert.match(got.lines[0], /projected=0\.6 pace=0\.3 paced=false/);
});
