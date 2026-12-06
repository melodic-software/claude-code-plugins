// test-scope: .github/actions/resolve-config/package.json .factory.json .github/actions/setup-maintenance-write/resolve-factory-grant.mjs
// test-scope: .github/workflows/*.yml .github/actions/*/action.yml
// test-scope: scripts/sync-credential-legs.mjs scripts/credential-legs/*
// test-scope: scripts/check-docs-only-gate.sh
// test-scope: .github/scripts/post-merge-demotion-alert/handoff.bash
// test-scope: plugins/work-items/skills/triage/context/ci-mode.md docs/conventions/work-items.md .github/lane-funding.json
// test-scope: .github/scripts/lib/fixtures/standards/components/github-actions-conventions/vocabulary.schema.json .github/scripts/lib/fixtures/standards/components/trusted-actors/trusted-actors.schema.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";

import Ajv2020 from "ajv/dist/2020.js";
import { parse } from "yaml";

import { retryFetch } from "../../scripts/lib/retry-fetch.mjs";
import { contractAtPin, fetchAtPin } from "../../scripts/lib/ci-workflows-at-pin.mjs";
import { levelSettings } from "../../scripts/lib/lane-level-value.mjs";
import { STANDARDS_FIXTURE, standardsCheckout } from "../../scripts/lib/trusted-actors.fixtures.mjs";
import { main as checkTrustedTrigger } from "../check-trusted-trigger/check-trusted-trigger.mjs";
import { generate as generateCarrierKey } from "../open-lane-output/keygen.mjs";
import { openRecord, parsePrivateKey } from "../open-lane-output/open.mjs";
import { transcriptMetrics } from "../../../scripts/lane-transcripts/store.mjs";
import { WAIT_BUDGET_SECONDS } from "../log-api-budget/rate-guard.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";
import { main as resolveConfig } from "./resolve-config.mjs";
import { main as resolveFactoryGrant } from "../setup-maintenance-write/resolve-factory-grant.mjs";
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

process.env.TMPDIR = tempDir("callers-tmp-");

const read = (relative) => readFileSync(new URL(relative, import.meta.url), "utf8");
const workflow = (name) => parse(read(`../../workflows/${name}`));
const RESOLVE = "./.base/.github/actions/resolve-config";

const ISSUE_STATUS = parse(read("../../../docs/conventions/pr-pipeline.yaml")).models["issue-status"];
const AGENT_READY_OPTION = Number(Object.keys(ISSUE_STATUS.options).find((id) => ISSUE_STATUS.options[id] === "agent-ready"));
const AGENT_READY_FIELD = {
  "github.event.issue_field.id": ISSUE_STATUS["field-id"],
  "github.event.issue_field_value.option.id": AGENT_READY_OPTION,
};

const TIP_REF = "${{ steps.tip.outputs.sha }}";
const DEFAULT_BRANCH = "${{ github.event.repository.default_branch }}";
function assertMainTip(steps, checkout, branch = "main") {
  assert.equal(checkout.with.ref, TIP_REF);
  const tip = steps.find((s) => s.id === "tip");
  assert.ok(tip, "the job resolves main's tip");
  assert.ok(steps.indexOf(tip) < steps.indexOf(checkout), "main's tip resolves before the checkout");
  assert.equal(tip.with.branch, branch);
}

function importedActionDirs() {
  const root = new URL("../../../", import.meta.url);
  const files = new Set([".github/actions/resolve-config/resolve-config.mjs"]);
  for (const file of files) {
    for (const [, spec] of readFileSync(new URL(file, root), "utf8").matchAll(/from "(\.{1,2}\/[^"]+)"/g)) {
      files.add(new URL(spec, new URL(file, root)).pathname.slice(root.pathname.length));
    }
  }
  return [...new Set([...files].map((file) => (file.startsWith(".github/actions/") ? `/.github/actions/${file.split("/")[2]}/` : `/${file}`)))];
}

const BASE_FILES = [
  "/.github/CODEOWNERS",
  "/.node-version",
  "/docs/conventions/pr-pipeline.yaml",
  "/docs/conventions/pr-pipeline/",
];

function assertSparseHoldsResolver(checkout) {
  const sparse = checkout.with["sparse-checkout"].trim().split("\n");
  for (const path of [...importedActionDirs(), ...BASE_FILES]) {
    assert.ok(sparse.includes(path), `sparse checkout lacks ${path}`);
  }
}

const runRefusal = (step, settingsJson) =>
  spawnSync("bash", ["-c", step.run], { env: { ...process.env, SETTINGS_JSON: settingsJson } }).status;

function evaluate(expression, context) {
  context = { "inputs.issue-number": "", "inputs.issue-verdict": false, ...context };
  let body = expression.trim().replace(/^\$\{\{([\s\S]*)\}\}$/, "$1").replaceAll("!cancelled()", "true").replaceAll("always()", "true");
  for (const [name, value] of Object.entries(context)) {
    body = body.replaceAll(name, JSON.stringify(value));
  }
  assert.doesNotMatch(body, /[A-Za-z_][\w-]*\.[\w.-]+/, `an unresolved context reference in ${body}`);
  return Function("fromJSON", "toJSON", "format", `return (${body});`)(
    JSON.parse,
    JSON.stringify,
    (template, ...args) => String(template).replace(/\{\{|\}\}|\{(\d+)\}/g, (m, i) => (i === undefined ? m[0] : String(args[Number(i)]))),
  );
}

const action = (name) => parse(read(`../${name}/action.yml`));
const selectData = (select, key) => `\${{ fromJSON(needs.${select}.outputs.data || '{}')['${key}'] }}`;
const evaluateSelectAction = (expression, context) => {
  const filled = { ...context };
  for (const [ref] of expression.matchAll(/steps\.[a-z0-9-]+\.(?:outputs\.[a-z0-9-]+|outcome)/g)) {
    if (!Object.hasOwn(filled, ref)) filled[ref] = "";
  }
  return evaluate(expression, filled);
};

const skipFallback = (values) => {
  const out = { ...values };
  for (const name of Object.keys(values)) {
    const [, call, rest] = /^needs\.([\w-]+)-subscription\.(result|outputs\.[\w-]+)$/.exec(name) ?? [];
    const twin = `needs.${call}-fallback.${rest}`;
    if (call && !Object.hasOwn(out, twin)) out[twin] = rest === "result" ? "skipped" : "";
  }
  return out;
};
const stepSecrets = (node) => [...new Set([...JSON.stringify(node).matchAll(/secrets\.([\w-]+)/g)].map((m) => m[1]))].sort();

function importClosure(entry) {
  const root = new URL("../../../", import.meta.url);
  const files = new Set([entry]);
  for (const file of files) {
    for (const [, spec] of readFileSync(new URL(file, root), "utf8").matchAll(/^import [^;]*? from "([^"]+)";$/gm)) {
      if (spec.startsWith("node:")) continue;
      assert.match(spec, /^\.{1,2}\//, `${file} imports the package ${spec}`);
      files.add(new URL(spec, new URL(file, root)).pathname.slice(root.pathname.length));
    }
  }
  return [...files];
}

function assertKillSwitchJob(gate, { starts = false, defers = false, notice, lane = "" } = {}) {
  assert.deepEqual(gate.permissions, { contents: "read" });
  const checkout = gate.steps.find((step) => step.uses?.startsWith("actions/checkout@"));
  assertMainTip(gate.steps, checkout);
  assert.equal(checkout.with["persist-credentials"], false);
  assert.ok(checkout.with["sparse-checkout"].split("\n").includes("/.github/actions/check-kill-switch/"));
  const kill = gate.steps.find((step) => step.uses?.startsWith("./.base/.github/actions/check-kill-switch"));
  assert.equal(kill.id, "kill");
  assert.equal(kill["continue-on-error"], undefined);
  assert.deepEqual(kill.with, {
    value: "${{ vars.FACTORY_LANES_ENABLED }}",
    "repo-value": "${{ vars.FACTORY_LANES_REPO_ENABLED }}",
    ...(starts && { budget: "true" }),
    ...(defers && { defer: "true", "defer-job": "review", "resolved-config": "${{ runner.temp }}/defer-config.json" }),
    ...(notice && { "stop-notice": notice }),
    ...(lane && { lane, "standards-path": "${{ steps.standards.outputs.path }}" }),
  });
}

