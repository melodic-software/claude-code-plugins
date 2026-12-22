// test-scope: .github/scripts/lib/step-runtime.mjs .github/capabilities/plugin-eval-leg/shared.ts .github/capabilities/plugin-eval-leg/resolve-options.ts .github/capabilities/plugin-eval-leg/check-subscription-guard.ts .github/capabilities/plugin-eval-leg/check-trusted-dispatcher.ts .github/capabilities/plugin-eval-leg/apply-edit.ts .github/capabilities/plugin-eval-leg/resolve-plugin-tools.ts .github/capabilities/plugin-eval-leg/plan-finalization.ts .github/capabilities/plugin-eval-leg/prepare-telemetry.ts .github/capabilities/plugin-eval-leg/report-credential-stop.ts .github/workflows/pr-run-plugin-evals-leg.yml .github/workflows/_measure-skill-edit-pass.yml
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { applyVerifiedEdit } from "./apply-edit.ts";
import { evaluateSubscriptionGuard } from "./check-subscription-guard.ts";
import { evaluateTrustedDispatcher } from "./check-trusted-dispatcher.ts";
import { buildFinalizationPlan } from "./plan-finalization.ts";
import { resolveTelemetryFields, runPrepareTelemetry } from "./prepare-telemetry.ts";
import {
  evaluateKeyStop,
  evaluateSubscriptionStop,
} from "./report-credential-stop.ts";
import {
  buildOptionOutputs,
  resolveLegOptions,
  runResolveOptions,
} from "./resolve-options.ts";
import { resolveRequiredPluginTools } from "./resolve-plugin-tools.ts";
import {
  OPTIONS_FILE_NAME,
  VERDICT_FAILED_FILE_NAME,
  VERDICT_FILE_NAME,
  readJsonFile,
  writeJsonFile,
} from "./shared.ts";

test("resolveLegOptions merges options-json overrides over legacy inputs and rejects malformed JSON", () => {
  const legacy = resolveLegOptions({
    OPTIONS_JSON: "{}",
    MODE: "suite",
    LEG: "key",
    LANE: "evals",
    EVENT_NAME: "workflow_dispatch",
    MAX_COST_USD: "7",
    ENV_SCRUB: "true",
    PROBES: "true",
    CALIBRATE: "true",
  });
  assert.equal(legacy.maxCostUsd, "7");
  assert.equal(legacy.envScrub, true);
  assert.equal(legacy.probes, true);
  assert.equal(legacy.jobId, "run-eval");

  const overridden = resolveLegOptions({
    OPTIONS_JSON: JSON.stringify({
      plugin: "testing",
      pass: "b",
      "max-cost-usd": 9,
      "env-scrub": false,
      "allow-subscription": true,
      cases: "c1 c2",
      "debug-errors": true,
    }),
    MODE: "pass",
    LEG: "subscription",
    LANE: "eval-compare",
    PLUGIN: "legacy-plugin",
    MAX_COST_USD: "5",
    ENV_SCRUB: "true",
  });
  assert.equal(overridden.plugin, "testing");
  assert.equal(overridden.pass, "b");
  assert.equal(overridden.maxCostUsd, "9");
  assert.equal(overridden.envScrub, false);
  assert.equal(overridden.allowSubscription, true);
  assert.equal(overridden.cases, "c1 c2");
  assert.equal(overridden.debugErrors, true);
  assert.equal(overridden.jobId, "run-eval-subscription");

  const outputs = buildOptionOutputs(legacy);
  assert.equal(outputs["event-name"], "workflow_dispatch");
  assert.equal(outputs["env-scrub-flag"], "1");
  assert.equal(outputs["effective-calibrate"], "true");
  assert.equal(outputs["effective-probes"], "true");
  assert.equal(outputs["stage-root"], ".base");

  const withLegOverrides = resolveLegOptions({
    OPTIONS_JSON: JSON.stringify({ plugin: "testing", "max-cost-usd": 7 }),
    LEG_OPTIONS_JSON: JSON.stringify({
      "job-id": "run-eval-subscription",
      pass: "compare-after",
      "prev-reason": "credit-stop",
    }),
    MODE: "pass",
    LEG: "subscription",
  });
  assert.equal(withLegOverrides.plugin, "testing");
  assert.equal(withLegOverrides.maxCostUsd, "7");
  assert.equal(withLegOverrides.pass, "compare-after");
  assert.equal(withLegOverrides.prevReason, "credit-stop");
  assert.equal(withLegOverrides.jobId, "run-eval-subscription");

  const prOutputs = buildOptionOutputs(
    resolveLegOptions({
      MODE: "suite",
      LEG: "key",
      EVENT_NAME: "workflow_run",
      ENV_SCRUB: "false",
      PROBES: "true",
      CALIBRATE: "true",
    }),
  );
  assert.equal(prOutputs["env-scrub-flag"], "1");
  assert.equal(prOutputs["effective-calibrate"], "false");
  assert.equal(prOutputs["effective-probes"], "false");
  assert.equal(prOutputs["stage-root"], ".head");
  assert.equal(prOutputs["run-stage-hooks"], "false");

  assert.throws(
    () => resolveLegOptions({ OPTIONS_JSON: "not-json" }),
    /not valid JSON/u,
  );
  assert.throws(
    () => resolveLegOptions({ OPTIONS_JSON: "[]" }),
    /must be a JSON object/u,
  );
});

