import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import {
  BudgetExhausted,
  RateLimited,
  buildHandoffEnvelope,
  compute,
  createBudgetedGh,
  fetchSnapshot,
  main,
  percentile,
  periodOf,
  renderMarkdown,
  resolveReadyAt,
  searchMergedSlices,
} from "./pr-cycle-time.mjs";

const makeWriter = () => {
  let buf = "";
  return { write: (s) => { buf += s; }, text: () => buf };
};

test("pr-cycle-time.mjs routes every gh call through lib/gh-run.mjs and checks timeline pageInfo.hasPreviousPage", () => {
  const src = readFileSync(new URL("./pr-cycle-time.mjs", import.meta.url), "utf8");
  assert.match(src, /import\(_pluginUrl\("lib\/gh-run\.mjs"\)\.href\)/);
  assert.equal(/execFileSync\(\s*["']gh["']/.test(src), false);
  assert.match(src, /pageInfo \{ hasPreviousPage \}/);
  assert.equal(/timelineItems\.totalCount/.test(src), false);
});

test("percentile and periodOf compute linear-interpolated percentiles and ISO weeks/months", () => {
  assert.equal(percentile([], 0.5), null);
  assert.equal(percentile([4], 0.9), 4);
  assert.equal(percentile([1, 2, 3, 4, 5], 0.5), 3);
  assert.equal(percentile([1, 2, 3, 4], 0.5), 2.5);
  assert.equal(Math.round(percentile([1, 2, 3, 4, 5, 6, 7, 8, 9, 10], 0.9) * 100) / 100, 9.1);
  const wed = Date.parse("2026-01-07T12:00:00Z") / 1000;
  assert.equal(periodOf(wed, "week"), "2026-01-05");
  assert.equal(periodOf(wed, "month"), "2026-01");
});

test("resolveReadyAt handles non-draft PRs, draft-to-ready transitions, high unfiltered totalCount, truncated timelines, and skipped timelines", () => {
  assert.equal(
    resolveReadyAt({
      createdAt: "2026-01-05T00:00:00Z",
      mergedAt: "2026-01-05T10:00:00Z",
      timelineItems: { pageInfo: { hasPreviousPage: false }, nodes: [] },
    }),
    "2026-01-05T00:00:00Z",
  );
  assert.equal(
    resolveReadyAt({
      createdAt: "2026-01-05T00:00:00Z",
      mergedAt: "2026-01-05T10:00:00Z",
      timelineItems: {
        pageInfo: { hasPreviousPage: false },
        nodes: [
          { __typename: "ReadyForReviewEvent", createdAt: "2026-01-05T02:00:00Z" },
          { __typename: "ConvertToDraftEvent", createdAt: "2026-01-05T04:00:00Z" },
          { __typename: "ReadyForReviewEvent", createdAt: "2026-01-05T08:00:00Z" },
        ],
      },
    }),
    "2026-01-05T08:00:00Z",
  );
  assert.equal(
    resolveReadyAt({
      createdAt: "2026-01-05T00:00:00Z",
      mergedAt: "2026-01-05T10:00:00Z",
      timelineItems: {
        totalCount: 50,
        pageInfo: { hasPreviousPage: false },
        nodes: [{ __typename: "ReadyForReviewEvent", createdAt: "2026-01-05T06:00:00Z" }],
      },
    }),
    "2026-01-05T06:00:00Z",
  );
  const computed = compute({
    since: Date.parse("2026-01-05T00:00:00Z") / 1000,
    until: Date.parse("2026-01-12T00:00:00Z") / 1000,
    bucket: "week",
    prs: [
      {
        number: 42,
        title: "feat: busy timeline",
        createdAt: "2026-01-05T00:00:00Z",
        mergedAt: "2026-01-05T10:00:00Z",
        timelineItems: {
          totalCount: 50,
          pageInfo: { hasPreviousPage: false },
          nodes: [{ __typename: "ReadyForReviewEvent", createdAt: "2026-01-05T06:00:00Z" }],
        },
      },
    ],
  });
  assert.equal(computed.totals.ready_to_merge_prs, 1);
  assert.equal(computed.totals.ready_to_merge_hours_median, 4);
  assert.equal(computed.totals.ready_to_merge_hours_p90, 4);
  assert.equal(
    resolveReadyAt({
      createdAt: "2026-01-05T00:00:00Z",
      mergedAt: "2026-01-05T10:00:00Z",
      timelineItems: { pageInfo: { hasPreviousPage: true }, nodes: [{ __typename: "ReadyForReviewEvent", createdAt: "2026-01-05T02:00:00Z" }] },
    }),
    null,
  );
  assert.equal(resolveReadyAt({ createdAt: "2026-01-05T00:00:00Z", mergedAt: "2026-01-05T10:00:00Z" }), null);
});

const SNAPSHOT_FIXTURE = {
  schema: 1,
  repo: "example-org/example-repo",
  since: Date.parse("2026-01-05T00:00:00Z") / 1000,
  until: Date.parse("2026-01-19T00:00:00Z") / 1000,
  truncated: [],
  gaps: [],
  prs: [
    { number: 1, title: "feat: one", createdAt: "2026-01-05T01:00:00Z", readyAt: "2026-01-05T01:30:00Z", mergedAt: "2026-01-05T02:00:00Z" },
    { number: 2, title: "feat: two", createdAt: "2026-01-06T00:00:00Z", readyAt: "2026-01-06T01:00:00Z", mergedAt: "2026-01-06T02:00:00Z" },
    { number: 3, title: "fix: three", createdAt: "2026-01-07T00:00:00Z", readyAt: "2026-01-07T01:30:00Z", mergedAt: "2026-01-07T03:00:00Z" },
    { number: 4, title: "feat: four", createdAt: "2026-01-12T00:00:00Z", readyAt: "2026-01-12T04:00:00Z", mergedAt: "2026-01-12T08:00:00Z" },
    { number: 5, title: "revert(core): undo four", createdAt: "2026-01-13T00:00:00Z", readyAt: "2026-01-13T06:00:00Z", mergedAt: "2026-01-13T12:00:00Z" },
    { number: 6, title: "feat: six", createdAt: "2026-01-14T00:00:00Z", readyAt: "2026-01-14T12:00:00Z", mergedAt: "2026-01-15T00:00:00Z" },
    { number: 99, title: "chore: old", createdAt: "2026-01-01T00:00:00Z", readyAt: "2026-01-01T00:00:00Z", mergedAt: "2026-01-02T00:00:00Z" },
  ],
};

test("compute calculates weekly and monthly median/p90 open-to-merged, ready-to-merge, and revert counter-metrics", () => {
  const weekly = compute({ ...SNAPSHOT_FIXTURE, bucket: "week" });
  assert.equal(weekly.totals.merged_prs, 6);
  assert.equal(weekly.totals.merged_prs_per_week, 3);
  assert.equal(weekly.totals.open_to_merged_hours_median, 5.5);
  assert.equal(weekly.totals.open_to_merged_hours_p90, 18);
  assert.equal(weekly.totals.ready_to_merge_prs, 6);
  assert.equal(weekly.totals.ready_to_merge_coverage, 1);
  assert.equal(weekly.totals.ready_to_merge_hours_median, 2.75);
  assert.equal(weekly.totals.ready_to_merge_hours_p90, 9);
  assert.equal(weekly.totals.revert_prs, 1);
  assert.equal(weekly.totals.revert_pr_rate, 0.1667);

  assert.equal(weekly.trend.length, 2);
  assert.equal(weekly.trend[0].period, "2026-01-05");
  assert.equal(weekly.trend[0].open_to_merged_hours_median, 2);
  assert.equal(weekly.trend[0].open_to_merged_hours_p90, 2.8);
  assert.equal(weekly.trend[1].period, "2026-01-12");
  assert.equal(weekly.trend[1].open_to_merged_hours_median, 12);
  assert.equal(weekly.trend[1].open_to_merged_hours_p90, 21.6);
  assert.equal(weekly.trend[1].revert_prs, 1);

  const monthly = compute({ ...SNAPSHOT_FIXTURE, bucket: "month" });
  assert.equal(monthly.trend.length, 1);
  assert.equal(monthly.trend[0].period, "2026-01");
  assert.equal(monthly.trend[0].merged_prs, 6);
});

test("offline --snapshot CLI emits JSON, Markdown, and candidate-handoff/v1 with zero gh calls", () => {
  const dir = mkdtempSync(join(tmpdir(), "prct-snap-"));
  try {
    const snapPath = join(dir, "snapshot.json");
    writeFileSync(snapPath, JSON.stringify(SNAPSHOT_FIXTURE));
    const failGh = () => {
      throw new Error("gh must not be called in --snapshot mode");
    };

    const outJson = makeWriter();
    const errJson = makeWriter();
    const rcJson = main(["--repo", dir, "--snapshot", snapPath, "--format", "json"], { ghRunner: failGh, stdout: outJson, stderr: errJson });
    assert.equal(rcJson, 0);
    const parsed = JSON.parse(outJson.text());
    assert.equal(parsed.repo, "example-org/example-repo");
    assert.equal(parsed.totals.open_to_merged_hours_median, 5.5);

    const outMd = makeWriter();
    const rcMd = main(["--repo", dir, "--snapshot", snapPath, "--format", "md"], { ghRunner: failGh, stdout: outMd, stderr: makeWriter() });
    assert.equal(rcMd, 0);
    assert.match(outMd.text(), /\| 2026-01-05 \| 3 \| 2 \| 2\.8 \| 1 \| 1\.4 \| 0 \| 0% \|/);
    assert.match(outMd.text(), /\| Window \| 6 \| 5\.5 \| 18 \| 2\.75 \| 9 \| 1 \| 16\.7% \|/);

    const outHandoff = makeWriter();
    const rcHandoff = main(["--repo", dir, "--snapshot", snapPath, "--json", "--unattended"], { ghRunner: failGh, stdout: outHandoff, stderr: makeWriter() });
    assert.equal(rcHandoff, 0);
    const env = JSON.parse(outHandoff.text());
    assert.equal(env.schema_version, "candidate-handoff/v1");
    assert.equal(env.status, "ok");
    assert.deepEqual(env.producer, {
      plugin: "work-items",
      skill: "measure-delivery",
      script: "skills/measure-delivery/scripts/pr-cycle-time.mjs",
    });
    assert.equal(env.gaps.length, 0);
    const ids = env.candidates.map((c) => c.id);
    assert.deepEqual(ids, [
      "pr-cycle-time:open-to-merged-median",
      "pr-cycle-time:open-to-merged-p90",
      "pr-cycle-time:ready-to-merge-p90",
    ]);
    for (const c of env.candidates) {
      assert.equal(c.rung, 2);
      assert.equal(c.confidence, "medium-high");
      assert.equal(c.human_gated, true);
      assert.deepEqual(c.locations, [{ path: "." }]);
      assert.equal(c.metrics.revert_prs, 1);
      assert.equal(c.metrics.revert_pr_rate, 0.1667);
      assert.match(c.evidence, /revert PRs/);
    }
    assert.equal(/author|committer|reviewer|login/i.test(`${outJson.text()}\n${outMd.text()}\n${outHandoff.text()}`), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("fetchSnapshot adaptively splits overflowing slices, respects CALL_BUDGET, and drops timeline near budget limit", () => {
  const since = Date.parse("2026-01-05T00:00:00Z") / 1000;
  const until = since + 7 * 86400;
  const allPrs = Array.from({ length: 1200 }, (_, i) => {
    const mergedSec = since + Math.floor((i * (7 * 86400 - 1)) / 1200);
    return {
      number: i + 1,
      title: i % 50 === 0 ? `revert: undo #${i}` : `feat: pr ${i + 1}`,
      createdAt: new Date((mergedSec - 3600) * 1000).toISOString(),
      mergedAt: new Date(mergedSec * 1000).toISOString(),
      timelineItems: { pageInfo: { hasPreviousPage: false }, nodes: [] },
    };
  });
  const queriesSeen = [];
  const snap = fetchSnapshot({
    repo: "example-org/example-repo",
    since,
    until,
    budget: 50,
    ghRunner: (args) => {
      const qArg = args.find((a) => a.startsWith("q=")).slice(2);
      const queryStr = args.find((a) => a.startsWith("query=")).slice(6);
      const afterArg = args.find((a) => a.startsWith("after="))?.slice(6) ?? null;
      queriesSeen.push({ qArg, hasTimeline: queryStr.includes("timelineItems"), afterArg });
      const [, fromIso, toIso] = /merged:([^.]+)\.\.(.+)$/.exec(qArg);
      const from = Date.parse(fromIso) / 1000;
      const to = Date.parse(toIso) / 1000;
      const inRange = allPrs.filter((p) => {
        const m = Date.parse(p.mergedAt) / 1000;
        return m >= from && m <= to;
      });
      const offset = afterArg ? Number(afterArg) : 0;
      const pageSize = 200;
      const nodes = inRange.slice(offset, offset + pageSize).map((p) => (queryStr.includes("timelineItems") ? p : { number: p.number, title: p.title, createdAt: p.createdAt, mergedAt: p.mergedAt }));
      return JSON.stringify({
        data: {
          search: {
            issueCount: inRange.length,
            pageInfo: { hasNextPage: offset + pageSize < inRange.length, endCursor: String(offset + pageSize) },
            nodes,
          },
        },
      });
    },
  });

  assert.equal(snap.truncated.length, 0);
  assert.equal(snap.prs.length, 1200);
  assert.ok(queriesSeen.length > 2, "must split the overflowing 7-day slice");
  const limited = createBudgetedGh({ budget: 1, ghRunner: () => "{}" });
  limited.ghCall(["api", "graphql"]);
  assert.throws(() => limited.ghCall(["api", "graphql"]), BudgetExhausted);

  const attendedBudget = fetchSnapshot({
    repo: "example-org/example-repo",
    since,
    until,
    budget: 2,
    ghRunner: () => JSON.stringify({ data: { search: { issueCount: 1500, pageInfo: { hasNextPage: false, endCursor: null }, nodes: [] } } }),
  });
  assert.ok(attendedBudget.gaps.some((g) => g.code === "call-budget-exhausted"));
  assert.ok(attendedBudget.gaps.some((g) => g.code === "ready-to-merge-budget-skipped"));

  const unattendedBudget = fetchSnapshot({
    repo: "example-org/example-repo",
    since,
    until,
    budget: 2,
    unattended: true,
    ghRunner: () => JSON.stringify({ data: { search: { issueCount: 1500, pageInfo: { hasNextPage: false, endCursor: null }, nodes: [] } } }),
  });
  assert.ok(unattendedBudget.gaps.some((g) => g.code === "call-budget-exhausted"));
  assert.ok(unattendedBudget.gaps.some((g) => g.code === "ready-to-merge-budget-skipped"));
});

test("attended BudgetExhausted returns partial PRs as a Markdown table with PARTIAL notice and exits 0", () => {
  const dir = mkdtempSync(join(tmpdir(), "prct-budget-"));
  try {
    let searchCalls = 0;
    const partialGh = (args) => {
      if (args[0] === "repo" && args[1] === "view") return JSON.stringify({ nameWithOwner: "example-org/example-repo" });
      searchCalls += 1;
      if (searchCalls === 1) {
        return JSON.stringify({
          data: {
            search: {
              issueCount: 2,
              pageInfo: { hasNextPage: false, endCursor: null },
              nodes: [
                {
                  number: 10,
                  title: "feat: first week",
                  createdAt: "2026-01-05T00:00:00Z",
                  mergedAt: "2026-01-05T04:00:00Z",
                  timelineItems: { pageInfo: { hasPreviousPage: false }, nodes: [] },
                },
                {
                  number: 11,
                  title: "feat: second",
                  createdAt: "2026-01-06T00:00:00Z",
                  mergedAt: "2026-01-06T06:00:00Z",
                  timelineItems: { pageInfo: { hasPreviousPage: false }, nodes: [] },
                },
              ],
            },
          },
        });
      }
      throw new Error("should not run after budget is exhausted");
    };
    const out = makeWriter();
    const err = makeWriter();
    const rc = main(["--repo", dir, "--since", "2026-01-05", "--until", "2026-01-18", "--format", "md"], {
      budget: 1,
      ghRunner: partialGh,
      stdout: out,
      stderr: err,
    });
    assert.equal(rc, 0);
    assert.match(out.text(), /PARTIAL \(call-budget-exhausted\):/);
    assert.match(out.text(), /\| 2026-01-05 \| 2 \| 5 \| 5\.8 \| 5 \| 5\.8 \| 0 \| 0% \|/);
    assert.match(out.text(), /\| Window \| 2 \| 5 \| 5\.8 \| 5 \| 5\.8 \| 0 \| 0% \|/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("RateLimited and missing forge access exit non-zero interactively and emit gap envelopes under --unattended --json", () => {
  const dir = mkdtempSync(join(tmpdir(), "prct-err-"));
  try {
    const rateLimitedGh = () => {
      throw new RateLimited("HTTP 429 secondary rate limit");
    };
    const missingForgeGh = () => {
      throw new Error("gh auth required");
    };

    assert.equal(main(["--repo", dir, "--since", "2026-01-05", "--until", "2026-01-18"], { ghRunner: rateLimitedGh, stdout: makeWriter(), stderr: makeWriter() }), 3);
    assert.equal(main(["--repo", dir, "--since", "2026-01-05", "--until", "2026-01-18"], { ghRunner: missingForgeGh, stdout: makeWriter(), stderr: makeWriter() }), 1);

    const outRl = makeWriter();
    assert.equal(main(["--repo", dir, "--since", "2026-01-05", "--until", "2026-01-18", "--unattended", "--json"], { ghRunner: rateLimitedGh, stdout: outRl, stderr: makeWriter() }), 0);
    const envRl = JSON.parse(outRl.text());
    assert.equal(envRl.schema_version, "candidate-handoff/v1");
    assert.equal(envRl.status, "gap");
    assert.deepEqual(envRl.candidates, []);
    assert.equal(envRl.gaps[0].code, "rate-limited");

    const outMf = makeWriter();
    assert.equal(main(["--repo", dir, "--since", "2026-01-05", "--until", "2026-01-18", "--unattended", "--handoff-json"], { ghRunner: missingForgeGh, stdout: outMf, stderr: makeWriter() }), 0);
    const envMf = JSON.parse(outMf.text());
    assert.equal(envMf.status, "gap");
    assert.equal(envMf.gaps[0].code, "forge-unavailable");

    const outPlain = makeWriter();
    assert.equal(main(["--repo", dir, "--since", "2026-01-05", "--until", "2026-01-18", "--unattended", "--format", "json"], { ghRunner: missingForgeGh, stdout: outPlain, stderr: makeWriter() }), 0);
    const plain = JSON.parse(outPlain.text());
    assert.equal(plain.gaps[0].code, "forge-unavailable");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("searchMergedSlices records truncation at minimum slice width and usage errors exit 2", () => {
  const truncated = [];
  searchMergedSlices({
    since: 1000,
    until: 1060,
    minSliceSeconds: 60,
    buildQuery: (a, b) => `merged:${a}..${b}`,
    fetchPage: () => ({ issueCount: 1200, pageInfo: { hasNextPage: false, endCursor: null }, nodes: [] }),
    onNode: () => {},
    onTruncated: (m) => truncated.push(m),
  });
  assert.equal(truncated.length, 1);

  const dir = mkdtempSync(join(tmpdir(), "prct-use-"));
  try {
    const checkUsage = (args) => assert.equal(main(args, { stdout: makeWriter(), stderr: makeWriter() }), 2, args.join(" "));
    checkUsage(["--unknown"]);
    checkUsage(["--repo", join(dir, "nope")]);
    checkUsage(["--repo", dir, "--bucket", "day"]);
    checkUsage(["--repo", dir, "--format", "csv"]);
    checkUsage(["--repo", dir, "--json", "--format", "md"]);
    checkUsage(["--repo", dir, "--since", "2026/01/05"]);
    checkUsage(["--repo", dir, "--since", "2026-02-31", "--until", "2026-04-01"]);
    checkUsage(["--repo", dir, "--since", "2026-02-01", "--until", "2026-01-01"]);
    checkUsage(["--repo", dir, "--json", "--handoff-json"]);
    checkUsage(["--repo", dir, "--unattended", "--unattended"]);
    checkUsage(["fetch", "--repo", dir]);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("both report scripts run through a symlinked path", () => {
  const dir = mkdtempSync(join(tmpdir(), "prct-link-"));
  try {
    const link = join(dir, "scripts");
    symlinkSync(import.meta.dirname, link, "junction");
    assert.match(execFileSync(process.execPath, [join(link, "pr-cycle-time.mjs"), "--help"], { encoding: "utf8" }), /pr-cycle-time/);
    assert.throws(() => execFileSync(process.execPath, [join(link, "merge-risk-failures.mjs"), "--unknown"], { stdio: "pipe" }), { status: 2 });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("buildHandoffEnvelope lowers confidence to medium-low when partial gaps exist", () => {
  const result = compute({ ...SNAPSHOT_FIXTURE, bucket: "week", truncated: ["slice hit cap"] });
  const env = buildHandoffEnvelope({ result, repo: "example-org/example-repo", elapsedMs: 42 });
  assert.equal(env.status, "partial");
  assert.equal(env.gaps[0].code, "search-cap-truncated");
  assert.ok(env.candidates.length > 0);
  for (const c of env.candidates) assert.equal(c.confidence, "medium-low");
});
