// test-scope: .github/capabilities/package.json .github/capabilities/demotion-revert/run-revert-filer.ts .github/scripts/post-merge-demotion-alert/revert.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import { shouldReportRedMain } from "../../capabilities/demotion-revert/run-revert-filer.ts";
import {
  ALLOWED_WORKFLOW_EVENTS,
  evaluateDemotionTrigger,
  RED_CONCLUSIONS,
} from "./resolve-trigger.mjs";
import { resolveRevertEscalation } from "./revert.mjs";

const text = readFileSync(
  new URL("../../workflows/file-demotion-issues.yml", import.meta.url),
  "utf8",
);
const filer = readFileSync(new URL("./file-demotion-issue.sh", import.meta.url), "utf8");
const closerScript = readFileSync(new URL("./close-cleared-records.sh", import.meta.url), "utf8");
const revertFilerScript = readFileSync(
  new URL("../../capabilities/demotion-revert/run-revert-filer.ts", import.meta.url),
  "utf8",
);
const job = text.slice(
  text.indexOf("\n  report-red-main:\n"),
  text.indexOf("\n  push-red-main-revert:\n"),
);
const alert = text.slice(
  text.indexOf("\n  file-demotion-issue:\n"),
  text.indexOf("\n  report-red-main:\n"),
);
const RED_RUN = {
  name: "PR Require Checks",
  event: "schedule",
  conclusion: "failure",
  branch: "main",
  repo: "o/r",
  repository: "o/r",
  recovered: "false",
  excused: "false",
  senderId: "1",
  appSenderId: "9",
};

const permsOf = (block) => {
  const raw = /\n {4}permissions:\n((?: {6}[a-z-]+: [a-z]+.*\n)+)/.exec(block)[1];
  return Object.fromEntries([...raw.matchAll(/ {6}([a-z-]+): ([a-z]+)/g)].map((m) => [m[1], m[2]]));
};

test("the report job runs only after the alert, for a failed full run on main", () => {
  assert.match(job, /\n {4}needs: \[file-demotion-issue\]\n/);
  assert.match(job, /needs\.file-demotion-issue\.outputs\.should-report-red-main == 'true'/);
  const alertJob = text.slice(
    text.indexOf("\n  file-demotion-issue:\n"),
    text.indexOf("\n  label-paths:\n"),
  );
  const gateStep = alertJob.slice(alertJob.indexOf("- name: Evaluate red-main report eligibility"));
  assert.match(
    gateStep,
    /\n {8}if: \$\{\{ !cancelled\(\) && steps\.run\.outcome == 'success' \}\}\n/,
  );
  for (const binding of [
    'RUN_WORKFLOW: "${{ steps.run.outputs.name }}"',
    'RUN_EVENT: "${{ steps.run.outputs.event }}"',
    'RUN_CONCLUSION: "${{ steps.run.outputs.conclusion }}"',
    'RUN_BRANCH: "${{ steps.run.outputs.branch }}"',
    'RUN_REPO: "${{ steps.run.outputs.repo }}"',
    'RECOVERED: "${{ steps.file.outputs.recovered }}"',
    'EXCUSED: "${{ steps.file.outputs.excused }}"',
    'SENDER_ID: "${{ github.event.sender.id }}"',
    'APP_SENDER_ID: "${{ vars.AUTOMATION_LANES_APP_SENDER_ID }}"',
  ]) {
    assert.ok(gateStep.includes(binding), `missing binding: ${binding}`);
  }
  assert.equal(shouldReportRedMain(RED_RUN), true);
  assert.equal(shouldReportRedMain({ ...RED_RUN, event: "workflow_dispatch" }), true);
  assert.equal(shouldReportRedMain({ ...RED_RUN, event: "push" }), false);
  assert.equal(shouldReportRedMain({ ...RED_RUN, conclusion: "success" }), false);
  assert.equal(shouldReportRedMain({ ...RED_RUN, branch: "feature" }), false);
  assert.equal(shouldReportRedMain({ ...RED_RUN, repo: "fork/r" }), false);
});

test("the report reads the run from the file-demotion-issue job's outputs, never the event, so a dispatch reaches it", () => {
  assert.doesNotMatch(job, /github\.event\.workflow_run/);
  for (const [env, output] of [
    ["RUN_ID", "id"],
    ["RUN_SHA", "sha"],
    ["RUN_URL", "url"],
    ["RUN_WORKFLOW_ID", "workflow-id"],
    ["RUN_CREATED", "created"],
  ]) {
    assert.match(
      job,
      new RegExp(
        `\\n {10}${env}: \\$\\{\\{ needs\\.file-demotion-issue\\.outputs\\.${output} \\}\\}\\n`,
      ),
    );
  }
  for (const output of [
    "name",
    "event",
    "conclusion",
    "branch",
    "repo",
    "sha",
    "url",
    "id",
    "workflow-id",
    "created",
  ]) {
    assert.match(
      alert,
      new RegExp(`\\n {6}${output}: \\$\\{\\{ steps\\.run\\.outputs\\.${output} \\}\\}\\n`),
    );
  }
});