test("runResolveOptions persists options file and appends outputs", () => {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "resolve-options-"));
  try {
    const ghOut = path.join(work, "github-output");
    fs.writeFileSync(ghOut, "", "utf8");
    runResolveOptions({
      OPTIONS_JSON: JSON.stringify({ plugin: "review", pass: "a", runs: 3 }),
      MODE: "pass",
      LEG: "key",
      LANE: "eval-hill-climb-pass",
      RUNNER_TEMP: work,
      GITHUB_OUTPUT: ghOut,
    });
    const stored = readJsonFile<{ plugin: string; pass: string; runs: string }>(
      path.join(work, OPTIONS_FILE_NAME),
    );
    assert.equal(stored?.plugin, "review");
    assert.equal(stored?.pass, "a");
    assert.equal(stored?.runs, "3");
    const written = fs.readFileSync(ghOut, "utf8");
    assert.match(written, /^plugin=review$/m);
    assert.match(written, /^artifact-tag=a$/m);
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});

test("evaluateSubscriptionGuard refuses off-default refs and wildcard-only or empty case filters", () => {
  for (const okCase of [
    { CASE: "p1-*" },
    { CASES: "c1 c2" },
    { TAGS: "interview" },
  ]) {
    const res = evaluateSubscriptionGuard({
      REF: "refs/heads/main",
      DEFAULT_BRANCH: "main",
      ...okCase,
    });
    assert.ok(res.ok, JSON.stringify(okCase));
  }

  for (const badCase of [
    {},
    { CASE: "*" },
    { CASE: " ** " },
    { CASE: "?" },
    { CASES: "  " },
    { TAGS: " " },
    { REF: "refs/heads/feat/x", CASES: "c1" },
    { REF: "refs/tags/v1", TAGS: "t" },
  ]) {
    const res = evaluateSubscriptionGuard({
      REF: "refs/heads/main",
      DEFAULT_BRANCH: "main",
      ...badCase,
    });
    assert.ok(!res.ok, JSON.stringify(badCase));
    assert.match(res.message ?? "", /^::error::/u);
  }
});

test("check-subscription-guard CLI fails closed when invoked directly or through a symlink", () => {
  const scriptPath = fileURLToPath(new URL("./check-subscription-guard.ts", import.meta.url));
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "sub-guard-cli-"));
  try {
    const symlinkPath = path.join(work, "check-subscription-guard-link.ts");
    fs.symlinkSync(scriptPath, symlinkPath);
    for (const entry of [scriptPath, symlinkPath]) {
      const res = spawnSync(process.execPath, [entry], {
        encoding: "utf8",
        env: {
          PATH: process.env.PATH,
          REF: "refs/heads/feat/branch",
          DEFAULT_BRANCH: "main",
          CASES: "c1",
        },
      });
      assert.equal(res.status, 1, entry);
      assert.match(res.stdout, /^::error::/u, entry);
    }
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});