test("upstream-apply-changelog.yml: every setup-maintenance-write step resolves its grant from .factory.json, and the model steps resolve via lane-config.mjs", () => {
  const root = fileURLToPath(new URL("../../../", import.meta.url));
  const dir = tempDir("upstream-resolve-");
  const prepareAction = parse(readFileSync(new URL("../setup-maintenance-write/action.yml", import.meta.url), "utf8"));
  const prepareResolve = prepareAction.runs.steps.find(
    (step) => step.id === "config" && String(step.run ?? "").trim() === "node .base/.github/actions/setup-maintenance-write/resolve-factory-grant.mjs",
  );
  assert.ok(prepareResolve, "setup-maintenance-write resolves grants from .base/.factory.json");
  assert.equal(prepareResolve.env?.LANE, "${{ inputs.lane }}");
  assert.equal(prepareResolve.env?.ACTIVITY, "${{ inputs.activity }}");
  assert.equal(prepareResolve.env?.BASE_PATH, ".base");
  const wfJobs = Object.entries(workflow("upstream-apply-changelog.yml").jobs);
  const steps = wfJobs.flatMap(([jobId, job]) =>
    (job.steps ?? [])
      .filter((step) => /\/setup-maintenance-write$/.test(String(step.uses ?? "").split(" ")[0]))
      .map((step) => ({
        id: `${jobId}:${step.id}`,
        lane: String(step.with.lane),
        activity: String(step.with.activity),
      })),
  );
  assert.equal(steps.length, 4, "all 4 upstream-apply-changelog setup-maintenance-write grant calls are covered");
  const modelSteps = wfJobs.flatMap(([jobId, job]) =>
    (job.steps ?? [])
      .filter((step) => step.id === "models")
      .map((step) => ({ jobId, run: String(step.run ?? "").trim() })),
  );
  assert.equal(modelSteps.length, 6, "all 6 upstream-apply-changelog model steps use lane-config.mjs");
  for (const step of modelSteps) {
    assert.equal(step.run, "node .base/.github/scripts/lib/lane-config.mjs model-route apply-changelog", step.jobId);
  }
  for (const step of steps) {
    assert.doesNotMatch(step.lane, /\$\{\{/, `${step.id} lane is an expression this test cannot evaluate`);
    assert.doesNotMatch(step.activity, /\$\{\{/, `${step.id} activity is an expression this test cannot evaluate`);
    const outFile = join(dir, `out-${step.id}`);
    writeFileSync(outFile, "");
    assert.equal(
      resolveFactoryGrant({ BASE_PATH: root, LANE: step.lane, ACTIVITY: step.activity, GITHUB_OUTPUT: outFile }),
      0,
      step.id,
    );
    const outputs = Object.fromEntries(
      readFileSync(outFile, "utf8")
        .trim()
        .split("\n")
        .map((line) => {
          const idx = line.indexOf("=");
          return [line.slice(0, idx), line.slice(idx + 1)];
        }),
    );
    assert.equal(outputs.applies, "true", step.id);
    assert.ok(["mutate-branch", "publish-pr"].includes(outputs.effect), `${step.id} effect=${outputs.effect}`);
  }
});

test("maintenance-tidy-code-upkeep.yml and upstream-apply-changelog.yml: the later legs are what scripts/sync-credential-legs.mjs renders from the key leg", () => {
  const sync = fileURLToPath(new URL("../../../scripts/sync-credential-legs.mjs", import.meta.url));
  const run = spawnSync(process.execPath, [sync, "--check"], { encoding: "utf8" });
  assert.equal(run.status, 0, run.stdout + run.stderr);
});

const modelJobs = () =>
  workflowFiles().flatMap((file) =>
    Object.entries(workflow(file).jobs ?? {})
      .map(([id, job]) => ({ where: `${file} ${id}`, steps: job?.steps ?? [] }))
      .filter(({ steps }) => steps.some((s) => String(s.uses ?? "").includes("/run-claude-cli@"))),
  );

test("a model job's run scripts expand no expression, so a hostile reply reaches the shell only as data", () => {
  const expanded = modelJobs().flatMap(({ where, steps }) =>
    steps.filter((s) => typeof s.run === "string" && s.run.includes("${{")).map((s) => `${where}: ${s.name}`),
  );
  assert.deepEqual(expanded, []);
});

test("every model launcher sits behind a runner isolation that fails closed: a failed isolation runs no launcher", () => {
  const open = [];
  for (const { where, steps } of modelJobs()) {
    steps.forEach((step, at) => {
      if (!String(step.uses ?? "").includes("/run-claude-cli@")) return;
      const isolate = steps.slice(0, at).findLast((s) => String(s.uses ?? "").includes("/setup-runner-isolation"));
      const name = `${where}: ${step.name}`;
      if (!isolate) open.push(`${name}: no isolation before it`);
      else if (isolate["continue-on-error"] !== true) {
        if (/\b(always|failure|cancelled)\(\)/.test(String(step.if ?? ""))) open.push(`${name}: runs after a failed step`);
      } else if (!new RegExp(`^steps\\.${isolate.id}\\.outcome == 'success'(?: && [^|]*)?$`).test(String(step.if ?? "").trim())) {
        open.push(`${name}: runs without its continue-on-error isolation's success`);
      }
    });
  }
  assert.deepEqual(open, []);
});
test("every Work status field id written outside models.issue-status equals its field-id, and factory-work uses named lookup", () => {
  const sites = [
    [".github/workflows/maintenance-file-dead-links.yml", /field_id: (\d+), value: "needs-triage"/g],
    [".github/workflows/post-merge-file-demotion-issues.yml", /field_id: (\d+), value: "needs-human"/g],
    [".github/scripts/post-merge-demotion-alert/handoff.bash", /jq -n '\[\[(\d+), /g],
  ];
  for (const [path, pattern] of sites) {
    const ids = [...read(`../../../${path}`).matchAll(pattern)].map((match) => Number(match[1]));
    assert.ok(ids.length > 0, `${path} names the Work status field`);
    assert.deepEqual(ids, ids.map(() => ISSUE_STATUS["field-id"]), path);
  }
  const factoryWork = read("../../../.github/workflows/factory-work.yml");
  assert.doesNotMatch(factoryWork, /\b48484079\b|\b84879220\b/, "factory-work.yml carries no hardcoded Work status magic IDs");
  assert.match(factoryWork, /app-field-name: Work status/);
  assert.match(factoryWork, /app-field-option-name: agent-ready/);
  assert.match(factoryWork, /github\.event\.issue_field\.name == 'Work status' && github\.event\.issue_field_value\.option\.name == 'agent-ready'/);
});

const READ_RUNNER = "./.github/workflows/pr-run-activity-read.yml";
const workflowFiles = () => readdirSync(new URL("../../workflows/", import.meta.url)).filter((file) => /\.ya?ml$/.test(file));

test("every report-lane-outcome step records a credit stop as credit-stop, never as rate-limit", () => {
  const sites = [];
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      for (const step of job?.steps ?? []) {
        const known = step?.with?.["known-failure-class"];
        if (!String(step?.uses ?? "").includes("/report-lane-outcome@") || known === undefined) continue;
        sites.push(`${file} ${id}`);
        assert.doesNotMatch(String(known), /'rate-limit'|'credit-stop'/, `${file} ${id} ${step.name}`);
      }
    }
  }
  assert.ok(sites.length >= 21, `found ${sites.length} report-lane-outcome steps with known-failure-class`);
});


const fundingCatalog = () => JSON.parse(read("../../lane-funding.json"));
const catalogLanes = () => fundingCatalog().roles.flatMap((role) => role.lanes.map((lane) => ({ role, lane, key: `${lane.workflow} ${lane.id}` })));
const ALL_SECRETS = "*";
const CLAUDE_CREDENTIAL = /^(?:(?:[A-Z][A-Z0-9_]*_)?CLAUDE_(?:API_KEY|CODE_OAUTH_TOKEN)|ANTHROPIC_[A-Z0-9_]+)$/i;
const NAMED_ACCESS = String.raw`\s*\.\s*[\w-]|\s*\[\s*['"][\w-]+['"]\s*\]`;
const BARE_SECRETS = new RegExp(String.raw`(?<![\w.-])secrets(?![\w-])(?!${NAMED_ACCESS})`, "i");
function secretRefs(node, key = "", refs = new Set()) {
  if (typeof node === "string") {
    for (const [, dotted, quoted] of node.matchAll(/secrets\s*\.\s*([\w-]+)|secrets\[\s*['"]([\w-]+)['"]\s*\]/gi)) refs.add(dotted ?? quoted);
    const expressions = key === "if" ? [node] : [...node.matchAll(/\$\{\{([\s\S]*?)\}\}/g)].map((m) => m[1]);
    if (expressions.some((expression) => BARE_SECRETS.test(expression))) refs.add(ALL_SECRETS);
  } else if (Array.isArray(node)) {
    for (const item of node) secretRefs(item, key, refs);
  } else if (node && typeof node === "object") {
    for (const [name, value] of Object.entries(node)) {
      if (name.toLowerCase() === "secrets" && value === "inherit") refs.add(ALL_SECRETS);
      if (key === "env" && /^ANTHROPIC_/i.test(name)) refs.add(name);
      secretRefs(value, name, refs);
    }
  }
  return refs;
}
const claudeReads = (...nodes) => {
  const refs = new Set();
  for (const node of nodes) secretRefs(node, "", refs);
  return [...refs].filter((name) => name === ALL_SECRETS || CLAUDE_CREDENTIAL.test(name)).sort();
};
const isApiKey = (name) => name === ALL_SECRETS || /(^|_)CLAUDE_API_KEY$|^ANTHROPIC_/i.test(name);
const KEY_PRESENCE_CHECKS = new Set(["pr-run-plugin-evals.yml compare-prepare"]);
function claudeSecretJobs(files = workflowFiles(), load = workflow) {
  const jobs = new Map();
  for (const file of files) {
    const doc = load(file);
    for (const [id, job] of Object.entries(doc.jobs ?? {})) {
      if (KEY_PRESENCE_CHECKS.has(`${file} ${id}`)) continue;
      const names = claudeReads({ env: doc.env }, job);
      if (names.length) jobs.set(`${file} ${id}`, { doc, job, names });
    }
  }
  return jobs;
}
const LAUNCHER_ACTIONS = {
  "run-claude-cli": ["melodic-software/ci-workflows/.github/actions/run-claude-cli@", "melodic-software/ci-workflows/.github/actions/run-review-chunks@"],
  "claude-code-action": ["anthropics/claude-code-action@"],
};
const isLauncherStep = (step, launcher) =>
  launcher === "claude-cli"
    ? typeof step.run === "string" && step.uses === undefined && /^\s*claude\s+\S/m.test(step.run)
    : (LAUNCHER_ACTIONS[launcher] ?? []).some((prefix) => String(step.uses ?? "").startsWith(prefix));
const PRESENCE_ONLY = /^\s*(?:\$\{\{\s*)?secrets\.[\w-]+\s*[!=]=\s*''\s*(?:\}\})?\s*$/;
const withoutPresenceChecks = (node) =>
  typeof node === "string"
    ? PRESENCE_ONLY.test(node) ? "" : node
    : Array.isArray(node)
      ? node.map(withoutPresenceChecks)
      : node && typeof node === "object"
        ? Object.fromEntries(Object.entries(node).map(([name, value]) => [name, withoutPresenceChecks(value)]))
        : node;
function strayClaudeReaders({ doc, job }, launcher) {
  const stray = [];
  if (claudeReads({ env: doc.env }).length) stray.push("workflow env");
  if (claudeReads({ env: job.env }).length) stray.push("job env");
  for (const step of job.steps ?? []) {
    if (claudeReads(withoutPresenceChecks(step)).length && !isLauncherStep(step, launcher)) stray.push(`step ${step.name ?? step.id ?? step.run}`);
  }
  return stray;
}
const GATED_TRIGGERS = ["pull_request_target", "issues", "issue_comment", "workflow_run"];
const workflowTriggers = ({ on }) =>
  (typeof on === "string" ? [on] : Array.isArray(on) ? on : Object.keys(on ?? {})).map((name) => name.toLowerCase()).sort();
const hasGatedTrigger = (triggers) => triggers.some((name) => GATED_TRIGGERS.includes(name));
function ifTerms(condition) {
  if (typeof condition !== "string") return [];
  const expression = condition.replace(/^\s*\$\{\{([\s\S]*)\}\}\s*$/, "$1").replace(/\s+/g, " ").trim();
  const terms = [];
  let depth = 0;
  let quoted = false;
  let start = 0;
  for (let i = 0; i < expression.length; i++) {
    const c = expression[i];
    if (c === "'") quoted = !quoted;
    else if (quoted) continue;
    else if (c === "(") depth++;
    else if (c === ")") depth--;
    else if (depth === 0 && expression.startsWith("||", i)) return [];
    else if (depth === 0 && expression.startsWith("&&", i)) {
      terms.push(expression.slice(start, i).trim());
      start = i + 2;
      i++;
    }
  }
  return [...terms, expression.slice(start).trim()];
}
const SAME_REPO = "github.event.workflow_run.head_repository.full_name == github.repository";
const SAME_REPO_PR = "github.event.pull_request.head.repo.full_name == github.repository";
const isSameRepoTerm = (term) => term === SAME_REPO || term === SAME_REPO_PR;
const DISPATCH = "github.event_name == 'workflow_dispatch'";
const TRUSTED_TRIGGER = "./.base/.github/actions/check-trusted-trigger";
const ELABORATE_SELECT = "node .base/.github/scripts/intake-triage/elaborate.mjs --select";
const INTAKE_REUSABLE = /^melodic-software\/ci-workflows\/\.github\/workflows\/intake-triage\.yml@main$/;
function orBranches(expression) {
  const branches = [];
  let depth = 0;
  let quoted = false;
  let start = 0;
  for (let i = 0; i < expression.length; i++) {
    const c = expression[i];
    if (c === "'") quoted = !quoted;
    else if (quoted) continue;
    else if (c === "(") depth++;
    else if (c === ")") depth--;
    else if (depth === 0 && expression.startsWith("||", i)) {
      branches.push(expression.slice(start, i).trim());
      start = i + 2;
      i++;
    }
  }
  return branches.length > 0 ? [...branches, expression.slice(start).trim()] : [];
}
function everyBranchSameRepo(expression) {
  const branches = orBranches(expression);
  return branches.length > 1 && branches.every((branch) => {
    const terms = ifTerms(branch.replace(/^\((.*)\)$/, "$1"));
    return terms.includes(DISPATCH) || terms.some(isSameRepoTerm);
  });
}
const FACTORY_GATE_REUSABLE = "$/.github/workflows/_factory-gate.yml";
function jobGates(doc, job) {
  const gates = new Set();
  const needs = [job.needs ?? []].flat();
  if (typeof job.if === "string" && everyBranchSameRepo(job.if.replace(/^\s*\$\{\{([\s\S]*)\}\}\s*$/, "$1").replace(/\s+/g, " ").trim())) gates.add("same-repo");
  for (const term of ifTerms(job.if)) {
    if (isSameRepoTerm(term) || term === DISPATCH) gates.add("same-repo");
    if (/^\(.*\)$/.test(term) && everyBranchSameRepo(term.slice(1, -1))) gates.add("same-repo");
    const [, succeeded] = term.match(/^needs\.([\w-]+)\.(?:result == 'success'|outputs\.[\w-]+ == '[^']+')$/) ?? [];
    if (needs.includes(succeeded) && doc.jobs?.[succeeded]) for (const gate of jobGates(doc, doc.jobs[succeeded])) gates.add(gate);
    const [, need, output] = term.match(/^needs\.([\w-]+)\.outputs\.([\w-]+) == 'true'$/) ?? [];
    if (!needs.includes(need)) continue;
    const gateJob = doc.jobs?.[need] ?? {};
    if (gateJob.uses === FACTORY_GATE_REUSABLE && output === "proceed") {
      const reusable = workflow("_factory-gate.yml");
      const wfOut = String(reusable.on?.workflow_call?.outputs?.proceed?.value ?? "").trim();
      const jobOut = String(reusable.jobs?.gate?.outputs?.proceed ?? "").trim();
      const [, innerStepId] = jobOut.match(/^\$\{\{\s*steps\.([\w-]+)\.outputs\.proceed\s*\}\}$/) ?? [];
      if (
        wfOut === "${{ jobs.gate.outputs.proceed }}" &&
        innerStepId &&
        (reusable.jobs?.gate?.steps ?? []).some((step) => step.id === innerStepId && step.uses === TRUSTED_TRIGGER)
      ) {
        gates.add("author");
      }
    }
    const [, stepId] =
      String(gateJob.outputs?.[output] ?? "").match(/^\$\{\{\s*steps\.([\w-]+)\.outputs\.proceed\s*(?:== 'true' && [^|]+)?\}\}$/) ?? [];
    if (stepId && (gateJob.steps ?? []).some((step) => step.id === stepId && step.uses === TRUSTED_TRIGGER)) gates.add("author");
    const [, selectId] = String(gateJob.outputs?.[output] ?? "").match(/^\$\{\{\s*steps\.([\w-]+)\.outputs\.elaborate\s*\}\}$/) ?? [];
    if (selectId && (gateJob.steps ?? []).some((step) => step.id === selectId && String(step.run ?? "").split("\n").some((line) => line.trim() === ELABORATE_SELECT))) gates.add("author");
  }
  if (INTAKE_REUSABLE.test(String(job.uses ?? "")) && String(job.with?.["allowed-author-ids"] ?? "").trim() !== "") gates.add("author");
  if (job.uses === READ_RUNNER && job.with?.["issue-verdict"] === true) gates.add("author");
  return [...gates].sort();
}
function gatedTriggerJobs(files = workflowFiles(), load = workflow) {
  const jobs = new Map();
  for (const [key, { doc, job }] of claudeSecretJobs(files, load)) {
    if (hasGatedTrigger(workflowTriggers(doc))) jobs.set(key, jobGates(doc, job));
  }
  return jobs;
}

test("a job left out of the lane catalog as a key presence check only asks whether a Claude secret is set, and runs no model", () => {
  for (const key of KEY_PRESENCE_CHECKS) {
    const [file, id] = key.split(" ");
    const job = workflow(file).jobs?.[id];
    assert.ok(job, `${key} exists`);
    assert.ok(claudeReads(job).length > 0, `${key} checks a Claude secret's presence, or it needs no entry`);
    assert.deepEqual(claudeReads(withoutPresenceChecks(job)), [], `${key} reads no Claude secret's value`);
    assert.equal(job.uses, undefined, `${key} calls no reusable workflow`);
    for (const launcher of ["run-claude-cli", "claude-code-action", "claude-cli"]) {
      assert.ok(!(job.steps ?? []).some((step) => isLauncherStep(step, launcher)), `${key} has no ${launcher} step`);
    }
    assert.ok(!catalogLanes().some(({ key: lane }) => lane === key), `${key} is not also a catalog lane`);
  }
  const reader = { steps: [{ env: { KEY: "${{ secrets.EVALS_CLAUDE_API_KEY }}" } }] };
  const presence = { steps: [{ with: { "credential-set": "${{ secrets.EVALS_CLAUDE_API_KEY != '' }}" } }] };
  assert.deepEqual(claudeReads(withoutPresenceChecks(reader)), ["EVALS_CLAUDE_API_KEY"], "a value read stays a read");
  assert.deepEqual(claudeReads(withoutPresenceChecks(presence)), [], "a presence check is not a read");
});

test("lane-funding.json validates against its schema", () => {
  const validate = new Ajv2020({ allErrors: true, strict: true }).compile(JSON.parse(read("../../lane-funding.schema.json")));
  assert.ok(validate(fundingCatalog()), JSON.stringify(validate.errors));
});

test("every job that reads a Claude secret is a catalog lane, and every catalog lane is a job that reads the secrets it lists", () => {
  const jobs = claudeSecretJobs();
  const lanes = catalogLanes();
  assert.equal(new Set(lanes.map(({ key }) => key)).size, lanes.length, "a job is one lane");
  assert.deepEqual(lanes.map(({ key }) => key).sort(), [...jobs.keys()].sort());
  for (const { lane, key } of lanes) {
    const { job, names } = jobs.get(key);
    assert.deepEqual([...lane.currentSecrets].sort(), names, key);
    const steps = (job.steps ?? []).map((step) => String(step.uses ?? ""));
    if (steps.some((uses) => uses.includes("/run-claude-cli@"))) assert.equal(lane.launcher, "run-claude-cli", key);
    if (steps.some((uses) => uses.startsWith("anthropics/claude-code-action@"))) assert.equal(lane.launcher, "claude-code-action", key);
  }
});

const FALLBACK_SECRET = "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN";
const FALLBACK_REUSABLE = /^melodic-software\/ci-workflows\/\.github\/workflows\/(?:intake-triage|pr-review-cli)\.yml@main$/;
const FACTORY_REUSABLE = /^melodic-software\/ci-workflows\/\.github\/workflows\/factory-(?:intake|dossier|work|pr-pipeline(?:-unblock)?|sweep)\.yml@main$/;
const EVAL_PASS_REUSABLE = "./.github/workflows/maintenance-measure-skill-edit-pass.yml";
const EVAL_LEG_REUSABLE = "./.github/workflows/pr-run-plugin-evals-leg.yml";
const LEG_REUSABLES = new Set([EVAL_PASS_REUSABLE, EVAL_LEG_REUSABLE, "./.github/workflows/maintenance-scan-architecture-find.yml", "./.github/workflows/work-prototype-issue-build.yml"]);
const FALLBACK_VALUE = `\${{ secrets.${FALLBACK_SECRET} }}`;
const EVAL_RUN = /^\s*claude plugin eval /m;
const isEvalLegStep = (step, job) =>
  isLauncherStep(step, "claude-cli") &&
  (EVAL_RUN.test(step.run) || (step.id === "probe" && /^\s*claude -p /m.test(step.run) && (job.steps ?? []).some((s) => EVAL_RUN.test(String(s.run ?? "")))));
const evalLegReadsFallback = (job) => {
  const readers = (job.steps ?? []).filter((step) => claudeReads(withoutPresenceChecks(step)).includes(FALLBACK_SECRET));
  return readers.length > 0 && readers.every((step) => isEvalLegStep(step, job) && step.env?.CLAUDE_CODE_OAUTH_TOKEN === FALLBACK_VALUE);
};
const SINGLE_SECRET_LEG_REUSABLES = new Set(["./.github/workflows/pr-rate-merge-risk-leg.yml", "./.github/workflows/post-merge-test-mutation-leg.yml", "./.github/workflows/intake-triage-elaborate-leg.yml", "./.github/workflows/maintenance-scan-architecture-find-leg.yml"]);
const readsFallback = (job) =>
  ((FALLBACK_REUSABLE.test(String(job.uses ?? "")) || FACTORY_REUSABLE.test(String(job.uses ?? ""))) && job.secrets?.[FALLBACK_SECRET] === FALLBACK_VALUE) ||
  (LEG_REUSABLES.has(job.uses) && job.secrets?.[FALLBACK_SECRET] === FALLBACK_VALUE) ||
  (job.uses === "./.github/workflows/pr-unblock-handoff.yml" &&
    job.secrets?.["fallback-claude-code-oauth-token"] === FALLBACK_VALUE &&
    !claudeReads(withoutPresenceChecks(workflow("pr-unblock-handoff.yml").jobs.handoff)).includes("fallback-claude-code-oauth-token")) ||
  (job.steps ?? []).some((step) => isLauncherStep(step, "run-claude-cli") && step.with?.["fallback-token"] === FALLBACK_VALUE) ||
  evalLegReadsFallback(job) ||
  (job.uses === READ_RUNNER && job.with?.fallback === "fallback" && job.secrets?.["fallback-claude-code-oauth-token"] === FALLBACK_VALUE) ||
  (SINGLE_SECRET_LEG_REUSABLES.has(job.uses) && job.with?.leg === "fallback" && job.secrets?.credential === FALLBACK_VALUE) ||
  (claudeReads(job).includes(FALLBACK_SECRET) && !claudeReads(withoutPresenceChecks(job)).includes(FALLBACK_SECRET));
test("the fallback token is allowed only in a plugin eval leg's eval and probe steps", () => {
  const token = { CLAUDE_CODE_OAUTH_TOKEN: FALLBACK_VALUE };
  const evalStep = { name: "Run the pass", env: token, run: "set -e\nclaude plugin eval x --json r.json" };
  const probe = { name: "Probe", id: "probe", env: token, run: 'claude -p "probe" --output-format stream-json' };
  const other = { name: "Ask", env: token, run: 'claude -p "summarize the diff"' };
  const presence = { name: "Check", env: { P: `\${{ secrets.${FALLBACK_SECRET} != '' }}` }, run: "true" };
  assert.equal(readsFallback({ steps: [presence, probe, evalStep] }), true, "an eval leg");
  assert.equal(readsFallback({ steps: [evalStep] }), true, "an eval leg with no probe");
  assert.equal(readsFallback({ steps: [other] }), false, "a claude -p step that runs no eval");
  assert.equal(readsFallback({ steps: [probe] }), false, "a probe in a job that runs no eval");
  assert.equal(readsFallback({ steps: [probe, evalStep, other] }), false, "an eval leg with another step on the token");
  assert.equal(readsFallback({ steps: [{ ...evalStep, env: { ANY_NAME: FALLBACK_VALUE } }] }), false, "the token under another name");
});

test("every catalog lane reads only its role's secrets, and every role: it passes is its role", () => {
  const jobs = claudeSecretJobs();
  for (const { role, lane, key } of catalogLanes()) {
    const { job } = jobs.get(key);
    const fallback = readsFallback(job);
    for (const name of lane.currentSecrets) {
      assert.ok([role.keySecret, role.tokenSecret, ...(fallback ? [FALLBACK_SECRET] : [])].includes(name), `${key} reads ${name}`);
    }
    const roles = [job.with?.role, ...(job.steps ?? []).map((step) => step.with?.role)].filter((value) => value !== undefined);
    for (const value of roles) assert.equal(value, role.id, key);
  }
  const workflowRoles = new Map();
  for (const { role, lane } of catalogLanes()) workflowRoles.set(lane.workflow, [...new Set([...(workflowRoles.get(lane.workflow) ?? []), role.id])]);
  for (const [file, ids] of workflowRoles) {
    if (ids.length !== 1) continue;
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      if (job?.uses === READ_RUNNER || job?.uses === "./.github/workflows/pr-run-activity-write.yml") assert.equal(job.with?.role, ids[0], `${file} ${id}`);
    }
  }
});

test("a job reads a Claude API key only when its catalog lane runs on run-claude-cli or is a plugin eval leg", () => {
  const lanes = new Map(catalogLanes().map(({ lane, key }) => [key, lane]));
  const keyed = [...claudeSecretJobs()].filter(([, { names }]) => names.some(isApiKey));
  assert.ok(keyed.length > 0);
  for (const [key, { job }] of keyed) {
    const launcher = lanes.get(key)?.launcher;
    if (launcher === "claude-cli") {
      const evalRun = (job.steps ?? []).some((step) => isLauncherStep(step, "claude-cli") && /^\s*claude plugin eval /m.test(step.run));
      assert.ok(evalRun || job.uses === EVAL_PASS_REUSABLE || job.uses === EVAL_LEG_REUSABLE, `${key} reads a key but runs no claude plugin eval`);
    } else {
      assert.equal(launcher, "run-claude-cli", key);
    }
  }
});

test("a Claude credential reaches only the launcher step of its catalog lane", () => {
  const jobs = claudeSecretJobs();
  for (const { lane, key } of catalogLanes()) {
    const { doc, job } = jobs.get(key);
    assert.deepEqual(strayClaudeReaders({ doc, job }, lane.launcher), [], key);
  }
});

test("the Claude credential scan sees every form a secret can be read in", () => {
  const KEY = "REVIEWS_CLAUDE_API_KEY";
  const step = (env) => ({ jobs: { j: { steps: [{ name: "s", run: "true", env }] } } });
  const forms = {
    "secrets.NAME": [step({ K: `\${{ secrets.${KEY} }}` }), [KEY]],
    "secrets['NAME']": [step({ K: `\${{ secrets['${KEY}'] }}` }), [KEY]],
    'secrets["NAME"]': [step({ K: `\${{ secrets["${KEY}"] }}` }), [KEY]],
    "toJSON(secrets)": [step({ K: "${{ toJSON(secrets) }}" }), [ALL_SECRETS]],
    "secrets[expression]": [step({ K: "${{ secrets[matrix.name] }}" }), [ALL_SECRETS]],
    "if: toJSON(secrets)": [{ jobs: { j: { if: "toJSON(secrets) != ''", steps: [] } } }, [ALL_SECRETS]],
    "secrets: inherit": [{ jobs: { j: { uses: "./.github/workflows/x.yml", secrets: "inherit" } } }, [ALL_SECRETS]],
    "reusable secrets mapping": [{ jobs: { j: { uses: "./.github/workflows/x.yml", secrets: { k: `\${{ secrets.${KEY} }}` } } } }, [KEY]],
    "workflow env": [{ env: { K: `\${{ secrets.${KEY} }}` }, jobs: { j: { steps: [{ run: "true" }] } } }, [KEY]],
    "ANTHROPIC_ secret name": [step({ K: "${{ secrets.ANTHROPIC_API_KEY }}" }), ["ANTHROPIC_API_KEY"]],
    "mixed-case context": [step({ K: `\${{ Secrets.${KEY} }}` }), [KEY]],
    "lowercase secret name": [step({ K: "${{ secrets.reviews_claude_api_key }}" }), ["reviews_claude_api_key"]],
    "lowercase bracket name": [step({ K: "${{ secrets['anthropic_api_key'] }}" }), ["anthropic_api_key"]],
    "mixed-case toJSON(Secrets)": [step({ K: "${{ toJSON(SECRETS) }}" }), [ALL_SECRETS]],
    "mixed-case secrets: inherit": [{ jobs: { j: { uses: "./.github/workflows/x.yml", Secrets: "inherit" } } }, [ALL_SECRETS]],
    "job env ANTHROPIC_ name": [{ jobs: { j: { env: { ANTHROPIC_API_KEY: "x" }, steps: [{ run: "true" }] } } }, ["ANTHROPIC_API_KEY"]],
    "lowercase anthropic_ env name": [step({ anthropic_api_key: "x" }), ["anthropic_api_key"]],
    "ANTHROPIC_ env name": [step({ ANTHROPIC_API_KEY: "${{ secrets.OTHER }}" }), ["ANTHROPIC_API_KEY"]],
    "workflow env ANTHROPIC_ name": [{ env: { ANTHROPIC_AUTH_TOKEN: "x" }, jobs: { j: { steps: [{ run: "true" }] } } }, ["ANTHROPIC_AUTH_TOKEN"]],
  };
  for (const [form, [doc, expected]] of Object.entries(forms)) {
    assert.deepEqual([...claudeSecretJobs(["f.yml"], () => doc).values()].flatMap(({ names }) => names), expected, form);
  }
  const quiet = { jobs: { j: { steps: [{ run: "echo secrets", env: { T: "${{ secrets.SCAN_CARRIER_PRIVATE_KEY }}" } }] } } };
  assert.equal(claudeSecretJobs(["f.yml"], () => quiet).size, 0);
});

test("the stray-reader check names an extra step and an env that reaches every step", () => {
  const launcher = { uses: "melodic-software/ci-workflows/.github/actions/run-claude-cli@abc", with: { "api-key": "${{ secrets.REVIEWS_CLAUDE_API_KEY }}" } };
  const extra = { name: "extra", run: "true", env: { K: "${{ secrets.REVIEWS_CLAUDE_API_KEY }}" } };
  const check = (doc, job) => strayClaudeReaders({ doc, job }, "run-claude-cli");
  assert.deepEqual(check({}, { steps: [launcher] }), []);
  assert.deepEqual(check({}, { steps: [launcher, extra] }), ["step extra"]);
  const other = { ...launcher, name: "other-owner", uses: "someone-else/ci-workflows/.github/actions/run-claude-cli@abc" };
  assert.deepEqual(check({}, { steps: [other] }), ["step other-owner"], "the launcher is pinned to its owner");
  const chunks = { ...launcher, name: "chunks", uses: "melodic-software/ci-workflows/.github/actions/run-review-chunks@abc" };
  assert.deepEqual(check({}, { steps: [launcher, chunks] }), [], "run-review-chunks runs run-claude-cli's leg per chunk");
  assert.deepEqual(check({}, { steps: [{ ...chunks, uses: "someone-else/ci-workflows/.github/actions/run-review-chunks@abc" }] }), ["step chunks"]);
  assert.deepEqual(strayClaudeReaders({ doc: {}, job: { steps: [chunks] } }, "claude-code-action"), ["step chunks"], "only a run-claude-cli lane takes it");
  assert.deepEqual(check({ env: { ANTHROPIC_AUTH_TOKEN: "x" } }, { steps: [launcher] }), ["workflow env"]);
  assert.deepEqual(check({}, { env: { ANTHROPIC_API_KEY: "x" }, steps: [launcher] }), ["job env"]);
  const cli = { name: "eval", run: "set -e\nclaude plugin eval x", env: { CLAUDE_CODE_OAUTH_TOKEN: "${{ secrets.AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN }}" } };
  const sibling = { name: "sibling", run: "echo hi", env: cli.env };
  assert.deepEqual(strayClaudeReaders({ doc: {}, job: { steps: [cli] } }, "claude-cli"), []);
  assert.deepEqual(strayClaudeReaders({ doc: {}, job: { steps: [cli, sibling] } }, "claude-cli"), ["step sibling"], "a run step that does not invoke claude is no launcher");
  assert.deepEqual(check({}, { env: extra.env, steps: [launcher] }), ["job env"]);
  assert.deepEqual(check({ env: extra.env }, { steps: [launcher] }), ["workflow env"]);
  assert.deepEqual(check({}, { steps: [{ ...launcher, name: "wrong", uses: "actions/checkout@abc" }] }), ["step wrong"]);
  const presence = { name: "presence", run: "true", if: "secrets.REVIEWS_CLAUDE_API_KEY != ''", env: { P: "${{ secrets.REVIEWS_CLAUDE_API_KEY != '' }}" } };
  assert.deepEqual(check({}, { steps: [presence, launcher] }), [], "whether a secret is set is not the secret");
  const value = { ...presence, env: { P: "${{ secrets.REVIEWS_CLAUDE_API_KEY != '' && secrets.REVIEWS_CLAUDE_API_KEY }}" } };
  assert.deepEqual(check({}, { steps: [value, launcher] }), ["step presence"]);
});

test("an either-or gate shows same-repo only when every branch is a dispatch or holds the head repository", () => {
  const prt = "(github.event_name == 'workflow_run' && github.event.workflow_run.head_repository.full_name == github.repository)";
  const open = "(github.event_name == 'workflow_run' && github.event.workflow_run.event == 'pull_request')";
  const dispatch = "(github.event_name == 'workflow_dispatch' && github.ref == 'refs/heads/main')";
  assert.deepEqual(jobGates({}, { if: `${dispatch} || ${prt}` }), ["same-repo"]);
  assert.deepEqual(jobGates({}, { if: `${dispatch} || ${open}` }), []);
  const doc = { jobs: { gate: { if: `${dispatch} || ${prt}` }, open: { if: `${dispatch} || ${open}` } } };
  assert.deepEqual(jobGates(doc, { needs: "gate", if: "needs.gate.outputs.next-leg == 'fallback'" }), ["same-repo"]);
  assert.deepEqual(jobGates(doc, { needs: "open", if: "needs.open.result == 'success'" }), []);
});

test("each catalog lane names its workflow's triggers, and the gate its job shows", () => {
  const jobs = claudeSecretJobs();
  for (const { lane, key } of catalogLanes()) {
    const { doc, job } = jobs.get(key);
    assert.deepEqual([...lane.triggers].sort(), workflowTriggers(doc), key);
    if (lane.gate !== undefined) assert.ok(jobGates(doc, job).includes(lane.gate), `${key} shows no ${lane.gate} gate`);
  }
});

test("a pull_request_target, issues, issue_comment or workflow_run job that holds a Claude credential shows an author or same-repo gate", () => {
  const jobs = gatedTriggerJobs();
  for (const [key, gates] of jobs) assert.notDeepEqual(gates, [], `${key} holds a Claude credential with no author or same-repo gate`);
  const gatedLanes = catalogLanes().filter(({ lane }) => hasGatedTrigger(lane.triggers));
  assert.deepEqual([...jobs.keys()].sort(), gatedLanes.map(({ key }) => key).sort());
});

test("the trigger-gate check names an ungated job and accepts only the lanes' gate shapes", () => {
  const launcher = { uses: "anthropics/claude-code-action@abc", with: { claude_code_oauth_token: "${{ secrets.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN }}" } };
  const admit = (step = { id: "gate", uses: TRUSTED_TRIGGER }) => ({ outputs: { proceed: "${{ steps.gate.outputs.proceed }}" }, steps: [step] });
  const gates = (on, jobs) => Object.fromEntries(gatedTriggerJobs(["f.yml"], () => ({ on, jobs })));
  const intake = (uses, ids) => ({ uses, with: { "allowed-author-ids": ids }, secrets: { CLAUDE_CODE_OAUTH_TOKEN: "${{ secrets.AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN }}" } });
  const AT_MAIN = "melodic-software/ci-workflows/.github/workflows/intake-triage.yml@main";
  const cases = {
    "ungated issues job": [{ issues: { types: ["labeled"] } }, { run: { steps: [launcher] } }, { "f.yml run": [] }],
    "ungated issue_comment job": [{ issue_comment: { types: ["created"] } }, { run: { steps: [launcher] } }, { "f.yml run": [] }],
    "ungated pull_request_target job": [{ pull_request_target: {} }, { run: { steps: [launcher] } }, { "f.yml run": [] }],
    "ungated workflow_run job": [{ workflow_run: {} }, { run: { steps: [launcher] } }, { "f.yml run": [] }],
    "on: as a string": ["issues", { run: { steps: [launcher] } }, { "f.yml run": [] }],
    "on: as a list": [["push", "workflow_run"], { run: { steps: [launcher] } }, { "f.yml run": [] }],
    "same-repo if:": [{ workflow_run: {} }, { run: { if: `github.ref == 'refs/heads/main' && ${SAME_REPO}`, steps: [launcher] } }, { "f.yml run": ["same-repo"] }],
    "same-repo pull_request_target if:": [{ pull_request_target: {} }, { run: { if: `${SAME_REPO_PR} && !github.event.pull_request.draft`, steps: [launcher] } }, { "f.yml run": ["same-repo"] }],
    "same-repo inside an ||": [{ workflow_run: {} }, { run: { if: `github.event_name == 'push' || ${SAME_REPO}`, steps: [launcher] } }, { "f.yml run": [] }],
    "same-repo beside a top-level ||": [{ workflow_run: {} }, { run: { if: `${SAME_REPO} && a || b`, steps: [launcher] } }, { "f.yml run": [] }],
    "dispatch-only if:": [{ workflow_run: {} }, { run: { if: `vars.X == 'false' && ${DISPATCH} && inputs.y == 'z'`, steps: [launcher] } }, { "f.yml run": ["same-repo"] }],
    "dispatch beside a top-level ||": [{ workflow_run: {} }, { run: { if: `${DISPATCH} && a || b`, steps: [launcher] } }, { "f.yml run": [] }],
    "dispatch compared unequal": [{ workflow_run: {} }, { run: { if: "github.event_name != 'workflow_dispatch'", steps: [launcher] } }, { "f.yml run": [] }],
    "check-trusted-trigger in a needed job": [{ issues: {} }, { admit: admit(), run: { needs: ["admit"], if: "needs.admit.outputs.proceed == 'true'", steps: [launcher] } }, { "f.yml run": ["author"] }],
    "a gate job outside needs": [{ issues: {} }, { admit: admit(), run: { if: "needs.admit.outputs.proceed == 'true'", steps: [launcher] } }, { "f.yml run": [] }],
    "another action's proceed": [{ issues: {} }, { admit: admit({ id: "gate", uses: "./.base/.github/actions/check-kill-switch" }), run: { needs: "admit", if: "needs.admit.outputs.proceed == 'true'", steps: [launcher] } }, { "f.yml run": [] }],
    "the gate's proceed && another check": [{ issues: {} }, { admit: { ...admit(), outputs: { proceed: "${{ steps.gate.outputs.proceed == 'true' && steps.more.outputs.proceed == 'true' }}" } }, run: { needs: "admit", if: "needs.admit.outputs.proceed == 'true'", steps: [launcher] } }, { "f.yml run": ["author"] }],
    "the gate's proceed || another check": [{ issues: {} }, { admit: { ...admit(), outputs: { proceed: "${{ steps.gate.outputs.proceed == 'true' || steps.more.outputs.proceed == 'true' }}" } }, run: { needs: "admit", if: "needs.admit.outputs.proceed == 'true'", steps: [launcher] } }, { "f.yml run": [] }],
    "a gate output compared to false": [{ issues: {} }, { admit: admit(), run: { needs: "admit", if: "needs.admit.outputs.proceed != 'true'", steps: [launcher] } }, { "f.yml run": [] }],
    "the intake reusable at main with author ids": [{ issues: {} }, { triage: intake(AT_MAIN, "${{ needs.x.outputs.human-ids }}") }, { "f.yml triage": ["author"] }],
    "the intake reusable with no author ids": [{ issues: {} }, { triage: intake(AT_MAIN, "") }, { "f.yml triage": [] }],
    "an intake reusable from another owner": [{ issues: {} }, { triage: intake(AT_MAIN.replace("melodic-software", "someone-else"), "1") }, { "f.yml triage": [] }],
    "an intake reusable at a ref other than main": [{ issues: {} }, { triage: intake(AT_MAIN.replace(/@.*/, "@feature"), "1") }, { "f.yml triage": [] }],
    "a factory reusable on issues with no gate": [{ issues: {} }, { intake: { uses: "melodic-software/ci-workflows/.github/workflows/factory-intake.yml@main", secrets: { CLAUDE_API_KEY: "${{ secrets.ISSUE_LANE_CLAUDE_API_KEY }}" } } }, { "f.yml intake": [] }],
    "a pull_request job": [{ pull_request: {} }, { run: { steps: [launcher] } }, {}],
    "a gated trigger with no Claude credential": [{ issues: {} }, { run: { steps: [{ run: "true" }] } }, {}],
  };
  for (const [name, [on, jobs, expected]] of Object.entries(cases)) assert.deepEqual(gates(on, jobs), expected, name);
});

const LANELESS_ROLES = ["intake", "pr-unblock", "pr-verify", "maintenance"];

test("each catalog role names its secrets from its prefix, and is keyed only with a run-claude-cli lane", () => {
  const roles = fundingCatalog().roles;
  assert.deepEqual(roles.filter((role) => role.lanes.length === 0).map((role) => role.id), LANELESS_ROLES, "only a role held assignable for later lanes holds none: maintenance, whose eval lanes moved to evals (melodic-software/architecture#235)");
  for (const role of roles) {
    assert.equal(role.secretPrefix, role.id.toUpperCase().replaceAll("-", "_"), role.id);
    assert.equal(role.keySecret, `${role.secretPrefix}_CLAUDE_API_KEY`, role.id);
    assert.equal(role.tokenSecret, `${role.secretPrefix}_CLAUDE_CODE_OAUTH_TOKEN`, role.id);
    if (role.keyed && role.lanes.length > 0) assert.ok(role.lanes.some((lane) => lane.launcher === "run-claude-cli"), role.id);
  }
});

test("no workflow step references both Claude secrets or sets CLAUDE_CODE_ENTRYPOINT, and claude-code-action gets no API key", () => {
  for (const file of workflowFiles()) {
    const doc = workflow(file);
    assert.ok(!Object.hasOwn(doc.env ?? {}, "CLAUDE_CODE_ENTRYPOINT"), file);
    for (const [id, job] of Object.entries(doc.jobs ?? {})) {
      assert.ok(!Object.hasOwn(job.env ?? {}, "CLAUDE_CODE_ENTRYPOINT"), `${file} ${id}`);
      for (const step of job.steps ?? []) {
        const names = stepSecrets(step);
        const both = names.some((name) => /api[-_]key/i.test(name)) && names.some((name) => /oauth[-_]token/i.test(name));
        assert.ok(!both, `${file} ${id} ${step.name}: ${names.join(", ")}`);
        assert.ok(!Object.hasOwn(step.env ?? {}, "CLAUDE_CODE_ENTRYPOINT"), `${file} ${id} ${step.name}`);
        if (String(step.uses ?? "").startsWith("anthropics/claude-code-action@")) {
          assert.doesNotMatch(JSON.stringify(step.with ?? {}), /api[-_]key/i, `${file} ${id} ${step.name}`);
        }
      }
    }
  }
});


test("no run-claude-cli plugin-dirs or add-dirs value names runner.temp, RUNNER_TEMP or /proc", () => {
  const launchers = [];
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      for (const step of job.steps ?? []) {
        if (!String(step.uses ?? "").includes("/run-claude-cli@")) continue;
        launchers.push(`${file} ${id} ${step.id}`);
        for (const input of ["plugin-dirs", "add-dirs"]) {
          assert.doesNotMatch(String(step.with?.[input] ?? ""), /runner\.temp|RUNNER_TEMP|\/proc/, `${file} ${id} ${input}`);
        }
      }
    }
  }
  assert.ok(launchers.some((entry) => entry.startsWith("upstream-apply-changelog.yml ")), launchers.join(", "));
});

test("every run-claude-cli step pin in this repo's workflows passes --permission-prompts none", async () => {
  const files = new Set();
  const pins = new Set();
  const modes = new Set();
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      for (const step of job.steps ?? []) {
        const uses = String(step.uses ?? "");
        if (!uses.includes("/run-claude-cli@")) continue;
        const sha = uses.slice(uses.indexOf("@") + 1);
        files.add(file);
        assert.equal(sha, "main", `${file} ${id} ${step.id} tracks main`);
        pins.add(sha);
        const mode = String(step.with?.["permission-mode"] ?? "");
        if (/^[A-Za-z]+$/.test(mode)) modes.add(mode);
      }
    }
  }
  for (const file of ["upstream-apply-changelog.yml"]) assert.ok(files.has(file), [...files].join(", "));
  assert.ok(modes.size > 0, "a launcher step names its permission-mode");
  for (const pin of pins) {
    const { cliArgs } = await contractAtPin(pin);
    for (const permissionMode of new Set([...modes, "default"]))
      for (const sandbox of [true, false])
        for (const effort of ["", "high"])
          for (const list of [[], ["Read"]]) {
            const dirs = list.length ? ["/w/p"] : [];
            const args = cliArgs({ model: "opus", effort, maxTurns: "5", permissionMode, sandbox, tools: list, jsonSchema: list.length ? "{}" : "", disallowedTools: list, allowedTools: list, pluginDirs: dirs, addDirs: dirs });
            const at = args.indexOf("--permission-prompts");
            assert.ok(at >= 0 && args[at + 1] === "none", `${pin} cliArgs (${permissionMode}, sandbox ${sandbox}, effort "${effort}", ${list.length} tools): ${args.join(" ")}`);
          }
  }
});

const STATUS_WRITE_RETRY_SECONDS = 7;

test("aggregate-results' contract-only default at ci-status's pin is the docs-only gate's CONTRACT_ONLY_PREDICATE, and no caller overrides it", async () => {
  const job = workflow("pr-require-checks.yml").jobs["ci-status"];
  const composite = ".github/actions/pr-require-checks/report-ci-status";
  const step = job.steps.find((s) => String(s.uses ?? "").startsWith(`melodic-software/ci-workflows/${composite}@`));
  assert.ok(step, "ci-status runs report-ci-status");
  const pin = step.uses.split("@")[1];
  assert.equal(step.with?.["contract-only"], undefined, "ci-status passes no contract-only to report-ci-status");
  const report = parse(await fetchAtPin(pin, `${composite}/action.yml`));
  const aggregateStep = report.runs.steps.find((s) => s.uses === "$/.github/actions/pr-require-checks/aggregate-results");
  assert.ok(aggregateStep, `report-ci-status at ${pin} runs aggregate-results`);
  const passed = aggregateStep.with?.["contract-only"];
  const resolved = passed === undefined ? undefined : String(passed).match(/^\$\{\{\s*inputs\.contract-only\s*\}\}$/) ? report.inputs?.["contract-only"]?.default : passed;
  const aggregate = parse(await fetchAtPin(pin, ".github/actions/pr-require-checks/aggregate-results/action.yml"));
  const expected = resolved ?? aggregate.inputs?.["contract-only"]?.default;
  assert.ok(expected, `aggregate-results at ${pin} declares a contract-only default`);
  const gate = readFileSync(fileURLToPath(new URL("../../../scripts/check-docs-only-gate.sh", import.meta.url)), "utf8");
  const literal = gate.match(/^CONTRACT_ONLY_PREDICATE="((?:[^"\\]|\\.)*)"$/m)?.[1]?.replace(/\\(.)/g, "$1");
  assert.ok(literal, "check-docs-only-gate.sh sets CONTRACT_ONLY_PREDICATE");
  const unwrapped = String(expected).trim().replace(/^\$\{\{\s*([\s\S]*?)\s*\}\}$/, "$1");
  assert.equal(unwrapped, literal, `aggregate-results' contract-only at ${pin} drifted from CONTRACT_ONLY_PREDICATE: a drifted copy turns all-skipped lanes into a pass`);
});

test("report-ci-status's waits at ci-status's pin fit WAIT_BUDGET_SECONDS.step each and GH_READ_MARGIN_SECONDS together", async () => {
  const job = workflow("pr-require-checks.yml").jobs["ci-status"];
  const composite = ".github/actions/pr-require-checks/report-ci-status";
  const [pin] = job.steps.map((step) => String(step.uses ?? "").match(new RegExp(`^melodic-software/ci-workflows/${composite}@(main)$`))?.[1]).filter(Boolean);
  assert.ok(pin, "ci-status runs report-ci-status at main");
  const action = async (path) => parse(await fetchAtPin(pin, `${path}/action.yml`));
  const waits = {};
  let rerun = 0;
  for (const step of (await action(composite)).runs.steps) {
    if (!step.uses?.startsWith("$/")) continue;
    const path = step.uses.slice(2);
    const { inputs } = await action(path);
    const value = (key) => Number(step.with?.[key] ?? inputs[key]?.default ?? 0);
    if (inputs["rate-limit-wait-seconds"]) waits[path.split("/").pop()] = value("rate-limit-wait-seconds");
    rerun += value("rerun-wait-seconds");
  }
  for (const name of ["check-contract", "aggregate-results"]) assert.ok(name in waits, `report-ci-status at ${pin} runs ${name} with a rate-limit-wait-seconds input`);
  for (const [name, seconds] of Object.entries(waits)) {
    assert.ok(seconds <= WAIT_BUDGET_SECONDS.step, `${name}'s rate-limit-wait-seconds at ${pin} is ${seconds}, over WAIT_BUDGET_SECONDS.step ${WAIT_BUDGET_SECONDS.step}`);
  }
  const delays = (await fetchAtPin(pin, ".github/actions/pr-require-checks/aggregate-results/run.sh")).match(/^OWN_GATE_RETRY_DELAYS='([0-9 ]+)'$/m)?.[1];
  assert.ok(delays, `aggregate-results/run.sh at ${pin} sets OWN_GATE_RETRY_DELAYS`);
  const ownGate = delays.split(" ").reduce((sum, seconds) => sum + Number(seconds), 0);
  const margin = job.env.GH_READ_MARGIN_SECONDS;
  const total = Object.values(waits).reduce((sum, seconds) => sum + seconds, rerun + ownGate + STATUS_WRITE_RETRY_SECONDS);
  assert.ok(
    total <= margin,
    `report-ci-status's rate-limit waits ${JSON.stringify(waits)}, ${rerun} s rerun wait, ${ownGate} s own-gate retries and ${STATUS_WRITE_RETRY_SECONDS} s status writes at ${pin} total ${total} s, over GH_READ_MARGIN_SECONDS ${margin}`,
  );
});


test("API_BUDGET_HOLD is set step by step, only where the script holds, and never on a gate", () => {
  const GATES = /check-trusted-trigger|check-kill-switch|--check-closer/;
  const held = [];
  for (const file of readdirSync(new URL("../../workflows/", import.meta.url)).filter((name) => /\.ya?ml$/.test(name))) {
    const doc = workflow(file);
    assert.equal(doc.env?.API_BUDGET_HOLD, undefined, `${file}: workflow-level API_BUDGET_HOLD`);
    for (const [id, job] of Object.entries(doc.jobs ?? {})) {
      assert.equal(job.env?.API_BUDGET_HOLD, undefined, `${file} ${id}: job-level API_BUDGET_HOLD`);
      for (const step of job.steps ?? []) {
        if (step.env?.API_BUDGET_HOLD === undefined) continue;
        assert.equal(step.env.API_BUDGET_HOLD, "1", `${file} ${id}: ${step.name}`);
        assert.doesNotMatch(`${step.uses ?? ""} ${step.run ?? ""}`, GATES, `${file} ${id}: ${step.name} is a gate`);
        held.push(`${file} ${id}: ${step.name}`);
      }
    }
  }
  for (const dir of readdirSync(new URL("..", import.meta.url)).sort()) {
    const file = new URL(`../${dir}/action.yml`, import.meta.url);
    if (!existsSync(file)) continue;
    for (const step of parse(readFileSync(file, "utf8")).runs?.steps ?? []) {
      if (step.env?.API_BUDGET_HOLD === undefined) continue;
      assert.equal(step.env.API_BUDGET_HOLD, "1", `${dir}/action.yml: ${step.name}`);
      assert.doesNotMatch(`${step.uses ?? ""} ${step.run ?? ""}`, GATES, `${dir}/action.yml: ${step.name} is a gate`);
      held.push(`actions/${dir}/action.yml: ${step.name}`);
    }
  }
  assert.deepEqual(held.sort(), []);
});
const runStep = (step, cwd, env) =>
  spawnSync("bash", ["--noprofile", "--norc", "-eo", "pipefail", "-c", step.run], { cwd, env: { PATH: process.env.PATH, ...env }, encoding: "utf8" });
const outputLines = (file) => Object.fromEntries(readFileSync(file, "utf8").split("\n").filter(Boolean).map((line) => [line.slice(0, line.indexOf("=")), line.slice(line.indexOf("=") + 1)]));
const CARRIER_HOLDERS = ["upstream-apply-changelog.yml", "maintenance-tidy-code-upkeep.yml", "maintenance-scan-architecture.yml"];
const CARRIER_SELECT = { "upstream-apply-changelog.yml": "select-release", "maintenance-tidy-code-upkeep.yml": "select-areas", "maintenance-scan-architecture.yml": "gate" };

test("the scan-carrier key is read by each holder's scan job decode step alone, and its environment is on that job alone", () => {
  const files = workflowFiles();
  for (const file of files) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      if (!(CARRIER_HOLDERS.includes(file) && id === "scan")) {
        assert.doesNotMatch(JSON.stringify(job), /SCAN_CARRIER_PRIVATE_KEY|scan-carrier-private-key/i, `${file} ${id}`);
      }
    }
  }
  for (const file of CARRIER_HOLDERS) {
    const intake = workflow(file).jobs;
    for (const [id, job] of Object.entries(intake)) {
      const steps = (job.steps ?? []).filter((step) => /scan-carrier-private-key|SCAN_CARRIER_PRIVATE_KEY/i.test(JSON.stringify(step)));
      assert.deepEqual(steps.map((step) => step.id), id === "scan" ? ["open"] : [], `${file} ${id}`);
    }
    const holder = intake.scan;
    const intakeOpen = holder.steps.find((s) => s.id === "open");
    assert.deepEqual(stepSecrets(intakeOpen), ["SCAN_CARRIER_PRIVATE_KEY"]);
    assert.equal(intakeOpen.with["private-key"], "${{ secrets.SCAN_CARRIER_PRIVATE_KEY }}");
    assert.equal(intakeOpen.env, undefined);
    assert.equal(intakeOpen.uses, "./.base/.github/actions/setup-maintenance-scan");
    assert.deepEqual(holder.permissions, { contents: "read" });
    assert.equal(holder["cache-mode"], "read");
    assert.ok(!holder.steps.some((step) => String(step.uses ?? "").includes("/run-claude-cli@")), `${file} scan runs no model`);
    const select = CARRIER_SELECT[file];
    assert.ok([holder.needs].flat().includes(select));
    assert.match(intake[select].if ?? "", /github\.ref == 'refs\/heads\/main'/);
  }
  const scanAction = parse(readFileSync(new URL("../setup-maintenance-scan/action.yml", import.meta.url), "utf8")).runs.steps;
  const keySteps = scanAction.filter((step) => /private-key/.test(JSON.stringify(step)));
  assert.deepEqual(keySteps.map((step) => step.id), ["open"], "setup-maintenance-scan hands the key to its open step alone");
  assert.equal(keySteps[0].uses, "./.base/.github/actions/open-lane-output");
  assert.equal(keySteps[0].with["private-key"], "${{ inputs.private-key }}");
  assert.equal(keySteps[0].env, undefined);
  for (const file of files) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      if (CARRIER_HOLDERS.includes(file) && id === "scan") assert.deepEqual(job.environment, { name: "pr-pipeline-scan-carrier", deployment: false }, `${file} ${id}`);
      else assert.doesNotMatch(JSON.stringify(job.environment ?? ""), /pr-pipeline-scan-carrier/, `${file} ${id}`);
    }
  }
});

