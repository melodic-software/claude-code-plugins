import { mkdirSync, readFileSync } from "node:fs";

import { LANE_WORKFLOWS } from "./pull.mjs";
import { iso, MARKER, NOW, REPO_ID, sinkDir } from "./pull-fixtures.mjs";
import { writeRows } from "./store.mjs";

export const DAYS = 86400_000;
export const stamp = (ms) => new Date(ms).toISOString();

export const annotation = (record) => ({
  annotation_level: "notice",
  message: `Lane stopped. lane-outcome ${JSON.stringify(record)} Last SDK result: ${MARKER}`,
});
export const laneRecord = (fields) => ({
  v: 1,
  lane: "upstream-apply-changelog",
  outcome: "failure",
  class: "max-turns",
  credential: { secret: "CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" },
  ...fields,
});
export const laneRun = (
  id,
  {
    attempt = 1,
    fork = false,
    path: workflowPath = ".github/workflows/upstream-apply-changelog.yml",
    created = NOW - 3600_000,
    conclusion = "success",
  } = {},
) => ({
  id,
  run_attempt: attempt,
  name: "upstream-apply-changelog",
  path: workflowPath,
  conclusion,
  repository: { id: REPO_ID },
  head_repository: { id: fork ? 1 : REPO_ID },
  created_at: iso(created),
});
export const laneJob = (
  id,
  {
    attempt = 1,
    conclusion = "failure",
    name = "apply-changelog",
    steps = [{ name: "Record the leg", conclusion: "success" }],
  } = {},
) => ({ id, run_attempt: attempt, name, conclusion, completed_at: iso(NOW - 3600_000), steps });
export const caughtUp = (except) => ({
  last_success_at: iso(NOW - 3600_000),
  resume_cutoff_at: iso(NOW - 30 * DAYS),
  cursors: Object.fromEntries(
    LANE_WORKFLOWS.filter((w) => w !== except).map((w) => [w, iso(NOW - 6 * 3600_000)]),
  ),
});

export const metricsRow = (
  artifactId,
  runId,
  jobId,
  { attempt = 1, created = NOW - 3600_000 } = {},
) => ({
  artifact_id: artifactId,
  run_id: runId,
  run_attempt: attempt,
  job_id: jobId,
  created_at: iso(created),
  date: "2026-11-02",
  transcript: null,
});

export function sinkWithRows(rows) {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  writeRows(sink, rows);
  return sink;
}

export function listedPage(runs, created, page, perPage = 100) {
  const [from, to] = decodeURIComponent(created).split("..").map(Date.parse);
  const matched = runs
    .filter((r) => Date.parse(r.created_at) >= from && Date.parse(r.created_at) <= to)
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));
  if (page * perPage > 1000) return { total_count: 0, workflow_runs: [] };
  return {
    total_count: matched.length,
    workflow_runs: matched.slice((page - 1) * perPage, page * perPage),
  };
}

function pageOneOnly(map, id, page) {
  return page === "1" ? (map[id] ?? []) : [];
}

function outcomeGhResponse(url, { runs, artifacts, artifactBytes, jobs, annotations, failing }) {
  let m =
    /actions\/workflows\/([^/]+)\/runs\?created=([^&]+)&status=completed&per_page=100&page=(\d+)$/.exec(
      url,
    );
  if (m) return Buffer.from(JSON.stringify(listedPage(runs[m[1]] ?? [], m[2], Number(m[3]))));
  if (failing.some((id) => url.includes(`runs/${id}/`) || url.includes(`artifacts/${id}/`))) {
    throw Object.assign(new Error("HTTP 502"), { status: 1 });
  }
  m = /actions\/runs\/(\d+)\/artifacts\?per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify({ artifacts: pageOneOnly(artifacts, m[1], m[2]) }));
  m = /actions\/artifacts\/(\d+)\/zip$/.exec(url);
  if (m) {
    const payload = artifactBytes[m[1]];
    if (payload === undefined) throw Object.assign(new Error("HTTP 404"), { status: 1 });
    return payload;
  }
  m = /actions\/runs\/(\d+)\/jobs\?filter=all&per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify({ jobs: pageOneOnly(jobs, m[1], m[2]) }));
  m = /check-runs\/(\d+)\/annotations\?per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify(pageOneOnly(annotations, m[1], m[2])));
  throw Object.assign(new Error(`unexpected gh call: ${url}`), { status: 9 });
}

export function outcomeDeps({
  runs = {},
  artifacts = {},
  artifactBytes = {},
  jobs = {},
  annotations = {},
  failing = [],
} = {}) {
  const calls = [];
  return {
    calls,
    now: () => NOW,
    sleep: () => {},
    gh(args) {
      calls.push(args[1]);
      return outcomeGhResponse(args[1], {
        runs,
        artifacts,
        artifactBytes,
        jobs,
        annotations,
        failing,
      });
    },
    unzip(args) {
      const entries = JSON.parse(readFileSync(args[1], "utf8"));
      if (args[0] === "-Z1") return Buffer.from(`${Object.keys(entries).join("\n")}\n`);
      if (args[0] === "-p") return Buffer.from(entries[args[2]]);
      throw new Error(`unexpected unzip args: ${args.join(" ")}`);
    },
  };
}
