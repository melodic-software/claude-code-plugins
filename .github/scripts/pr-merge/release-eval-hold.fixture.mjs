import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after } from "node:test";

import { CANNOT_START_JOB, COMPARE_RUNS_LIST, LABEL, main, VERDICT_JOB } from "./release-eval-hold.mjs";

export const REPO = "melodic-software/claude-code-plugins";
export const PERSON = { login: "kyle-sexton", id: 153232337, type: "User" };
export const STRANGER = { login: "someone", id: 42, type: "User" };
export const APP = { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" };
export const HEAD = "b".repeat(40);
export const OLD = "c".repeat(40);
export const LABELED_AT = "2026-11-06T10:00:00Z";
export const HUMANS = new Set([PERSON.id]);

export const holdLine = (reason) => `<!-- pr-hold reason=${reason} -->`;
export const recordLine = (head) => `<!-- eval-pair verdict=no-loss validity=VALID head=${head} -->`;

let nextId = 100;
export const comment = (body, { user = PERSON, at = "2026-11-06T11:00:00Z", app = null } = {}) => ({
  id: nextId++,
  html_url: `https://github.com/${REPO}/pull/7#issuecomment-${nextId}`,
  user,
  author_association: user === PERSON ? "OWNER" : "NONE",
  performed_via_github_app: app,
  created_at: at,
  body,
});

export const SKILL_FILE = { filename: "plugins/alpha/skills/x/SKILL.md" };
export const pull = ({ labels = [LABEL], head = HEAD, body = "Closes #1", user = APP, changedFiles = 1 } = {}) => ({
  number: 7,
  user,
  state: "open",
  head: { sha: head },
  base: { repo: { default_branch: "main" } },
  body,
  changed_files: changedFiles,
  labels: labels.map((name) => ({ name })),
});

export const CAPTURED_LABEL_EVENT = JSON.parse(readFileSync(new URL("./fixtures/release-eval-hold-labeled-event.json", import.meta.url), "utf8"));
export const labeledBy = (actor, created_at = LABELED_AT) => ({
  ...CAPTURED_LABEL_EVENT,
  actor: actor === PERSON ? CAPTURED_LABEL_EVENT.actor : actor,
  performed_via_github_app: actor === APP ? { id: 1, slug: "lanes" } : CAPTURED_LABEL_EVENT.performed_via_github_app,
  created_at,
});

export const events = [labeledBy(PERSON)];
export const appEvents = [labeledBy(APP)];
export const holdComment = (at = "2026-11-06T10:01:00Z") => comment(`Held for eval.\n${holdLine("eval")}`, { at });
export const recordComment = (head = HEAD, options = {}) => comment(`Paired eval: no loss.\n\n${recordLine(head)}\n`, options);

export const TRUSTED_DIR = mkdtempSync(join(tmpdir(), "release-eval-hold-"));
after(() => rmSync(TRUSTED_DIR, { recursive: true, force: true }));
export const TRUSTED = join(TRUSTED_DIR, "trusted-actors.json");
writeFileSync(
  TRUSTED,
  JSON.stringify({
    version: 1,
    actors: [
      { id: PERSON.id, login: PERSON.login, kind: "human" },
      { id: APP.id, login: APP.login, kind: "bot" },
    ],
  }),
);

let outputs = 0;
export const outputFile = () => {
  const path = join(TRUSTED_DIR, `output-${outputs++}`);
  writeFileSync(path, "");
  return path;
};

export const TIP = "9".repeat(40);
export const RAN = { total_count: 2, jobs: [
  { name: "Compare Prepare", status: "completed", conclusion: "success" },
  { name: "Compare Record", status: "completed", conclusion: "success" },
] };
export function fakeGitHub(pulls, { failDelete = [], open = [], labeled = Object.keys(pulls), runs = {}, jobs = {}, compareStatus = "ahead", tip = TIP, listed = [], timeline = events } = {}) {
  const calls = [];
  const github = async (method, path, body) => {
    calls.push({ method, path, body });
    if (method === "GET" && path.startsWith(`/repos/${REPO}${COMPARE_RUNS_LIST}&page=`)) {
      if (listed === null) throw new Error("HTTP 502");
      const page = Number(path.slice(`/repos/${REPO}${COMPARE_RUNS_LIST}&page=`.length));
      return { total_count: listed.length, workflow_runs: listed.slice((page - 1) * 100, page * 100) };
    }
    const jobsPath = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)\/jobs\?/.exec(path);
    if (method === "GET" && jobsPath) {
      if (!(jobsPath[1] in runs) && !(listed ?? []).some((run) => String(run.id) === jobsPath[1])) throw new Error("HTTP 404");
      return jobs[jobsPath[1]] ?? RAN;
    }
    if (method === "GET" && path === `/repos/${REPO}/git/ref/heads/main`) {
      if (tip === null) throw new Error("HTTP 404");
      return { ref: "refs/heads/main", object: { sha: tip } };
    }
    if (method === "GET" && new RegExp(`^/repos/[^/]+/[^/]+/compare/[0-9a-f]{40}\\.\\.\\.${TIP}$`).test(path)) {
      return { status: compareStatus };
    }
    const runPath = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)$/.exec(path);
    if (method === "GET" && runPath) {
      if (!(runPath[1] in runs)) throw new Error("HTTP 404");
      return runs[runPath[1]];
    }
    if (method === "POST" && path === "/graphql") {
      return { data: { repository: { pullRequests: { pageInfo: { hasNextPage: false, endCursor: null }, nodes: open } } } };
    }
    if (method === "DELETE" && failDelete.some((n) => path.includes(`/issues/${n}/labels/`))) {
      throw new Error("HTTP 502");
    }
    const page = /[?&]page=([0-9]+)/.exec(path);
    if (page && page[1] !== "1") {
      return [];
    }
    if (method === "GET" && path.startsWith(`/repos/${REPO}/issues?state=open&labels=${LABEL}`)) {
      return labeled.map((n) => ({ number: Number(n), pull_request: {}, labels: [{ name: LABEL }] }));
    }
    const match = /^\/repos\/[^/]+\/[^/]+\/(pulls|issues)\/([0-9]+)(\/[a-z]+)?/.exec(path);
    const entry = pulls[match?.[2]];
    if (method === "GET" && match[1] === "pulls" && !match[3]) return entry.pull;
    if (method === "GET" && match[1] === "pulls" && match[3] === "/files") {
      if (entry.files === null) throw new Error("HTTP 502");
      return entry.files ?? [SKILL_FILE];
    }
    if (method === "GET" && match[3] === "/comments") return entry.comments;
    if (method === "GET" && match[3] === "/events") return timeline;
    if (method === "GET" && match[3] === "/reviews") return [];
    if (method === "POST" || method === "DELETE") return null;
    throw new Error(`unexpected ${method} ${path}`);
  };
  return { github, calls };
}