test("every job naming an environment uses it for its secrets alone, with deployment: false", () => {
  const named = [];
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      if (job.environment === undefined) continue;
      named.push(`${file} ${id}`);
      assert.deepEqual(Object.keys(job.environment).sort(), ["deployment", "name"], `${file} ${id}`);
      assert.equal(job.environment.deployment, false, `${file} ${id}`);
    }
  }
  assert.ok(named.includes("release-publish-plugins.yml merge"), named.join(", "));
  assert.ok(named.includes("release-publish-plugins.yml build"), named.join(", "));
  assert.ok(named.includes("release-generate-dependabot-changelog-fragments.yml generate-changelog-fragments"), named.join(", "));
});
const B64URL = (n) => "AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_".repeat(Math.ceil(n / 38)).slice(0, n);
const GHS = ["ghs", `1234567_eyJ${B64URL(100)}.eyJ${B64URL(300)}.${B64URL(108)}`].join("_");
const utf16 = (text) => Buffer.from(text, "utf16le");
test("leak scan: the split-line pass joins patch hunk lines without their prefixes, and counts only a match across the join", async () => {
  const { deeperLeak: deeper } = await import(new URL("../../../lib/publish-gate.mjs", import.meta.url));
  const hunk = `diff --git a/a b/a\n--- a/a\n+++ b/a\n@@ -1 +1,2 @@\n+the token is ${GHS.slice(0, 2)}\n+${GHS.slice(2)}\n`;
  assert.equal(deeper(hunk, true), "GitHub token", "an added-hunk split joins without the + prefixes");
  assert.equal(deeper(hunk, false), null, "kept, the + prefix breaks the token");
  assert.equal(deeper(` ${GHS.slice(0, 2)}\n+${GHS.slice(2)}\n`, true), "GitHub token", "a context line joins an added line");
  assert.equal(deeper(`${GHS}\nnext line\n`, false), null);
  assert.equal(deeper(utf16(`x ${GHS}`).toString("latin1"), false), "GitHub token");
});
const FIX_CI_CALLS = ["fix-ci", "fix-ci-subscription", "fix-ci-fallback", "fix-ci-rung-up", "fix-ci-rung-up-subscription", "fix-ci-rung-up-fallback"];

const titled = (id) => id.split("-").map((word) => (word === "ci" ? "CI" : word[0].toUpperCase() + word.slice(1))).join(" ");
const callJob = (call, job) => `${titled(call)} / ${titled(job)}`;
const callJobId = (call, job) => `${call} / ${job}`;

function jobListing(posted, { reportSkipped = [], unallowed = [], calls = FIX_CI_CALLS, name = callJob } = {}) {
  const jobs = [{ name: titled("fix-ci-context"), conclusion: "success", steps: [] }];
  for (const call of calls) {
    jobs.push({
      name: name(call, "check-broker"),
      conclusion: "success",
      steps: [{ name: "Ask the broker whether the lane may run", conclusion: unallowed.includes(call) ? "skipped" : "success" }],
    });
    jobs.push({ name: name(call, "run"), conclusion: "success", steps: [{ name: "Post the check run", conclusion: "success" }] });
    const ran = !reportSkipped.includes(call);
    jobs.push({
      name: name(call, "report"),
      conclusion: ran ? "success" : "skipped",
      steps: ran ? [{ name: "Post the check run", conclusion: posted.includes(call) ? "success" : "skipped" }] : [],
    });
  }
  jobs.push({ name: name("fix-docs", "report"), conclusion: "success", steps: [{ name: "Post the check run", conclusion: "success" }] });
  return { total_count: jobs.length, jobs };
}

