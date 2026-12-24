// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { existsSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { carry, main, read, withCarried } from "./carry-run-cache.mjs";
import { forgetMainTip } from "./head-ref-map.mjs";
import { mainCall } from "./on-main.fixture.mjs";

const REPO = "example-org/example-repo";
const NOW = Date.parse("2026-10-19T12:00:00+00:00");
const AT = "2026-10-19T11:00:00+00:00";
const MAIN_SHA = "c".repeat(40);
const opts = { repo: REPO, branch: "main", now: NOW };
const entry = (value, at = AT) => ({ at, value });
const origin = (id, overrides = {}) => ({
  id,
  path: ".github/workflows/pr-verify.yml",
  event: "workflow_run",
  head_branch: "main",
  head_sha: MAIN_SHA,
  repository: { full_name: REPO },
  head_repository: { full_name: REPO },
  status: "completed",
  conclusion: "failure",
  run_attempt: 1,
  run_started_at: "2026-10-19T10:00:00Z",
  ...overrides,
});

test("keeps origin run records, FAIL head refs and run heads on main, each under a carried name", () => {
  const kept = carry(
    {
      "run-record": { [`${REPO}|7`]: entry(origin(7)) },
      "carried-run-record": { [`${REPO}|6`]: entry(origin(6)) },
      "fail-head-ref": { [`${REPO}|70`]: entry({ head_ref: "feat/x" }) },
      "carried-fail-head-ref": { [`${REPO}|60`]: entry({ head_ref: "feat/y" }) },
      "on-branch": { [`${REPO}|${MAIN_SHA}...main`]: entry(true) },
      "carried-on-branch": { [`${REPO}|${"e".repeat(40)}...main`]: entry(true) },
    },
    opts,
  );
  assert.deepEqual(kept, {
    "carried-run-record": { [`${REPO}|6`]: entry(origin(6)), [`${REPO}|7`]: entry(origin(7)) },
    "carried-fail-head-ref": {
      [`${REPO}|60`]: entry({ head_ref: "feat/y" }),
      [`${REPO}|70`]: entry({ head_ref: "feat/x" }),
    },
    "carried-on-branch": {
      [`${REPO}|${"e".repeat(40)}...main`]: entry(true),
      [`${REPO}|${MAIN_SHA}...main`]: entry(true),
    },
    "carried-lane-run": {},
  });
});

test("trims a run record's repositories to their names, keeping every other field", () => {
  const full = { full_name: REPO, id: 1, owner: { login: "o" }, description: "x".repeat(99) };
  const kept = carry(
    {
      "run-record": {
        [`${REPO}|7`]: entry(origin(7, { repository: full, head_repository: { ...full } })),
      },
      "carried-run-record": { [`${REPO}|6`]: entry(origin(6)) },
    },
    opts,
  );
  assert.deepEqual(kept["carried-run-record"], {
    [`${REPO}|6`]: entry(origin(6)),
    [`${REPO}|7`]: entry(origin(7)),
  });
});

test("drops every section that can change between runs", () => {
  const sections = [
    "permission",
    "default-branch",
    "max-in-flight",
    "acting-login",
    "identity-only",
    "human-gated-label",
    "branch-rules",
    "queue-sweep",
    "trusted-humans",
  ];
  const restored = Object.fromEntries(sections.map((s) => [s, { [REPO]: entry("x") }]));
  for (const s of ["on-branch", "run-record", "fail-head-ref"]) restored[s] = {};
  restored["on-branch"][`${REPO}|${MAIN_SHA}...main`] = entry(true);
  restored["run-record"][`${REPO}|7`] = entry(origin(7));
  restored["fail-head-ref"][`${REPO}|70`] = entry({ head_ref: "feat/x" });
  const kept = carry(restored, opts);
  assert.deepEqual(Object.keys(kept).sort(), [
    "carried-fail-head-ref",
    "carried-lane-run",
    "carried-on-branch",
    "carried-run-record",
  ]);
});

