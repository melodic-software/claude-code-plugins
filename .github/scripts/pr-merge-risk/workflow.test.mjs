// test-scope: scripts/sync-credential-legs.mjs scripts/credential-legs/*
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { workflowText } from "../lib/workflow-text.mjs";
import { assertPerHeadUnlessUpstreamCancelled } from "../lib/workflow-run-group.mjs";
import { ARTIFACT_PREFIX, RATING_WORKFLOW_PATH, runTitle } from "../pr-merge/merge-risk-line.mjs";

const text = readFileSync(new URL("../../workflows/pr-rate-merge-risk.yml", import.meta.url), "utf8");
const legText = readFileSync(new URL("../../workflows/pr-rate-merge-risk-leg.yml", import.meta.url), "utf8");
const LEGS = { key: "rate-merge-risk", subscription: "rate-merge-risk-subscription", fallback: "rate-merge-risk-fallback" };
const wf = workflowText(text);
const legWf = workflowText(legText);
const { job } = wf;
const legJob = legWf.job("rate");
const stepsOf = new Map(legWf.steps("rate").map((s) => [s.name, s.text]));
const step = (name) => legWf.stepNamed("rate", name).text;
const list = (block, key) =>
  new RegExp(`\\n {10}${key}: \\|\\n((?: {12}.+\\n)+)`)
    .exec(block)[1]
    .trim()
    .split("\n")
    .map((line) => line.trim());

test("the run-name renders as runTitle, so a run still going is found for its head", () => {
  const line = /^run-name: (.+)$/m.exec(text)[1];
  assert.equal(line, `"PR Rate Merge Risk #\${{ github.event.workflow_run.pull_requests[0].number || 'none' }} \${{ github.event.workflow_run.head_sha }}"`);
  const rendered = JSON.parse(line.replaceAll(/\$\{\{ github\.event\.workflow_run\.pull_requests\[0\]\.number \|\| 'none' \}\}/g, "7").replaceAll("${{ github.event.workflow_run.head_sha }}", "a".repeat(40)));
  assert.equal(rendered, runTitle(7, "a".repeat(40)));
});

test("the workflow grants nothing, its three leg callers call pr-rate-merge-risk-leg.yml, and every job token only reads", () => {
  assert.match(text, /\npermissions: \{\}\n/);
  assert.match(legText, /\npermissions: \{\}\n/);
  assert.deepEqual(wf.ids, [LEGS.key, "rate-merge-risk-handoff", LEGS.subscription, LEGS.fallback]);
  assert.deepEqual(legWf.ids, ["rate"]);
  for (const id of Object.values(LEGS)) {
    assert.match(job(id), /\n {4}cache-mode: read\n {4}permissions:\n {6}contents: read\n {6}pull-requests: read\n {6}actions: read\n {4}uses: \.\/\.github\/workflows\/pr-rate-merge-risk-leg\.yml/, id);
  }
  assert.match(job("rate-merge-risk-handoff"), /\n {4}permissions: \{\}\n/);
  assert.match(legJob, /\n {4}cache-mode: read\n {4}permissions:\n {6}contents: read\n {6}pull-requests: read\n {6}actions: read\n {4}outputs:/);
  for (const src of [text, legText]) {
    assert.doesNotMatch(src, /^ +[a-z-]+: write\b/m);
    assert.doesNotMatch(src, /id-token|request-lane-token|create-github-app-token/);
    assert.doesNotMatch(src, /secrets:\s*inherit/);
  }
});

