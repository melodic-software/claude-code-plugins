// test-scope: .github/scripts/maintenance-scan-architecture/fixtures/workflows.json .github/scripts/maintenance-scan-architecture/fixtures/workflow-runs-window.json
import assert from "node:assert/strict";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { healthOf, main, readHealth } from "./ci-health.mjs";

const captured = (name) => JSON.parse(readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8"));
const WORKFLOWS = captured("workflows.json");
const WINDOW = captured("workflow-runs-window.json");
const SCAN = { name: "Maintenance Scan Architecture", path: ".github/workflows/maintenance-scan-architecture.yml" };
const NOW = Date.parse("2026-11-30T10:00:00Z");

function forge({ listing = { ...WORKFLOWS, total_count: WORKFLOWS.workflows.length }, runsFor = () => WINDOW } = {}) {
  const calls = [];
  const call = async (method, path) => {
    calls.push(path);
    if (/\/actions\/workflows\?/.test(path)) return structuredClone(listing);
    const id = /\/actions\/workflows\/(\d+)\/runs\?/.exec(path)?.[1];
    if (id) return structuredClone(runsFor(Number(id)));
    throw new Error(`the fake forge has no answer for ${method} ${path}`);
  };
  return { call, calls };
}

test("a workflow's row holds the hand-computed metrics of the captured four-run window, labeled by the span it sampled", () => {
  assert.deepEqual(healthOf(SCAN, WINDOW), {
    ...SCAN,
    total_count: 11,
    sample: 4,
    window_used: "2026-11-30T02:50:45Z..2026-11-30T09:23:30Z",
    failure_ratio: 0.5,
    conclusions: { failure: 2, success: 2 },
    median_seconds: 753,
    trend: { older_median_seconds: 779.5, newer_median_seconds: 391.5 },
    retried: 0,
    deliberate_stops: "unknown",
    by_event: {
      schedule: {
        sample: 1,
        window_used: "2026-11-30T07:43:44Z..2026-11-30T07:43:44Z",
        failure_ratio: 0,
        conclusions: { success: 1 },
        median_seconds: 26,
        trend: null,
        retried: 0,
      },
      workflow_dispatch: {
        sample: 3,
        window_used: "2026-11-30T02:50:45Z..2026-11-30T09:23:30Z",
        failure_ratio: 2 / 3,
        conclusions: { failure: 2, success: 1 },
        median_seconds: 757,
        trend: { older_median_seconds: 749, newer_median_seconds: 757 },
        retried: 0,
      },
    },
  });
  const retried = structuredClone(WINDOW);
  retried.workflow_runs[1].run_attempt = 2;
  assert.equal(healthOf(SCAN, retried).retried, 1, "a run on its second attempt counts as retried");
  assert.equal(healthOf(SCAN, retried).by_event.schedule.retried, 1, "the retry counts under its own event");
});

test("a shift in run mix moves the whole-sample trend while each event's own median holds", () => {
  const at = (minute, event, durationSeconds, conclusion = "success") => {
    const start = Date.parse("2026-11-30T00:00:00Z") + minute * 60_000;
    const iso = new Date(start).toISOString();
    return { conclusion, created_at: iso, event, run_attempt: 1, run_started_at: iso, updated_at: new Date(start + durationSeconds * 1000).toISOString() };
  };
  const runs = [at(0, "issues", 40), at(1, "issues", 50, "cancelled"), at(2, "issues", 45), at(3, "workflow_dispatch", 460, "failure"), at(4, "issues", 55), at(5, "workflow_dispatch", 470), at(6, "workflow_dispatch", 480)];
  const row = healthOf(SCAN, { total_count: runs.length, workflow_runs: runs });
  assert.deepEqual(row.trend, { older_median_seconds: 45, newer_median_seconds: 470 }, "the mixed sample looks like a slowdown");
  assert.deepEqual(row.by_event.issues.trend, { older_median_seconds: 45, newer_median_seconds: 50 });
  assert.deepEqual(row.by_event.workflow_dispatch.trend, { older_median_seconds: 460, newer_median_seconds: 480 });
  assert.deepEqual(row.conclusions, { success: 5, cancelled: 1, failure: 1 }, "a cancelled run is its own class, apart from a failure");
  assert.equal(row.by_event.issues.failure_ratio, 0);
  assert.equal(row.by_event.workflow_dispatch.failure_ratio, 1 / 3);
});

test("a workflow with no run in the window is a gap row, never a healthy one", () => {
  const row = healthOf(SCAN, { total_count: 0, workflow_runs: [] });
  assert.deepEqual(row, { ...SCAN, total_count: 0, sample: 0, gap: "no completed runs in the last 14 days" });
});

test("the reader lists the workflows once and reads each one's completed runs created in the last 14 days, never the timing endpoint", async () => {
  const [first] = WORKFLOWS.workflows;
  const fake = forge({ runsFor: (id) => (id === first.id ? WINDOW : { total_count: 0, workflow_runs: [] }) });
  const health = await readHealth({ call: fake.call, repository: "o/r", now: NOW });
  assert.equal(fake.calls.length, 4, "one listing and one runs page per workflow");
  assert.equal(fake.calls[0], "/repos/o/r/actions/workflows?per_page=100");
  assert.equal(fake.calls[1], `/repos/o/r/actions/workflows/${first.id}/runs?status=completed&created=%3E%3D2026-11-16&exclude_pull_requests=true&per_page=100`);
  assert.ok(!fake.calls.some((path) => path.includes("/timing")));
  assert.equal(health.since, "2026-11-16");
  assert.match(health.coverage, /^sample: /);
  assert.deepEqual(health.workflows.map((row) => [row.path, row.sample, row.gap ?? null]), [
    [first.path, 4, null],
    ...WORKFLOWS.workflows.slice(1).map((workflow) => [workflow.path, 0, "no completed runs in the last 14 days"]),
  ]);
});

function run(fake) {
  const dir = tempDir("ci-health-");
  const out = join(dir, "ci-health.json");
  const output = join(dir, "github-output");
  writeFileSync(out, "stale\n");
  writeFileSync(output, "");
  const lines = [];
  return main([out], { REPOSITORY: "o/r", GITHUB_OUTPUT: output }, { call: fake.call, now: NOW, log: (line) => lines.push(line) }).then((code) => ({ code, out, output: readFileSync(output, "utf8"), lines }));
}

test("a complete read writes the file and tells the upload step so", async () => {
  const done = await run(forge());
  assert.equal(done.code, 0);
  assert.equal(JSON.parse(readFileSync(done.out, "utf8")).workflows.length, 3);
  assert.equal(done.output, "written=true\n");
  assert.match(done.lines[0], /^::notice::CI health for 3 workflows is in /);
});

test("a partial or failed read removes the file and warns, as the hotspots step does", async () => {
  const partial = await run(forge({ listing: WORKFLOWS }));
  assert.equal(existsSync(partial.out), false, "a listing short of its total_count (3 of 62) is partial");
  assert.equal(partial.output, "");
  assert.match(partial.lines[0], /^::warning::CI health was not read \(the workflow listing returned 3 of 62 workflows\)/);
  let calls = 0;
  const failing = forge({
    runsFor: () => {
      calls += 1;
      if (calls === 2) throw Object.assign(new Error("GET /repos/o/r/actions/workflows/1/runs: HTTP 502"), { status: 502 });
      return WINDOW;
    },
  });
  const failed = await run(failing);
  assert.equal(failed.code, 0, "the job that reads CI health stays green");
  assert.equal(existsSync(failed.out), false);
  assert.match(failed.lines[0], /HTTP 502/);
  const missing = await run(forge({ runsFor: () => null }));
  assert.equal(existsSync(missing.out), false, "a workflow whose runs are not found is a partial read");
});
