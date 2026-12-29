// test-scope: .github/capabilities/package.json .github/capabilities/demotion-revert/run-revert-filer.ts .github/capabilities/demotion-revert/run-gate.ts .github/capabilities/demotion-revert/github-records.ts .github/capabilities/demotion-revert/record-renderer.ts .github/scripts/post-merge-demotion-alert/label-reverted.sh
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import { evaluateRunGate } from "../../capabilities/demotion-revert/run-gate.ts";
import {
  ALLOWED_WORKFLOW_EVENTS,
  evaluateDemotionTrigger,
  RED_CONCLUSIONS,
} from "./resolve-trigger.mjs";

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
const runGateScript = readFileSync(
  new URL("../../capabilities/demotion-revert/run-gate.ts", import.meta.url),
  "utf8",
);
const githubRecordsScript = readFileSync(
  new URL("../../capabilities/demotion-revert/github-records.ts", import.meta.url),
  "utf8",
);
const recordRendererScript = readFileSync(
  new URL("../../capabilities/demotion-revert/record-renderer.ts", import.meta.url),
  "utf8",
);
const alert = text.slice(
  text.indexOf("\n  file-demotion-issue:\n"),
  text.indexOf("\n  label-reverted:\n"),
);

const permsOf = (block) => {
  const raw = /\n {4}permissions:\n((?: {6}[a-z-]+: [a-z]+.*\n)+)/.exec(block)[1];
  return Object.fromEntries([...raw.matchAll(/ {6}([a-z-]+): ([a-z]+)/g)].map((m) => [m[1], m[2]]));
};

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
  assert.match(filer, /run-revert-filer\.ts" demotion/);

  const pairs = new Set([
    ...ALLOWED_WORKFLOW_EVENTS,
    "PR Require Checks:pull_request",
    "PR Require Checks:merge_group",
    "Post Merge Detect Silent Revert:schedule",
    "other:push",
  ]);
  const conclusions = new Set([
    ...RED_CONCLUSIONS,
    "action_required",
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
  const sha = "0123456789abcdef0123456789abcdef01234567";
  const acted = cases.map((c) => {
    const decision = evaluateRunGate({
      workflow: c.name,
      event: c.event,
      conclusion: c.conclusion,
      attempt: String(c.attempt),
      branch: c.branch,
      repo: c.repo,
      targetRepo: "o/r",
      sha,
      eventName: "workflow_run",
    });
    assert.notEqual(decision.outcome, "error", "every case is well formed for the step");
    return decision.outcome === "proceed" ? "acts" : "exits";
  });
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

test("label-reverted runs only for a revert, can label pull requests and runs no model", () => {
  const labeler = text.slice(
    text.indexOf("\n  label-reverted:\n"),
    text.indexOf("\n  file-revert:\n"),
  );
  assert.match(
    labeler,
    /\n {4}if: \$\{\{ !cancelled\(\) && needs\.file-demotion-issue\.outputs\.reverted-prs != '' \}\}\n/,
  );
  assert.match(alert, /\n {6}reverted-prs: \$\{\{ steps\.file\.outputs\.reverted-prs \}\}\n/);
  assert.match(
    labeler,
    /REVERTED_PRS: "\$\{\{ needs\.file-demotion-issue\.outputs\.reverted-prs \}\}"/,
  );
  assert.match(
    labeler,
    /\n {8}run: bash \.base\/\.github\/scripts\/post-merge-demotion-alert\/label-reverted\.sh\n/,
  );
  assert.deepEqual(permsOf(labeler), {
    contents: "read",
    issues: "write",
    "pull-requests": "write",
  });
  assert.doesNotMatch(
    labeler,
    /claude-code-action|request-lane-token|create-github-app-token|secrets\./,
  );
});

test("label-reverted.sh marks each merged pull request, leaves the rest, and fails after trying them all", () => {
  const dir = mkdtempSync(path.join(tmpdir(), "label-reverted-"));
  try {
    const log = path.join(dir, "log");
    writeFileSync(
      path.join(dir, "gh"),
      [
        "#!/usr/bin/env bash",
        `printf '%s\\n' "$*" >>"${log}"`,
        'case "$*" in',
        '  *"/issues/2 "*) echo "HTTP 502" >&2; exit 1 ;;',
        '  *"/issues/4/labels "*) echo "HTTP 403" >&2; exit 1 ;;',
        '  *"/issues/3 "*) printf \'%s\' \'{"pull_request":{"merged_at":null}}\' | jq -r "$4" ;;',
        '  *"/issues/6 "*) printf \'%s\' \'{"number":6}\' | jq -r "$4" ;;',
        '  *"/labels "*) ;;',
        '  *) printf \'%s\' \'{"pull_request":{"merged_at":"2026-12-01T00:00:00Z"}}\' | jq -r "$4" ;;',
        "esac",
      ].join("\n"),
    );
    chmodSync(path.join(dir, "gh"), 0o755);
    const label = (numbers) => {
      writeFileSync(log, "");
      const run = spawnSync("bash", [new URL("./label-reverted.sh", import.meta.url).pathname], {
        encoding: "utf8",
        env: {
          PATH: `${dir}${path.delimiter}${process.env.PATH}`,
          GITHUB_REPOSITORY: "o/r",
          REVERTED_PRS: numbers,
        },
      });
      const posts = readFileSync(log, "utf8")
        .split("\n")
        .filter((line) => line.includes("-X POST"));
      return { status: run.status, posts, out: run.stdout };
    };
    const post = (n) => `api -X POST repos/o/r/issues/${n}/labels -f labels[]=post-merge: reverted`;
    assert.deepEqual(label("1 5"), {
      status: 0,
      posts: [post(1), post(5)],
      out: "labeled #1\nlabeled #5\n",
    });
    const skipped = label("3 6 1");
    assert.equal(skipped.status, 0);
    assert.deepEqual(
      skipped.posts,
      [post(1)],
      "neither an unmerged pull request nor an issue is labeled",
    );
    const failed = label("2 4 5");
    assert.equal(failed.status, 1);
    assert.deepEqual(failed.posts, [post(4), post(5)]);
    assert.match(
      failed.out,
      /::error::could not read #2\n::error::could not label #4\nlabeled #5\n/,
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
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
    .replace(/\bvars\./g, "ctx.vars?.")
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
  const vars = { WORKFLOWS_DISABLED: "true" };
  assert.equal(
    admits({ ...ctx({}, "schedule", undefined, { result: "skipped", outputs: {} }), vars }),
    false,
    "WORKFLOWS_DISABLED stops the 4-hour schedule",
  );
  assert.equal(
    admits({ ...ctx({}, "workflow_dispatch", { "close-cleared": "true" }), vars }),
    true,
    "WORKFLOWS_DISABLED lets a close dispatch through",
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
  assert.match(closerScript, /jq -r '\.agentIdentity \/\/ ""'/);
  assert.match(closerScript, /=~ \^\[A-Za-z0-9\]\+\(-\[A-Za-z0-9\]\+\)\*\\\[bot\\\]\$ \]\]/);
  assert.match(
    githubRecordsScript,
    /contents\/\.github\/automation-lanes\.json\?ref=main/,
    "github-records reads automation-lanes.json from main",
  );
  assert.match(githubRecordsScript, /doc\.agentIdentity/, "github-records extracts agentIdentity");
  assert.match(
    runGateScript,
    /BOT_LOGIN_PATTERN = \/\^\[A-Za-z0-9\]\+\(-\[A-Za-z0-9\]\+\)\*\\\[bot\\\]\$\/u/,
  );
  assert.match(revertFilerScript, /export \{ BOT_LOGIN_PATTERN \}/);
});

test("file-revert uses plain verb-first title, body marker, and recurring label", () => {
  const revertJob = text.slice(
    text.indexOf("\n  file-revert:\n"),
    text.indexOf("\n  close-cleared:\n"),
  );
  assert.match(revertJob, /run-revert-filer\.ts validate/);
  assert.match(revertJob, /run-revert-filer\.ts file/);
  assert.match(revertFilerScript, /\^Re-land or confirm the revert/);
  assert.doesNotMatch(revertFilerScript, /Post-merge revert/);
  assert.match(revertFilerScript, /labels: \["recurring"\]/);
  assert.match(recordRendererScript, /Re-land or confirm the revert/);
  assert.doesNotMatch(recordRendererScript, /Post-merge revert/);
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