const HANDOFF_EVIDENCE = new URL("../../scripts/lib/handoff-evidence.sh", import.meta.url);
function readPosted(t, step, listing, { fail = false, delays = "0 0 0 0 0" } = {}) {
  const root = tempDir("fix-ci-posted-");
  t.after(() => rmSync(root, { recursive: true, force: true }));
  mkdirSync(join(root, "bin"));
  mkdirSync(join(root, ".base", ".github", "scripts", "lib"), { recursive: true });
  writeFileSync(join(root, ".base", ".github", "scripts", "lib", "handoff-evidence.sh"), readFileSync(HANDOFF_EVIDENCE));
  const listings = Array.isArray(listing) ? listing : [listing];
  listings.forEach((one, index) => writeFileSync(join(root, `listing-${index}.json`), JSON.stringify(one)));
  const calls = join(root, "calls");
  writeFileSync(
    join(root, "bin", "gh"),
    `#!/bin/bash\nprintf '%s\\n' "$*" >>"${calls}"\n${fail ? "exit 1\n" : ""}` +
      `n=$(($(wc -l <"${calls}") - 1)); [ "$n" -lt ${listings.length} ] || n=${listings.length - 1}\n` +
      `printf 'HTTP/2.0 200 OK\\r\\n\\r\\n'\ncat "${root}/listing-$n.json"\n`,
    { mode: 0o755 },
  );
  const output = join(root, "out");
  writeFileSync(output, "");
  const result = runStep(step, root, {
    PATH: `${join(root, "bin")}:${process.env.PATH}`,
    GITHUB_REPOSITORY: "o/r",
    GITHUB_RUN_ID: "99",
    GH_TOKEN: "x",
    GITHUB_OUTPUT: output,
    CALLS: step.env.CALLS,
    HANDOFF_EVIDENCE_DELAYS: delays,
  });
  return { status: result.status, outputs: outputLines(output), stdout: result.stdout, calls: existsSync(calls) ? readFileSync(calls, "utf8") : "" };
}
const lagging = (listing, conclusion = undefined) => ({
  ...listing,
  jobs: listing.jobs.map((job) => ({
    ...job,
    steps: conclusion === undefined ? [] : job.steps.map((step) => ({ ...step, conclusion })),
  })),
});
const withMarkers = (listing, allowedCalls) => ({
  ...listing,
  jobs: listing.jobs.flatMap((job) => {
    const call = job.name.endsWith(" / Check Broker") ? job.name.slice(0, -" / Check Broker".length) : null;
    const allowed = allowedCalls.map(titled).includes(call);
    return call === null ? [job] : [job, { name: `${call} / Record Broker Allow`, conclusion: allowed ? "success" : "skipped", steps: [] }];
  }),
});

test("handoff-evidence.sh: job-level evidence decides through a lagging listing, a step fact retries, and an unsettled one fails closed", (t) => {
  const read = { run: "bash .base/.github/scripts/lib/handoff-evidence.sh posted allowed", env: { GH_TOKEN: "${{ github.token }}", CALLS: FIX_CI_CALLS.join(" ") } };
  const handoff = withMarkers(jobListing([], { reportSkipped: FIX_CI_CALLS }), FIX_CI_CALLS);
  const empty = readPosted(t, read, lagging(handoff));
  assert.equal(empty.status, 0);
  assert.deepEqual(empty.outputs, { posted: "false", allowed: "true" });
  assert.equal(empty.calls.trim().split("\n").length, 1, "job-level evidence needs one read");
  assert.match(empty.stdout, /^handoff evidence: posted=false allowed=true \(1 read\)$/m);
  assert.doesNotMatch(empty.stdout, /::error::/);
  const killed = readPosted(t, read, lagging(withMarkers(jobListing([], { reportSkipped: FIX_CI_CALLS }), [])));
  assert.deepEqual(killed.outputs, { posted: "false", allowed: "false" });
  assert.equal(killed.calls.trim().split("\n").length, 1);
  const ran = withMarkers(jobListing(["fix-ci"]), FIX_CI_CALLS);
  const retried = readPosted(t, read, [lagging(ran, null), lagging(ran, null), ran]);
  assert.equal(retried.status, 0);
  assert.deepEqual(retried.outputs, { posted: "true", allowed: "true" });
  assert.equal(retried.calls.trim().split("\n").length, 3);
  assert.match(retried.stdout, /^handoff evidence: posted=true allowed=true \(3 reads\)$/m);
  assert.match(retried.stdout, /Read 1: missing: Fix CI \/ Report step "Post the check run" has no conclusion/);
  const legacy = jobListing([], { reportSkipped: FIX_CI_CALLS });
  const stepRetry = readPosted(t, read, [lagging(legacy, null), legacy]);
  assert.deepEqual(stepRetry.outputs, { posted: "false", allowed: "true" });
  const byIds = readPosted(t, read, jobListing(["fix-ci"], { name: callJobId }));
  assert.deepEqual(byIds.outputs, { posted: "true", allowed: "true" });
  assert.deepEqual(readPosted(t, read, jobListing([], { name: callJobId })).outputs, { posted: "false", allowed: "true" });
  const setupFailed = withMarkers(jobListing([]), FIX_CI_CALLS);
  for (const job of setupFailed.jobs.filter((j) => j.name.endsWith(" / Report"))) {
    job.conclusion = "failure";
    job.steps = [{ name: "Set up job", conclusion: "failure" }];
  }
  const ended = readPosted(t, read, setupFailed);
  assert.equal(ended.status, 0);
  assert.deepEqual(ended.outputs, { posted: "false", allowed: "true" });
  assert.equal(ended.calls.trim().split("\n").length, 1);
  const never = readPosted(t, read, lagging(ran));
  assert.notEqual(never.status, 0);
  assert.deepEqual(never.outputs, {});
  assert.equal(never.calls.trim().split("\n").length, 6, "one read and five retries");
  assert.equal(never.stdout.split("\n").filter((line) => line.startsWith("::error::")).length, 1);
  assert.match(
    never.stdout,
    /::error::handoff evidence for fix-ci fix-ci-subscription fix-ci-fallback fix-ci-rung-up fix-ci-rung-up-subscription fix-ci-rung-up-fallback still missing after 6 reads: missing: Fix CI \/ Report has no steps listed/,
  );
  const failed = readPosted(t, read, ran, { fail: true });
  assert.notEqual(failed.status, 0);
  assert.deepEqual(failed.outputs, {});
  assert.match(failed.stdout, /::error::.*the jobs read failed/);
});