test("no report runs when the judge excused the run", () => {
  assert.equal(shouldReportRedMain({ ...RED_RUN, excused: "true" }), false);
  assert.match(alert, /\n {6}excused: \$\{\{ steps\.file\.outputs\.excused \}\}\n/);
});

test("no report runs when the alert found main already recovered", () => {
  assert.equal(shouldReportRedMain({ ...RED_RUN, recovered: "true" }), false);
  assert.match(alert, /\n {6}recovered: \$\{\{ steps\.file\.outputs\.recovered \}\}\n/);
  assert.match(alert, /\n {8}id: file\n/);
});

test("an event the lanes App sent is skipped", () => {
  assert.equal(shouldReportRedMain({ ...RED_RUN, senderId: "9" }), false);
});

test("the token writes issues and nothing else, and the job mints no token", () => {
  assert.deepEqual(permsOf(job), {
    actions: "read",
    checks: "read",
    contents: "read",
    issues: "write",
    "pull-requests": "read",
  });
  assert.doesNotMatch(
    job,
    /id-token|request-lane-token|create-github-app-token|secrets\.|claude-code-action/,
  );
});

test("the kill switch is checked before the report reads anything", () => {
  const kill = job.indexOf("check-kill-switch");
  const work = job.indexOf("node .base/.github/scripts/post-merge-demotion-alert/report.mjs");
  assert.ok(kill > 0 && work > kill);
  assert.match(job, /"value":\{0\}[\s\S]*toJSON\(vars\.AUTOMATION_LANES_ENABLED\)/);
  for (const step of job.split("\n      - name: ").filter((s) => /^Report the culprit/.test(s))) {
    assert.match(step, /\n {8}if: steps\.kill\.outputs\.proceed == 'true'\n/);
  }
});

test("main's tip is checked out without credentials, and every action ref follows the pin rule", () => {
  assert.match(job, /\n {10}branch: main\n/);
  assert.match(job, /ref: \$\{\{ steps\.tip\.outputs\.sha \}\}\n/);
  assert.match(job, /persist-credentials: false\n/);
  for (const [, ref] of job.matchAll(/uses: ([^\s]+)/g)) {
    if (ref.startsWith("./") || ref.startsWith("$/")) continue;
    assert.match(
      ref,
      /^(?:melodic-software\/\S+@main|(?:actions|github|dependabot|microsoft|azure|Azure|anthropics|openai)\/\S+@(?:v\d+(?:\.\d+){0,2}|[0-9a-f]{40})|(?!(?:melodic-software|actions|github|dependabot|microsoft|azure|Azure|anthropics|openai)\/)\S+@[0-9a-f]{40})$/,
      ref,
    );
  }
});