test("never carries a run's draft judgments or run artifacts into a later run", () => {
  const onBranch = { [`${REPO}|${MAIN_SHA}...main`]: entry(true) };
  const restored = { "on-branch": onBranch, "carried-on-branch": onBranch };
  for (const section of ["draft-judgment", "run-artifacts"]) {
    restored[section] = { [`${REPO}|7`]: entry(true) };
    restored[`carried-${section}`] = { [`${REPO}|7`]: entry(true) };
  }
  assert.deepEqual(Object.keys(carry(restored, opts)).sort(), [
    "carried-fail-head-ref",
    "carried-lane-run",
    "carried-on-branch",
    "carried-run-record",
  ]);
  assert.deepEqual(withCarried({}, restored), { "carried-on-branch": onBranch });
});

test("drops a run record that would turn a FAIL away", () => {
  const forgeries = {
    "another workflow": { path: ".github/workflows/pr-require-checks.yml" },
    "a pull_request run": { event: "pull_request" },
    "a branch other than main": { head_branch: "feat/x" },
    "another repository": { repository: { full_name: "someone/fork" } },
    "a fork head": { head_repository: { full_name: "someone/fork" } },
    "a malformed run head": { head_sha: "c".repeat(39) },
    "another run's record": { id: 8 },
  };
  for (const [label, overrides] of Object.entries(forgeries)) {
    const kept = carry({ "run-record": { [`${REPO}|7`]: entry(origin(7, overrides)) } }, opts);
    assert.deepEqual(kept["carried-run-record"], {}, label);
  }
  const otherRepo = carry({ "run-record": { "someone/fork|7": entry(origin(7)) } }, opts);
  assert.deepEqual(otherRepo["carried-run-record"], {});
});

test("drops a head ref or run head of no known shape", () => {
  const kept = carry(
    {
      "fail-head-ref": {
        [`${REPO}|None`]: entry({ head_ref: "feat/x" }),
        [`${REPO}|71`]: entry({ head_ref: null }),
        [`${REPO}|72`]: entry("feat/x"),
      },
      "on-branch": {
        [`${REPO}|${MAIN_SHA}...feat/x`]: entry(true),
        [`someone/fork|${MAIN_SHA}...main`]: entry(true),
        [`${REPO}|${"d".repeat(40)}...main`]: entry(false),
      },
    },
    opts,
  );
  assert.deepEqual(kept["carried-fail-head-ref"], {});
  assert.deepEqual(kept["carried-on-branch"], {});
});

test("drops an entry dated in the future, with no zone, or past the 90-day retention", () => {
  const key = `${REPO}|${MAIN_SHA}...main`;
  for (const at of [
    "2026-10-19T13:00:00+00:00",
    "2026-10-19T11:00:00",
    "2026-07-20T11:59:00+00:00",
  ]) {
    assert.deepEqual(
      carry({ "on-branch": { [key]: entry(true, at) } }, opts)["carried-on-branch"],
      {},
      at,
    );
  }
  assert.deepEqual(
    Object.keys(
      carry({ "on-branch": { [key]: entry(true, "2026-07-22T12:00:00+00:00") } }, opts)[
        "carried-on-branch"
      ],
    ),
    [key],
  );
});

const laneKey = (id, attempts = 1, suffix = "claude-review-status") =>
  `${REPO}|${id}|${attempts}|${suffix}|v2`;
const laneRun = (id, attempts = 1) => ({
  updated_at: "2026-10-19T10:30:00Z",
  attempts: Array.from({ length: attempts }, (_, i) => ({
    id,
    run_attempt: i + 1,
    status: "completed",
    conclusion: "success",
    jobs: [{ id: 100 + i, name: "pr-review / claude-review-status", annotations: [] }],
  })),
});

