// test-scope: .github/capabilities/plugin-eval/check-compare-inputs.ts .github/capabilities/plugin-eval/check-pr-human-author.ts .github/capabilities/plugin-eval/build-compare-arms.ts .github/capabilities/plugin-eval/check-compare-arm-artifacts.ts .github/capabilities/plugin-eval/post-compare-record.ts .github/workflows/pr-run-plugin-evals.yml .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { classifyCompareArmsOutcome, runBuildCompareArms } from "./build-compare-arms.ts";
import { checkCompareArmArtifacts } from "./check-compare-arm-artifacts.ts";
import { runCheckCompareInputs, validateCompareInputs } from "./check-compare-inputs.ts";
import { evaluatePrHumanAuthor } from "./check-pr-human-author.ts";
import { runPostCompareRecord } from "./post-compare-record.ts";

const SHA_A = "a".repeat(40);
const SHA_B = "b".repeat(40);

test("validateCompareInputs checks PR, head SHA, target, cost cap, selection, and hashes concurrency group", () => {
  const base = {
    PR: "21322",
    HEAD_SHA: SHA_A,
    TARGET: "plugins/testing",
    COST_CAP: "5",
    CASE: "",
    CASES: "c1 c2",
    TAGS: "",
    PROBES: "false",
  };
  const ok = validateCompareInputs(base);
  assert.equal(ok.ok, true);
  assert.equal(ok.plugin, "testing");
  assert.equal(ok.costCapUsd, "5");
  assert.match(ok.concurrencyGroup ?? "", /^eval-compare-21322-[0-9a-f]{64}$/u);

  const fromMaxCost = validateCompareInputs({ ...base, COST_CAP: "", MAX_COST_USD: "8" });
  assert.equal(fromMaxCost.ok, true);
  assert.equal(fromMaxCost.costCapUsd, "8");

  const capOverridesMax = validateCompareInputs({ ...base, COST_CAP: "9", MAX_COST_USD: "5" });
  assert.equal(capOverridesMax.ok, true);
  assert.equal(capOverridesMax.costCapUsd, "9");

  assert.equal(
    validateCompareInputs({ ...base, TARGET: "plugins/testing/" }).concurrencyGroup,
    ok.concurrencyGroup,
  );
  assert.equal(
    validateCompareInputs({ ...base, HEAD_SHA: SHA_B, COST_CAP: "12" }).concurrencyGroup,
    ok.concurrencyGroup,
  );
  assert.notEqual(
    validateCompareInputs({ ...base, CASES: "c1" }).concurrencyGroup,
    ok.concurrencyGroup,
  );
  assert.notEqual(
    validateCompareInputs({ ...base, PROBES: "true" }).concurrencyGroup,
    ok.concurrencyGroup,
  );

  for (const [label, overrides, pattern] of [
    ["bad pr", { PR: "0" }, /pr must be a pull request number/u],
    ["bad sha", { HEAD_SHA: "abc" }, /head-sha must be a full 40-character SHA/u],
    ["bad target", { TARGET: "other/testing" }, /target must be a plugin directory/u],
    [
      "cost cap empty and no max cost",
      { COST_CAP: "", MAX_COST_USD: "" },
      /cost-cap-usd or max-cost-usd is required/u,
    ],
    [
      "cost cap 0 overrides valid max cost",
      { COST_CAP: "0", MAX_COST_USD: "5" },
      /cost-cap-usd or max-cost-usd is required/u,
    ],
    ["cost cap 13", { COST_CAP: "13" }, /cost-cap-usd or max-cost-usd is required/u],
    ["cost cap decimal", { COST_CAP: "2.5" }, /cost-cap-usd or max-cost-usd is required/u],
    [
      "max cost 0 when cost cap empty",
      { COST_CAP: "", MAX_COST_USD: "0" },
      /cost-cap-usd or max-cost-usd is required/u,
    ],
    [
      "max cost 13 when cost cap empty",
      { COST_CAP: "", MAX_COST_USD: "13" },
      /cost-cap-usd or max-cost-usd is required/u,
    ],
    ["no selection", { CASE: "", CASES: "", TAGS: "" }, /set case, cases or tag/u],
    [
      "wildcard probes",
      { CASE: "* ?", CASES: "", TAGS: "", PROBES: "true" },
      /probes compare needs/u,
    ],
    ["case and cases", { CASE: "a*", CASES: "c1" }, /case and cases cannot both be set/u],
    ["leading dash", { CASES: "ok -bad" }, /must not start with -/u],
  ] as const) {
    const res = validateCompareInputs({ ...base, ...overrides });
    assert.equal(res.ok, false, label);
    assert.match(res.message ?? "", pattern, label);
  }

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "compare-inputs-"));
  try {
    const outFile = path.join(dir, "gh-out");
    fs.writeFileSync(outFile, "", "utf8");
    const written = runCheckCompareInputs({
      ...base,
      COST_CAP: "",
      MAX_COST_USD: "7",
      GITHUB_OUTPUT: outFile,
    });
    assert.equal(written.ok, true);
    const content = fs.readFileSync(outFile, "utf8");
    assert.match(content, /^plugin=testing$/mu);
    assert.match(content, /^cost-cap-usd=7$/mu);
    assert.match(content, /^concurrency-group=eval-compare-21322-[0-9a-f]{64}$/mu);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("evaluatePrHumanAuthor accepts listed human, rejects bot and unread author", () => {
  const doc = {
    version: 1,
    actors: [
      { id: 153232337, kind: "human" },
      { id: 337595936, kind: "bot" },
    ],
  };
  const readDoc = () => doc;
  const env = { GITHUB_REPOSITORY: "o/r", PR: "7", LIST: "list.json" };

  assert.deepEqual(
    evaluatePrHumanAuthor(env, () => "153232337", readDoc),
    { ok: true },
  );

  const bot = evaluatePrHumanAuthor(env, () => "337595936", readDoc);
  assert.equal(bot.ok, false);
  assert.match(bot.message ?? "", /^::notice::bot-author:/u);

  const unread = evaluatePrHumanAuthor(env, () => "", readDoc);
  assert.equal(unread.ok, false);
  assert.match(unread.message ?? "", /^::notice::read-fault:/u);

  const missingDoc = evaluatePrHumanAuthor(
    env,
    () => "153232337",
    () => null,
  );
  assert.equal(missingDoc.ok, false);
  assert.match(missingDoc.message ?? "", /^::notice::bot-author:/u);
});

test("build-compare-arms classifies known refusal exit codes and writes cannot-start output", () => {
  assert.deepEqual(classifyCompareArmsOutcome(0, []), { exitCode: 0 });
  assert.deepEqual(classifyCompareArmsOutcome(3, []), { exitCode: 3 });
  assert.equal(classifyCompareArmsOutcome(3, ["refused=true"]).cannotStart, "compare-refused");
  assert.equal(
    classifyCompareArmsOutcome(4, ["refused=tool-not-granted"]).cannotStart,
    "compare-tool-not-granted",
  );
  assert.equal(classifyCompareArmsOutcome(4, ["refused=true"]).exitCode, 4);
  assert.equal(
    classifyCompareArmsOutcome(5, ["refused=selection-not-granted"]).cannotStart,
    "compare-selection-not-granted",
  );
  assert.equal(classifyCompareArmsOutcome(1, ["refused=true"]).exitCode, 1);

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "compare-arms-ts-"));
  try {
    const outFile = path.join(dir, "gh-out");
    fs.writeFileSync(outFile, "refused=true\n", "utf8");
    const res = runBuildCompareArms({ GITHUB_OUTPUT: outFile }, () => 3);
    assert.equal(res.exitCode, 0);
    assert.equal(res.cannotStart, "compare-refused");
    assert.match(fs.readFileSync(outFile, "utf8"), /^cannot-start=compare-refused$/mu);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test("checkCompareArmArtifacts fails when either arm artifact id is empty", () => {
  assert.deepEqual(checkCompareArmArtifacts({ BEFORE_ID: "1", AFTER_ID: "2" }), {
    ok: true,
  });
  assert.deepEqual(checkCompareArmArtifacts({ AFTER_ID: "2", AFTER_ONLY: "true" }), {
    ok: true,
  });
  for (const env of [
    { BEFORE_ID: "", AFTER_ID: "2" },
    { BEFORE_ID: "1", AFTER_ID: "" },
    { AFTER_ID: "", AFTER_ONLY: "true" },
    { AFTER_ID: "2", AFTER_ONLY: "false" },
    {},
  ]) {
    const res = checkCompareArmArtifacts(env);
    assert.equal(res.ok, false);
    assert.match(res.message ?? "", /^::error::an arm uploaded no result/u);
  }
});

test("runPostCompareRecord guards verdict and attempt, stages body, and posts via callback", () => {
  const badVerdict = runPostCompareRecord({ VERDICT: "LOSS", GITHUB_RUN_ATTEMPT: "1" });
  assert.equal(badVerdict.exitCode, 1);
  assert.match(badVerdict.stdout, /compare-record requires VERDICT=PASS, got LOSS/u);

  const emptyVerdict = runPostCompareRecord({ VERDICT: "", GITHUB_RUN_ATTEMPT: "1" });
  assert.equal(emptyVerdict.exitCode, 1);
  assert.match(emptyVerdict.stdout, /got empty/u);

  const rerun = runPostCompareRecord({ VERDICT: "PASS", GITHUB_RUN_ATTEMPT: "2" });
  assert.equal(rerun.exitCode, 1);
  assert.match(rerun.stdout, /rerun-refused:/u);

  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "post-record-"));
  try {
    let seen: { repo: string; pr: string; body: string } | null = null;
    const posted = runPostCompareRecord(
      {
        VERDICT: "PASS",
        GITHUB_RUN_ATTEMPT: "1",
        GITHUB_REPOSITORY: "o/r",
        PR: "42",
        BODY: "record body",
        RUNNER_TEMP: dir,
      },
      (repo, pr, recordPath) => {
        seen = { repo, pr, body: fs.readFileSync(recordPath, "utf8") };
        return { status: 0, stdout: "https://github.com/o/r/issues/42#comment-1\n", stderr: "" };
      },
    );
    assert.equal(posted.exitCode, 0);
    assert.deepEqual(seen, { repo: "o/r", pr: "42", body: "record body" });
    assert.match(posted.stdout, /#comment-1/u);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});