export const isWrite = (call) => call.method !== "GET" && call.path !== "/graphql";

export const WORKFLOW = { login: "github-actions[bot]", id: 41898282, type: "Bot" };
export const RUN_ID = "44900000001";
export const compareRun = (overrides = {}) => ({
  id: Number(RUN_ID),
  path: ".github/workflows/pr-run-plugin-evals.yml",
  event: "workflow_dispatch",
  head_branch: "main",
  status: "completed",
  conclusion: "success",
  run_attempt: 1,
  head_sha: "e".repeat(40),
  display_title: `eval-compare pr=7 head=${HEAD}`,
  repository: { full_name: REPO },
  head_repository: { full_name: REPO },
  ...overrides,
});
export const ciRecord = (head = HEAD, { id = RUN_ID, user = WORKFLOW } = {}) =>
  comment(`Compare eval: PASS.\n\n${recordLine(head)}\n<!-- eval-pair-run id=${id} -->\n`, { user, app: { id: 15368, slug: "github-actions" } });

export const quietMain = async (github) => {
  const log = console.log;
  const lines = [];
  console.log = (line) => lines.push(line);
  try {
    const code = await main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: outputFile() }, github, now: () => Date.parse("2026-11-06T11:30:00Z") });
    return { code, lines };
  } finally {
    console.log = log;
  }
};

export const quiet = async (fn) => {
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(line);
  try {
    return { code: await fn(), lines };
  } finally {
    console.log = log;
  }
};

export const CANNOT_RUN_ID = "44900000002";
export const CAPTURED_JOBS = JSON.parse(readFileSync(new URL("./fixtures/release-eval-hold-compare-jobs.json", import.meta.url), "utf8"));
export const withJob = (answer, job) => ({ ...answer, total_count: answer.total_count + 1, jobs: [...answer.jobs, job] });
export const cannotStartJob = (cause, overrides = {}) => {
  const prepare = CAPTURED_JOBS.jobs.find((job) => job.name === "Compare Prepare");
  return { ...prepare, id: prepare.id + 1, name: `${CANNOT_START_JOB}: ${cause}`, conclusion: "success", ...overrides };
};
export const cannotStartJobs = (cause = "compare-refused", overrides = {}) =>
  withJob(
    { ...CAPTURED_JOBS, jobs: CAPTURED_JOBS.jobs.map((job) => (job.name === "Compare Prepare" ? { ...job, conclusion: "success" } : job)) },
    cannotStartJob(cause, overrides),
  );
export const recordedToo = (answer) => ({ ...answer, jobs: answer.jobs.map((job) => (job.name === "Compare Record" ? { ...job, conclusion: "success" } : job)) });
export const listedRun = (overrides = {}) =>
  compareRun({
    id: Number(CANNOT_RUN_ID),
    html_url: `https://github.com/${REPO}/actions/runs/${CANNOT_RUN_ID}`,
    created_at: "2026-11-06T10:30:00Z",
    display_title: `eval-compare pr=7 head=${HEAD} target=plugins/alpha`,
    ...overrides,
  });

export const LOSS_RUN_ID = 44900000003;
export const lossJobs = () => ({
  ...CAPTURED_JOBS,
  jobs: CAPTURED_JOBS.jobs.map((job) =>
    job.name === "Compare Prepare" ? { ...job, conclusion: "success" } : job.name === VERDICT_JOB ? { ...job, conclusion: "failure" } : job,
  ),
});
export const lossRun = (overrides = {}) => listedRun({ id: LOSS_RUN_ID, created_at: "2026-11-06T10:20:00Z", conclusion: "failure", ...overrides });