test("keeps completed lane runs from this run and the last, under carried-lane-run", () => {
  const kept = carry(
    {
      "lane-run": { [laneKey(7, 2)]: entry(laneRun(7, 2)) },
      "carried-lane-run": { [laneKey(6)]: entry(laneRun(6)) },
    },
    opts,
  );
  assert.deepEqual(kept["carried-lane-run"], {
    [laneKey(7, 2)]: entry(laneRun(7, 2)),
    [laneKey(6)]: entry(laneRun(6)),
  });
});

test("drops a lane run of no known shape", () => {
  const forgeries = {
    "another repository": ["someone/fork|7|1|claude-review-status|v2", laneRun(7)],
    "another format": [`${REPO}|7|1|claude-review-status|v1`, laneRun(7)],
    "another run's attempts": [laneKey(7), laneRun(8)],
    "fewer attempts than the key": [laneKey(7, 2), laneRun(7)],
    "no updated_at": [laneKey(7), { ...laneRun(7), updated_at: null }],
    "jobs not a list": [
      laneKey(7),
      { ...laneRun(7), attempts: [{ ...laneRun(7).attempts[0], jobs: {} }] },
    ],
    "a run id of no shape": [`${REPO}|07|1|claude-review-status|v2`, laneRun(7)],
    oversized: [laneKey(7), { ...laneRun(7), padding: "x".repeat(70_000) }],
  };
  for (const [label, [key, value]] of Object.entries(forgeries)) {
    assert.deepEqual(
      carry({ "lane-run": { [key]: entry(value) } }, opts)["carried-lane-run"],
      {},
      label,
    );
  }
});

test("keeps lane runs read in the last 30 days, the 400 newest", () => {
  const day = 86_400_000;
  const old = new Date(NOW - 31 * day).toISOString();
  const recent = new Date(NOW - 29 * day).toISOString();
  const aged = carry(
    {
      "lane-run": { [laneKey(7)]: entry(laneRun(7), old), [laneKey(8)]: entry(laneRun(8), recent) },
    },
    opts,
  );
  assert.deepEqual(Object.keys(aged["carried-lane-run"]), [laneKey(8)]);
  const many = Object.fromEntries(
    Array.from({ length: 450 }, (_, i) => [
      laneKey(i + 1),
      entry(laneRun(i + 1), new Date(NOW - (i + 1) * 60_000).toISOString()),
    ]),
  );
  const kept = Object.keys(carry({ "lane-run": many }, opts)["carried-lane-run"]);
  assert.equal(kept.length, 400);
  assert.ok(
    kept.includes(laneKey(1)) && kept.includes(laneKey(400)) && !kept.includes(laneKey(401)),
  );
});

test("carries file to file, and writes nothing when the file is missing or unreadable", (t) => {
  const dir = tempDir("carry-run-cache-");
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const from = join(dir, "from.json");
  const to = join(dir, "to.json");
  const output = join(dir, "output");
  const env = { CARRY_FROM: from, CARRY_TO: to, GITHUB_REPOSITORY: REPO, GITHUB_OUTPUT: output };
  const logs = [];
  t.mock.method(console, "log", (line) => logs.push(line));

  main(env, NOW);
  assert.equal(existsSync(to), false);
  writeFileSync(from, "{not json");
  main(env, NOW);
  assert.equal(existsSync(to), false);
  assert.match(logs.at(-1), /^::warning::the run cache was not carried: /);
  assert.equal(existsSync(output), false);

  writeFileSync(
    from,
    JSON.stringify({
      "trusted-humans": { [REPO]: entry([1]) },
      "run-record": { [`${REPO}|7`]: entry(origin(7)) },
    }),
  );
  main(env, NOW);
  assert.deepEqual(JSON.parse(readFileSync(to, "utf8")), {
    "carried-run-record": { [`${REPO}|7`]: entry(origin(7)) },
    "carried-fail-head-ref": {},
    "carried-on-branch": {},
    "carried-lane-run": {},
  });
  assert.equal(
    logs.at(-1),
    "carried-run-record=1 carried-fail-head-ref=0 carried-on-branch=0 carried-lane-run=0",
  );
  assert.equal(readFileSync(output, "utf8"), "carried=true\nkept=true\n");
});