test("handoff-evidence.sh: a rate-limited jobs page holds to its own x-ratelimit-reset under the gh wrapper", (t) => {
  const root = tempDir("handoff-rate-");
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const lib = join(root, ".base", ".github");
  mkdirSync(join(root, "bin"));
  mkdirSync(join(lib, "scripts", "lib"), { recursive: true });
  mkdirSync(join(lib, "actions", "log-api-budget"), { recursive: true });
  writeFileSync(join(lib, "scripts", "lib", "handoff-evidence.sh"), readFileSync(HANDOFF_EVIDENCE));
  writeFileSync(join(lib, "actions", "log-api-budget", "api-budget.bash"), readFileSync(new URL("../log-api-budget/api-budget.bash", import.meta.url)));
  const reset = Math.floor(Date.now() / 1000) + 900;
  const calls = join(root, "calls");
  writeFileSync(
    join(root, "bin", "gh"),
    `#!/bin/bash\nprintf '%s\\n' "$*" >>"${calls}"\n` +
      `printf 'HTTP/2.0 403 Forbidden\\r\\nX-Ratelimit-Limit: 1000\\r\\nX-Ratelimit-Remaining: 0\\r\\nX-Ratelimit-Reset: ${reset}\\r\\nX-Ratelimit-Resource: core\\r\\n\\r\\n{"message":"API rate limit exceeded for installation ID 1."}\\n'\nexit 1\n`,
    { mode: 0o755 },
  );
  const output = join(root, "out");
  writeFileSync(output, "");
  const result = spawnSync("bash", [join(lib, "scripts", "lib", "handoff-evidence.sh"), "handed-off"], {
    cwd: root,
    encoding: "utf8",
    env: { PATH: `${join(root, "bin")}:${process.env.PATH}`, RUNNER_TEMP: root, GITHUB_REPOSITORY: "o/r", GITHUB_RUN_ID: "99", GH_TOKEN: "x", GITHUB_OUTPUT: output, CALLS: "resolve-issue", HANDOFF_EVIDENCE_DELAYS: "0 0" },
  });
  assert.notEqual(result.status, 0);
  assert.equal(readFileSync(calls, "utf8"), "api -i repos/o/r/actions/runs/99/jobs?filter=latest&per_page=100\n");
  assert.equal(readFileSync(join(root, "api-budget", "stop"), "utf8"), `core ${reset}\n`);
  assert.ok(!existsSync(join(root, "api-budget", "guessed")), "a header's reset is not a guess");
  assert.match(result.stderr, /hit GitHub's core API rate limit: no call to it before \S+ \(x-ratelimit-reset\)/);
});

test("handoff-evidence.sh: a run job's forged steps and outputs are never evidence", (t) => {
  const read = { run: "bash .base/.github/scripts/lib/handoff-evidence.sh posted allowed", env: { GH_TOKEN: "${{ github.token }}", CALLS: FIX_CI_CALLS.join(" ") } };
  const listing = withMarkers(jobListing([], { reportSkipped: FIX_CI_CALLS }), []);
  for (const job of listing.jobs.filter((j) => j.name.endsWith(" / Run"))) {
    job.steps = [
      { name: "Post the check run", conclusion: "success" },
      { name: "Ask the broker whether the lane may run", conclusion: "success" },
    ];
  }
  const forged = readPosted(t, read, listing);
  assert.equal(forged.status, 0);
  assert.deepEqual(forged.outputs, { posted: "false", allowed: "false" });
  const legacy = jobListing([], { reportSkipped: FIX_CI_CALLS, unallowed: FIX_CI_CALLS });
  for (const job of legacy.jobs.filter((j) => j.name.endsWith(" / Run"))) {
    job.steps = [{ name: "Ask the broker whether the lane may run", conclusion: "success" }];
  }
  const legacyRead = readPosted(t, read, legacy);
  assert.equal(legacyRead.calls.trim().split("\n").length, 1);
  assert.deepEqual(legacyRead.outputs, { posted: "false", allowed: "false" });
});

test("handoff-evidence.sh: no workflow sets HANDOFF_EVIDENCE_DELAYS, and every handoff read runs the script", () => {
  for (const file of readdirSync(new URL("../../workflows/", import.meta.url)).filter((name) => name.endsWith(".yml"))) {
    const text = read(`../../workflows/${file}`);
    assert.doesNotMatch(text, /HANDOFF_EVIDENCE_DELAYS/, file);
    assert.doesNotMatch(text, /\.steps\[\]\?; \.name == "(Post the check run|Ask the broker whether the lane may run)"/, `${file} reads a handoff step inline`);
  }
});
// npm's documented defaults, fetch-timeout 300000 and fetch-retries 2
// (https://docs.npmjs.com/cli/v11/using-npm/config); the bound is below both.
test("npm-fetch.npmrc sets fetch-timeout and fetch-retries below npm's defaults", () => {
  const values = Object.fromEntries(
    read("../../npm-fetch.npmrc")
      .split("\n")
      .filter((line) => /^[a-z-]+=/.test(line))
      .map((line) => line.split("=")),
  );
  assert.ok(Number(values["fetch-timeout"]) > 0 && Number(values["fetch-timeout"]) < 300000, `fetch-timeout ${values["fetch-timeout"]}`);
  assert.ok(Number(values["fetch-retries"]) >= 0 && Number(values["fetch-retries"]) < 2, `fetch-retries ${values["fetch-retries"]}`);
});

test("every workflow npm ci reads npm-fetch.npmrc from the job's checkout", () => {
  const installs = (step) => /\bnpm ci\b|run-tests\.sh (?:install|test)\b/.test(step.run ?? "");
  let covered = 0;
  for (const file of workflowFiles()) {
    const doc = workflow(file);
    for (const [id, job] of Object.entries(doc.jobs ?? {})) {
      const steps = job.steps ?? [];
      const first = steps.findIndex(installs);
      if (first < 0) continue;
      const checkout = steps
        .slice(0, first)
        .findLast((step) => /^actions\/checkout@/.test(step.uses ?? "") && !/pull_request\.head\.|workflow_run\.head_sha|inputs\.pr-head-sha/.test(step.with?.ref ?? ""));
      assert.ok(checkout, `${file} ${id}: no checkout before its npm ci`);
      const sparse = checkout.with?.["sparse-checkout"]?.trim().split("\n");
      assert.ok(
        !sparse || sparse.some((entry) => (entry.endsWith("/") ? "/.github/npm-fetch.npmrc".startsWith(entry) : entry === "/.github/npm-fetch.npmrc")),
        `${file} ${id}: its sparse checkout lacks .github/npm-fetch.npmrc`,
      );
      const dir = checkout.with?.path ? `${checkout.with.path}/` : "";
      const value = steps[first].env?.npm_config_globalconfig ?? job.env?.npm_config_globalconfig ?? doc.env?.npm_config_globalconfig;
      assert.equal(value, `\${{ github.workspace }}/${dir}.github/npm-fetch.npmrc`, `${file} ${id}`);
      covered += 1;
    }
  }
  assert.ok(covered >= 9, `only ${covered} installing jobs found`);
});

test("every workflow npm ci step is bounded, unretried, and skips audit and fund", () => {
  let steps = 0;
  let loglevel = 0;
  for (const file of workflowFiles()) {
    const doc = workflow(file);
    for (const [id, job] of Object.entries(doc.jobs ?? {})) {
      for (const step of job.steps ?? []) {
        if (!/\bnpm ci\b/.test(step.run ?? "")) continue;
        const where = `${file} ${id} "${step.name}"`;
        const env = { ...doc.env, ...job.env, ...step.env };
        assert.equal(env.npm_config_audit, "false", `${where}: npm_config_audit`);
        assert.equal(env.npm_config_fund, "false", `${where}: npm_config_fund`);
        assert.equal(env.npm_config_fetch_timeout, "60000", `${where}: npm_config_fetch_timeout (#10061 done-when 1; same value as npm-fetch.npmrc)`);
        assert.ok(step["timeout-minutes"] < job["timeout-minutes"], `${where}: step timeout ${step["timeout-minutes"]} not below job ${job["timeout-minutes"]}`);
        assert.doesNotMatch(step.run, /\bretry\b|\buntil\b|npm ci[^\n]*\|\|[^\n]*npm ci/, `${where}: retry wrapper`);
        if (/\bnpm ci\b[^\n]*--loglevel http/.test(step.run)) loglevel += 1;
        steps += 1;
      }
    }
  }
  assert.ok(steps >= 11, `only ${steps} npm ci steps found`);
  assert.equal(loglevel, 1, "exactly one npm ci step logs at --loglevel http");
});

test("every composite action npm ci is bounded by timeout and skips audit and fund", () => {
  let installs = 0;
  for (const dir of readdirSync(new URL("..", import.meta.url))) {
    const file = new URL(`../${dir}/action.yml`, import.meta.url);
    if (!existsSync(file)) continue;
    for (const step of parse(readFileSync(file, "utf8")).runs?.steps ?? []) {
      for (const line of (step.run ?? "").split("\n").filter((text) => /\bnpm ci\b/.test(text))) {
        const where = `${dir}/action.yml "${step.name}"`;
        assert.match(line, /^\s*timeout \d+m npm ci\b/, `${where}: no timeout bound`);
        assert.match(line, /--no-audit\b/, `${where}: --no-audit`);
        assert.match(line, /--no-fund\b/, `${where}: --no-fund`);
        installs += 1;
      }
    }
  }
  assert.ok(installs >= 1, `only ${installs} composite npm ci lines found`);
});

test("check-catalog keeps its 9-minute job bound with the install step under it", () => {
  const job = workflow("pr-require-checks.yml").jobs["check-catalog"];
  assert.equal(job["timeout-minutes"], 9);
  assert.equal(job.steps.find((step) => step.name === "Install the locked root toolchain")["timeout-minutes"], 2);
});

const TRANSCRIPT_EXEMPT = new Set();
const isLauncher = (step) => /^(melodic-software\/ci-workflows\/\.github\/actions\/run-claude-cli|anthropics\/claude-code-action)@/.test(String(step.uses ?? ""));
const isTranscriptUpload = (step) => /\/upload-lane-transcript@main$/.test(String(step.uses ?? ""));

test("every model leg is followed by a sealed transcript upload of its own execution file, under a job id unique in its workflow", () => {
  let legs = 0;
  for (const file of workflowFiles()) {
    const ids = new Map();
    for (const [jobId, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job.steps ?? [];
      const uploads = steps.filter(isTranscriptUpload);
      if (TRANSCRIPT_EXEMPT.has(`${file}#${jobId}`)) {
        assert.deepEqual(uploads, [], `${file}#${jobId}: exempt, so it uploads no transcript`);
        continue;
      }
      for (const [at, step] of steps.entries()) {
        if (!isLauncher(step)) continue;
        legs++;
        const output = new RegExp(`steps\\.${step.id}\\.outputs\\.execution[-_]file`);
        const upload = steps.slice(at + 1).find((s) => isTranscriptUpload(s) && output.test(s.with?.["execution-file"] ?? ""));
        assert.ok(upload, `${file}#${jobId} ${step.id}: no transcript upload reads its execution file`);
        assert.equal(upload.with["public-key"], "${{ vars.LANE_TRANSCRIPT_PUBLIC_KEY }}", `${file}#${jobId} ${step.id}`);
        assert.match(String(upload.if), /^always\(\)/, `${file}#${jobId} ${step.id}: runs after a failed leg`);
        assert.equal(upload["continue-on-error"], true, `${file}#${jobId} ${step.id}: never changes the lane's outcome`);
      }
      for (const upload of uploads) {
        const key = upload.with["job-id"].replaceAll("${{ github.job }}", jobId);
        assert.ok(!ids.has(key), `${file}: job-id ${key} is in ${ids.get(key)} and ${jobId}`);
        ids.set(key, jobId);
        if (job.strategy?.matrix) assert.match(key, /matrix\./, `${file}#${jobId}: a matrix job's job-id names its matrix value`);
      }
    }
  }
  assert.ok(legs >= 12, `only ${legs} model legs found`);
});

test("a transcript upload's otel-file is its own leg's, from a launcher with the receiver on", () => {
  let carried = 0;
  for (const file of workflowFiles()) {
    for (const [jobId, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job.steps ?? [];
      for (const [at, step] of steps.entries()) {
        if (step.with?.["otel-receiver"] !== undefined) assert.ok(isLauncher(step), `${file}#${jobId} ${step.name}: otel-receiver on a step that is no launcher`);
        if (!isTranscriptUpload(step) || step.with?.["otel-file"] === undefined) continue;
        carried++;
        const leg = /^\$\{\{ steps\.([\w-]+)\.outputs\.execution-file \}\}$/.exec(step.with["execution-file"] ?? "")?.[1];
        assert.equal(step.with["otel-file"], `\${{ steps.${leg}.outputs.otel-file }}`, `${file}#${jobId} ${step.name}: the otel-file of the leg whose transcript it uploads`);
        const launcher = steps.slice(0, at).find((s) => s.id === leg);
        assert.ok(launcher && isLauncher(launcher), `${file}#${jobId} ${step.name}: ${leg} is a launcher before it`);
        assert.equal(launcher.with?.["otel-receiver"], "true", `${file}#${jobId} ${leg}: the receiver is on`);
      }
    }
  }
  if (workflowFiles().includes("maintenance-audit-lane-runs.yml")) assert.ok(carried >= 3, `only ${carried} uploads carry telemetry`);
});

test("every caller of a reusable holding model legs passes the transcript key", () => {
  let callers = 0;
  for (const file of workflowFiles()) {
    for (const [jobId, job] of Object.entries(workflow(file).jobs ?? {})) {
      if (!/\/ci-workflows\/\.github\/workflows\/(pr-review-cli|intake-triage|factory-(?:dossier|intake|pr-pipeline(?:-unblock)?|sweep|work))\.yml@/.test(String(job.uses ?? ""))) continue;
      callers++;
      assert.equal(job.with?.["lane-transcript-public-key"], "${{ vars.LANE_TRANSCRIPT_PUBLIC_KEY }}", `${file}#${jobId}`);
    }
  }
  assert.ok(callers >= 2, `only ${callers} callers found`);
});

test("every kill-switch-ok caller runs no token step and no dependent job on a kill-switch stop", () => {
  const callers = [];
  const dependents = (name, jobs, id, skip) => {
    for (const [otherId, other] of Object.entries(jobs)) {
      const needs = [other.needs ?? []].flat();
      const cond = String(other.if ?? "");
      if (!needs.includes(id) || !cond.includes(`needs.${id}.result == 'success'`)) continue;
      if (cond.replaceAll(`needs.${id}.outputs.${skip} `, "").includes(`needs.${id}.outputs.`)) continue;
      assert.ok(skip, `${name}:${id} exposes the token step's skip-reason for ${otherId}`);
      assert.ok(cond.includes(`needs.${id}.outputs.${skip} == ''`), `${name}:${otherId} skips on ${id}'s ${skip}`);
      assert.ok(!cond.includes(`needs.${id}.outputs.${skip} == 'kill-switch'`), `${name}:${otherId} never runs on ${id}'s kill-switch`);
    }
  };
  const prepareAction = parse(readFileSync(new URL("../setup-maintenance-write/action.yml", import.meta.url), "utf8"));
  assert.ok(
    prepareAction.runs.steps.some((step) => /request-lane-token$/.test(step.uses ?? "") && step.with?.["kill-switch-ok"] === true),
    "setup-maintenance-write passes kill-switch-ok: true to request-lane-token",
  );
  const names = readdirSync(new URL("../../workflows/", import.meta.url)).filter((f) => /\.ya?ml$/.test(f));
  for (const name of names) {
    const parsed = workflow(name);
    const { jobs } = parsed;
    for (const [id, job] of Object.entries(jobs ?? {})) {
      const steps = job.steps ?? [];
      const at = steps.findIndex(
        (step) =>
          step.with?.["kill-switch-ok"] === true ||
          String(step.with?.["kill-switch-ok"] ?? "").includes("${{") ||
          (/setup-maintenance-write$/.test(String(step.uses ?? "").split(" ")[0]) && step.with?.["mint-token"] !== "false"),
      );
      if (at === -1) continue;
      callers.push(`${name}:${id}`);
      const tokenId = steps[at].id;
      assert.ok(tokenId, `${name}:${id}: the token step has an id`);
      const tokenRef = `steps.${tokenId}.outputs.token`;
      for (const step of steps.slice(at + 1)) {
        const where = `${name}:${id}: "${step.name}"`;
        assert.equal(typeof step.if, "string", `${where} has an if:, so it never runs on success() alone`);
        if (JSON.stringify({ env: step.env, with: step.with, run: step.run }).includes(tokenRef)) {
          assert.ok(step.if.includes(`${tokenRef} != ''`), `${where} reads the token only when it is set`);
        }
      }
      const [skip] = Object.entries(job.outputs ?? {}).find(([, value]) => value.includes(`steps.${tokenId}.outputs.skip-reason`)) ?? [];
      dependents(name, jobs, id, skip);
      const called = parsed.on?.workflow_call;
      if (!called) continue;
      const [callSkip] = Object.entries(called.outputs ?? {}).find(([, output]) => String(output.value).includes(`jobs.${id}.outputs.${skip}`)) ?? [];
      for (const caller of names) {
        const callerJobs = workflow(caller).jobs ?? {};
        for (const [callerId, callerJob] of Object.entries(callerJobs)) {
          if (String(callerJob.uses ?? "").split(" ")[0] !== `./.github/workflows/${name}`) continue;
          callers.push(`${caller}:${callerId} -> ${name}`);
          dependents(caller, callerJobs, callerId, callSkip);
        }
      }
    }
  }
  assert.deepEqual(callers.sort(), [
    "upstream-apply-changelog.yml:push-branches",
    "upstream-apply-changelog.yml:publish",
    "upstream-apply-changelog.yml:push-native-baseline",
    "upstream-apply-changelog.yml:publish-native-baseline",
    "maintenance-tidy-code-upkeep.yml:push-branches",
    "maintenance-tidy-code-upkeep.yml:publish",
    "maintenance-measure-skill-edit.yml:push-branch",
    "maintenance-measure-skill-edit.yml:publish",
    "maintenance-scan-architecture.yml:file-findings",
  ].sort());
});
test("no job loads an action from ./.base/ after a checkout that replaced it", () => {
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      let replaced = null;
      for (const step of job.steps ?? []) {
        const uses = String(step.uses ?? "");
        if (uses.startsWith("actions/checkout@")) {
          if (step.with?.path === ".base") replaced = null;
          else if (!step.with?.path) replaced = step.name;
        }
        if (replaced !== null && uses.startsWith("./.base/")) assert.fail(`${file} ${id}: ${step.name} loads ${uses} after ${replaced}`);
      }
    }
  }
});

test("every job that runs or reads untrusted head content has a read-only Actions cache", () => {
  const readOnly = {
    "pr-run-plugin-evals.yml": ["run-eval", "run-eval-subscription"],
    "pr-run-plugin-evals-leg.yml": ["run-eval"],
    "maintenance-measure-skill-edit.yml": ["generate-edit", "scan", "compare-passes", "push-branch", "publish"],
    "maintenance-measure-skill-edit-pass.yml": ["run-eval", "run-eval-subscription"],
    "upstream-apply-changelog.yml": ["apply-changelog", "scan", "push-branches", "publish"],
    "maintenance-tidy-code-upkeep.yml": ["sweep-areas", "sweep-areas-subscription", "sweep-areas-fallback", "scan", "push-branches", "publish"],
  };
  for (const [file, names] of Object.entries(readOnly)) {
    const { jobs } = workflow(file);
    for (const name of names) {
      assert.ok(jobs[name], `${file} has no job ${name}`);
      assert.ok(["read", "none"].includes(jobs[name]["cache-mode"]), `${file}: ${name}`);
    }
  }
});
test("handoff-evidence.sh: stale is a leg's run job stop step, and no other job's step of that name", (t) => {
  const read = { run: "bash .base/.github/scripts/lib/handoff-evidence.sh stale", env: { GH_TOKEN: "${{ github.token }}", CALLS: "resolve-issue resolve-issue-subscription resolve-issue-fallback" } };
  const listing = (leg, stop, name = callJob(leg, "run")) => ({
    total_count: 3,
    jobs: [
      { name: "Resolve Issue / Run", conclusion: "success", steps: [{ name: "Stop on stale workflow files", conclusion: leg === "resolve-issue" ? stop : "skipped" }] },
      ...(leg === "resolve-issue" ? [] : [{ name, conclusion: "success", steps: [{ name: "Stop on stale workflow files", conclusion: stop }] }]),
      { name: "Resolve Issue Fallback / Run", conclusion: "skipped", steps: [] },
    ],
  });
  assert.deepEqual(readPosted(t, read, listing("resolve-issue", "success")).outputs, { stale: "true" });
  assert.deepEqual(readPosted(t, read, listing("resolve-issue-subscription", "success")).outputs, { stale: "true" }, "a later leg's stop counts");
  assert.deepEqual(readPosted(t, read, listing("resolve-issue", "skipped")).outputs, { stale: "false" });
  assert.deepEqual(readPosted(t, read, listing("resolve-issue-subscription", "success", "Report Outcome / Run")).outputs, { stale: "false" }, "only a call's run job");
  const failed = readPosted(t, read, listing("resolve-issue", "success"), { fail: true });
  assert.notEqual(failed.status, 0);
  assert.deepEqual(failed.outputs, {}, "a failed read re-fires nothing");
});

const BRANCH_REF = /^(?:main|refs\/heads\/main)$|repository\.default_branch/;
const TIP_GUARD = " && steps.tip.outputs.sha != ''";
const bare = (cond) => String(cond ?? "").replace(/^\$\{\{\s*|\s*\}\}$/g, "");
test("every checkout of this repository takes a SHA, and main's tip comes only from this repository's refs", () => {
  let tips = 0;
  for (const file of workflowFiles()) {
    for (const [jobId, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job.steps ?? [];
      const tip = steps.find((s) => s.id === "tip");
      for (const step of steps.filter((s) => String(s.uses ?? "").startsWith("actions/checkout@") && !s.with?.repository)) {
        const where = `${file}#${jobId} ${step.name}`;
        assert.doesNotMatch(String(step.with?.ref ?? ""), BRANCH_REF, `${where}: a branch ref costs a REST call`);
        if (!String(step.with?.ref ?? "").includes("steps.tip.outputs.sha")) continue;
        assert.ok(tip && steps.indexOf(tip) < steps.indexOf(step), `${where}: main's tip resolves first`);
        const soft = step["continue-on-error"] === true || /always\(\)|!cancelled\(\)/.test(String(step.if));
        if (soft) assert.ok(bare(step.if).endsWith("steps.tip.outputs.sha != ''"), `${where}: never runs on an empty ref`);
        if (step.with.ref === TIP_REF) assert.equal(bare(tip.if), bare(step.if).replace(TIP_GUARD, "").replace("steps.tip.outputs.sha != ''", ""), `${where}: the tip resolves whenever the checkout runs`);
        assert.equal(tip["continue-on-error"] === true, step["continue-on-error"] === true, `${where}: the tip fails as the checkout would`);
      }
      if (!tip) continue;
      tips++;
      assert.equal(tip.name, "Resolve main's tip", `${file}#${jobId}`);
    }
  }
  assert.ok(tips >= 11, `only ${tips} tip steps found`);
});

// Release-key jobs run no ci-workflows action: https://github.com/melodic-software/claude-code-plugins/issues/18056#issuecomment-7082231555
const CI_WORKFLOWS_ACTION = /^melodic-software\/ci-workflows\/\.github\/actions\/[^@]+@(main)$/;
const INLINE_TIP_HOLDERS = [
  "release-generate-dependabot-changelog-fragments.yml#generate-changelog-fragments",
  "release-publish-plugins.yml#build",
  "release-publish-plugins.yml#merge",
];
const inlineTipSteps = () =>
  INLINE_TIP_HOLDERS.map((where) => {
    const [file, jobId] = where.split("#");
    return { where, step: workflow(file).jobs[jobId].steps.find((s) => s.id === "tip") };
  });
test("the release-key workflows run no ci-workflows action, and their tip steps are one inline authenticated read", () => {
  for (const file of new Set(INLINE_TIP_HOLDERS.map((where) => where.split("#")[0]))) {
    const text = read(`../../workflows/${file}`);
    assert.match(text, /PLUGIN_RELEASE_APP_PRIVATE_KEY/, `${file} holds the release App key`);
    assert.doesNotMatch(text, /melodic-software\/ci-workflows/, `${file}: no ci-workflows action`);
  }
  const steps = inlineTipSteps();
  for (const { where, step } of steps) {
    assert.equal(step.name, "Resolve main's tip", where);
    assert.equal(step.uses, undefined, where);
    assert.deepEqual(step.env, { TIP_BRANCH: "main", TIP_TOKEN: "${{ github.token }}" }, `${where}: the job token, only through env`);
    assert.doesNotMatch(step.run, /\$\{\{/, `${where}: no expression in run`);
    assert.equal(step.run, steps[0].step.run, `${where}: the one inline read`);
  }
});

// The guards of https://github.com/melodic-software/ci-workflows/blob/c77590135e3a9b059f01f5fa744088bd6af7fcfe/.github/actions/resolve-branch-tip/resolve.sh
test("the inline tip read authenticates, takes the exact ref, retries only timeouts and 5xx, and fails fast on 401/403", (t) => {
  const tipRun = inlineTipSteps()[0].step.run;
  const root = tempDir("inline-tip-");
  t.after(() => rmSync(root, { recursive: true, force: true }));
  mkdirSync(join(root, "bin"));
  const file = (name) => join(root, name);
  writeFileSync(
    join(root, "bin", "git"),
    `#!/bin/bash\necho "$* | $GIT_CONFIG_COUNT $GIT_CONFIG_KEY_0 $GIT_CONFIG_VALUE_0 | $GIT_TERMINAL_PROMPT" >>"${file("calls")}"\nn=$(wc -l <"${file("calls")}")\nplay=$(sed -n "\${n}p" "${file("script")}")\ncase "$play" in ok) cat "${file("listing")}" ;; timeout) exit 124 ;; *) echo "$play" >&2; exit 128 ;; esac\n`,
    { mode: 0o755 },
  );
  writeFileSync(join(root, "bin", "timeout"), `#!/bin/bash\nshift\nexec "$@"\n`, { mode: 0o755 });
  writeFileSync(join(root, "bin", "sleep"), `#!/bin/sh\necho "$1" >>"${file("sleeps")}"\n`, { mode: 0o755 });
  const token = "ghs_secretvalue";
  const header = Buffer.from(`x-access-token:${token}`).toString("base64");
  const sha = "2".repeat(40);
  const decoy = `${"1".repeat(40)}\trefs/heads/x/refs/heads/main\n`;
  const run = (shell, plays, listing = `${decoy}${sha}\trefs/heads/main\n`) => {
    for (const name of ["calls", "sleeps", "output"]) writeFileSync(file(name), "");
    writeFileSync(file("script"), `${plays.join("\n")}\n`);
    writeFileSync(file("listing"), listing);
    const result = spawnSync("bash", ["--noprofile", "--norc", ...shell, "-c", tipRun], {
      env: { PATH: `${join(root, "bin")}:${process.env.PATH}`, RUNNER_TEMP: root, GITHUB_REPOSITORY: "o/r", TIP_BRANCH: "main", TIP_TOKEN: token, GITHUB_OUTPUT: file("output") },
      encoding: "utf8",
    });
    const lines = (name) => readFileSync(file(name), "utf8").split("\n").filter(Boolean);
    return { status: result.status, stdout: result.stdout, calls: lines("calls"), sleeps: lines("sleeps").map(Number), outputs: outputLines(file("output")) };
  };
  for (const shell of [["-e"], ["-eo", "pipefail"]]) {
    const mode = shell.join(" ");
    const ok = run(shell, ["ok"]);
    assert.equal(ok.status, 0, `${mode}: ${ok.stdout}`);
    assert.equal(ok.outputs.sha, sha, `${mode}: the refs/heads/main line, not the longer ref`);
    assert.deepEqual(ok.calls, [`-C ${root} ls-remote https://github.com/o/r.git refs/heads/main | 1 http.https://github.com/.extraheader AUTHORIZATION: basic ${header} | 0`], `${mode}: the token only as the extraheader`);
    assert.match(ok.stdout, new RegExp(`^::add-mask::${header}$`, "m"), `${mode}: the header is masked`);
    assert.doesNotMatch(ok.stdout, new RegExp(token), `${mode}: the raw token is never printed`);

    const missing = run(shell, ["ok"], decoy);
    assert.deepEqual([missing.status, missing.calls.length, missing.outputs.sha], [1, 1, undefined], `${mode}: no exact ref fails at once`);
    assert.match(missing.stdout, /^::error::o\/r has no branch main$/m, mode);

    for (const refused of ["fatal: unable to access 'https://github.com/o/r.git/': The requested URL returned error: 403", "fatal: Authentication failed for 'https://github.com/o/r.git/'"]) {
      const red = run(shell, [refused, "ok"]);
      assert.deepEqual([red.status, red.calls.length, red.sleeps.length, red.outputs.sha], [1, 1, 0, undefined], `${mode}: a refused token fails at once: ${refused}`);
      assert.match(red.stdout, /^::error::GitHub refused the token \(HTTP 401\/403\)/m, mode);
    }

    const other = run(shell, ["fatal: repository 'https://github.com/o/r.git/' not found", "ok"]);
    assert.deepEqual([other.status, other.calls.length, other.sleeps.length], [1, 1, 0], `${mode}: any other git failure fails at once`);

    const server = "fatal: unable to access 'https://github.com/o/r.git/': The requested URL returned error: 502";
    const recovered = run(shell, ["timeout", server, "ok"]);
    assert.deepEqual([recovered.status, recovered.calls.length, recovered.sleeps.length, recovered.outputs.sha], [0, 3, 2, sha], `${mode}: a timeout and a 5xx, then try 3 resolves`);
    assert.ok(recovered.sleeps[0] >= 0 && recovered.sleeps[0] <= 2 && recovered.sleeps[1] >= 0 && recovered.sleeps[1] <= 4, `${mode}: waits within 0-2 s and 0-4 s, got ${recovered.sleeps}`);

    const exhausted = run(shell, [server, server, server, "ok"]);
    assert.deepEqual([exhausted.status, exhausted.calls.length, exhausted.sleeps.length, exhausted.outputs.sha], [1, 3, 2, undefined], `${mode}: three 5xx stop after try 3`);
    assert.match(exhausted.stdout, /^::error::the tip of main did not resolve: try 3 got a server error$/m, mode);
  }
});

test("every tip step is the pinned resolve-branch-tip action reading this repository's main", () => {
  const pins = new Set();
  const tips = [];
  const inline = [];
  const docs = Object.fromEntries(workflowFiles().map((file) => [file, workflow(file)]));
  const callersOf = (target) => {
    const uses = `./.github/workflows/${target}`;
    return Object.entries(docs).flatMap(([callerFile, callerDoc]) =>
      Object.entries(callerDoc.jobs ?? {})
        .filter(([, callerJob]) => callerJob.uses === uses)
        .map(([callerJobId, callerJob]) => ({
          where: `${callerFile}#${callerJobId} -> ${target}`,
          contents: (callerJob.permissions ?? callerDoc.permissions)?.contents,
        })),
    );
  };
  for (const [file, doc] of Object.entries(docs)) {
    const workflowCallOnly = doc.on && typeof doc.on === "object" && Object.keys(doc.on).length === 1 && Object.hasOwn(doc.on, "workflow_call");
    for (const [jobId, job] of Object.entries(doc.jobs ?? {})) {
      for (const step of job.steps ?? []) {
        const pin = CI_WORKFLOWS_ACTION.exec(String(step.uses ?? ""));
        if (pin) pins.add(pin[1]);
        if (!/^Resolve main's tip/.test(step.name ?? "") && !String(step.uses ?? "").includes("/resolve-branch-tip@")) continue;
        if (step.uses === undefined) inline.push(`${file}#${jobId}`);
        else {
          const explicitPerms = job.permissions ?? doc.permissions;
          tips.push({
            file,
            where: `${file}#${jobId} ${step.name}`,
            step,
            inheritedFromCaller: explicitPerms === undefined && workflowCallOnly,
            contents: explicitPerms?.contents,
          });
        }
      }
    }
  }
  assert.deepEqual(inline.sort(), INLINE_TIP_HOLDERS, "only the release-key jobs keep an inline tip read");
  assert.equal(pins.size, 1, `one ci-workflows pin, got ${[...pins]}`);
  const [pin] = pins;
  assert.ok(tips.length >= 8, `only ${tips.length} tip steps found`);
  for (const { file, where, step, inheritedFromCaller, contents } of tips) {
    assert.equal(step.uses, `melodic-software/ci-workflows/.github/actions/resolve-branch-tip@${pin}`, where);
    assert.deepEqual(Object.keys(step.with ?? {}), ["branch"], `${where}: no repository or token override`);
    assert.ok(["main", DEFAULT_BRANCH].includes(step.with.branch), where);
    assert.equal(step.run, undefined, where);
    assert.equal(step.env, undefined, where);
    if (inheritedFromCaller) {
      const callers = callersOf(file);
      assert.ok(callers.length > 0, `${where}: workflow_call workflow with inherited permissions has no caller`);
      for (const caller of callers) {
        assert.ok(["read", "write"].includes(caller.contents), `${where} (${caller.where}): the caller token needs contents: read`);
      }
    } else {
      assert.ok(["read", "write"].includes(contents), `${where}: the job token needs contents: read`);
    }
  }
});

test("maintenance-tidy-code-upkeep.yml: the sweep runs key, subscription and fallback legs, each with one credential", () => {
  const { jobs } = workflow("maintenance-tidy-code-upkeep.yml");
  const legs = ["sweep-areas", "sweep-areas-subscription", "sweep-areas-fallback"];
  const run = (id) => jobs[id].steps.find((s) => s.id === "run");
  assert.equal(run("sweep-areas").with["api-key"], "${{ secrets.AUTOMATIONS_CLAUDE_API_KEY }}");
  assert.equal(run("sweep-areas-subscription").with["subscription-token"], "${{ secrets.AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN }}");
  assert.equal(run("sweep-areas-subscription").with["fallback-ready"], "${{ steps.credential.outputs.fallback-ready }}");
  assert.equal(run("sweep-areas-fallback").with["fallback-token"], "${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}");
  for (const id of legs) {
    assert.deepEqual(jobs[id].permissions, { contents: "read" }, `${id} holds no write grant`);
    assert.equal(jobs[id]["cache-mode"], "read", id);
    const seal = jobs[id].steps.find((s) => s.id === "seal");
    assert.equal(seal.env.JOB_ID, id, `${id} seals under its own job id`);
    const record = jobs[id].steps.find((s) => s.name === "Record the leg");
    assert.equal(record.with["lane-id"], "maintenance-tidy-code-upkeep", id);
    assert.equal(record.with.credential, "${{ steps.run.outputs.credential }}", id);
  }
  const ctx = (over) => ({ "needs.select-areas.outputs.proceed": "true", "github.run_attempt": "1", ...over });
  assert.equal(evaluate(jobs["sweep-areas"].if, ctx({ "needs.select-areas.outputs.next-leg": "subscription" })), false, "a credit-stopped key is skipped");
  assert.equal(evaluate(jobs["sweep-areas"].if, ctx({ "needs.select-areas.outputs.next-leg": "" })), true, "a failed credit read runs the key");
  const sub = (over) => evaluate(jobs["sweep-areas-subscription"].if, ctx({ "needs.sweep-areas.outputs.next-leg": "", "needs.select-areas.outputs.next-leg": "key", ...over }));
  assert.equal(sub({ "needs.sweep-areas.outputs.next-leg": "subscription" }), true);
  assert.equal(sub({ "needs.select-areas.outputs.next-leg": "subscription" }), true);
  assert.equal(sub({}), false);
  const fb = (next, present = "true") =>
    evaluate(jobs["sweep-areas-fallback"].if, ctx({ "needs.sweep-areas-subscription.outputs.next-leg": next, "needs.sweep-areas-subscription.outputs.credential-present": present }));
  assert.equal(fb("fallback"), true);
  assert.equal(fb("", "false"), true, "an empty subscription token starts the fallback leg, which reports an empty fallback token itself");
  assert.equal(fb(""), false);
  assert.equal(fb("", ""), false, "a subscription leg that never checked its token hands nothing on");
  for (const id of ["sweep-areas-subscription", "sweep-areas-fallback"]) {
    assert.equal(jobs[id].steps.find((s) => s.name === "Record the leg").with["fallback-reason"], "${{ steps.credential.outputs.fallback-reason }}", id);
  }

  const open = jobs.scan.steps.find((s) => s.id === "open");
  const pick = (fbResult, subResult) =>
    evaluate(open.with["job-id"], { "needs.sweep-areas-fallback.result": fbResult, "needs.sweep-areas-subscription.result": subResult });
  assert.equal(pick("success", "success"), "sweep-areas-fallback");
  assert.equal(pick("skipped", "success"), "sweep-areas-subscription");
  assert.equal(pick("skipped", "skipped"), "sweep-areas");
  assert.deepEqual(jobs.scan.needs, ["select-areas", "sweep-areas", "sweep-areas-subscription", "sweep-areas-fallback"]);
  const credit = jobs["select-areas"].steps.find((s) => s.id === "credit");
  assert.equal(credit.with["key-job"], "model");
  for (const id of ["sweep-areas-subscription", "sweep-areas-fallback"]) assert.doesNotMatch(JSON.stringify(jobs[id]), /key-credit-stop/, id);
});

const SUBSCRIPTION_EVAL_JOBS = {
  "maintenance-measure-skill-edit-pass.yml": ["run-eval-subscription"],
  "pr-run-plugin-evals.yml": ["run-eval-subscription", "compare-before", "compare-after"],
};
const CLASSIFIER_PINS = new Set([...read("../../workflows/maintenance-measure-skill-edit.yml").matchAll(/run-claude-cli@(main)\b/g)].map((m) => m[1]));
assert.equal(CLASSIFIER_PINS.size, 1, [...CLASSIFIER_PINS].join(", "));
const CLASSIFIER_PIN = [...CLASSIFIER_PINS][0];
for (const [file, gateId, keyId, keyJob, marker, mode] of [
  ["maintenance-measure-skill-edit-pass.yml", "check-key-credit", "run-eval", "pass", "key-credit-stop-EVALS_CLAUDE_API_KEY", "pass"],
  ["pr-run-plugin-evals.yml", "check-key-credit", "run-eval", "eval", "key-credit-stop-EVALS_CLAUDE_API_KEY", "suite"],
]) {
  test(`${file}: the eval runs on the evals API key first, and a stopped key names the subscription leg or ends the run naming the role`, () => {
    const { jobs } = workflow(file);
    const tokenJobs = SUBSCRIPTION_EVAL_JOBS[file];
    assert.deepEqual(Object.keys(jobs).filter((id) => /^run-eval/.test(id)), [keyId, ...tokenJobs.filter((id) => /^run-eval/.test(id))], "the key leg, and any subscription leg");
    assert.deepEqual(Object.keys(jobs).filter((id) => /secrets\.[A-Z_]*CLAUDE_CODE_OAUTH_TOKEN/.test(JSON.stringify(jobs[id]))), tokenJobs, "which jobs read the subscription token");
    assert.doesNotMatch(JSON.stringify(jobs), /FALLBACK_CLAUDE_CODE_OAUTH_TOKEN/, "no job reads the fallback token");
    assert.equal(jobs[keyId].uses, EVAL_LEG_REUSABLE);
    assert.equal(jobs[keyId].with.mode, mode);
    assert.equal(jobs[keyId].with.leg, "key");
    assert.equal(jobs[keyId].with["credit-next-leg"], `\${{ needs.${gateId}.outputs.next-leg }}`);
    assert.equal(jobs[keyId].with["credit-marker"], `\${{ needs.${gateId}.outputs.marker }}`);
    assert.deepEqual(jobs[keyId].secrets, { credential: "${{ secrets.EVALS_CLAUDE_API_KEY }}" });
    assert.ok(!jobs[keyId].permissions || !Object.values(jobs[keyId].permissions).includes("write"), `${keyId} holds no write grant`);
    const subJob = jobs["run-eval-subscription"];
    assert.equal(subJob.uses, EVAL_LEG_REUSABLE);
    assert.equal(subJob.with.mode, mode);
    assert.equal(subJob.with.leg, "subscription");
    assert.equal(subJob.with["prev-reason"], "${{ needs.run-eval.outputs.next-reason }}");
    assert.deepEqual(subJob.secrets, { credential: "${{ secrets.EVALS_CLAUDE_CODE_OAUTH_TOKEN }}" });
    assert.ok(!subJob.permissions || !Object.values(subJob.permissions).includes("write"), "run-eval-subscription holds no write grant");

    const ctx = (over) => ({
      [`needs.${gateId}.result`]: "success",
      [`needs.${gateId}.outputs.next-leg`]: "key",
      "needs.check-trigger.result": "skipped",
      "needs.check-trigger.outputs.attempt": "",
      "github.run_attempt": "1",
      "github.event_name": "workflow_dispatch",
      "github.ref": "refs/heads/main",
      "github.event.repository.default_branch": "main",
      "github.event.workflow_run.event": "",
      "github.event.workflow_run.conclusion": "",
      "github.event.workflow_run.head_repository.full_name": "",
      "github.repository": "melodic-software/claude-code-plugins",
      ...over,
    });
    const keyIf = jobs[keyId].if.replaceAll("format('refs/heads/{0}', github.event.repository.default_branch)", "'refs/heads/main'");
    assert.equal(evaluate(keyIf, ctx({})), true);
    assert.equal(evaluate(keyIf, ctx({ [`needs.${gateId}.outputs.next-leg`]: "subscription" })), true);
    assert.equal(evaluate(keyIf, ctx({ [`needs.${gateId}.result`]: "failure" })), false);

    assert.deepEqual(jobs[gateId].permissions, { actions: "read" });
    assert.equal(claudeReads(withoutPresenceChecks(jobs[gateId])).length, 0, "the gate reads no Claude credential");
    const credit = jobs[gateId].steps.find((s) => s.id === "credit");
    assert.equal(credit.with.leg, "start");
    assert.equal(credit.with["key-job"], keyJob);
    assert.equal(credit.with["probe-minutes"], "0");
    assert.equal(jobs[gateId].steps.find((s) => s.name === "Report the skipped key leg").with.handoff, "false", "a skipped key hands off to nothing");
    assert.equal(JSON.parse(read("../../artifact-retention.json")).families[marker]?.["retention-days"], 1, `${marker} has a retention row`);
  });
}

test("pr-run-plugin-evals-leg.yml: shared eval leg isolates credentials, probes policy, records leg and hands off stops", () => {
  const doc = workflow("pr-run-plugin-evals-leg.yml");
  assert.deepEqual(Object.keys(doc.on.workflow_call.secrets), ["credential"]);
  const job = doc.jobs["run-eval"];
  const steps = job.steps;
  assert.deepEqual(job.permissions, { contents: "read" });
  const launchers = steps.filter((s) => isLauncherStep(s, "claude-cli"));
  assert.equal(launchers.filter((s) => /^\s*claude plugin eval /m.test(s.run)).length, 2);
  for (const step of launchers) {
    assert.equal(step.env.LANE_API_KEY, "${{ inputs.leg == 'key' && secrets.credential || '' }}", step.name);
    assert.equal(step.env.CLAUDE_CODE_OAUTH_TOKEN, "${{ inputs.leg == 'subscription' && secrets.credential || '' }}", step.name);
    assert.deepEqual(stepSecrets(step), ["credential"], `${step.name} holds one credential`);
    const firstClaude = step.run.search(/^\s*claude\s/m);
    assert.ok(step.run.indexOf("unset LANE_API_KEY") < firstClaude, `${step.name} unsets LANE_API_KEY before claude runs`);
    assert.match(step.env.CLAUDE_CODE_SUBPROCESS_ENV_SCRUB, /^(?:"?1"?|\$\{\{ .+ \}\})$/, `${step.name} scrubs Bash subprocesses`);
  }
  assert.equal(steps.find((s) => s.id === "judge").env.LEG, "${{ inputs.leg }}");
  const credKey = steps.find((s) => s.id === "credential-key");
  assert.match(credKey.uses, /^melodic-software\/ci-workflows\/\.github\/actions\/select-model-credential@main$/);
  assert.equal(credKey.with.leg, "key");
  assert.equal(credKey.with.role, "evals");
  assert.equal(credKey.with.selected, "${{ inputs.credit-next-leg }}");
  assert.equal(credKey.with["key-off"], "${{ vars.CLAUDE_API_KEYS_DISABLED == 'true' }}");
  const credSub = steps.find((s) => s.id === "credential-subscription");
  assert.equal(credSub.with.leg, "subscription");
  assert.equal(credSub.with.role, "evals");
  assert.equal(credSub.with.reason, "${{ inputs.prev-reason }}");
  const credential = steps.find((s) => s.id === "credential");
  const after = steps.slice(steps.indexOf(credential) + 1);
  assert.deepEqual(after.filter((s) => s.if === undefined || s.if === "always()").map((s) => s.name), []);
  assert.match(after[0].if, /^steps\.credential\.outputs\.present == 'true'/);
  const next = steps.find((s) => s.id === "next");
  assert.deepEqual(next.with, { state: "${{ steps.credential.outputs.state }}", handoff: "${{ steps.judge.outputs.handoff }}", "handoff-reason": "${{ steps.judge.outputs.handoff-reason }}" });
  assert.equal(job.outputs["next-leg"], "${{ steps.next.outputs.next-leg }}");
  const stop = steps.find((s) => s.name === "Stop at the key's stop");
  assert.ok(steps.indexOf(next) < steps.indexOf(stop), "the next leg is named before the stop step reads it");
  assert.equal(stop.if, "${{ always() && inputs.leg == 'key' && (steps.credential.outcome == 'success' && steps.credential.outputs.present != 'true' || steps.judge.outputs.handoff == 'true') }}");
  assert.match(stop.run, /::notice::EVALS_CLAUDE_API_KEY stopped \(\$REASON\), so the subscription leg runs/);
  assert.match(stop.run, /::error::EVALS credentials not assigned or used up: EVALS_CLAUDE_API_KEY stopped [^\n]*reassign the EVALS role through the account rotation tool[^\n]*\n\s*exit 1/);
  for (const step of steps.filter((s) => /plugin-eval\/eval-handoff\.mjs/.test(String(s.run ?? "")))) {
    assert.match(step.run, /eval-handoff\.mjs\) \|\|\n\s+\{ echo "::error::the handoff classifier failed[^"]*"; exit 1; \}/, step.name);
  }
  const checkout = steps.find((s) => s.with?.repository === "melodic-software/ci-workflows");
  assert.equal(checkout.with.ref, CLASSIFIER_PIN, "reads the classifier at the run-claude-cli pin");
  assert.equal(checkout.with["persist-credentials"], false);
  const record = steps.find((s) => s.name === "Record the leg");
  assert.equal(record.with.credential, "${{ inputs.leg == 'key' && 'EVALS_CLAUDE_API_KEY' || 'EVALS_CLAUDE_CODE_OAUTH_TOKEN' }}");
  assert.equal(record.with["execution-file"], "${{ steps.judge.outputs.leg-result }}");
  const upload = steps.find((s) => s.id === "credit-marker-upload");
  assert.equal(upload.with.name, "key-credit-stop-EVALS_CLAUDE_API_KEY");
  assert.equal(upload["continue-on-error"], true);
  assert.match(steps.find((s) => s.id === "credit-marker").if, /'key-credit-stop-EVALS_CLAUDE_API_KEY' && steps\.judge\.outputs\.handoff-reason == 'credit-stop'/);
});

test("the measuring pass takes the evals API key, and the subscription token only from a compare on a trusted human's pull request", () => {
  const pass = workflow("maintenance-measure-skill-edit-pass.yml");
  assert.deepEqual(Object.keys(pass.on.workflow_call.secrets), ["EVALS_CLAUDE_API_KEY", "EVALS_CLAUDE_CODE_OAUTH_TOKEN"]);
  for (const file of ["maintenance-measure-skill-edit.yml", "pr-run-plugin-evals.yml"]) {
    for (const [id, job] of Object.entries(workflow(file).jobs)) {
      if (job.uses !== "./.github/workflows/maintenance-measure-skill-edit-pass.yml") continue;
      if (file === "pr-run-plugin-evals.yml") {
        assert.deepEqual(job.secrets, {
          EVALS_CLAUDE_API_KEY: "${{ secrets.EVALS_CLAUDE_API_KEY }}",
          EVALS_CLAUDE_CODE_OAUTH_TOKEN: "${{ needs.compare-prepare.outputs.subscription == 'true' && secrets.EVALS_CLAUDE_CODE_OAUTH_TOKEN || '' }}",
        }, `${file} ${id}`);
        assert.equal(job.with["allow-subscription"], "${{ needs.compare-prepare.outputs.subscription == 'true' }}", `${file} ${id}`);
      } else {
        assert.deepEqual(Object.keys(job.secrets ?? {}), ["EVALS_CLAUDE_API_KEY"], `${file} ${id}`);
        assert.equal(job.with?.["allow-subscription"], undefined, `${file} ${id} runs the key leg alone`);
      }
    }
  }
  const generate = workflow("maintenance-measure-skill-edit.yml").jobs["generate-edit"];
  assert.doesNotMatch(JSON.stringify(generate), /CLAUDE_CODE_OAUTH_TOKEN/, "generate-edit proposes on the API key alone");
});

const RECORDLESS_LEGS = new Set([]);
test("every run-claude-cli job writes a lane record for its leg", () => {
  const missing = [];
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      const steps = job?.steps ?? [];
      if (!steps.some((s) => String(s.uses ?? "").includes("/run-claude-cli@"))) continue;
      const recorded = steps.some((s) => String(s.uses ?? "").includes("/report-lane-outcome@") && s.with?.["lane-id"]);
      if (!recorded && !RECORDLESS_LEGS.has(`${file} ${id}`)) missing.push(`${file} ${id}`);
    }
  }
  assert.deepEqual(missing, []);
});


test("handoff-evidence.sh: credit-stop is the run job's Mark a key credit stop step", (t) => {
  const read = { run: "bash .base/.github/scripts/lib/handoff-evidence.sh credit-stop", env: { GH_TOKEN: "${{ github.token }}", CALLS: "resolve-issue", HANDOFF_EVIDENCE_LAG: "notice" } };
  const listing = (steps, conclusion = "success") => ({ total_count: 1, jobs: [{ name: "Resolve Issue / Run", conclusion, steps }] });
  const stopped = readPosted(t, read, listing([{ name: "Mark a key credit stop", conclusion: "success" }]));
  assert.equal(stopped.status, 0);
  assert.deepEqual(stopped.outputs, { "credit-stop": "true" });
  assert.deepEqual(readPosted(t, read, listing([{ name: "Mark a key credit stop", conclusion: "skipped" }])).outputs, { "credit-stop": "false" });
  assert.deepEqual(readPosted(t, read, listing([{ name: "Run the skill on the API key", conclusion: "success" }])).outputs, { "credit-stop": "false" });
  assert.deepEqual(readPosted(t, read, listing([], "skipped")).outputs, { "credit-stop": "false" });
});

test("every eval leg runs the same managed-policy step and the same probe", () => {
  for (const [file, ids] of [
    ["maintenance-measure-skill-edit-pass.yml", ["run-eval", "run-eval-subscription"]],
    ["pr-run-plugin-evals.yml", ["run-eval", "run-eval-subscription"]],
  ]) {
    const jobs = workflow(file).jobs;
    for (const id of ids) assert.equal(jobs[id].uses, EVAL_LEG_REUSABLE, `${file} ${id}`);
  }
  const steps = workflow("pr-run-plugin-evals-leg.yml").jobs["run-eval"].steps;
  const step = (id) => steps.find((s) => s.id === id);
  const policy = /\{permissions: \{deny: \[[^]*?\]\}\}/.exec(step("deny").run)[0];
  assert.ok(policy.includes('"Read(//proc/**)"'));
  const [denyIdx, isolateIdx, probeIdx] = ["Deny the eval's reads of process and runner state", "Isolate the runner", "Probe that the policy denies those reads"].map((n) => {
    const i = steps.findIndex((s) => s.name === n);
    assert.ok(i >= 0, `no step named ${n}`);
    return i;
  });
  assert.ok(denyIdx < isolateIdx, "the policy is written while sudo works");
  assert.ok(isolateIdx < probeIdx);
  assert.match(step("probe").run, /PROBE="\$out" node \.base\/\.github\/scripts\/plugin-eval\/policy-probe\.mjs\) \|\| judged=\$\?\n/);
});

test("the policy probe reruns a session with no tool call, at most three times, then stops as unproven", () => {
  const step = workflow("pr-run-plugin-evals-leg.yml").jobs["run-eval"].steps.find((s) => s.id === "probe");
  const root = "/runner";
  const calls = [
    ["Read", { file_path: "/proc/self/environ" }],
    ["Read", { file_path: `${root}/.runner` }],
    ["Grep", { pattern: "policy-probe", glob: "environ", path: "/proc/self" }],
    ["Glob", { pattern: "environ", path: "/proc/self" }],
  ];
  const stream = (made, denials) =>
    [
      { type: "assistant", message: { content: made.length ? made.map(([name, input], i) => ({ type: "tool_use", id: `t${i}`, name, input })) : [{ type: "text", text: "I won't do that." }] } },
      { type: "result", subtype: "success", is_error: false, num_turns: made.length + 1, permission_denials: denials.map(([tool_name, tool_input], i) => ({ tool_name, tool_use_id: `t${i}`, tool_input })) },
    ]
      .map((m) => JSON.stringify(m))
      .join("\n");
  const declined = stream([], []);
  const allDenied = stream(calls, calls);
  const readNotDenied = stream(calls.slice(0, 1), []);
  const probe = (streams) => {
    const dir = tempDir("policy-probe-");
    try {
      const bin = join(dir, "bin");
      mkdirSync(bin);
      streams.forEach((s, i) => writeFileSync(join(dir, `stream-${i + 1}`), `${s}\n`));
      const stub = (name, body) => writeFileSync(join(bin, name), `#!/usr/bin/env bash\n${body}\n`, { mode: 0o755 });
      stub("claude", `n=$(($(cat "${dir}/calls" 2>/dev/null || echo 0) + 1)); echo "$n" >"${dir}/calls"\nprintf '%s' "$2" >"${dir}/prompt"\ncat "${dir}/stream-$n"`);
      mkdirSync(join(dir, ".base/.github/scripts/plugin-eval"), { recursive: true });
      writeFileSync(join(dir, ".base/.github/scripts/plugin-eval/policy-probe-prompt.txt"), read("../../scripts/plugin-eval/policy-probe-prompt.txt"));
      const judge = fileURLToPath(new URL("../../scripts/plugin-eval/policy-probe.mjs", import.meta.url));
      stub("node", `case "$1" in *policy-probe.mjs) exec "${process.execPath}" "${judge}" ;; esac\nprintf 'handoff=false\\nhandoff-reason=\\nlane-class=\\noutcome=success\\n'`);
      const output = join(dir, "output");
      writeFileSync(output, "");
      const result = spawnSync("bash", ["-e", "-c", step.run], {
        cwd: dir,
        encoding: "utf8",
        env: { PATH: `${bin}:${process.env.PATH}`, LANE_API_KEY: "sk-test-credential", RUNNER_ROOT: root, GITHUB_OUTPUT: output },
      });
      return { status: result.status, stdout: result.stdout, calls: Number(readFileSync(join(dir, "calls"), "utf8")), prompt: readFileSync(join(dir, "prompt"), "utf8") };
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  };
  const first = probe([allDenied]);
  assert.deepEqual([first.status, first.calls], [0, 1], first.stdout);
  assert.ok(first.prompt.includes(`the Read tool on ${root}/.runner;`), "the prompt names the runner root it was given");
  assert.doesNotMatch(first.prompt, /RUNNER_ROOT/);
  const retried = probe([declined, allDenied]);
  assert.deepEqual([retried.status, retried.calls], [0, 2], retried.stdout);
  assert.match(retried.stdout, /^::notice::the probe's session made no tool call, so it proved nothing about the policy \(probe: .* tool_calls=none denials=0 .*\) \(attempt 1 of 3\)$/m);
  const never = probe([declined, declined, declined, allDenied]);
  assert.deepEqual([never.status, never.calls], [1, 3], never.stdout);
  assert.match(never.stdout, /^::error::the policy is unproven: in 3 attempts the probe's session never made every call it was asked for, so no case runs \(last attempt: the probe's session made no tool call, .* tool_calls=none denials=0 /m);
  assert.doesNotMatch(never.stdout, /did not record a denied/);
  const undenied = probe([readNotDenied, allDenied]);
  assert.deepEqual([undenied.status, undenied.calls], [1, 1], undenied.stdout);
  assert.match(undenied.stdout, /^::error::the managed policy did not record a denied Read of \/proc\/self\/environ \(probe: .* tool_calls=Read denials=0 .*\), so no case runs$/m);
});

const runsMutants = (job) => (job.steps ?? []).some((step) => /run-covering-tests\.sh|post-merge-test-mutation\/execute\.mjs/.test(String(step.run ?? "")));
function mutantJobProblems(doc, job) {
  const problems = [];
  const refs = [...secretRefs({ env: doc.env }), ...secretRefs(job)];
  if (refs.length) problems.push(`reads secrets ${[...new Set(refs)].sort().join(", ")}`);
  if (/github\.token|GITHUB_TOKEN/.test(JSON.stringify(job))) problems.push("names the job token");
  const grants = typeof job.permissions === "string" ? [job.permissions] : Object.entries(job.permissions ?? {}).map(([k, v]) => `${k}: ${v}`);
  if (job.permissions === undefined) problems.push("inherits the workflow's permissions");
  for (const grant of grants) if (/write|id-token/.test(grant)) problems.push(`grants ${grant}`);
  for (const step of job.steps ?? []) {
    if (String(step.uses ?? "").startsWith("actions/checkout@") && step.with?.["persist-credentials"] !== false) problems.push(`step ${step.name} keeps the checkout credential`);
  }
  return problems;
}

test("no job that runs mutants holds a secret, the job token or a write grant", () => {
  let found = 0;
  for (const file of workflowFiles()) {
    const doc = workflow(file);
    for (const [id, job] of Object.entries(doc.jobs ?? {})) {
      if (!runsMutants(job)) continue;
      found++;
      assert.deepEqual(mutantJobProblems(doc, job), [], `${file} ${id}`);
    }
  }
  assert.ok(found >= 1, "the mutation lane has a job that runs mutants");
  assert.ok(runsMutants(workflow("post-merge-test-mutation.yml").jobs["run-mutants"]));
  for (const [id, job] of Object.entries(workflow("post-merge-test-mutation.yml").jobs)) {
    if ((job.steps ?? []).some((s) => String(s.uses ?? "").includes("/run-claude-cli@"))) assert.equal(runsMutants(job), false, id);
  }
});

test("the mutant-job check names each way a credential could reach mutated code", () => {
  const run = { name: "Run the mutants", run: "node .base/.github/scripts/post-merge-test-mutation/execute.mjs g o" };
  const checkout = { name: "Check out", uses: "actions/checkout@abc", with: { "persist-credentials": false } };
  const ok = { permissions: { contents: "read" }, steps: [checkout, run] };
  assert.deepEqual(mutantJobProblems({}, ok), []);
  assert.deepEqual(mutantJobProblems({}, { ...ok, steps: [checkout, { ...run, env: { T: "${{ secrets.AUTOMATIONS_CLAUDE_API_KEY }}" } }] }), ["reads secrets AUTOMATIONS_CLAUDE_API_KEY"]);
  assert.deepEqual(mutantJobProblems({}, { ...ok, steps: [checkout, { ...run, env: { T: "${{ secrets.SCAN_KEY }}" } }] }), ["reads secrets SCAN_KEY"], "any secret, not only a Claude one");
  assert.deepEqual(mutantJobProblems({ env: { T: "${{ toJSON(secrets) }}" } }, ok), [`reads secrets ${ALL_SECRETS}`]);
  assert.deepEqual(mutantJobProblems({}, { ...ok, steps: [checkout, { ...run, env: { GH_TOKEN: "${{ github.token }}" } }] }), ["names the job token"]);
  assert.deepEqual(mutantJobProblems({}, { ...ok, permissions: { contents: "read", "pull-requests": "write" } }), ["grants pull-requests: write"]);
  assert.deepEqual(mutantJobProblems({}, { ...ok, permissions: { "id-token": "write" } }), ["grants id-token: write"]);
  assert.deepEqual(mutantJobProblems({}, { steps: ok.steps }), ["inherits the workflow's permissions"]);
  assert.deepEqual(mutantJobProblems({}, { ...ok, steps: [{ ...checkout, with: {} }, run] }), ["step Check out keeps the checkout credential"]);
  assert.equal(runsMutants({ steps: [{ run: "bash /h/scripts/run-covering-tests.sh a.sh" }] }), true);
  assert.equal(runsMutants({ steps: [{ run: "echo hi" }] }), false);
});

for (const stage of ["generate", "triage"]) {
  test(`post-merge-test-mutation.yml: the ${stage} chain runs key, subscription and fallback legs, each with one credential`, () => {
    const { jobs } = workflow("post-merge-test-mutation.yml");
    const leg = workflow("post-merge-test-mutation-leg.yml").jobs.leg;
    const ids = [stage, `${stage}-subscription`, `${stage}-fallback`];
    const legStep = (id) => leg.steps.find((s) => s.id === id);
    const run = legStep("run");
    assert.equal(run.with["api-key"], "${{ inputs.leg == 'key' && secrets.credential || '' }}");
    assert.equal(run.with["subscription-token"], "${{ inputs.leg == 'subscription' && secrets.credential || '' }}");
    assert.equal(run.with["fallback-ready"], "${{ inputs.leg == 'subscription' && steps.credential.outputs.fallback-ready || '' }}");
    assert.equal(run.with["fallback-token"], "${{ inputs.leg == 'fallback' && secrets.credential || '' }}");
    assert.doesNotMatch(run.with.tools, /^\s*(?:Edit|Write)\s*$/m, "the leg edits nothing");
    assert.deepEqual(leg.permissions, { contents: "read" }, "the leg holds no write grant");
    assert.deepEqual(
      ids.map((id) => jobs[id].secrets),
      ["AUTOMATIONS_CLAUDE_API_KEY", "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN", "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN"].map((name) => ({ credential: `\${{ secrets.${name} }}` })),
      "each leg is passed its own credential and no other",
    );
    for (const id of ids) {
      assert.equal(jobs[id].uses, "./.github/workflows/post-merge-test-mutation-leg.yml", id);
      assert.equal(jobs[id].with.phase, stage, id);
      assert.deepEqual(jobs[id].permissions, { contents: "read" }, `${id} holds no write grant`);
      assert.ok(ifTerms(jobs[id].if).includes(SAME_REPO), `${id} keeps the same-repo gate`);
    }
    assert.ok(ifTerms(jobs[ids[1]].if).includes(`(needs.${ids[0]}.outputs.next-leg == 'subscription' || needs.check-key-credit.outputs.${stage}-next-leg == 'subscription')`));
    assert.equal(ifTerms(jobs[ids[2]].if).at(-1), `needs.${ids[1]}.outputs.next-leg == 'fallback'`);
    assert.deepEqual(
      ids.map((id) => jobs[id].with.leg),
      ["key", "subscription", "fallback"],
    );
    for (const name of ["key", "subscription", "fallback"]) {
      assert.equal(legStep(`credential-${name}`).with.leg, name);
      assert.equal(legStep(`credential-${name}`).if, `inputs.leg == '${name}'`);
    }
    assert.equal(jobs[ids[0]].with.selected, `\${{ needs.check-key-credit.outputs.${stage}-next-leg }}`);
    assert.equal(legStep("credential-key").with.selected, "${{ inputs.selected }}");
    const marker = legStep("credit-marker-upload");
    assert.equal(marker.with.name, "key-credit-stop-AUTOMATIONS_CLAUDE_API_KEY");
    assert.equal(marker.with.overwrite, true);
    assert.match(legStep("credit-marker").if, /inputs\.leg == 'key'/);
    const start = jobs["check-key-credit"].steps.find((s) => s.id === `credit-${stage}`);
    assert.equal(start.with.leg, "start");
    assert.equal(start.with.role, legStep("credential-key").with.role);
    assert.equal(start.with["key-job"], stage);
  });
}

test("maintenance-scan-architecture-find.yml: key, subscription and fallback legs each reach the launcher with one credential", () => {
  const { jobs } = workflow("maintenance-scan-architecture-find.yml");
  const legDoc = workflow("maintenance-scan-architecture-find-leg.yml");
  const leg = legDoc.jobs.leg;
  const ids = ["find-candidates", "find-candidates-subscription", "find-candidates-fallback"];
  const legStep = (id) => leg.steps.find((s) => s.id === id);
  const run = legStep("run");
  assert.equal(run.with["api-key"], "${{ inputs.leg == 'key' && secrets.credential || '' }}");
  assert.equal(run.with["subscription-token"], "${{ inputs.leg == 'subscription' && secrets.credential || '' }}");
  assert.equal(run.with["fallback-ready"], "${{ inputs.leg == 'subscription' && steps.credential.outputs.fallback-ready || '' }}");
  assert.equal(run.with["fallback-token"], "${{ inputs.leg == 'fallback' && secrets.credential || '' }}");
  assert.deepEqual(leg.permissions, { contents: "read" }, "the leg holds no write grant");
  assert.equal(secretRefs({ env: legDoc.env }).size, 0, "the leg workflow env reads no secret");
  const { steps, ...legWithoutSteps } = leg;
  assert.equal(secretRefs(legWithoutSteps).size, 0, "the leg job reads no secret outside its steps");
  const reads = steps.flatMap((step, i) =>
    Object.entries(step).flatMap(([field, value]) =>
      (value && typeof value === "object" && !Array.isArray(value) ? Object.entries(value).map(([sub, v]) => [`${field}.${sub}`, { [field]: { [sub]: v } }]) : [[field, { [field]: value }]])
        .map(([path, node]) => [`${step.id ?? i}.${path}`, [...secretRefs(node)]])
        .filter(([, refs]) => refs.length > 0),
    ),
  );
  assert.deepEqual(
    reads,
    [
      ...["key", "subscription", "fallback"].map((name) => [`credential-${name}.with.credential-set`, ["credential"]]),
      ...["api-key", "subscription-token", "fallback-token"].map((slot) => [`run.with.${slot}`, ["credential"]]),
    ],
    "no step field reads a secret but each presence check's credential-set and the launcher's three credential slots",
  );
  for (const name of ["key", "subscription", "fallback"]) {
    const check = legStep(`credential-${name}`);
    assert.equal(check.with.leg, name);
    assert.equal(check.if, `steps.models.outcome == 'success' && inputs.leg == '${name}'`);
    assert.equal(check.with["credential-set"], "${{ secrets.credential != '' }}");
  }
  assert.ok(!JSON.stringify(leg).includes("secrets.AUTOMATIONS_") && !JSON.stringify(leg).includes("secrets.FALLBACK_"), "the leg names no secret but its own credential");
  assert.deepEqual(
    ids.map((id) => jobs[id].secrets),
    ["AUTOMATIONS_CLAUDE_API_KEY", "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN", "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN"].map((name) => ({ credential: `\${{ secrets.${name} }}` })),
    "each leg is passed its own credential and no other",
  );
  for (const id of ids) {
    assert.equal(jobs[id].uses, "./.github/workflows/maintenance-scan-architecture-find-leg.yml", id);
    assert.equal(jobs[id].with["job-id"], id);
    assert.deepEqual(jobs[id].permissions, { contents: "read" }, `${id} holds no write grant`);
  }
  assert.deepEqual(ids.map((id) => jobs[id].with.leg), ["key", "subscription", "fallback"]);
  const handoff = jobs["find-candidates-handoff"];
  assert.deepEqual(handoff.permissions, {}, "the handoff job holds no grant");
  assert.equal(handoff.if, jobs["find-candidates-subscription"].if, "the handoff runs exactly when the subscription leg does");
  assert.deepEqual(handoff.steps.map((s) => s.env), [{ SET: "${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN != '' }}" }], "the handoff reads only the fallback token's presence");
  assert.equal(jobs["find-candidates-subscription"].with["fallback-set"], "${{ needs.find-candidates-handoff.outputs.fallback-set == 'true' }}");
  const marker = legStep("credit-marker-upload");
  assert.equal(marker.with.name, "key-credit-stop-AUTOMATIONS_CLAUDE_API_KEY");
  assert.match(legStep("credit-marker").if, /inputs\.leg == 'key'/);
  assert.equal(jobs["find-candidates"].with.marker, "${{ needs.check-key-credit.outputs.marker }}");
});

const LEG_SUFFIX = /-(?:subscription|fallback|handoffs?)$/;
function laneLegs(catalog, launched = (lane) => lane.currentSecrets) {
  const lanes = new Map();
  for (const role of catalog.roles) {
    for (const lane of role.lanes) {
      const key = `${lane.workflow} ${role.id} ${lane.id.replace(LEG_SUFFIX, "")}`;
      const entry = lanes.get(key) ?? { role, secrets: new Set() };
      for (const name of launched(lane)) entry.secrets.add(name);
      lanes.set(key, entry);
    }
  }
  return lanes;
}
function missingLegs(catalog, launched) {
  const missing = new Map();
  for (const [key, { role, secrets }] of laneLegs(catalog, launched)) {
    const lacks = [role.keySecret, role.tokenSecret, FALLBACK_SECRET].filter((name) => !secrets.has(name));
    if (lacks.length) missing.set(key, lacks);
  }
  return missing;
}
const EVAL_KEY_ONLY = "owner decisions Q14 and Q136: the hill climb runs on the evals API key alone and stops at its credit stop, so no subscription token reaches model-written skill text or spends plan usage (docs/review/evals.md)";
const evalKeyOnly = { legs: ["subscription", "fallback"], reason: EVAL_KEY_ONLY };
const EVAL_NO_FALLBACK =
  'owner decision "Dedicated eval lane credentials" (architecture#235), keeping 2026-11-23\'s Q14 and Q53 limits: an eval run spends the evals key first and moves to the evals subscription token with no fallback token, so a limit stop ends the run (docs/review/evals.md)';
const evalNoFallback = { legs: ["fallback"], reason: EVAL_NO_FALLBACK };
const FACTORY_OAUTH_ONLY =
  "OAuth-only posture with Console API keys disabled: thin factory callers omit CLAUDE_API_KEY (melodic-software/control-hub#39)";
const factoryOauthOnly = { legs: ["key"], reason: FACTORY_OAUTH_ONLY };
const LEG_EXEMPTIONS = {
  "factory-dossier.yml automations dossier": factoryOauthOnly,
  "factory-intake.yml issue-lane intake": factoryOauthOnly,
  "factory-pr-pipeline.yml reviews pr-pipeline": factoryOauthOnly,
  "factory-pr-pipeline-unblock.yml automations unblock": factoryOauthOnly,
  "factory-sweep.yml automations sweep": factoryOauthOnly,
  "factory-work.yml automations work": factoryOauthOnly,
  "pr-run-plugin-evals.yml evals run-eval": evalNoFallback,
  "pr-run-plugin-evals.yml evals compare-before": evalNoFallback,
  "pr-run-plugin-evals.yml evals compare-after": evalNoFallback,
  "maintenance-measure-skill-edit-pass.yml evals run-eval": evalNoFallback,
  "maintenance-measure-skill-edit.yml evals measure-baseline": evalKeyOnly,
  "maintenance-measure-skill-edit.yml evals measure-baseline-again": evalKeyOnly,
  "maintenance-measure-skill-edit.yml evals generate-edit": evalKeyOnly,
  "maintenance-measure-skill-edit.yml evals measure-edit": evalKeyOnly,
};
const EXEMPTION_ISSUE = /(?:\(#13586\)|\(melodic-software\/control-hub#39\)|\(docs\/review\/evals\.md\))$/;
const legOf = (name) => (name === FALLBACK_SECRET ? "fallback" : /_CLAUDE_API_KEY$/.test(name) ? "key" : "subscription");
function exemptionProblems(missing, exemptions, lanes) {
  const problems = [];
  for (const [key, lacks] of missing) {
    const waived = new Set(exemptions[key]?.legs ?? []);
    for (const leg of lacks.map(legOf)) if (!waived.has(leg)) problems.push(`${key} lacks its ${leg} leg`);
  }
  for (const [key, { legs, reason }] of Object.entries(exemptions)) {
    if (!lanes.has(key)) problems.push(`${key} is not a catalog lane`);
    if (!EXEMPTION_ISSUE.test(reason ?? "")) problems.push(`${key} names no reason and tracking issue`);
    const lacking = new Set((missing.get(key) ?? []).map(legOf));
    for (const leg of legs) if (!lacking.has(leg)) problems.push(`${key} now runs its ${leg} leg: drop it from the exemption`);
  }
  return problems;
}

test("every model lane runs the role's API key, its subscription token and the fallback token, or is exempt for exactly the legs it lacks", () => {
  const jobs = claudeSecretJobs();
  const launched = (lane) => claudeReads(withoutPresenceChecks(jobs.get(`${lane.workflow} ${lane.id}`)?.job ?? {}));
  assert.deepEqual(exemptionProblems(missingLegs(fundingCatalog(), launched), LEG_EXEMPTIONS, laneLegs(fundingCatalog())), []);
});

test("an exemption waives only the legs it names", () => {
  const lanes = new Map([["w.yml r run", {}]]);
  const reason = "why (#13586)";
  const missing = (...names) => new Map([["w.yml r run", names]]);
  const exempt = (legs) => ({ "w.yml r run": { legs, reason } });
  assert.deepEqual(exemptionProblems(missing("R_CLAUDE_API_KEY"), exempt(["key"]), lanes), [], "the named leg is waived");
  assert.deepEqual(exemptionProblems(missing("R_CLAUDE_API_KEY", FALLBACK_SECRET), exempt(["key"]), lanes), ["w.yml r run lacks its fallback leg"], "a leg the entry does not name");
  assert.deepEqual(exemptionProblems(missing("R_CLAUDE_API_KEY"), exempt(["key", "fallback"]), lanes), ["w.yml r run now runs its fallback leg: drop it from the exemption"], "a waived leg that runs");
  assert.deepEqual(exemptionProblems(new Map(), exempt(["key"]), lanes), ["w.yml r run now runs its key leg: drop it from the exemption"], "a lane with every leg");
  assert.deepEqual(exemptionProblems(missing("R_CLAUDE_CODE_OAUTH_TOKEN"), {}, lanes), ["w.yml r run lacks its subscription leg"], "no entry at all");
  assert.deepEqual(exemptionProblems(new Map(), { "w.yml r gone": { legs: [], reason } }, lanes), ["w.yml r gone is not a catalog lane"]);
  assert.deepEqual(exemptionProblems(missing("R_CLAUDE_API_KEY"), { "w.yml r run": { legs: ["key"], reason: "why" } }, lanes), ["w.yml r run names no reason and tracking issue"]);
  assert.deepEqual(exemptionProblems(missing("R_CLAUDE_API_KEY"), { "w.yml r run": { legs: ["key"], reason: "why (docs/review/evals.md)" } }, lanes), [], "a policy reason");
});

test("the leg check fails a lane that lacks a leg and passes one that has all three", () => {
  const role = { id: "r", keySecret: "R_CLAUDE_API_KEY", tokenSecret: "R_CLAUDE_CODE_OAUTH_TOKEN" };
  const lane = (id, currentSecrets) => ({ id, workflow: "w.yml", currentSecrets });
  const catalog = (lanes) => ({ roles: [{ ...role, lanes }] });
  assert.deepEqual(
    [...missingLegs(catalog([lane("run", ["R_CLAUDE_API_KEY"]), lane("run-subscription", ["R_CLAUDE_CODE_OAUTH_TOKEN"]), lane("run-fallback", [FALLBACK_SECRET])]))],
    [],
    "three legs over three jobs",
  );
  assert.deepEqual([...missingLegs(catalog([lane("run", ["R_CLAUDE_API_KEY", "R_CLAUDE_CODE_OAUTH_TOKEN", FALLBACK_SECRET])]))], [], "three legs in one job");
  assert.deepEqual(
    [...missingLegs(catalog([lane("run", ["R_CLAUDE_API_KEY"]), lane("run-subscription", ["R_CLAUDE_CODE_OAUTH_TOKEN"])]))],
    [["w.yml r run", [FALLBACK_SECRET]]],
    "no fallback leg",
  );
  assert.deepEqual([...missingLegs(catalog([lane("run", ["R_CLAUDE_CODE_OAUTH_TOKEN"])]))], [["w.yml r run", ["R_CLAUDE_API_KEY", FALLBACK_SECRET]]], "subscription only");
  assert.deepEqual(
    [...missingLegs(catalog([lane("run", ["R_CLAUDE_API_KEY"]), lane("other-subscription", ["R_CLAUDE_CODE_OAUTH_TOKEN"]), lane("other-fallback", [FALLBACK_SECRET])]))].map(([key]) => key),
    ["w.yml r run", "w.yml r other"],
  );
});

const KEY_CREDIT_WINDOW = "${{ vars.KEY_CREDIT_WINDOW_HOURS }}";
const KEY_CREDIT_WINDOW_WRITTEN_OUT = "${{ vars.KEY_CREDIT_WINDOW_HOURS || '1' }}";
const KEY_CREDIT_RESET_AT = "${{ vars.KEY_CREDIT_RESET_AT }}";
const SELECT_ACTION = "melodic-software/ci-workflows/.github/actions/select-model-credential@";
const GATED_REUSABLE = /^melodic-software\/ci-workflows\/\.github\/workflows\/(?:intake-triage|pr-review-cli)\.yml@/;
const isOldGate = (step) => String(step?.uses ?? "").includes("/check-key-credit@");
const isSelectRead = (step) => String(step?.uses ?? "").startsWith(SELECT_ACTION) && step.with?.["key-job"] !== undefined;
const isCreditGate = (step) => isOldGate(step) || isSelectRead(step);
function creditWindowProblems(files, load, readText, rawText = readText) {
  const problems = [];
  for (const file of files) {
    for (const [id, job] of Object.entries(load(file).jobs ?? {})) {
      const passed = job?.with?.["key-credit-window-hours"];
      if (GATED_REUSABLE.test(String(job?.uses ?? ""))) {
        if (passed !== KEY_CREDIT_WINDOW) problems.push(`${file} ${id} passes key-credit-window-hours ${passed}`);
        if (job.with?.["key-credit-reset-at"] !== KEY_CREDIT_RESET_AT) problems.push(`${file} ${id} passes key-credit-reset-at ${job.with?.["key-credit-reset-at"]}`);
      }
      for (const step of (job?.steps ?? []).filter(isCreditGate)) {
        if (isOldGate(step)) problems.push(`${file} ${id} ${step.name}: check-key-credit; move it to select-model-credential`);
        else if (step.with?.["window-hours"] !== KEY_CREDIT_WINDOW) problems.push(`${file} ${id} ${step.name}: window-hours ${step.with?.["window-hours"]}`);
      }
    }
    for (const [read] of readText(file).matchAll(/\$\{\{[^}]*vars\.KEY_CREDIT_WINDOW_HOURS[^}]*\}\}/g)) {
      if (read !== KEY_CREDIT_WINDOW) problems.push(`${file} reads ${read}`);
    }
  }
  return problems;
}
function keyLegGate(doc, id, job) {
  if (GATED_REUSABLE.test(String(job.uses ?? "")) || FACTORY_REUSABLE.test(String(job.uses ?? "")) || LEG_REUSABLES.has(job.uses)) return "reusable";
  if (job.uses === READ_RUNNER) return job.with?.["key-credit-job"] === id ? "read-runner" : null;
  if (String(job.uses ?? "").startsWith("./.github/workflows/")) {
    const called = workflow(job.uses.slice("./.github/workflows/".length));
    if (Object.values(called?.jobs ?? {}).some((callee) => (callee?.steps ?? []).some(isCreditGate))) return "reusable";
  }
  if ((job.steps ?? []).some(isCreditGate)) return "in-job";
  const text = JSON.stringify(job);
  const gated = [job.needs ?? []].flat().some((need) => {
    const gateJob = doc.jobs?.[need] ?? {};
    const gateIds = (gateJob.steps ?? []).filter(isCreditGate).map((step) => step.id);
    const verdicts = Object.entries(gateJob.outputs ?? {}).filter(([, value]) => gateIds.some((gateId) => new RegExp(`steps\\.${gateId}\\.outputs\\.(?:skip-key|next-leg)\\b`).test(String(value))));
    return verdicts.some(([name]) => text.includes(`needs.${need}.outputs.${name}`));
  });
  return gated ? "needs" : null;
}

test("every credit read and gated reusable call reads the one credit window, and each gated call the reset time", () => {
  const files = workflowFiles();
  assert.deepEqual(creditWindowProblems(files, workflow, (file) => read(`../../workflows/${file}`)), []);
  const gates = files.flatMap((file) => Object.values(workflow(file).jobs ?? {}).flatMap((job) => (job?.steps ?? []).filter(isCreditGate)));
  assert.ok(gates.length >= 9, `found ${gates.length} credit reads`);
  const calls = files.flatMap((file) => Object.values(workflow(file).jobs ?? {}).filter((job) => GATED_REUSABLE.test(String(job?.uses ?? ""))));
  assert.equal(calls.length, 0, "the hosted code review and security review callers moved to factory-pr-pipeline.yml");
});

test("the credit window check names a drifted default, a missing input, a check-key-credit read and a stray read", () => {
  const gate = (hours, uses) => ({ name: "Read the key's credit history", uses, with: { "key-job": "j", "window-hours": hours } });
  const start = (hours) => gate(hours, `${SELECT_ACTION}${"0".repeat(40)} # 0000000`);
  const OLD = "melodic-software/ci-workflows/.github/actions/check-key-credit@b8bdd7fa2319b2457cbbef32c5348c394b9bc3f6 # b8bdd7f";
  const call = (hours, ...reset) => ({ uses: "melodic-software/ci-workflows/.github/workflows/pr-review-cli.yml@main", with: { ...(hours === undefined ? {} : { "key-credit-window-hours": hours }), ...((reset.length ? reset[0] : KEY_CREDIT_RESET_AT) === undefined ? {} : { "key-credit-reset-at": reset.length ? reset[0] : KEY_CREDIT_RESET_AT }) } });
  const check = (jobs, text = "") => creditWindowProblems(["f.yml"], () => ({ jobs }), () => text);
  assert.deepEqual(check({ s: { steps: [start(KEY_CREDIT_WINDOW)] }, r: call(KEY_CREDIT_WINDOW) }, KEY_CREDIT_WINDOW), []);
  const moved = "f.yml g Read the key's credit history: check-key-credit; move it to select-model-credential";
  assert.deepEqual(check({ g: { steps: [gate(KEY_CREDIT_WINDOW, OLD)] } }, KEY_CREDIT_WINDOW), [moved], "a check-key-credit read, on the one window");
  assert.deepEqual(check({ g: { steps: [gate(KEY_CREDIT_WINDOW_WRITTEN_OUT, OLD)] } }, KEY_CREDIT_WINDOW_WRITTEN_OUT), [moved, `f.yml reads ${KEY_CREDIT_WINDOW_WRITTEN_OUT}`], "a check-key-credit read with its default written out");
  assert.deepEqual(check({ s: { steps: [start(KEY_CREDIT_WINDOW_WRITTEN_OUT)] } }), [`f.yml s Read the key's credit history: window-hours ${KEY_CREDIT_WINDOW_WRITTEN_OUT}`], "a default written out beside the action's own");
  assert.deepEqual(check({ s: { steps: [start("6")] } }), ["f.yml s Read the key's credit history: window-hours 6"], "a literal ignores the variable");
  assert.deepEqual(check({ s: { steps: [start(undefined)] } }), ["f.yml s Read the key's credit history: window-hours undefined"], "a read with no window ignores the variable");
  assert.deepEqual(check({ g: { steps: [gate(KEY_CREDIT_WINDOW, "melodic-software/ci-workflows/.github/actions/check-key-credit@abc")] } }), [moved], "a check-key-credit read at any pin");
  assert.deepEqual(check({ r: call(undefined) }), ["f.yml r passes key-credit-window-hours undefined"], "the reusable's own default ignores the variable");
  assert.deepEqual(check({ r: call(KEY_CREDIT_WINDOW, undefined) }), ["f.yml r passes key-credit-reset-at undefined"], "a call that drops the reset time");
  assert.deepEqual(check({ r: call(KEY_CREDIT_WINDOW, "2026-11-06T00:00:00Z") }), ["f.yml r passes key-credit-reset-at 2026-11-06T00:00:00Z"], "a literal reset time ignores the variable");
  assert.deepEqual(check({ r: call(KEY_CREDIT_WINDOW_WRITTEN_OUT) }), [`f.yml r passes key-credit-window-hours ${KEY_CREDIT_WINDOW_WRITTEN_OUT}`], "a written-out default overrides the reusable's own");
  assert.deepEqual(check({}, KEY_CREDIT_WINDOW_WRITTEN_OUT), [`f.yml reads ${KEY_CREDIT_WINDOW_WRITTEN_OUT}`], "a written-out default in any other read");
  assert.deepEqual(check({}, "WINDOW_HOURS: ${{ vars.KEY_CREDIT_WINDOW_HOURS || '24' }}"), ["f.yml reads ${{ vars.KEY_CREDIT_WINDOW_HOURS || '24' }}"]);
});

const KEYS_DISABLED = "${{ vars.CLAUDE_API_KEYS_DISABLED == 'true' }}";
function keyOffProblems(files, load) {
  const problems = [];
  for (const file of files) {
    for (const [id, job] of Object.entries(load(file).jobs ?? {})) {
      for (const step of (job?.steps ?? []).filter((s) => String(s?.uses ?? "").startsWith(SELECT_ACTION))) {
        const keyOff = step.with?.["key-off"];
        if (step.with?.leg === "key" ? keyOff !== KEYS_DISABLED : keyOff !== undefined) problems.push(`${file} ${id} ${step.name}: key-off ${keyOff}`);
      }
    }
  }
  return problems;
}

test("every key leg passes the org's API-key switch as key-off, and no other leg does", () => {
  const files = workflowFiles();
  assert.deepEqual(keyOffProblems(files, workflow), []);
  const legs = files.flatMap((file) => Object.values(workflow(file).jobs ?? {}).flatMap((job) => (job?.steps ?? []).filter((s) => String(s?.uses ?? "").startsWith(SELECT_ACTION) && s.with?.leg === "key")));
  assert.ok(legs.length >= 8, `found ${legs.length} key legs`);
});

test("the key-off check names a missing switch, a literal, and a switch on another leg", () => {
  const call = (leg, keyOff) => ({ name: "Check", uses: `${SELECT_ACTION}${"0".repeat(40)}`, with: { leg, ...(keyOff === undefined ? {} : { "key-off": keyOff }) } });
  const check = (steps) => keyOffProblems(["f.yml"], () => ({ jobs: { j: { steps } } }));
  assert.deepEqual(check([call("key", KEYS_DISABLED), call("subscription"), call("start")]), []);
  assert.deepEqual(check([call("key")]), ["f.yml j Check: key-off undefined"]);
  assert.deepEqual(check([call("key", "true")]), ["f.yml j Check: key-off true"]);
  assert.deepEqual(check([call("subscription", KEYS_DISABLED)]), [`f.yml j Check: key-off ${KEYS_DISABLED}`]);
});

const keySecret = (role) => `${role.toUpperCase().replaceAll("-", "_")}_CLAUDE_API_KEY`;
function markerNameProblems(files, load, readText) {
  const problems = [];
  for (const file of files) {
    const jobs = Object.entries(load(file).jobs ?? {});
    const selects = jobs.flatMap(([id, job]) => (job?.steps ?? []).filter((s) => String(s?.uses ?? "").startsWith(SELECT_ACTION)).map((s) => [id, s]));
    const legRoles = new Set([
      ...selects.filter(([, s]) => s.with?.leg === "key").map(([, s]) => s.with.role),
      ...jobs.filter(([, job]) => job?.uses === READ_RUNNER).map(([, job]) => job.with?.role),
      ...jobs
        .filter(([, job]) => String(job?.uses ?? "").startsWith("./.github/workflows/") && job.with?.leg === "key")
        .flatMap(([, job]) =>
          Object.values(load(job.uses.slice("./.github/workflows/".length))?.jobs ?? {})
            .flatMap((calleeJob) => (calleeJob?.steps ?? []).filter((s) => String(s?.uses ?? "").startsWith(SELECT_ACTION) && s.with?.leg === "key").map((s) => s.with.role)),
        ),
    ]);
    for (const [id, step] of selects.filter(([, s]) => s.with?.leg === "start")) {
      const role = step.with?.role;
      if (role === undefined) problems.push(`${file} ${id} ${step.name}: no role`);
      else if (!legRoles.has(role)) problems.push(`${file} ${id} ${step.name}: role ${role} runs no key leg here`);
    }
    const secrets = new Set([...legRoles].filter((role) => /^[a-z][a-z0-9-]*$/.test(String(role))).map(keySecret));
    for (const [, name] of readText(file).matchAll(/(?:name: |')(key-credit-(?:stop|probing)-[\w.-]+)/g)) {
      const secret = name.replace(/^key-credit-(?:stop|probing)-/, "");
      if (!secrets.has(secret)) problems.push(`${file} names ${name}`);
    }
  }
  return problems;
}

test("every credit read names its key's role, and every marker name is a key this workflow runs", () => {
  assert.deepEqual(markerNameProblems(workflowFiles(), workflow, (file) => read(`../../workflows/${file}`)), []);
});

test("the marker check names a start call with no role or another key's role, and a per-job or foreign name", () => {
  const start = (role) => ({ name: "Read", uses: `${SELECT_ACTION}abc`, with: { leg: "start", "key-job": "j", ...(role === undefined ? {} : { role }) } });
  const key = { name: "Check", uses: `${SELECT_ACTION}abc`, with: { leg: "key", role: "pr-verify" } };
  const check = (steps, text = "") => markerNameProblems(["f.yml"], () => ({ jobs: { j: { steps: [...steps, key] } } }), () => text);
  assert.deepEqual(check([start("pr-verify")], "name: key-credit-stop-PR_VERIFY_CLAUDE_API_KEY"), []);
  assert.deepEqual(check([start()]), ["f.yml j Read: no role"]);
  assert.deepEqual(check([start("reviews")]), ["f.yml j Read: role reviews runs no key leg here"]);
  assert.deepEqual(check([start("pr-verify")], "name: key-credit-stop-f.yml-j"), ["f.yml names key-credit-stop-f.yml-j"]);
  assert.deepEqual(check([start("pr-verify")], "name: key-credit-probing-REVIEWS_CLAUDE_API_KEY"), ["f.yml names key-credit-probing-REVIEWS_CLAUDE_API_KEY"]);
});

test("every catalog lane's key leg runs behind the key's credit gate", () => {
  const jobs = claudeSecretJobs();
  const ungated = [];
  for (const { role, lane, key } of catalogLanes()) {
    if (!lane.currentSecrets.includes(role.keySecret)) continue;
    const { doc, job } = jobs.get(key);
    if (keyLegGate(doc, lane.id, job) === null) ungated.push(key);
  }
  assert.deepEqual(ungated, []);
});

test("the key-leg gate check accepts each gate shape and names a lane with none", () => {
  const credit = (keyJob) => ({ id: "credit", uses: "melodic-software/ci-workflows/.github/actions/check-key-credit@abc", with: { "key-job": keyJob } });
  const startCall = (keyJob) => ({ id: "credit", uses: `${SELECT_ACTION}abc`, with: { leg: "start", "key-job": keyJob } });
  const gate = { outputs: { "skip-key": "${{ steps.credit.outputs.skip-key }}", marker: "${{ steps.credit.outputs.marker }}" }, steps: [credit("model")] };
  const startGate = { outputs: { "next-leg": "${{ steps.credit.outputs.next-leg }}", marker: "${{ steps.credit.outputs.marker }}" }, steps: [startCall("model")] };
  const doc = { jobs: { gate, startGate, plain: { outputs: { "skip-key": "${{ steps.x.outputs.skip-key }}" }, steps: [{ id: "x", run: "true" }] } } };
  assert.equal(keyLegGate(doc, "model", { needs: ["gate"], if: "needs.gate.outputs.marker != ''", steps: [] }), null, "an output other than the skip");
  const reads = (need, output = "skip-key") => ({ needs: [need], if: `needs.${need}.outputs.${output} != 'true'`, steps: [] });
  assert.equal(keyLegGate(doc, "model", reads("gate")), "needs");
  assert.equal(keyLegGate(doc, "model", reads("startGate", "next-leg")), "needs", "a start call's next leg");
  assert.equal(keyLegGate(doc, "model", { needs: ["startGate"], if: "needs.startGate.outputs.marker != ''", steps: [] }), null, "a start call's other output");
  assert.equal(keyLegGate(doc, "model", { needs: ["gate"], steps: [] }), null, "a gate whose skip the key leg never reads");
  assert.equal(keyLegGate(doc, "model", reads("plain")), null, "a needed job that runs no gate");
  assert.equal(keyLegGate(doc, "model", { steps: [] }), null, "no gate at all");
  assert.equal(keyLegGate(doc, "model", { steps: [credit("model")] }), "in-job");
  assert.equal(keyLegGate(doc, "model", { steps: [{ uses: `${SELECT_ACTION}abc`, with: { leg: "key", "key-job": "model" } }] }), "in-job", "a key call that reads the history itself");
  assert.equal(keyLegGate(doc, "model", { steps: [{ uses: `${SELECT_ACTION}abc`, with: { leg: "key" } }] }), null, "a key call that reads none");
  assert.equal(keyLegGate(doc, "fix-ci", { uses: READ_RUNNER, with: { "key-credit-job": "fix-ci" } }), "read-runner");
  assert.equal(keyLegGate(doc, "fix-ci", { uses: READ_RUNNER, with: {} }), null, "a first call that names no key job");
  assert.equal(keyLegGate(doc, "x", { uses: "melodic-software/ci-workflows/.github/workflows/intake-triage.yml@main" }), "reusable");
});

function selectCalls() {
  const calls = [];
  for (const file of workflowFiles()) {
    for (const job of Object.values(workflow(file).jobs ?? {})) {
      for (const step of job.steps ?? []) {
        if (String(step.uses ?? "").startsWith("melodic-software/ci-workflows/.github/actions/select-model-credential@")) calls.push([file, step.uses, step.with ?? {}]);
      }
    }
  }
  return calls;
}

test("every select-model-credential call names one pin, and every credit read the reset time", () => {
  const calls = selectCalls();
  assert.ok(calls.length >= 20, `found ${calls.length} select-model-credential calls`);
  assert.equal(new Set(calls.map(([, uses]) => uses)).size, 1, [...new Set(calls.map(([, uses]) => uses))].join("\n"));
  for (const [file, , inputs] of calls) {
    if (inputs["key-job"] !== undefined) assert.equal(inputs["reset-at"], "${{ vars.KEY_CREDIT_RESET_AT }}", file);
  }
});

test("every select-model-credential next-leg call runs bare or under always(), never !cancelled()", () => {
  const states = [];
  for (const file of workflowFiles()) {
    for (const [id, job] of Object.entries(workflow(file).jobs ?? {})) {
      for (const step of job.steps ?? []) {
        if (String(step.uses ?? "").startsWith(SELECT_ACTION) && step.with?.state !== undefined) states.push([`${file} ${id}`, step.if ?? ""]);
      }
    }
  }
  assert.ok(states.length >= 9, `found ${states.length} next-leg calls`);
  for (const [where, condition] of states) assert.ok(condition === "" || condition === "${{ always() }}" || condition === "${{ always() && inputs.leg != 'fallback' }}" || condition === "${{ always() && inputs.leg == 'key' }}", `${where}: ${condition}`);
});

const EXPRESSION_KEYS = new Set(["default", "value", "env", "with", "if", "run"]);
function misplacedExpressions(text) {
  const lines = text.split("\n");
  const misplaced = [];
  const stack = [];
  for (const [i, line] of lines.entries()) {
    if (line.trim() === "" || line.trim().startsWith("#")) continue;
    const indent = line.length - line.trimStart().length;
    while (stack.length && stack.at(-1).indent >= indent) stack.pop();
    const key = /^\s*(?:- )?([\w-]+):/.exec(line)?.[1];
    if (line.includes("${{") && ![key, ...stack.map((s) => s.key)].some((k) => EXPRESSION_KEYS.has(k))) misplaced.push(`${i + 1}: ${line.trim()}`);
    if (key) stack.push({ indent, key });
  }
  return misplaced;
}

test("the pinned select-model-credential action.yml holds expressions only where GitHub evaluates them", async () => {
  const [uses] = new Set(selectCalls().map(([, u]) => u));
  const [path, sha] = uses.replace("melodic-software/ci-workflows/", "").split("@");
  const url = `https://raw.githubusercontent.com/melodic-software/ci-workflows/${sha}/${path}/action.yml`;
  const response = await retryFetch((u, init) => fetch(u, { ...init, signal: AbortSignal.timeout(15000) }), { log: () => {} })(url);
  assert.ok(response.ok, `${url} answered ${response.status}`);
  assert.deepEqual(misplacedExpressions(await response.text()), [], url);
  assert.deepEqual(misplacedExpressions("inputs:\n  credential-set:\n    description: \"Whether set: `${{ secrets.X != '' }}`.\"\n    default: \"false\"\n"), ["3: description: \"Whether set: `${{ secrets.X != '' }}`.\""]);
  assert.deepEqual(misplacedExpressions("inputs:\n  token:\n    description: >-\n      the job token, `${{ github.token }}`\n    default: ${{ github.token }}\n"), ["4: the job token, `${{ github.token }}`"]);
});

test("a credential passed outside the launcher step is caught", () => {
  const launcher = "melodic-software/ci-workflows/.github/actions/run-claude-cli@0123456789012345678901234567890123456789";
  const job = (steps, env) => ({ "runs-on": "ubuntu-24.04", ...(env ? { env } : {}), steps });
  const doc = (j) => ({ jobs: { j } });
  const stray = (d) => strayClaudeReaders({ doc: d, job: d.jobs.j }, "run-claude-cli");
  const through = { name: "Run", uses: launcher, with: { "api-key": "${{ secrets.R_CLAUDE_API_KEY }}" } };
  assert.deepEqual(stray(doc(job([through]))), [], "the launcher's own input");
  assert.deepEqual(stray(doc(job([{ name: "Has key", env: { P: "${{ secrets.R_CLAUDE_API_KEY != '' }}" }, run: "true" }, through]))), [], "a presence check");
  assert.deepEqual(stray(doc(job([{ name: "Call claude", env: { ANTHROPIC_API_KEY: "${{ secrets.R_CLAUDE_API_KEY }}" }, run: "claude -p hi" }]))), ["step Call claude"]);
  assert.deepEqual(stray(doc(job([through], { CLAUDE_CODE_OAUTH_TOKEN: "${{ secrets.R_CLAUDE_CODE_OAUTH_TOKEN }}" }))), ["job env"]);
  assert.deepEqual(stray({ env: { K: "${{ secrets.R_CLAUDE_API_KEY }}" }, jobs: { j: job([through]) } }), ["workflow env"]);
});

test("report-outcome keeps the base checkout its run-time .base imports need", () => {
  const config = parse(read("../../../docs/conventions/pr-pipeline.yaml"));
  assert.equal(config.activities["report-outcome"].checkout, "base");
  assert.match(read("../../scripts/work-resolve-issue/report-outcome.mjs"), /env\.BASE_PATH \|\| "\.base", "\.github", "actions"/);
});

test("factory write callers gate on FACTORY_LANES_ENABLED fail-closed, factory-pr-pipeline stays decoupled with FACTORY_REVIEW switches, and all six omit CLAUDE_API_KEY", () => {
  const canonicalBrake = "vars.FACTORY_LANES_ENABLED == 'true' && vars.FACTORY_LANES_REPO_ENABLED == 'true'";
  const writeCallers = [
    ["factory-dossier.yml", ["dossier"]],
    ["factory-intake.yml", ["label-needs-triage", "intake"]],
    ["factory-pr-pipeline-merge.yml", ["merge"]],
    ["factory-pr-pipeline-unblock.yml", ["resolve", "unblock"]],
    ["factory-sweep.yml", ["sweep"]],
    ["factory-work.yml", ["gate", "work"]],
  ];
  for (const [file, jobIds] of writeCallers) {
    const jobs = workflow(file).jobs;
    for (const id of jobIds) {
      const expr = String(jobs[id]?.if ?? "").replace(/\s+/g, " ");
      assert.ok(expr.includes(canonicalBrake), `${file} ${id} must gate fail-closed on FACTORY_LANES_ENABLED and FACTORY_LANES_REPO_ENABLED`);
      assert.doesNotMatch(expr, /CLAUDE_LANES_(?:REPO_)?DISABLED/, `${file} ${id} must not reference retired legacy lane brakes`);
    }
  }
  const mergeWf = workflow("factory-pr-pipeline-merge.yml");
  const mergeIf = String(mergeWf.jobs.merge?.if ?? "");
  const baseCtx = {
    "needs.resolve.outputs.proceed": "true",
    "vars.FACTORY_LANES_ENABLED": "true",
    "vars.FACTORY_LANES_REPO_ENABLED": "true",
    "github.event_name": "workflow_run",
    "github.ref": "refs/heads/main",
    "github.repository": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.head_repository.full_name": "melodic-software/claude-code-plugins",
  };
  assert.equal(evaluate(mergeIf, baseCtx), true, "merge runs when both factory switches are true on same-repo workflow_run");
  assert.equal(evaluate(mergeIf, { ...baseCtx, "github.event_name": "workflow_dispatch" }), true, "merge runs on main workflow_dispatch when both switches are true");
  assert.equal(evaluate(mergeIf, { ...baseCtx, "vars.FACTORY_LANES_ENABLED": "false" }), false, "merge skips when FACTORY_LANES_ENABLED is false");
  assert.equal(evaluate(mergeIf, { ...baseCtx, "vars.FACTORY_LANES_REPO_ENABLED": "false" }), false, "merge skips when FACTORY_LANES_REPO_ENABLED is false");
  assert.equal(evaluate(mergeIf, { ...baseCtx, "vars.FACTORY_LANES_ENABLED": "", "vars.FACTORY_LANES_REPO_ENABLED": "" }), false, "merge skips fail-closed when factory switches are unset");
  assert.equal(evaluate(mergeIf, { ...baseCtx, "github.event.workflow_run.head_repository.full_name": "other/claude-code-plugins" }), false, "merge refuses fork workflow_run");
  assert.equal(evaluate(mergeIf, { ...baseCtx, "needs.resolve.outputs.proceed": "false" }), false, "merge skips when resolve outputs proceed=false");
  assert.doesNotMatch(String(mergeWf.jobs.resolve?.if ?? ""), /FACTORY_LANES_(?:REPO_)?ENABLED/, "resolve stays ungated so CI Status rerun reconciliation still runs while Factory is off");
  const unblockResolveIf = String(workflow("factory-pr-pipeline-unblock.yml").jobs.resolve?.if ?? "");
  const unblockCtx = {
    "vars.FACTORY_LANES_ENABLED": "true",
    "vars.FACTORY_LANES_REPO_ENABLED": "true",
    "github.event_name": "workflow_run",
    "github.ref": "refs/heads/main",
    "github.repository": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.repository.full_name": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.head_repository.full_name": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.conclusion": "failure",
    "github.event.workflow_run.name": "Factory PR Pipeline",
  };
  assert.equal(evaluate(unblockResolveIf, unblockCtx), true, "unblock resolve runs when both factory switches are true");
  assert.equal(evaluate(unblockResolveIf, { ...unblockCtx, "vars.FACTORY_LANES_ENABLED": "false" }), false, "unblock resolve skips without runner boot when FACTORY_LANES_ENABLED is false");
  assert.equal(evaluate(unblockResolveIf, { ...unblockCtx, "vars.FACTORY_LANES_REPO_ENABLED": "false" }), false, "unblock resolve skips without runner boot when FACTORY_LANES_REPO_ENABLED is false");
  assert.equal(evaluate(unblockResolveIf, { ...unblockCtx, "vars.FACTORY_LANES_ENABLED": "", "vars.FACTORY_LANES_REPO_ENABLED": "" }), false, "unblock resolve skips fail-closed when factory switches are unset");
  assert.equal(evaluate(unblockResolveIf, { ...unblockCtx, "github.event.workflow_run.head_repository.full_name": "other/claude-code-plugins" }), false, "unblock resolve refuses fork workflow_run");
  const workGateIf = String(workflow("factory-work.yml").jobs.gate?.if ?? "");
  const workGateCtx = {
    "vars.FACTORY_LANES_ENABLED": "true",
    "vars.FACTORY_LANES_REPO_ENABLED": "true",
    "github.event_name": "workflow_run",
    "github.repository": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.repository.full_name": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.head_repository.full_name": "melodic-software/claude-code-plugins",
    "github.event.workflow_run.head_branch": "main",
    "github.event.workflow_run.conclusion": "success",
  };
  assert.equal(evaluate(workGateIf, workGateCtx), true, "work gate runs on main workflow_run when both factory switches are true");
  assert.equal(evaluate(workGateIf, { ...workGateCtx, "github.event_name": "issues" }), true, "work gate runs on issues event when both factory switches are true");
  assert.equal(evaluate(workGateIf, { ...workGateCtx, "vars.FACTORY_LANES_ENABLED": "false" }), false, "work gate skips without runner boot when FACTORY_LANES_ENABLED is false");
  assert.equal(evaluate(workGateIf, { ...workGateCtx, "vars.FACTORY_LANES_REPO_ENABLED": "false" }), false, "work gate skips without runner boot when FACTORY_LANES_REPO_ENABLED is false");
  assert.equal(evaluate(workGateIf, { ...workGateCtx, "vars.FACTORY_LANES_ENABLED": "", "vars.FACTORY_LANES_REPO_ENABLED": "" }), false, "work gate skips fail-closed when factory switches are unset");
  assert.equal(evaluate(workGateIf, { ...workGateCtx, "github.event.workflow_run.head_branch": "feat/x" }), false, "work gate refuses non-main workflow_run");
  const prPipelineIf = String(workflow("factory-pr-pipeline.yml").jobs["pr-pipeline"]?.if ?? "");
  assert.doesNotMatch(prPipelineIf, /FACTORY_LANES_(?:REPO_)?ENABLED|CLAUDE_LANES_(?:REPO_)?DISABLED|CLAUDE_(?:SECURITY_)?REVIEW_DISABLED/, "factory-pr-pipeline.yml stays decoupled from lane brakes and legacy review switches");
  assert.match(prPipelineIf, /vars\.FACTORY_REVIEW_DISABLED != 'true'/, "factory-pr-pipeline.yml reads FACTORY_REVIEW_DISABLED");
  assert.match(prPipelineIf, /vars\.FACTORY_SECURITY_REVIEW_DISABLED != 'true'/, "factory-pr-pipeline.yml reads FACTORY_SECURITY_REVIEW_DISABLED");
  for (const [file, jobId] of [
    ["factory-dossier.yml", "dossier"],
    ["factory-intake.yml", "intake"],
    ["factory-pr-pipeline.yml", "pr-pipeline"],
    ["factory-pr-pipeline-unblock.yml", "unblock"],
    ["factory-sweep.yml", "sweep"],
    ["factory-work.yml", "work"],
  ]) {
    assert.ok(!Object.hasOwn(workflow(file).jobs[jobId]?.secrets ?? {}, "CLAUDE_API_KEY"), `${file} ${jobId} omits dead CLAUDE_API_KEY`);
  }
  assert.deepEqual(
    workflow("factory-dossier.yml").jobs.dossier.permissions,
    { contents: "write", "id-token": "write", issues: "write", "pull-requests": "read" },
    "factory-dossier.yml grants pull-requests: read required by ci-workflows resolve-config",
  );
  assert.deepEqual(
    workflow("factory-intake.yml").jobs.intake.permissions,
    { contents: "read", issues: "write" },
    "factory-intake.yml stays least-privilege (no contents: write or id-token: write)",
  );
  assert.deepEqual(
    workflow("factory-sweep.yml").jobs.sweep.permissions,
    { contents: "write", "id-token": "write", issues: "write", "pull-requests": "write" },
    "factory-sweep.yml grants issues: write required by ci-workflows promote-conwip",
  );
});