test("the run step takes every event field through env", () => {
  const runs = [...job.matchAll(/\n {8}run: (.*)/g)].map((match) => match[1]);
  assert.ok(
    runs.includes("node .base/.github/scripts/post-merge-demotion-alert/report.mjs"),
    runs.join("\n"),
  );
  for (const run of runs) {
    assert.doesNotMatch(run, /\$\{\{/);
  }
});

test("the alert's group keys on signal and head SHA, the same for a dispatch and a workflow_run event", () => {
  const block = /\n {4}concurrency:\n {6}group: (.*)\n {6}cancel-in-progress: false\n/.exec(alert);
  assert.ok(block, "a job-level concurrency block that cancels nothing");
  assert.doesNotMatch(block[1], /workflow_run\.id|run-id/);
  const group = (ctx) =>
    block[1].replace(/\$\{\{ (.*?) \}\}/g, (_, expr) => {
      for (const alt of expr.split(" || ")) {
        const value = /^'(.*)'$/.exec(alt)?.[1] ?? ctx[alt];
        if (value) return value;
      }
      return "";
    });
  const sha = "0123456789abcdef0123456789abcdef01234567";
  const sighting = group({
    "github.event.workflow_run.name": "PR Require Checks",
    "github.event.workflow_run.event": "workflow_dispatch",
    "github.event.workflow_run.head_sha": sha,
  });
  assert.equal(sighting, `post-merge-demotion-alert-PR Require Checks-workflow_dispatch-${sha}`);
  assert.equal(group({ "inputs['head-sha']": sha }), sighting);
});

test("reports run one at a time across the repository, so two cannot both read the log before writing", () => {
  assert.match(
    job,
    /\n {4}concurrency:\n {6}group: red-main-report\n {6}cancel-in-progress: false\n/,
  );
});

test("the alert's job if admits exactly the workflow_run events the file step acts on", () => {
  const folded = /\n {4}if: >-\n((?: {6}.*\n)+)/.exec(alert);
  assert.ok(folded, "the file-demotion-issue job has a folded if:");
  const expr = folded[1]
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .join(" ")
    .replace(/^\$\{\{\s*/, "")
    .replace(/\s*\}\}$/, "");
  const js = expr
    .replace(/\bneeds\.resolve-trigger\.outputs\.([a-z-]+)/g, 'ctx.rt.outputs["$1"]')
    .replace(/\bneeds\.verify-trigger\./g, "ctx.vt.")
    .replace(/\binputs\.([a-z-]+)/g, 'ctx.inputs?.["$1"]')
    .replace(/github\.event\.workflow_run\./g, "ctx.wr.")
    .replace(/github\./g, "ctx.")
    .replace(/([!=])=/g, "$1==");
  const evalAdmits = new Function("ctx", "cancelled", `return (${js});`);
  const admits = (ctx) => {
    const rtOutputs = evaluateDemotionTrigger({
      eventName: ctx.event_name,
      ref: ctx.ref ?? "refs/heads/main",
      repository: ctx.repository,
      closeCleared: ctx.inputs?.["close-cleared"] ?? "",
      workflowRun: ctx.wr,
    });
    return evalAdmits({ ...ctx, rt: { outputs: rtOutputs } }, () => false);
  };

  const step = alert.slice(
    alert.indexOf("\n      - name: File or comment on the demotion issue\n"),
  );
  assert.match(
    step,
    /^\n {6}- name: [^\n]*\n(?: {8}[^\n]*\n)*? {8}run: bash \.base\/\.github\/scripts\/post-merge-demotion-alert\/file-demotion-issue\.sh\n/,
  );
  const body = /\nset -e\n([\s\S]*?)\nnewly=''\n/.exec(filer);
  assert.ok(body, "the file step's early exits end at newly=''");
  const script = body[1];

  const stepLabels = [...script.matchAll(/^\s+"?([\w|: -]+)"?\)/gm)].flatMap((m) =>
    m[1].split("|").map((s) => s.trim()),
  );
  const pairs = new Set([
    ...ALLOWED_WORKFLOW_EVENTS,
    ...stepLabels.filter((label) => label.includes(":")),
    "PR Require Checks:pull_request",
    "PR Require Checks:merge_group",
    "Post Merge Detect Silent Revert:schedule",
    "other:push",
  ]);
  const conclusions = new Set([
    ...RED_CONCLUSIONS,
    ...stepLabels.filter((label) => /^[a-z_]+$/.test(label)),
    "success",
    "neutral",
    "skipped",
    "stale",
  ]);
  const places = [
    ["main", "o/r"],
    ["feature", "o/r"],
    ["main", "fork/r"],
  ];
  const cases = [];
  for (const pair of pairs) {
    const [name, event] = pair.split(":");
    for (const conclusion of conclusions) {
      for (const attempt of [1, 2, 3]) {
        for (const [branch, repo] of places) {
          cases.push({ name, event, conclusion, attempt, branch, repo });
        }
      }
    }
  }
  const driver = [
    `step() {\n${script}\n}`,
    "while IFS=$'\\t' read -r RUN_WORKFLOW RUN_EVENT RUN_CONCLUSION RUN_ATTEMPT RUN_BRANCH RUN_REPO; do",
    "  export RUN_WORKFLOW RUN_EVENT RUN_CONCLUSION RUN_ATTEMPT RUN_BRANCH RUN_REPO",
    "  ( step >/dev/null 2>&1; exit 42 )",
    "  case $? in 42) echo acts ;; 0) echo exits ;; *) echo error ;; esac",
    "done",
  ].join("\n");
  const input = `${cases.map((c) => [c.name, c.event, c.conclusion, c.attempt, c.branch, c.repo].join("\t")).join("\n")}\n`;
  const home = mkdtempSync(path.join(tmpdir(), "demotion-alert-gh-"));
  writeFileSync(
    path.join(home, "gh"),
    "#!/bin/sh\necho 'To get started with GitHub CLI, please run:  gh auth login' >&2\nexit 4\n",
  );
  chmodSync(path.join(home, "gh"), 0o755);
  let out;
  try {
    out = spawnSync("bash", ["-c", driver], {
      input,
      encoding: "utf8",
      env: {
        PATH: `${home}${path.delimiter}${process.env.PATH}`,
        HOME: home,
        EVENT_NAME: "workflow_run",
        GITHUB_REPOSITORY: "o/r",
        RUN_SHA: "0123456789abcdef0123456789abcdef01234567",
      },
    });
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
  assert.equal(out.status, 0, out.stderr);
  const acted = out.stdout.trim().split("\n");
  assert.equal(acted.length, cases.length);
  assert.ok(!acted.includes("error"), "every case is well formed for the step");
  const mismatches = cases.filter((c, i) => {
    const trustedPair =
      (c.name === "Post Merge Detect Silent Revert" && c.event === "push") ||
      (c.name === "PR Require Checks" &&
        (c.event === "schedule" || c.event === "workflow_dispatch"));
    const ctx = {
      event_name: "workflow_run",
      repository: "o/r",
      vt: trustedPair
        ? { result: "success", outputs: { proceed: "true", reason: "ok" } }
        : { result: "skipped", outputs: {} },
      wr: {
        name: c.name,
        event: c.event,
        conclusion: c.conclusion,
        run_attempt: c.attempt,
        head_branch: c.branch,
        head_repository: { full_name: c.repo },
      },
    };
    return admits(ctx) !== (acted[i] === "acts");
  });
  assert.deepEqual(
    mismatches,
    [],
    "the job if and the file step disagree on these workflow_run events",
  );
  assert.ok(acted.includes("acts") && acted.includes("exits"), "the cases cover both outcomes");
  for (const wr of [
    {
      name: "Post Merge Detect Silent Revert",
      event: "push",
      conclusion: "failure",
      run_attempt: 1,
      head_branch: "main",
      head_repository: { full_name: "o/r" },
    },
    {
      name: "PR Require Checks",
      event: "schedule",
      conclusion: "failure",
      run_attempt: 1,
      head_branch: "main",
      head_repository: { full_name: "o/r" },
    },
  ]) {
    assert.equal(
      admits({
        event_name: "workflow_run",
        repository: "o/r",
        vt: { result: "skipped", outputs: {} },
        wr,
      }),
      false,
      `a skipped verify-trigger never admits ${wr.name}`,
    );
  }
  const dispatch = (
    inputs,
    vt = { result: "success", outputs: { proceed: "true", reason: "ok" } },
    ref = "refs/heads/main",
  ) => admits({ event_name: "workflow_dispatch", ref, repository: "o/r", vt, wr: {}, inputs });
  assert.equal(
    dispatch({ "run-id": "41", "head-sha": "0".repeat(40), "close-cleared": "" }),
    true,
    "a red-run dispatch runs",
  );
  assert.equal(
    dispatch({ "run-id": "41", "head-sha": "0".repeat(40) }),
    true,
    "a red-run dispatch without the input runs",
  );
  assert.equal(
    dispatch(
      { "run-id": "41", "head-sha": "0".repeat(40) },
      { result: "success", outputs: { proceed: "false", reason: "automation-lanes-disabled" } },
    ),
    true,
    "a red-run dispatch still files when lanes switch is off",
  );
  assert.equal(
    dispatch({ "run-id": "41", "head-sha": "0".repeat(40) }, { result: "skipped", outputs: {} }),
    false,
    "a skipped verify-trigger never admits workflow_dispatch",
  );
  assert.equal(
    dispatch({ "run-id": "41", "head-sha": "0".repeat(40) }, undefined, "refs/heads/feature"),
    false,
    "an off-main dispatch is stopped",
  );
  assert.equal(
    dispatch(
      { "run-id": "41", "head-sha": "0".repeat(40) },
      { result: "success", outputs: { proceed: "false", reason: "untrusted-actor" } },
    ),
    false,
    "an untrusted dispatch is stopped by verify-trigger",
  );
  assert.equal(
    dispatch({ "close-cleared": "true" }),
    false,
    "a close-cleared dispatch files nothing",
  );
  const rtBlock = text.slice(
    text.indexOf("\n  resolve-trigger:\n"),
    text.indexOf("\n  verify-trigger:\n"),
  );
  assert.match(
    rtBlock,
    /failure,timed_out,startup_failure,cancelled/,
    "resolve-trigger gates workflow_run on failure conclusions before booting a VM",
  );
  for (const key of [
    "TRUST_LANES_DISABLED",
    "CURRENT_RUN_ID",
    "CURRENT_RUN_ATTEMPT",
    "RUN_PATH",
    "TRUSTED_ACTORS_PATH",
  ]) {
    assert.match(
      alert,
      new RegExp(`(?:\\n {10}|, )${key}: "?\\$\\{\\{ `),
      `Read the failed run receives ${key}`,
    );
  }
  assert.match(
    alert,
    /(?:\n {10}|, )TRUST_LANES_DISABLED: "?\$\{\{ needs\.verify-trigger\.outputs\.proceed != 'true' && needs\.verify-trigger\.outputs\.reason == 'automation-lanes-disabled' \}\}"?/,
    "TRUST_LANES_DISABLED binds to verify-trigger outputs rather than live vars.*",
  );
});

test("label-paths can label pull requests and runs no model", () => {
  const labeler = text.slice(text.indexOf("\n  label-paths:\n"));
  assert.deepEqual(permsOf(labeler), {
    contents: "read",
    issues: "write",
    "pull-requests": "write",
  });
  const next = labeler.slice(1).search(/\n  [a-z][a-z-]*:\n/);
  const steps = next < 0 ? labeler : labeler.slice(0, next + 1);
  assert.doesNotMatch(
    steps,
    /claude-code-action|request-lane-token|create-github-app-token|secrets\./,
  );
});

test("close-cleared runs on the 4-hour schedule on main and on a close dispatch, with a narrow token", () => {
  assert.match(text, /\n {2}schedule:\n {4}- cron: '13 \*\/4 \* \* \*'\n/);
  const closer = text.slice(text.indexOf("\n  close-cleared:\n"));
  const folded = /\n {4}if: >-\n((?: {6}.*\n)+)/.exec(closer);
  assert.ok(folded, "close-cleared has a folded if:");
  const js = folded[1]
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .join(" ")
    .replace(/^\$\{\{\s*/, "")
    .replace(/\s*\}\}$/, "")
    .replace(/\bneeds\.resolve-trigger\.outputs\.([a-z-]+)/g, 'ctx.rt.outputs["$1"]')
    .replace(/\bneeds\.verify-trigger\.outputs\.([a-z-]+)/g, 'ctx.vt.outputs["$1"]')
    .replace(/\bneeds\.verify-trigger\./g, "ctx.vt.")
    .replace(/\binputs\.([a-z-]+)/g, 'ctx.inputs?.["$1"]')
    .replace(/github\.event\.workflow_run\./g, "ctx.wr.")
    .replace(/github\./g, "ctx.")
    .replace(/([!=])=/g, "$1==");
  const evalAdmits = new Function("ctx", "cancelled", `return (${js});`);
  const admits = (ctxArg) => {
    const rtOutputs = evaluateDemotionTrigger({
      eventName: ctxArg.event_name,
      ref: ctxArg.ref ?? "refs/heads/main",
      repository: ctxArg.repository,
      closeCleared: ctxArg.inputs?.["close-cleared"] ?? "",
      workflowRun: ctxArg.wr,
    });
    return evalAdmits({ ...ctxArg, rt: { outputs: rtOutputs } }, () => false);
  };
  const base = {
    name: "PR Require Checks",
    event: "schedule",
    conclusion: "success",
    run_attempt: 1,
    head_branch: "main",
    head_repository: { full_name: "o/r" },
  };
  const ctx = (
    wr,
    event_name = "workflow_run",
    inputs,
    vt = {
      result: "success",
      outputs: { proceed: "true", reason: "ok", "trigger-trusted": "true" },
    },
    ref = "refs/heads/main",
  ) => ({ event_name, ref, repository: "o/r", vt, wr: { ...base, ...wr }, inputs });
  assert.equal(
    admits(ctx({}, "schedule", undefined, { result: "skipped", outputs: {} })),
    true,
    "4-hour schedule on main runs close-cleared",
  );
  assert.equal(
    admits(
      ctx({}, "schedule", undefined, { result: "skipped", outputs: {} }, "refs/heads/feature"),
    ),
    false,
    "schedule off main does not run close-cleared",
  );
  assert.equal(admits(ctx({})), false, "green workflow_run no longer wakes close-cleared");
  assert.equal(
    admits(ctx({ name: "Post Merge Detect Silent Revert" })),
    false,
    "green silent-revert push does not wake close-cleared",
  );
  const greenDispatchVt = {
    result: "success",
    outputs: { proceed: "true", reason: "ok", "trigger-trusted": "true" },
  };
  const lanesDisabledDispatchVt = {
    result: "success",
    outputs: { proceed: "false", reason: "automation-lanes-disabled", "trigger-trusted": "true" },
  };
  assert.equal(
    admits(ctx({}, "workflow_dispatch", { "run-id": "41", "close-cleared": "" }, greenDispatchVt)),
    false,
    "a red-run dispatch does not run it",
  );
  assert.equal(
    admits(ctx({}, "workflow_dispatch", { "close-cleared": "false" }, greenDispatchVt)),
    false,
    "only 'true' runs it",
  );
  assert.equal(
    admits(ctx({}, "workflow_dispatch", { "close-cleared": "true" }, greenDispatchVt)),
    true,
    "a close-cleared dispatch runs it",
  );
  assert.equal(
    admits(ctx({}, "workflow_dispatch", { "close-cleared": "true" }, lanesDisabledDispatchVt)),
    true,
    "a trusted close-cleared dispatch runs even when lanes are disabled",
  );
  assert.equal(
    admits(
      ctx(
        {},
        "workflow_dispatch",
        { "close-cleared": "true" },
        greenDispatchVt,
        "refs/heads/feature",
      ),
    ),
    false,
    "an off-main close-cleared dispatch is stopped",
  );
  assert.equal(
    admits(
      ctx(
        {},
        "workflow_dispatch",
        { "close-cleared": "true" },
        {
          result: "success",
          outputs: { proceed: "false", reason: "untrusted-actor", "trigger-trusted": "false" },
        },
      ),
    ),
    false,
    "an untrusted close-cleared dispatch is stopped",
  );
  assert.match(
    closer,
    /\n {4}concurrency:\n {6}group: post-merge-close-cleared\n {6}cancel-in-progress: false\n/,
  );
  assert.deepEqual(permsOf(closer), {
    actions: "read",
    contents: "read",
    issues: "write",
    "pull-requests": "read",
  });
});

test("load_records and close-cleared extract agentIdentity identically", () => {
  const lines = (pattern) =>
    `${filer}\n${closerScript}`
      .split("\n")
      .filter((line) => line.includes(pattern))
      .map((line) => line.trim());
  const queries = lines("jq -r '.agentIdentity // \"\"'");
  assert.equal(queries.length, 2, "one extraction in each place");
  assert.equal(queries[0].replace(/configured_identity/, "identity"), queries[1]);
  const checks = lines("=~ ^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\\[bot\\]$ ]]");
  assert.equal(checks.length, 2, "one login check in each shell script");
  assert.equal(checks[0].replace(/lane_filer/, "identity"), checks[1]);
  assert.match(
    revertFilerScript,
    /BOT_LOGIN_PATTERN = \/\^\[A-Za-z0-9\]\+\(-\[A-Za-z0-9\]\+\)\*\\\[bot\\\]\$\/u/,
  );
});

test("file-revert uses plain verb-first title, body marker, and recurring label", () => {
  const revertJob = text.slice(
    text.indexOf("\n  file-revert:\n"),
    text.indexOf("\n  report-red-main:\n"),
  );
  assert.match(revertJob, /run-revert-filer\.ts validate/);
  assert.match(revertJob, /run-revert-filer\.ts file/);
  assert.match(revertFilerScript, /\^Re-land or confirm the revert/);
  assert.doesNotMatch(revertFilerScript, /Post-merge revert/);
  assert.match(revertFilerScript, /"labels\[\]=recurring"/);
  assert.match(filer, /revert-title=Re-land or confirm the revert/);
  assert.doesNotMatch(filer, /Post-merge revert/);
});

test("split red-main revert jobs hold only contents:read and id-token:write, mint single effects, revoke tokens, and escalate failures", () => {
  const pushJob = text.slice(
    text.indexOf("\n  push-red-main-revert:\n"),
    text.indexOf("\n  open-red-main-revert-pr:\n"),
  );
  const openJob = text.slice(
    text.indexOf("\n  open-red-main-revert-pr:\n"),
    text.indexOf("\n  report-red-main-revert-failure:\n"),
  );
  const escalateJob = text.slice(
    text.indexOf("\n  report-red-main-revert-failure:\n"),
    text.indexOf("\n  close-cleared:\n"),
  );

  assert.deepEqual(permsOf(pushJob), { contents: "read", "id-token": "write" });
  assert.deepEqual(permsOf(openJob), { contents: "read", "id-token": "write" });
  assert.deepEqual(permsOf(escalateJob), { contents: "read", issues: "write" });

  assert.match(pushJob, /needs\.report-red-main\.outputs\.should-revert == 'true'/);
  assert.match(pushJob, /lane: file-demotion-issues\n {10}activity: push-red-main-revert\b/);
  assert.match(
    pushJob,
    /run: node \.base\/\.github\/scripts\/post-merge-demotion-alert\/revert\.mjs push\n/,
  );
  assert.match(pushJob, /revoke-lane-token\.sh/);

  assert.match(openJob, /needs\.report-red-main\.outputs\.should-revert == 'true'/);
  assert.match(openJob, /needs\.push-red-main-revert\.result == 'success'/);
  assert.match(openJob, /lane: file-demotion-issues\n {10}activity: open-red-main-revert-pr\b/);
  assert.match(
    openJob,
    /run: node \.base\/\.github\/scripts\/post-merge-demotion-alert\/revert\.mjs publish\n/,
  );
  assert.match(openJob, /revoke-lane-token\.sh/);

  assert.match(escalateJob, /PUSH_RESULT: "\$\{\{ needs\.push-red-main-revert\.result \}\}"/);
  assert.match(escalateJob, /PUBLISH_RESULT: "\$\{\{ needs\.open-red-main-revert-pr\.result \}\}"/);
  assert.equal(
    resolveRevertEscalation({
      PUSH_RESULT: "success",
      PUSH_HEAD_SHA: "abc",
      PUBLISH_RESULT: "success",
    }).shouldEscalate,
    false,
  );
  assert.equal(
    resolveRevertEscalation({
      PUSH_RESULT: "failure",
      PUSH_HEAD_SHA: "",
      PUBLISH_RESULT: "skipped",
    }).stage,
    "push",
  );
  assert.equal(
    resolveRevertEscalation({
      PUSH_RESULT: "success",
      PUSH_HEAD_SHA: "abc",
      PUBLISH_RESULT: "failure",
    }).stage,
    "publish",
  );
  assert.match(
    escalateJob,
    /run: node \.base\/\.github\/scripts\/post-merge-demotion-alert\/revert\.mjs escalate\n/,
  );
  assert.doesNotMatch(escalateJob, /id-token|request-lane-token|setup-maintenance-write|secrets\./);

  for (const block of [pushJob, openJob, escalateJob]) {
    assert.doesNotMatch(
      block,
      /claude-code-action|run-claude-cli|secrets\.|create-github-app-token/,
    );
    for (const [, runLine] of block.matchAll(/\n {8}run: (.*)/g)) {
      assert.doesNotMatch(runLine, /\$\{\{/);
    }
  }
});

test("read-failed-run.sh verifies workflow_run metadata when automation lanes are disabled", () => {
  const scriptPath = new URL("./read-failed-run.sh", import.meta.url).pathname;
  const capturedRun = JSON.parse(
    readFileSync(
      new URL("../pr-pipeline/fixtures/workflow-run-47405314875.json", import.meta.url),
      "utf8",
    ),
  );
  const sha = capturedRun.head_sha;
  const tipSha = "b".repeat(40);
  const repo = capturedRun.repository.full_name;
  const dir = mkdtempSync(path.join(tmpdir(), "read-failed-run-"));
  const ghStub = [
    "#!/usr/bin/env bash",
    'endpoint="$2"',
    'case "$endpoint" in',
    `  repos/${repo}/actions/runs/501|repos/${repo}/actions/runs/501/attempts/1) printf "%s\\n" "$STUB_UPSTREAM" ;;`,
    `  repos/${repo}/actions/runs/901) printf "%s\\n" "$STUB_OWN" ;;`,
    `  repos/${repo}/git/ref/tags/main) echo "HTTP 404: Not Found" >&2; exit 1 ;;`,
    `  repos/${repo}/git/ref/heads/main) echo "${tipSha}" ;;`,
    `  repos/${repo}/compare/${sha}...${tipSha}) echo '{"status":"ahead"}' ;;`,
    '  *) echo "unexpected gh call: $*" >&2; exit 2 ;;',
    "esac",
  ].join("\n");
  try {
    writeFileSync(path.join(dir, "gh"), ghStub);
    chmodSync(path.join(dir, "gh"), 0o755);
    const trustedPath = path.join(dir, "trusted.json");
    writeFileSync(
      trustedPath,
      JSON.stringify({
        version: 1,
        actors: [
          {
            id: capturedRun.triggering_actor.id,
            login: capturedRun.triggering_actor.login,
            kind: "human",
          },
        ],
      }),
    );
    const runCase = (overrides = {}) => {
      const outFile = path.join(dir, `out-${Math.random().toString(16).slice(2)}.txt`);
      writeFileSync(outFile, "");
      const runPath = overrides.RUN_PATH ?? ".github/workflows/post-merge-detect-silent-revert.yml";
      const runEvent = overrides.RUN_EVENT ?? "push";
      const runConclusion = overrides.RUN_CONCLUSION ?? "failure";
      const runAttempt = overrides.RUN_ATTEMPT ?? "1";
      const curAttempt = overrides.CURRENT_RUN_ATTEMPT ?? "1";
      const rerunnerId = overrides.RERUNNER_ID ?? 41898282;
      const upstream = JSON.stringify({
        ...capturedRun,
        id: 501,
        run_attempt: Number(runAttempt),
        path: runPath,
        event: runEvent,
        conclusion: runConclusion,
        head_branch: "main",
      });
      const own = JSON.stringify({
        ...capturedRun,
        id: 901,
        run_attempt: Number(curAttempt),
        triggering_actor: { ...capturedRun.triggering_actor, id: rerunnerId },
      });
      const res = spawnSync("bash", [scriptPath], {
        encoding: "utf8",
        env: {
          PATH: `${dir}${path.delimiter}${process.env.PATH}`,
          EVENT_NAME: "workflow_run",
          TRUST_LANES_DISABLED: "true",
          GITHUB_REPOSITORY: repo,
          GITHUB_OUTPUT: outFile,
          APP_SENDER_ID: "99999",
          TRUSTED_ACTORS_PATH: trustedPath,
          CURRENT_RUN_ID: "901",
          CURRENT_RUN_ATTEMPT: curAttempt,
          RUN_PATH: runPath,
          RUN_WORKFLOW: "Post Merge Detect Silent Revert",
          RUN_EVENT: runEvent,
          RUN_CONCLUSION: runConclusion,
          RUN_BRANCH: "main",
          RUN_REPO: repo,
          RUN_SHA: sha,
          RUN_URL: capturedRun.html_url,
          RUN_ID: "501",
          RUN_WORKFLOW_ID: String(capturedRun.workflow_id),
          RUN_CREATED: capturedRun.created_at,
          RUN_ATTEMPT: runAttempt,
          RUN_TRIGGERING_ACTOR: capturedRun.triggering_actor.login,
          RUN_COMMIT_MESSAGE: capturedRun.head_commit.message,
          STUB_UPSTREAM: upstream,
          STUB_OWN: own,
          ...overrides,
        },
      });
      return { res, out: readFileSync(outFile, "utf8") };
    };
    const canaryFail = runCase({ RUN_CONCLUSION: "failure" });
    assert.equal(canaryFail.res.status, 0, canaryFail.res.stderr + canaryFail.res.stdout);
    assert.match(canaryFail.out, /^conclusion=failure$/m);
    const prChecksFail = runCase({
      RUN_PATH: ".github/workflows/pr-require-checks.yml",
      RUN_WORKFLOW: "PR Require Checks",
      RUN_EVENT: "schedule",
      RUN_CONCLUSION: "failure",
    });
    assert.equal(prChecksFail.res.status, 0, prChecksFail.res.stderr + prChecksFail.res.stdout);
    const prChecksPassAttempt1 = runCase({
      RUN_PATH: ".github/workflows/pr-require-checks.yml",
      RUN_WORKFLOW: "PR Require Checks",
      RUN_EVENT: "schedule",
      RUN_CONCLUSION: "success",
      RUN_ATTEMPT: "1",
    });
    assert.notEqual(prChecksPassAttempt1.res.status, 0);
    assert.match(prChecksPassAttempt1.res.stdout, /attempt-1 succeeding/);
    const untrustedRerun = runCase({ CURRENT_RUN_ATTEMPT: "2", RERUNNER_ID: 41898282 });
    assert.notEqual(untrustedRerun.res.status, 0);
    assert.match(untrustedRerun.res.stdout, /untrusted-rerunner/);

    const mergeQueue = 118344674;
    const mergeQueueFirst = runCase({ RERUNNER_ID: mergeQueue });
    assert.equal(
      mergeQueueFirst.res.status,
      0,
      mergeQueueFirst.res.stderr + mergeQueueFirst.res.stdout,
    );
    const dispatched = {
      ...capturedRun,
      id: 501,
      run_attempt: 1,
      path: ".github/workflows/pr-require-checks.yml",
      event: "workflow_dispatch",
      actor: { login: "github-actions[bot]" },
      head_branch: "main",
      status: "completed",
      conclusion: "failure",
    };
    const dispatch = {
      EVENT_NAME: "workflow_dispatch",
      TRUST_LANES_DISABLED: "",
      INPUT_RUN_ID: "501",
      INPUT_HEAD_SHA: sha,
      ACTOR_ID: "41898282",
      TRIGGERING_ACTOR: "github-actions[bot]",
      STUB_UPSTREAM: JSON.stringify(dispatched),
    };
    const actionsBotDispatch = runCase(dispatch);
    assert.equal(
      actionsBotDispatch.res.status,
      0,
      actionsBotDispatch.res.stderr + actionsBotDispatch.res.stdout,
    );
    for (const refused of [{ CURRENT_RUN_ATTEMPT: "2" }, dispatch]) {
      const { res } = runCase({ ...refused, RERUNNER_ID: mergeQueue });
      assert.notEqual(res.status, 0);
      assert.match(res.stdout, /untrusted-rerunner: actor 118344674/);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