const TEST_WORKFLOW = ".github/workflows/example-merge.yml";

const wf = (id, event, headSha = String(id).padStart(40, "a")) => ({
  id,
  event,
  head_branch: "main",
  path: TEST_WORKFLOW,
  head_sha: headSha,
});

async function readRun(
  t,
  { pages = [[]], files = {}, verify = {}, offMain = [], fail, planted, mainTag = false } = {},
) {
  forgetMainTip();
  const dir = tempDir("carry-run-cache-read-");
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const to = join(dir, "pr-merge-carried.json");
  if (planted !== undefined) writeFileSync(to, planted);
  const downloads = [];
  const actions = async (method, url) => {
    if (fail) throw fail;
    const page = /\/actions\/workflows\/example-merge\.yml\/runs\?branch=main&.*&page=(\d+)$/.exec(
      url,
    )?.[1];
    if (page) return { workflow_runs: pages[Number(page) - 1] ?? [] };
    const onMain = mainCall(url, { offMain, mainTag });
    if (onMain !== undefined) return onMain;
    const id = /\/actions\/runs\/(\d+)\/artifacts\?per_page=100$/.exec(url)?.[1];
    assert.ok(id, `unexpected call ${url}`);
    const artifacts = [
      ...(id in files ? [{ name: "pr-merge-run-cache", expired: false }] : []),
      ...(id in verify ? [{ name: "pr-merge-verify-run-cache", expired: false }] : []),
    ];
    return { total_count: artifacts.length, artifacts };
  };
  const download = (id, name = "pr-merge-run-cache") => {
    if (name === "pr-merge-verify-run-cache") {
      downloads.push(`verify:${id}`);
      return verify[id];
    }
    assert.equal(name, "pr-merge-run-cache");
    downloads.push(id);
    return files[id];
  };
  const logs = [];
  t.mock.method(console, "log", (line) => logs.push(String(line)));
  await read({
    env: {
      GITHUB_REPOSITORY: REPO,
      GITHUB_RUN_ID: "999",
      CARRY_TO: to,
      CARRY_WORKFLOW_PATH: TEST_WORKFLOW,
    },
    actions,
    download,
  });
  t.mock.restoreAll();
  return { written: existsSync(to) ? readFileSync(to, "utf8") : undefined, downloads, logs };
}

const CACHE_NOT_CARRIED = "::warning::the pr-merge-run-cache file was not carried: ";
const READS_NOT_CARRIED = "::warning::the verifier reads were not carried: ";
const warned = (result, prefix) => result.logs.some((line) => line.startsWith(prefix));

test("read takes the carried file from the newest trusted run on main only", async (t) => {
  const kept = JSON.stringify({
    "carried-run-record": { [`${REPO}|7`]: entry(origin(7)) },
    "skip-unchanged": { 12: { at: AT, value: { reason: "risk:MED" } } },
  });
  const result = await readRun(t, {
    pages: [
      [
        wf(999, "schedule"),
        wf(10, "pull_request_target"),
        wf(9, "workflow_dispatch"),
        wf(8, "schedule"),
      ],
    ],
    files: { 10: "{}", 9: "{}", 8: kept },
    offMain: [wf(9).head_sha],
  });
  assert.deepEqual(result.downloads, [8]);
  assert.equal(result.written, kept);
});

test("read removes a file already at its path and never reads it", async (t) => {
  const planted = JSON.stringify({
    "carried-on-branch": { [`${REPO}|${MAIN_SHA}...main`]: entry(true) },
  });
  for (const options of [
    { planted },
    { planted, pages: [[wf(8, "schedule")]], files: { 8: "not json" } },
    { planted, pages: [[wf(8, "schedule")]], files: { 8: "[]" } },
    { planted, fail: new Error("HTTP 502") },
  ]) {
    const result = await readRun(t, options);
    assert.equal(result.written, undefined);
  }
});