test("evaluateTrustedDispatcher allows listed human on attempt 1 and rejects reruns, bots, invalid sender ids, and unlisted actors", () => {
  const listDoc = {
    version: 1,
    actors: [
      { id: 153232337, kind: "human" },
      { id: 337595936, kind: "bot" },
    ],
  };
  const readStub = () => listDoc;

  assert.ok(
    evaluateTrustedDispatcher(
      {
        GITHUB_RUN_ATTEMPT: "1",
        APP_SENDER_ID: "337595936",
        ACTOR_ID: "153232337",
        LIST: "trusted.json",
      },
      readStub,
    ).ok,
  );

  const rerun = evaluateTrustedDispatcher(
    {
      GITHUB_RUN_ATTEMPT: "2",
      APP_SENDER_ID: "337595936",
      ACTOR_ID: "153232337",
      LIST: "trusted.json",
    },
    readStub,
  );
  assert.ok(!rerun.ok);
  assert.match(rerun.message ?? "", /rerun-refused/u);

  const badSender = evaluateTrustedDispatcher(
    {
      GITHUB_RUN_ATTEMPT: "1",
      APP_SENDER_ID: "0",
      ACTOR_ID: "153232337",
      LIST: "trusted.json",
    },
    readStub,
  );
  assert.ok(!badSender.ok);
  assert.match(badSender.message ?? "", /AUTOMATION_LANES_APP_SENDER_ID/u);

  const botActor = evaluateTrustedDispatcher(
    {
      GITHUB_RUN_ATTEMPT: "1",
      APP_SENDER_ID: "337595936",
      ACTOR_ID: "337595936",
      LIST: "trusted.json",
    },
    readStub,
  );
  assert.ok(!botActor.ok);
  assert.match(botActor.message ?? "", /bot-actor/u);

  const unlisted = evaluateTrustedDispatcher(
    {
      GITHUB_RUN_ATTEMPT: "1",
      APP_SENDER_ID: "337595936",
      ACTOR_ID: "99999",
      LIST: "trusted.json",
    },
    readStub,
  );
  assert.ok(!unlisted.ok);
  assert.match(unlisted.message ?? "", /untrusted-actor/u);
});

test("applyVerifiedEdit refuses missing/symlink patches and SHA mismatches, and applies verified patches", () => {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "apply-edit-"));
  try {
    const patchPath = path.join(work, "edit.patch");
    const content = "diff --git a/a.txt b/a.txt\n";
    fs.writeFileSync(patchPath, content, "utf8");
    const digest = crypto.createHash("sha256").update(content).digest("hex");

    const symlinkPath = path.join(work, "link.patch");
    fs.symlinkSync(patchPath, symlinkPath);
    const symResult = applyVerifiedEdit({ PATCH: symlinkPath, WANT: digest });
    assert.ok(!symResult.ok);
    assert.match(symResult.message ?? "", /holds no edit\.patch/u);

    const missingResult = applyVerifiedEdit({
      PATCH: path.join(work, "missing.patch"),
      WANT: digest,
    });
    assert.ok(!missingResult.ok);
    assert.match(missingResult.message ?? "", /holds no edit\.patch/u);

    const badSha = applyVerifiedEdit({ PATCH: patchPath, WANT: "0".repeat(64) });
    assert.ok(!badSha.ok);
    assert.match(badSha.message ?? "", /does not match the SHA-256/u);

    const gitCalls: readonly string[][] = [];
    const okResult = applyVerifiedEdit(
      { PATCH: patchPath, WANT: digest, BASE_DIR: ".base" },
      (args) => {
        (gitCalls as string[][]).push([...args]);
        return 0;
      },
    );
    assert.ok(okResult.ok);
    assert.deepEqual(gitCalls, [
      ["-C", ".base", "apply", "--check", patchPath],
      ["-C", ".base", "apply", patchPath],
    ]);
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});

test("resolveRequiredPluginTools detects ffmpeg, shfmt, goimports, and typos plugins accurately", () => {
  assert.deepEqual(resolveRequiredPluginTools(""), {
    ffmpeg: false,
    shfmt: false,
    goimports: false,
    typos: false,
  });
  assert.deepEqual(
    resolveRequiredPluginTools(
      "plugins/knowledge\nplugins/bash-format\nplugins/go-format\nplugins/spelling\n",
    ),
    {
      ffmpeg: true,
      shfmt: true,
      goimports: true,
      typos: true,
    },
  );
  assert.equal(resolveRequiredPluginTools("plugins/source-control").shfmt, true);
  assert.equal(resolveRequiredPluginTools("plugins/explainer-video").ffmpeg, true);
  assert.equal(resolveRequiredPluginTools("plugins/playwright").ffmpeg, true);
});