test("no pull request code is checked out, and every script and local action is main's", () => {
  assert.equal([...legJob.matchAll(/uses: actions\/checkout@/g)].length, 1);
  assert.match(step("Check out the default branch tip"), /ref: \$\{\{ steps\.tip\.outputs\.sha \}\}\n {10}path: \.base\n {10}persist-credentials: false/);
  for (const src of [text, legText]) {
    for (const [, uses] of src.matchAll(/uses: (\.\/[^\s]+)/g)) {
      if (uses === "./.github/workflows/pr-rate-merge-risk-leg.yml") continue;
      assert.match(uses, /^\.\/\.base\//, uses);
    }
    for (const [, script] of src.matchAll(/node (\S+\.mjs)/g)) assert.match(script, /^\.base\//, script);
  }
});

test("each caller passes only its own single secret, and only the handoff job checks fallback presence", () => {
  const credential = {
    key: "PR_VERIFY_CLAUDE_API_KEY",
    subscription: "PR_VERIFY_CLAUDE_CODE_OAUTH_TOKEN",
    fallback: "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN",
  };
  for (const [leg, id] of Object.entries(LEGS)) {
    const secret = credential[leg];
    assert.deepEqual([...job(id).matchAll(/secrets\.([A-Z_]+)/g)].map(([, name]) => name), [secret], id);
    assert.match(job(id), new RegExp(`\\n {4}secrets:\\n {6}credential: \\$\\{\\{ secrets\\.${secret} \\}\\}(?:\\n|$)`), id);
    assert.match(job(id), new RegExp(`\\n {6}leg: ${leg}\\n {6}job-id: ${id}\\n`), id);
  }
  const handoffSecrets = [...job("rate-merge-risk-handoff").matchAll(/secrets\.([A-Z_]+)( != '')?/g)].map(([whole]) => whole);
  assert.deepEqual(handoffSecrets, ["secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN != ''"]);
  const holders = [...stepsOf].filter(([, block]) => /secrets\./.test(block)).map(([name]) => name);
  assert.deepEqual(holders, ["Check the API key", "Check the OAuth token", "Check the fallback token", "Rate the pull request"]);
  for (const [leg, name] of [["key", "Check the API key"], ["subscription", "Check the OAuth token"], ["fallback", "Check the fallback token"]]) {
    const check = step(name);
    assert.match(check, /uses: melodic-software\/ci-workflows\/\.github\/actions\/select-model-credential@main\b/, name);
    assert.match(check, new RegExp(`\\n {10}leg: ${leg}\\n {10}role: pr-verify\\n {10}credential-set: \\$\\{\\{ secrets\\.credential != '' \\}\\}\\n`), name);
  }
  const rate = step("Rate the pull request");
  assert.deepEqual([...new Set([...rate.matchAll(/secrets\.([A-Za-z0-9_]+)/g)].map(([, name]) => name))], ["credential"]);
  assert.match(rate, /\n {10}api-key: \$\{\{ inputs\.leg == 'key' && secrets\.credential \|\| '' \}\}\n/);
  assert.match(rate, /\n {10}subscription-token: \$\{\{ inputs\.leg == 'subscription' && secrets\.credential \|\| '' \}\}\n/);
  assert.match(rate, /\n {10}fallback-token: \$\{\{ inputs\.leg == 'fallback' && secrets\.credential \|\| '' \}\}\n/);
  assert.match(rate, /\n {10}fallback-ready: \$\{\{ inputs\.leg == 'subscription' && steps\.credential\.outputs\.fallback-ready \|\| '' \}\}\n/);
});

test("each leg starts only after the one before named it as the next leg, and a handoff is no failure", () => {
  assert.match(job("rate-merge-risk-handoff"), /\n {4}needs: rate-merge-risk\n/);
  assert.match(job(LEGS.subscription), /\n {4}needs: \[rate-merge-risk, rate-merge-risk-handoff\]\n/);
  assert.match(job(LEGS.subscription), /&& needs\.rate-merge-risk\.result == 'success'\n {6}&& needs\.rate-merge-risk\.outputs\.next-leg == 'subscription'\n {6}&& needs\.rate-merge-risk-handoff\.result == 'success'\n/);
  assert.match(job(LEGS.fallback), /\n {4}needs: rate-merge-risk-subscription\n/);
  assert.match(job(LEGS.fallback), /&& needs\.rate-merge-risk-subscription\.result == 'success'\n {6}&& needs\.rate-merge-risk-subscription\.outputs\.next-leg == 'fallback'\n/);
  for (const id of ["rate-merge-risk-handoff", LEGS.subscription, LEGS.fallback]) assert.match(job(id), /\n {4}if: >-\n {6}!cancelled\(\)\n {6}&& github\.ref == 'refs\/heads\/main'\n/, id);
  assert.match(step("Fail without a rating"), /if: always\(\) && steps\.checker\.outcome == 'success' && steps\.credential\.outputs\.present == 'true' && steps\.rating\.outcome != 'success' && steps\.rate\.outputs\.handoff != 'true'\n/);
  const credit = step("Read the key's credit history");
  assert.match(credit, /\n {8}id: credit\n/);
  assert.match(credit, /\n {8}continue-on-error: true\n {8}timeout-minutes: 2\n/);
  assert.match(credit, /\n {10}leg: start\n {10}role: pr-verify\n {10}key-job: rate-merge-risk\n/);
  assert.match(credit, /\n {10}probe-minutes: "0"\n/);
  const order = [...stepsOf.keys()];
  assert.deepEqual(order.slice(order.indexOf("Resolve the pull request"), order.indexOf("Check the trigger") + 1), ["Resolve the pull request", "Read the key's credit history", "Check the API key", "Report the skipped key leg", "Check the trigger"]);
  assert.match(credit, /\n {8}if: inputs\.leg == 'key' && steps\.pr\.outputs\.proceed == 'true'\n/);
  assert.match(step("Check the API key"), /\n {8}if: inputs\.leg == 'key' && steps\.pr\.outputs\.proceed == 'true'\n/);
  assert.match(step("Check the trigger"), /\n {8}if: steps\.pr\.outputs\.proceed == 'true' && \(inputs\.leg != 'key' \|\| steps\.credential-key\.outputs\.present == 'true'\)\n/);
  assert.match(step("Check the API key"), /\n {10}selected: \$\{\{ steps\.credit\.outputs\.next-leg \}\}\n/);
  assert.doesNotMatch(step("Check the API key"), /key-job/);
  assert.match(step("Report the skipped key leg"), /if: inputs\.leg == 'key' && steps\.credential-key\.outputs\.key-skipped == 'true'\n/);
  assert.match(step("Write the key's credit-stop marker"), /inputs\.leg == 'key' && steps\.credit\.outputs\.marker == 'key-credit-stop-PR_VERIFY_CLAUDE_API_KEY' && steps\.rate\.outputs\.handoff-reason == 'credit-stop'/);
  assert.match(step("Upload the key's credit-stop marker"), /name: key-credit-stop-PR_VERIFY_CLAUDE_API_KEY\n/);
  assert.match(step("Pick the next leg"), /\n {8}if: \$\{\{ always\(\) && inputs\.leg != 'fallback' \}\}\n/);
  assert.match(step("Report the rating's outcome"), /\n {10}fallback-reason: \$\{\{ steps\.credential\.outputs\.fallback-reason \}\}\n/);
});

test("scripts/sync-credential-legs.mjs --check passes with pr-rate-merge-risk retired to a reusable workflow", () => {
  const sync = fileURLToPath(new URL("../../../scripts/sync-credential-legs.mjs", import.meta.url));
  const run = spawnSync(process.execPath, [sync, "--check"], { encoding: "utf8" });
  assert.equal(run.status, 0, run.stdout + run.stderr);
});

const requires = () => {
  const ifs = new Map();
  for (const block of stepsOf.values()) {
    const sid = /^ {8}id: (\S+)$/m.exec(block)?.[1];
    if (sid) ifs.set(sid, /^ {8}if: (.*)$/m.exec(block)?.[1] ?? "");
  }
  return (start) => {
    const seen = new Set();
    const walk = (cond, at) => {
      if (at !== "step gate" && at !== "step credential") assert.doesNotMatch(cond, /\|\|/, `rate ${at}'s if is a conjunction`);
      for (const [, dep] of cond.matchAll(/steps\.([a-z-]+)\.(?:outcome == 'success'|outputs\.[a-z-]+ (?:== '[^']+'|!= ''))/g)) {
        if (!seen.has(dep)) {
          seen.add(dep);
          walk(ifs.get(dep) ?? "", `step ${dep}`);
        }
      }
    };
    walk(start, "the step");
    return seen;
  };
};

test("no model or upload step runs unless the resolver and the trigger check let the head through", () => {
  const GUARDED = ["Stage the review plugin", "Apply the Claude managed settings", "Isolate the runner", "Write the prompt and schema", "Rate the pull request", "Write the rating", "Upload the rating", "Upload the sealed transcript", "Upload the key's credit-stop marker"];
  const needs = requires();
  const names = [...stepsOf.keys()];
  for (const name of GUARDED) {
    assert.ok(names.includes(name), `rate has ${name}`);
    const deps = needs(/^ {8}if: (.*)$/m.exec(step(name))?.[1] ?? "");
    for (const gate of ["pr", "gate", "agree"]) assert.ok(deps.has(gate), `rate: ${name} requires step ${gate}`);
  }
  assert.match(step("Check the trigger"), /\n {8}if: steps\.pr\.outputs\.proceed == 'true' && \(inputs\.leg != 'key' \|\| steps\.credential-key\.outputs\.present == 'true'\)\n/);
  assert.match(step("Assert the gate and the resolver agree"), /\n {8}if: steps\.gate\.outputs\.proceed == 'true'\n/);
});

test("the rating runs under dontAsk on the data directory and the review plugin's copy alone", () => {
  const rate = step("Rate the pull request");
  assert.match(rate, /uses: melodic-software\/ci-workflows\/\.github\/actions\/run-claude-cli@main\b/);
  assert.match(rate, /role: pr-verify\n/);
  assert.match(rate, /permission-mode: dontAsk\n/);
  assert.match(rate, /continue-on-error: true\n/);
  assert.deepEqual(list(rate, "tools"), ["Read", "Skill", "Agent"]);
  assert.deepEqual(list(rate, "allowed-tools"), ["Read(./merge-risk-data/**)", "Read(./.lane/plugins/review/**)", "Skill(review:merge-risk *)", "Agent"]);
  const denied = list(rate, "disallowed-tools");
  assert.deepEqual(denied, [
    "Read(./.base/**)",
    "Read(/${{ runner.temp }}/**)",
    "Read(~/.config/**)",
    "Read(~/.git-credentials)",
    "Read(~/.claude/**)",
    "Read(//proc/**)",
    "Read(//sys/**)",
    "Read(//etc/**)",
    "Glob",
    "Grep",
    "Bash",
    "Edit",
    "Write",
    "NotebookEdit",
    "WebFetch",
    "WebSearch",
    "mcp__*",
  ]);
  assert.ok(!denied.some((rule) => ["Read(~/**)", "Read(./**)", "Read(//**)", "Read"].includes(rule)));
  assert.deepEqual(list(rate, "plugin-dirs"), [".lane/plugins/review"]);
  assert.match(rate, /\n {10}CLAUDE_CODE_SUBAGENT_MODEL_FORCE: \$\{\{ steps\.data\.outputs\.chunks == '1' && steps\.checker\.outputs\.force \|\| '' \}\}\n/, "the checker model is forced on a one-chunk diff only");
  const order = [...stepsOf.keys()];
  assert.ok(order.indexOf("Apply the Claude managed settings") < order.indexOf("Isolate the runner"));
  assert.ok(order.indexOf("Isolate the runner") < order.indexOf("Rate the pull request"));
  assert.match(step("Stage the review plugin"), /chmod -R a-w \.lane\/plugins\/review/);
  assert.match(readFileSync(new URL("../../../plugins/review/skills/merge-risk/SKILL.md", import.meta.url), "utf8"), /^allowed-tools: \[[^\]]*"Read"/m);
});

test("the leg cuts the diff with no size refusal, runs every chunk's agents at once, and checks the rating against the parts it cut", () => {
  const data = step("Write the rating's data");
  assert.doesNotMatch(data, /MAX_DIFF_BYTES/);
  const coverage = /\n {10}COVERAGE_FILE: (.+)\n/.exec(data)?.[1];
  assert.ok(coverage);
  assert.equal(/\n {10}COVERAGE_FILE: (.+)\n/.exec(step("Write the rating"))?.[1], coverage);
  assert.match(step("Rate the pull request"), /\n {10}CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS: \$\{\{ steps\.data\.outputs\.agents \}\}\n/);
  const prompt = step("Write the prompt and schema");
  assert.match(prompt, /\n {10}CHUNKS: \$\{\{ steps\.data\.outputs\.chunks \}\}\n {10}RATER_MODEL: \$\{\{ steps\.models\.outputs\.model \}\}\n {10}CHECKER_MODEL: \$\{\{ steps\.checker\.outputs\.model \}\}\n/);
  assert.match(prompt, /node \.base\/\.github\/scripts\/pr-merge-risk\/prompt\.mjs\n/);
  assert.match(step("Write the rating"), /\n {10}CHUNKS: \$\{\{ steps\.data\.outputs\.chunks \}\}\n {10}CHECKER_MODEL: \$\{\{ steps\.checker\.outputs\.model \}\}\n/);
});

test("the names the arm side reads match merge-risk-line.mjs", () => {
  const resolve = step("Resolve the pull request");
  assert.match(resolve, new RegExp(`RATED_WORKFLOW_PATH: ${RATING_WORKFLOW_PATH.replaceAll(".", "\\.")}\\n`));
  assert.match(resolve, new RegExp(`RATED_ARTIFACT_PREFIX: ${ARTIFACT_PREFIX}\\n`));
  assert.match(resolve, /VERIFY_AUTHORS: lane\n/);
  const upload = step("Upload the rating");
  assert.match(upload, new RegExp(`name: ${ARTIFACT_PREFIX}-\\$\\{\\{ steps\\.pr\\.outputs\\.pr-number \\}\\}-\\$\\{\\{ steps\\.pr\\.outputs\\.head-sha \\}\\}\\n`));
  assert.match(upload, /retention-days: 7\n/);
  assert.match(upload, /steps\.scan-upload\.outputs\.clean == 'true'/);
});

test("the trigger is pr-verify's: a same-repository pull_request run on main that passed, or failed for resolve-pr.mjs to read as held only", () => {
  assert.match(text, /\non:\n {2}# [^\n]+\n {2}workflow_run: # zizmor: ignore\[dangerous-triggers\]\n {4}workflows: \[PR Require Checks\]\n {4}types: \[completed\]\n/);
  const verifyGate = (id) => /^ {4}if: >-\n((?: {6}.*\n)+)/m.exec(workflowText(readFileSync(new URL("../../workflows/pr-verify.yml", import.meta.url), "utf8")).job(id))[1];
  const trigger = /github\.ref == 'refs\/heads\/main'\n {6}&& github\.event\.workflow_run\.event == 'pull_request'\n {6}&& \(github\.event\.workflow_run\.conclusion == 'success' \|\| github\.event\.workflow_run\.conclusion == 'failure'\)\n {6}&& github\.event\.workflow_run\.head_repository\.full_name == github\.repository\n/;
  assert.match(verifyGate("check-intent"), trigger, "pr-verify's own trigger");
  for (const id of wf.ids) {
    assert.match(job(id), trigger, id);
  }
  assert.match(text, /cancel-in-progress: false\n/);
});

test("the concurrency group is per PR and head unless the upstream was cancelled, whose run judges nothing", () => {
  assertPerHeadUnlessUpstreamCancelled(text, "pr-rate-merge-risk");
});