test("read warns on a file it cannot use, and is quiet when no run has one", async (t) => {
  const quiet = await readRun(t, { pages: [[wf(8, "schedule")]] });
  assert.ok(!warned(quiet, "::warning"));
  const bad = await readRun(t, { pages: [[wf(8, "schedule")]], files: { 8: "not json" } });
  assert.ok(warned(bad, CACHE_NOT_CARRIED));
});

test("read takes no file while a tag shares main's name", async (t) => {
  const options = { pages: [[wf(8, "schedule")]], files: { 8: "{}" } };
  assert.deepEqual((await readRun(t, options)).downloads, [8]);
  const result = await readRun(t, { ...options, mainTag: true });
  assert.deepEqual(result.downloads, []);
  assert.equal(result.written, undefined);
});

const skip = { 12: { at: AT, value: { reason: "risk:MED" } } };
const mergeFile = JSON.stringify({
  "carried-run-record": { [`${REPO}|7`]: entry(origin(7)) },
  "carried-fail-head-ref": {},
  "carried-on-branch": {},
  "skip-unchanged": skip,
});
const VERIFY_CARRIED = {
  "carried-run-record": { [`${REPO}|9`]: entry(origin(9)) },
  "carried-fail-head-ref": { [`${REPO}|90`]: entry({ head_ref: "feat/z" }) },
  "carried-on-branch": {},
};
const verifyFile = JSON.stringify({
  ...VERIFY_CARRIED,
  "skip-unchanged": { 13: { at: AT, value: { reason: "risk:HIGH" } } },
  "run-record": { [`${REPO}|11`]: entry(origin(11)) },
});

test("read adds the verify file's carried sections to the merge file, every other section as it was", async (t) => {
  const result = await readRun(t, {
    pages: [[wf(9, "schedule"), wf(8, "schedule")]],
    files: { 8: mergeFile },
    verify: { 9: verifyFile },
  });
  assert.deepEqual(result.downloads, [8, "verify:9"]);
  const written = JSON.parse(result.written);
  assert.deepEqual(written, {
    "carried-run-record": { [`${REPO}|7`]: entry(origin(7)), [`${REPO}|9`]: entry(origin(9)) },
    "carried-fail-head-ref": { [`${REPO}|90`]: entry({ head_ref: "feat/z" }) },
    "carried-on-branch": {},
    "skip-unchanged": skip,
  });
  assert.equal(
    JSON.stringify(written["skip-unchanged"]),
    JSON.stringify(JSON.parse(mergeFile)["skip-unchanged"]),
  );
});

test("read writes the merge file as it is when the verify file does not read", async (t) => {
  const result = await readRun(t, {
    pages: [[wf(8, "schedule")]],
    files: { 8: mergeFile },
    verify: { 8: "not json" },
  });
  assert.equal(result.written, mergeFile);
  assert.ok(warned(result, READS_NOT_CARRIED));
});

test("read carries the verify file's sections when the merge file does not read", async (t) => {
  for (const bad of ["not json", "[]"]) {
    const result = await readRun(t, {
      pages: [[wf(9, "schedule"), wf(8, "schedule")]],
      files: { 8: bad },
      verify: { 9: verifyFile },
    });
    assert.deepEqual(JSON.parse(result.written), VERIFY_CARRIED);
    assert.ok(warned(result, CACHE_NOT_CARRIED));
  }
});

test("read writes nothing when neither file reads", async (t) => {
  const result = await readRun(t, {
    pages: [[wf(9, "schedule"), wf(8, "schedule")]],
    files: { 8: "not json" },
    verify: { 9: "not json" },
  });
  assert.equal(result.written, undefined);
  assert.ok(warned(result, CACHE_NOT_CARRIED));
  assert.ok(warned(result, READS_NOT_CARRIED));
});