test("buildFinalizationPlan and resolveTelemetryFields produce exact routing and fallback outcomes", () => {
  const opts = resolveLegOptions({
    MODE: "suite",
    LEG: "key",
    LANE: "evals",
    EVENT_NAME: "workflow_dispatch",
    CREDIT_MARKER: "key-credit-stop-EVALS_CLAUDE_API_KEY",
    CALIBRATE: "true",
    DEBUG_ERRORS: "true",
    DEBUG_COMMANDS: "false",
    ADVISORY: "true",
    RUNS: "2",
    MODEL: "claude-opus-5-5",
    EFFORT: "high",
  });
  const plan = buildFinalizationPlan(
    {
      MODE: "suite",
      EVENT_NAME: "workflow_dispatch",
      STAGE_GO: "true",
      JUDGE_HANDOFF: "false",
    },
    opts,
  );
  assert.equal(plan.suiteNotHandedOff, true);
  assert.equal(plan.suiteDispatchReady, true);
  assert.equal(plan.scoreCalibration, true);
  assert.equal(plan.printBashErrors, true);
  assert.equal(plan.printBashCommands, false);
  assert.equal(plan.redactFlag, "");

  const prPlan = buildFinalizationPlan(
    {
      MODE: "suite",
      EVENT_NAME: "workflow_run",
      STAGE_GO: "true",
      JUDGE_HANDOFF: "false",
    },
    opts,
  );
  assert.equal(prPlan.suiteNotHandedOff, true);
  assert.equal(prPlan.suiteDispatchReady, false);
  assert.equal(prPlan.redactFlag, "--redact");

  const meta = resolveTelemetryFields({
    env: {
      MODE: "suite",
      LEG: "key",
      JOB_STATUS: "success",
      EVAL_OUTCOME: "failure",
      RUNNER_TEMP: "/tmp/test",
    },
    options: opts,
    verdict: {
      handoff: true,
      handoffReason: "credit-stop",
      laneClass: "credit-stop",
      outcome: "failure",
      suites: "plugins/testing\tevals\n",
    },
  });
  assert.equal(meta.writeCreditMarker, true);
  assert.equal(meta.outcome, "failure");
  assert.equal(meta.credential, "EVALS_CLAUDE_API_KEY");
  assert.equal(meta.effort, "high");

  const envFirstMeta = resolveTelemetryFields({
    env: {
      MODE: "suite",
      LEG: "key",
      JOB_STATUS: "success",
      CLAUDE_CODE_EFFORT_LEVEL: "medium",
      RUNNER_TEMP: "/tmp/test",
    },
    options: opts,
    verdict: null,
  });
  assert.equal(envFirstMeta.effort, "medium");

  const prOpts = resolveLegOptions({
    MODE: "suite",
    LEG: "key",
    EVENT_NAME: "workflow_run",
    EFFORT: "high",
  });
  const prMeta = resolveTelemetryFields({
    env: { MODE: "suite", LEG: "key", JOB_STATUS: "success", RUNNER_TEMP: "/tmp/test" },
    options: prOpts,
    verdict: null,
  });
  assert.equal(prMeta.effort, "unset");

  const noJudgeMeta = resolveTelemetryFields({
    env: {
      MODE: "pass",
      LEG: "subscription",
      JOB_STATUS: "success",
      EVAL_OUTCOME: "skipped",
      FALLBACK_REASON: "credit-stop",
      RUNNER_TEMP: "/tmp/test",
    },
    options: null,
    verdict: null,
  });
  assert.equal(noJudgeMeta.outcome, "skipped");
  assert.equal(noJudgeMeta.fallbackReason, "credit-stop");
  assert.equal(noJudgeMeta.credential, "EVALS_CLAUDE_CODE_OAUTH_TOKEN");
  assert.equal(noJudgeMeta.effort, "unset");

  const work = fs.mkdtempSync(path.join(os.tmpdir(), "prepare-telemetry-"));
  try {
    const ghOut = path.join(work, "github-output");
    fs.writeFileSync(ghOut, "", "utf8");
    runResolveOptions({
      OPTIONS_JSON: JSON.stringify({ effort: "xhigh", model: "claude-opus-5-5" }),
      MODE: "suite",
      LEG: "key",
      EVENT_NAME: "workflow_dispatch",
      RUNNER_TEMP: work,
      GITHUB_OUTPUT: ghOut,
    });
    const teleOut = path.join(work, "telemetry-output");
    fs.writeFileSync(teleOut, "", "utf8");
    const prepared = runPrepareTelemetry({
      MODE: "suite",
      LEG: "key",
      JOB_STATUS: "success",
      EVAL_OUTCOME: "success",
      RUNNER_TEMP: work,
      GITHUB_OUTPUT: teleOut,
    });
    assert.equal(prepared.effort, "xhigh");
    assert.match(fs.readFileSync(teleOut, "utf8"), /^effort=xhigh$/m);

    writeJsonFile(path.join(work, VERDICT_FILE_NAME), {
      handoff: false,
      handoffReason: "",
      laneClass: "",
      outcome: "success",
      suites: "plugins/testing\tevals\n",
    });
    fs.writeFileSync(
      path.join(work, VERDICT_FAILED_FILE_NAME),
      "eval-verdict\n",
      "utf8",
    );
    const advisoryOut = path.join(work, "telemetry-advisory-output");
    fs.writeFileSync(advisoryOut, "", "utf8");
    const advisoryFailed = runPrepareTelemetry({
      MODE: "suite",
      LEG: "key",
      JOB_STATUS: "success",
      EVAL_OUTCOME: "success",
      RUNNER_TEMP: work,
      GITHUB_OUTPUT: advisoryOut,
    });
    assert.equal(advisoryFailed.outcome, "failure");
    assert.equal(advisoryFailed.judgeOutcome, "failure");
    assert.equal(advisoryFailed.failureClass, "eval-verdict");
    const advisoryText = fs.readFileSync(advisoryOut, "utf8");
    assert.match(advisoryText, /^outcome=failure$/m);
    assert.match(advisoryText, /^judge-outcome=failure$/m);
    assert.match(advisoryText, /^failure-class=eval-verdict$/m);

    const jobFailed = resolveTelemetryFields({
      env: {
        MODE: "suite",
        LEG: "key",
        JOB_STATUS: "failure",
        EVAL_OUTCOME: "success",
        RUNNER_TEMP: "/tmp/test",
      },
      options: opts,
      verdict: {
        handoff: false,
        handoffReason: "",
        laneClass: "",
        outcome: "success",
        suites: "plugins/testing\tevals\n",
      },
    });
    assert.equal(jobFailed.outcome, "failure");
    assert.equal(jobFailed.judgeOutcome, "failure");
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});

test("evaluateKeyStop and evaluateSubscriptionStop match all handoff and refusal states", () => {
  const passMove = evaluateKeyStop({
    MODE: "pass",
    REASON: "credit-stop",
    NEXT: "subscription",
  });
  assert.equal(passMove.exitCode, 0);
  assert.match(passMove.message, /^::notice::/u);

  const passRefuse = evaluateKeyStop({
    MODE: "pass",
    REASON: "no-key",
    NEXT: "",
  });
  assert.equal(passRefuse.exitCode, 1);
  assert.match(passRefuse.message, /^::error::EVALS credentials not assigned/u);

  const prWarn = evaluateKeyStop({
    MODE: "suite",
    EVENT: "workflow_run",
    REASON: "credit-stop",
    NEXT: "subscription",
  });
  assert.equal(prWarn.exitCode, 0);
  assert.match(prWarn.message, /^::warning::/u);

  const unfilteredSuite = evaluateKeyStop({
    MODE: "suite",
    EVENT: "workflow_dispatch",
    REASON: "credit-stop",
    NEXT: "subscription",
    CASE: "*",
  });
  assert.equal(unfilteredSuite.exitCode, 1);
  assert.match(unfilteredSuite.message, /names case, cases or tag/u);

  const filteredSuite = evaluateKeyStop({
    MODE: "suite",
    EVENT: "workflow_dispatch",
    REASON: "credit-stop",
    NEXT: "subscription",
    CASES: "c1",
  });
  assert.equal(filteredSuite.exitCode, 0);
  assert.match(filteredSuite.message, /^::notice::/u);

  const subPass = evaluateSubscriptionStop({
    MODE: "pass",
    KEY_REASON: "credit-stop",
    REASON: "limit-stop",
  });
  assert.equal(subPass.exitCode, 1);
  assert.match(subPass.message, /uploads no result; no fallback leg runs/u);

  const subSuite = evaluateSubscriptionStop({
    MODE: "suite",
    KEY_REASON: "no-key",
    REASON: "no-token",
  });
  assert.equal(subSuite.exitCode, 1);
  assert.match(subSuite.message, /so no case ran; no fallback leg runs/u);
});