test("read yields the carried sections of a run holding only one of the two files", async (t) => {
  const verifyOnly = await readRun(t, { pages: [[wf(8, "schedule")]], verify: { 8: verifyFile } });
  assert.deepEqual(JSON.parse(verifyOnly.written), VERIFY_CARRIED);
  const mergeOnly = await readRun(t, { pages: [[wf(8, "schedule")]], files: { 8: mergeFile } });
  assert.equal(mergeOnly.written, mergeFile);
});

test("read takes no verify file from an untrusted run or one off main", async (t) => {
  const result = await readRun(t, {
    pages: [
      [
        wf(11, "pull_request_target"),
        wf(10, "push"),
        wf(9, "workflow_dispatch"),
        wf(8, "schedule"),
      ],
    ],
    files: { 8: mergeFile },
    verify: { 11: verifyFile, 10: verifyFile, 9: verifyFile },
    offMain: [wf(9).head_sha],
  });
  assert.deepEqual(result.downloads, [8]);
  assert.equal(result.written, mergeFile);
  const tagged = await readRun(t, {
    pages: [[wf(8, "schedule")]],
    verify: { 8: verifyFile },
    mainTag: true,
  });
  assert.deepEqual(tagged.downloads, []);
  assert.equal(tagged.written, undefined);
});

test("keep reports kept=true only when it kept a read", (t) => {
  const dir = tempDir("carry-run-cache-kept-");
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const from = join(dir, "from.json");
  const output = join(dir, "output");
  const env = {
    CARRY_FROM: from,
    CARRY_TO: join(dir, "to.json"),
    GITHUB_REPOSITORY: REPO,
    GITHUB_OUTPUT: output,
  };
  t.mock.method(console, "log", () => {});
  writeFileSync(from, JSON.stringify({ "trusted-humans": { [REPO]: entry([1]) } }));
  main(env, NOW);
  assert.equal(readFileSync(output, "utf8"), "carried=true\n");
});

test("a second tick starts its run cache from the first tick's verifier reads", async (t) => {
  const dir = tempDir("carry-run-cache-ticks-");
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const logs = [];
  t.mock.method(console, "log", (line) => logs.push(String(line)));
  const keep = (cache, name) => {
    const from = join(dir, `${name}-cache.json`);
    const to = join(dir, `${name}-carried.json`);
    const output = join(dir, `${name}-output`);
    writeFileSync(from, JSON.stringify(cache));
    main({ CARRY_FROM: from, CARRY_TO: to, GITHUB_REPOSITORY: REPO, GITHUB_OUTPUT: output }, NOW);
    return { text: readFileSync(to, "utf8"), output: readFileSync(output, "utf8") };
  };
  const merge = keep({ "trusted-humans": { [REPO]: entry([1]) } }, "merge");
  const mergeWithSkip = JSON.stringify({ ...JSON.parse(merge.text), "skip-unchanged": skip });
  const arm = keep(
    {
      "run-record": { [`${REPO}|7`]: entry(origin(7)) },
      "on-branch": { [`${REPO}|${MAIN_SHA}...main`]: entry(true) },
    },
    "arm",
  );
  assert.equal(merge.output, "carried=true\n");
  assert.equal(arm.output, "carried=true\nkept=true\n");
  t.mock.restoreAll();

  const next = await readRun(t, {
    pages: [[wf(8, "schedule")]],
    files: { 8: mergeWithSkip },
    verify: { 8: arm.text },
  });
  const from = join(dir, "next-carried.json");
  writeFileSync(from, next.written);
  const runCache = join(dir, "next-run-cache.json");
  t.mock.method(console, "log", (line) => logs.push(String(line)));
  main({ CARRY_FROM: from, CARRY_TO: runCache, GITHUB_REPOSITORY: REPO }, NOW);
  assert.equal(
    logs.at(-1),
    "carried-run-record=1 carried-fail-head-ref=0 carried-on-branch=1 carried-lane-run=0",
  );
  assert.deepEqual(JSON.parse(next.written)["skip-unchanged"], skip);
});
