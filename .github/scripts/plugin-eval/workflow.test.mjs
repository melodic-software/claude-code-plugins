// test-scope: .github/scripts/plugin-eval/resolve-models.sh .github/scripts/plugin-eval/last-messages.mjs .github/scripts/plugin-eval/summarize.mjs .github/scripts/plugin-eval/compare-verdict.mjs .github/scripts/plugin-eval/judge-compare.sh plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/bash_paths.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/model_id.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py
// test-scope: plugins/evals/vendor/gitleaks/gitleaks-rules.json plugins/evals/scripts/redact.py .github/actions/log-api-budget/api-budget.bash lib/publish-gate.mjs .github/scripts/plugin-eval/run-stage-hook.sh .github/scripts/lib/step-runtime.mjs .github/capabilities/package.json .github/capabilities/plugin-eval-leg/shared.ts
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { apiBudgetLibrary } from "../lib/api-budget-library.mjs";
import { evaluate } from "../lib/gate-expression.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const text = readFileSync(new URL("../../workflows/pr-run-plugin-evals.yml", import.meta.url), "utf8");
const legText = readFileSync(new URL("../../workflows/pr-run-plugin-evals-leg.yml", import.meta.url), "utf8");
const finalizeActionText = readFileSync(new URL("../../actions/collect-eval-leg-results/action.yml", import.meta.url), "utf8");
const telemetryActionText = readFileSync(new URL("../../actions/publish-eval-leg-telemetry/action.yml", import.meta.url), "utf8");
const denyScript = readFileSync(new URL("./deny-runner-reads.sh", import.meta.url), "utf8");
const probeScript = readFileSync(new URL("./probe-policy.sh", import.meta.url), "utf8");
const runPassScript = readFileSync(new URL("./run-pass.sh", import.meta.url), "utf8");
const runEvalScript = readFileSync(new URL("./run-plugin-eval.sh", import.meta.url), "utf8");
const summarizeScript = readFileSync(new URL("./summarize-results.sh", import.meta.url), "utf8");
const step = (name) => {
  const start = legText.indexOf(`- name: ${name}\n`);
  assert.ok(start > 0, `step ${name}`);
  return legText.slice(start).split("\n      - name:")[0];
};
const actionStep = (actionText, name) => {
  const start = actionText.indexOf(`- name: ${name}\n`);
  assert.ok(start > 0, `action step ${name}`);
  return `${actionText.slice(start).split("\n    - name:")[0]}\n`;
};

test("every step of the leg fails on a model that the account may not use", () => {
  const top = legText.slice(legText.indexOf("\nenv:\n"), legText.indexOf("\njobs:\n"));
  assert.match(top, /\n {2}CLAUDE_CODE_DISABLE_MODEL_ACCESS_FALLBACK: "1"\n/);
  assert.equal(legText.split("CLAUDE_CODE_DISABLE_MODEL_ACCESS_FALLBACK").length, 2, "no step sets it again");
});

test("a pull request run denies reads of /proc and runner state before sudo is removed", () => {
  const deny = step("Deny the eval's reads of process and runner state");
  assert.match(deny, /if: steps\.credential\.outputs\.present == 'true' && \(inputs\.mode == 'pass' \|\| steps\.stage\.outputs\.go == 'true' && steps\.opts\.outputs\.event-name == 'workflow_run'\)\n/);
  assert.match(deny, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/deny-runner-reads\.sh\n/);
  for (const rule of ["Read(//proc/**)", "Read(//sys/**)", "Read(//home/runner/runners/**)", "Read(//home/runner/actions-runner/**)"]) {
    assert.ok(denyScript.includes(`"${rule}"`), rule);
  }
  assert.match(denyScript, /case "\$exe" in\n\s+\*\/bin\/Runner\.Worker\)\n\s+runner_root=/);
  assert.match(denyScript, /--arg runner "Read\(\/\$runner_root\/\*\*\)" --arg temp "Read\(\/\$work\/_temp\/\*\*\)" --arg actions "Read\(\/\$work\/_actions\/\*\*\)"/);
  assert.match(denyScript, /if \[\[ -z "\$runner_root" \]\]; then\n\s+echo "::error::[^"]+"\n\s+exit 1/);
  assert.match(denyScript, /sudo install -D -m 0644 -o root -g root "\$policy" \/etc\/claude-code\/managed-settings\.json/);
  assert.match(denyScript, /jq -e '\(\.permissions\.deny \| index\("Read\(\/\/proc\/\*\*\)"\)\) and \.permissions\.disableBypassPermissionsMode == "disable"'/);
  assert.ok(legText.indexOf("- name: Deny the eval's reads") < legText.indexOf("- name: Isolate the runner"));
  assert.ok(legText.indexOf("- name: Deny the eval's reads") < legText.indexOf("- name: Run the plugin eval"));
});

test("a pull request run proves the policy denies the reads before any case runs", () => {
  const probe = step("Probe that the policy denies those reads");
  assert.match(probe, /if: steps\.credential\.outputs\.present == 'true' && \(inputs\.mode == 'pass' \|\| steps\.stage\.outputs\.go == 'true' && steps\.opts\.outputs\.event-name == 'workflow_run'\)\n/);
  assert.match(probe, /RUNNER_ROOT: \$\{\{ steps\.deny\.outputs\.runner-root \}\}/);
  assert.match(probe, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/probe-policy\.sh\n/);
  assert.match(probeScript, /--tools Read,Grep,Glob --permission-mode dontAsk --allowedTools Read,Grep,Glob /, "only the three read tools exist, the mode is fixed, and allow rules leave every denial to the deny rules");
  const judge = 'reason=$(env -u ANTHROPIC_API_KEY -u CLAUDE_CODE_OAUTH_TOKEN PROBE="$out" node .base/.github/scripts/plugin-eval/policy-probe.mjs) || judged=$?';
  assert.ok(probeScript.includes(judge), "the judge runs from the base checkout without the credential");
  assert.match(probeScript, /\ncase \$judged in\n {2}0\) echo "\$reason" ;;\n {2}3\)\n {4}echo "::error::[^\n]*"\n {4}exit 1\n {4};;\n {2}\*\)\n {4}echo "::error::[^\n]*"\n {4}exit 1\n {4};;\nesac\n/);
  assert.match(probeScript, /credential=\$\{ANTHROPIC_API_KEY:-\$\{CLAUDE_CODE_OAUTH_TOKEN:-\}\}\n\[\[ -n "\$credential" \]\] \|\| /);
  assert.match(probeScript, /if grep -qF "\$credential" "\$out"; then\n[^\n]*\n {4}exit 1/);
  assert.match(probeScript, /trap 'rm -f "\$out"' EXIT/);
  assert.ok(probeScript.indexOf("eval-handoff.mjs") < probeScript.indexOf("policy-probe.mjs"));
  assert.ok(probeScript.indexOf('if grep -qF "$credential"') < probeScript.indexOf("eval-handoff.mjs"), "the leak check runs before the classifier");
  assert.match(probeScript, /env -u ANTHROPIC_API_KEY -u CLAUDE_CODE_OAUTH_TOKEN PROBE="\$out"/, "the classifier runs without the credential");
  assert.doesNotMatch(probeScript, /cat "\$out"|jq [^\n]*"\$out"[^\n]*\| *tee/);
  assert.ok(legText.indexOf("- name: Install the locked root toolchain") < legText.indexOf("- name: Probe that the policy"));
  assert.ok(legText.indexOf("- name: Probe that the policy") < legText.indexOf("- name: Run the plugin eval"));
});

test("each summary also reaches the job log and the results folder, with workflow commands off", () => {
  const summarize = actionStep(finalizeActionText, "Summarize the results");
  assert.match(summarize, /ADVISORY: \$\{\{ steps\.plan\.outputs\.advisory \}\}\n/);
  assert.match(summarize, /\n {6}run: bash \.base\/\.github\/scripts\/plugin-eval\/summarize-results\.sh\n/);
  assert.match(summarizeScript, /summarize\.mjs "\$results" [^\n]*>"\$summary" \|\| summarize_rc=\$\?\n/);
  assert.match(summarizeScript, /grep -qx 'Result: FAIL' "\$summary"/);
  assert.match(summarizeScript, /summary="\$OUT\/\$name\/summary\.md"\n/);
  assert.match(summarizeScript, /cat "\$summary" >>"\$GITHUB_STEP_SUMMARY"\n/);
  assert.match(summarizeScript, /echo "::stop-commands::\$token"\n\s+cat "\$summary"\n\s+echo "::\$token::"\n/);
});

test("a red summary names the failed cases or the suite that did not run in one ::error or advisory ::warning", () => {
  assert.match(summarizeScript, /summarize\.mjs "\$results" [^\n]*--annotation "\$annotation" >"\$summary"/);
  assert.ok(summarizeScript.indexOf('echo "::$token::"') < summarizeScript.indexOf('line="$(head -n 1 "$annotation")"'));
  assert.match(summarizeScript, /\$\{line\/#::error \/::warning \}/);
  assert.match(summarizeScript, /echo "::error title=Plugin eval did not run%3A \$\{plugin\/\/\[\$'\\r\\n%:,'\]\/_\}::No result was written/);
  assert.match(summarizeScript, /elif \[\[ ! -e "\$annotation" \]\]; then\n\s+echo "::error title=Plugin eval did not run%3A [^\n]*::The result could not be read\."/);
  const { jobInputs, step } = workflowText(text);
  assert.match(text, /\n {6}advisory: \{[^\n]*default: false \}\n/);
  assert.equal(jobInputs("run-eval").advisory, "${{ inputs.advisory == true }}");
  assert.equal(jobInputs("run-eval-subscription").advisory, "${{ inputs.advisory == true }}");
  assert.equal(step("compare-verdict", "verdict").env.ADVISORY, "${{ inputs.advisory == true }}");
});

test("a dispatched run writes the validity bash ran and verdict lines and the noise report into its uploaded results", () => {
  const summarize = actionStep(finalizeActionText, "Summarize the results");
  assert.match(summarize, /DISPATCHED: \$\{\{ steps\.plan\.outputs\.dispatched \}\}\n/);
  assert.match(summarize, /RUNS: \$\{\{ steps\.plan\.outputs\.runs \}\}\n/);
  assert.match(summarizeScript, /if \[\[ "\$DISPATCHED" == true \]\]; then\n\s+validity=\$\(python3 \.base\/plugins\/evals\/skills\/plugin-eval\/scripts\/run-validity\.py "\$results" --runs "\$RUNS" --scaffolded --own-copy-search-warns --count-unread-denials\) \|\| true\n/);
  assert.match(summarizeScript, /bash_ran=\$\(printf '%s\\n' "\$validity" \| tail -n 2 \| head -n 1 \| grep -xE 'bash ran: \(n\/a\|\[a-z-\]\+ /);
  assert.match(summarizeScript, /\(, unknown \[0-9\]\+\)\?\)\(, absent tool \[0-9\]\+\)\?' \|\| true\)\n/);
  assert.match(summarizeScript, /verdict=\$\(printf '%s\\n' "\$validity" \| tail -n 1\)\n/);
  assert.match(summarizeScript, /printf '%s\\n' \$\{bash_ran:\+"\$bash_ran"\} "\$verdict" >"\$OUT\/\$name\/validity\.txt"\n/);
  assert.match(summarizeScript, /printf '\\nValidity: %s\\n' "\$verdict" >>"\$summary"\n/);
  assert.match(summarizeScript, /if \[\[ -n "\$bash_ran" \]\]; then printf '\\n%s\\n' "\$bash_ran" >>"\$summary"; fi\n/);
  assert.match(summarizeScript, /noise-report\.py "\$results" >"\$OUT\/\$name\/noise\.txt"/);
  assert.doesNotMatch(summarizeScript, /\$validity"? >/);
});

test("both legs of a dispatched suite run keep each run's final reply beside its results.json for the upload", () => {
  const capture =
    /if \[\[ "\$DISPATCHED" == true \]\]; then\n(?: +[^\n]*\n){5}\s+node \.base\/\.github\/scripts\/plugin-eval\/last-messages\.mjs "\$results" "\$OUT\/\$name\/last-messages\.jsonl" \|\|\n\s+echo "::warning::[^"\n]+"\n/g;
  assert.equal(summarizeScript.match(capture)?.length, 1);
  const { job } = workflowText(text);
  assert.match(job("check-key-credit"), /inputs\.mode != 'compare'/);
  assert.match(job("run-eval"), /needs: check-key-credit\n[\s\S]*needs\.check-key-credit\.result == 'success'/);
  assert.match(job("run-eval"), /uses: \$\/\.github\/workflows\/pr-run-plugin-evals-leg\.yml\b/);
  assert.match(job("run-eval-subscription"), /inputs\.mode != 'compare'/);
  assert.match(job("run-eval-subscription"), /uses: \$\/\.github\/workflows\/pr-run-plugin-evals-leg\.yml\b/);
});

test("a pull request run redacts its summary and uploads no results", async () => {
  const { buildFinalizationPlan } = await import("../../capabilities/plugin-eval-leg/plan-finalization.ts");
  assert.match(step("Finalize eval leg results"), /uses: \$\/\.github\/actions\/collect-eval-leg-results\n/);
  assert.match(actionStep(finalizeActionText, "Summarize the results"), /REDACT: \$\{\{ steps\.plan\.outputs\.redact-flag \}\}/);
  const prPlan = buildFinalizationPlan({ MODE: "suite", EVENT_NAME: "workflow_run", STAGE_GO: "true", JUDGE_HANDOFF: "false" }, null);
  assert.equal(prPlan.redactFlag, "--redact");
  assert.equal(prPlan.suiteDispatchReady, false);
  const dispatchPlan = buildFinalizationPlan({ MODE: "suite", EVENT_NAME: "workflow_dispatch", STAGE_GO: "true", JUDGE_HANDOFF: "false" }, null);
  assert.equal(dispatchPlan.redactFlag, "");
  assert.equal(dispatchPlan.suiteDispatchReady, true);
  assert.match(summarizeScript, /summarize\.mjs "\$results" --plugin "\$plugin" "\$\{redact\[@\]\}"/);
  const scan = actionStep(finalizeActionText, "Scan the upload for credentials");
  assert.match(scan, /if: always\(\) && steps\.plan\.outputs\.suite-dispatch-ready == 'true'\n/);
  assert.match(scan, /\n {6}id: scan-upload\n/);
  assert.match(scan, /\n {8}path: \$\{\{ runner\.temp \}\}\/eval-results\/(?:\n|$)/);
  assert.match(
    actionStep(finalizeActionText, "Upload the eval results"),
    /if: \(always\(\) && steps\.plan\.outputs\.suite-dispatch-ready == 'true'\) && steps\.scan-upload\.outputs\.clean == 'true'\n/,
  );
  assert.ok(finalizeActionText.indexOf("- name: Scan the upload for credentials") < finalizeActionText.indexOf("- name: Upload the eval results"));
});

test("each suite leg takes its cost ceiling from the checked max-cost-usd input, default 5, at most 12", () => {
  assert.equal((runPassScript + runEvalScript).match(/--max-cost-usd "\$MAX_COST"/g).length, 2, "the pass step and the suite step");
  assert.doesNotMatch(legText + runPassScript + runEvalScript, /--max-cost-usd \d/);
  const { jobInputs } = workflowText(text);
  for (const id of ["run-eval", "run-eval-subscription"]) {
    assert.equal(jobInputs(id)["max-cost-usd"], "${{ inputs.max-cost-usd }}", id);
    assert.equal(jobInputs(id).runs, "${{ inputs.runs }}", id);
  }
  assert.match(step("Resolve leg options"), /OPTIONS_JSON: \$\{\{ inputs\.options-json \}\}/);
  assert.match(step("Run the plugin eval"), /MAX_COST: \$\{\{ steps\.opts\.outputs\.max-cost-usd \}\}/);
  const guards = (runPassScript + runEvalScript).match(/if ! \[\[ \$MAX_COST .*?\nfi\n/gs);
  assert.equal(guards.length, 2);
  assert.equal(guards[1], guards[0]);
  const passes = (value) => spawnSync("bash", ["-c", guards[0]], { env: { MAX_COST: value } }).status === 0;
  for (const value of ["1", "5", "12"]) {
    assert.ok(passes(value), value);
  }
  for (const value of ["", "0", "13", "2.5", "1;true", "-1"]) {
    assert.ok(!passes(value), value);
  }
});

const compare = text.slice(text.indexOf("\n  compare-prepare:\n"));
const { job } = workflowText(text);
const armsScript = readFileSync(new URL("./compare-arms.sh", import.meta.url), "utf8");

test("compare mode reads the pull request's commits only as git objects for the arm patches", () => {
  assert.equal(text.match(/ref: \$\{\{ inputs\.head-sha \}\}/g).length, 1);
  assert.match(job("compare-prepare"), /ref: \$\{\{ inputs\.head-sha \}\}\n {10}path: \.head\n {10}fetch-depth: 0\n {10}persist-credentials: false\n/);
  assert.deepEqual(compare.match(/[^\n]*\.head(?![\w-])[^\n]*/g).map((line) => line.trim()), ["path: .head", "REPO: .head"]);
  assert.doesNotMatch(compare, /working-directory|\.\/\.head|\.head\//);
  const uses = armsScript.match(/[^\n]*\$REPO[^\n]*/g);
  for (const line of uses) {
    assert.match(line, /git -C "\$REPO" (?:merge-base|diff|ls-tree|cat-file blob|read-tree|update-index|write-tree|rev-parse)(?: |$)|--repo "\$REPO"/, line);
  }
  assert.doesNotMatch(armsScript, /\b(?:source|\.)\s+"?\$REPO|bash "?\$REPO|node "?\$REPO|checkout|worktree|apply/);
});

test("compare mode hands each arm the evals key, and the token only for a trusted human's pull request, and stops without a cost cap", async () => {
  const { jobInputs } = workflowText(text);
  const { validateCompareInputs } = await import("../../capabilities/plugin-eval/check-compare-inputs.ts");
  const { runPostCompareRecord } = await import("../../capabilities/plugin-eval/post-compare-record.ts");
  for (const name of ["compare-before", "compare-after"]) {
    const arm = job(name);
    const armInputs = jobInputs(name);
    const secrets = /\n {4}secrets:\n((?: {6}.*\n?)+)/.exec(arm)[1];
    const passed = Object.fromEntries([...secrets.matchAll(/^ {6}([\w-]+): (.*)$/gm)].map((m) => [m[1], m[2]]));
    assert.deepEqual(Object.keys(passed), ["EVALS_CLAUDE_API_KEY", "EVALS_CLAUDE_CODE_OAUTH_TOKEN"], name);
    const allow = armInputs["allow-subscription"];
    for (const subscription of ["true", "false", ""]) {
      const ctx = { "needs.compare-prepare.outputs.subscription": subscription, "secrets.EVALS_CLAUDE_API_KEY": "key", "secrets.EVALS_CLAUDE_CODE_OAUTH_TOKEN": "token" };
      assert.equal(evaluate(passed.EVALS_CLAUDE_API_KEY, ctx), "key", `${name} subscription=${subscription}`);
      assert.equal(evaluate(passed.EVALS_CLAUDE_CODE_OAUTH_TOKEN, ctx), subscription === "true" ? "token" : "", `${name} subscription=${subscription}`);
      assert.equal(evaluate(allow, ctx), subscription === "true", `${name} subscription=${subscription}`);
    }
    assert.equal(armInputs["max-cost-usd"], "${{ needs.compare-prepare.outputs['cost-cap-usd'] }}", name);
    assert.equal(armInputs.cases, "${{ inputs.cases }}", name);
    assert.equal(armInputs.ablation, "none", name);
    for (const [runs, want] of [[1, "3"], [3, "3"], [5, "5"], [50, "3"]]) assert.equal(evaluate(armInputs.runs, { "inputs.runs": runs }), want, `${name} runs=${runs}`);
  }
  assert.doesNotMatch(compare, /FALLBACK_CLAUDE_CODE_OAUTH_TOKEN|secrets: inherit/);
  assert.doesNotMatch(text, /\n {6}credential:\n|inputs\.credential/, "no input chooses the credential: the key runs first");
  assert.match(text, /cost-cap-usd:\n(?: {8}[^\n]*\n)*? {8}default: ""\n/);
  assert.match(job("compare-prepare"), /MAX_COST_USD: \$\{\{ inputs\.max-cost-usd \}\}\n/);
  assert.match(job("compare-prepare"), /cost-cap-usd: \$\{\{ steps\.inputs\.outputs\['cost-cap-usd'\] \}\}\n/);
  assert.match(job("compare-prepare"), /run: node \.base\/\.github\/capabilities\/plugin-eval\/check-compare-inputs\.ts\n/);
  const baseEnv = { PR: "7", HEAD_SHA: "a".repeat(40), TARGET: "plugins/testing", COST_CAP: "5", CASE: "p1-*", CASES: "", TAGS: "", PROBES: "false" };
  const passes = (value) => validateCompareInputs({ ...baseEnv, COST_CAP: value }).ok;
  assert.ok(passes("1") && passes("12"));
  for (const value of ["", "0", "13", "2.5"]) assert.ok(!passes(value), value);
  assert.equal(validateCompareInputs({ ...baseEnv, COST_CAP: "", MAX_COST_USD: "8" }).costCapUsd, "8", "compare mode accepts max-cost-usd when cost-cap-usd is empty");
  assert.equal(validateCompareInputs({ ...baseEnv, COST_CAP: "6", MAX_COST_USD: "8" }).costCapUsd, "6", "explicit cost-cap-usd overrides max-cost-usd for backwards compatibility");
  const selects = (env) => validateCompareInputs({ ...baseEnv, ...env }).ok;
  assert.ok(!selects({ CASE: "", CASES: "", TAGS: "" }), "no case, cases, or tag runs nothing");
  assert.ok(selects({ CASE: "p1-*", CASES: "", TAGS: "" }));
  assert.ok(selects({ CASE: "", CASES: "", TAGS: "interview" }));
  assert.ok(selects({ CASE: "", CASES: "c1 c2", TAGS: "" }));
  assert.ok(!selects({ CASE: "p1-*", CASES: "c1", TAGS: "" }), "case and cases cannot both be set");
  assert.ok(!selects({ CASE: "", CASES: "-bad", TAGS: "" }), "cases name must not start with -");
  assert.ok(!selects({ CASE: "", CASES: "ok -bad", TAGS: "" }), "later cases name must not start with -");
  assert.match(job("compare-record"), /run: node \.base\/\.github\/capabilities\/plugin-eval\/post-compare-record\.ts\n/);
  assert.equal(runPostCompareRecord({ VERDICT: "PASS", GITHUB_RUN_ATTEMPT: "2" }).exitCode, 1);
});

test("only the compare record job writes, after the verdict and a fresh head check", () => {
  assert.deepEqual(compare.match(/[a-z-]+: write/g), ["pull-requests: write"]);
  const record = job("compare-record");
  assert.match(record, /\n {6}pull-requests: write\n/, "a comment on a pull request needs pull-requests: write, issues: write gets a 403");
  assert.match(record, /needs: \[compare-prepare, compare-verdict\]\n/);
  assert.ok(record.indexOf("compare-head.sh") > 0 && record.indexOf("compare-head.sh") < record.indexOf("- name: Post the record"));
  assert.doesNotMatch(record, /inputs\.head-sha \}\}\n {10}path/);
  assert.match(job("compare-verdict"), /needs: \[compare-prepare, compare-after, compare-before\]\n/);
  const { jobIf } = workflowText(text);
  const verdict = { "needs.compare-verdict.result": "success", "needs.compare-verdict.outputs.verdict": "PASS", "inputs.probes": false };
  assert.equal(evaluate(jobIf("compare-record"), verdict), true);
  for (const other of [{ "needs.compare-verdict.result": "failure" }, { "needs.compare-verdict.outputs.verdict": "LOSS" }, { "needs.compare-verdict.outputs.verdict": "" }, { "inputs.probes": true }]) {
    assert.equal(evaluate(jobIf("compare-record"), { ...verdict, ...other }), false, JSON.stringify(other));
  }
});

test("the after arm runs first, and the before arm runs unless the after arm alone rules out a loss", () => {
  const { jobIf, step, stepNamed } = workflowText(text);
  assert.match(job("compare-after"), /\n {4}needs: compare-prepare\n {4}if: >-\n {6}needs\.compare-prepare\.result == 'success'\n/);
  assert.match(job("compare-before"), /\n {4}needs: \[compare-prepare, compare-after\]\n/);
  assert.doesNotMatch(jobIf("compare-before"), /always\(|cancelled\(|failure\(/, "a failed prepare or after arm stops the before arm");
  const runsBefore = (decides) =>
    evaluate(jobIf("compare-before"), { "needs.compare-prepare.outputs.cannot-start": "", "github.event_name": "workflow_dispatch", "needs.compare-after.outputs.decides": decides });
  assert.deepEqual([runsBefore("false"), runsBefore(""), runsBefore("true")], [true, true, false]);
  const judges = (after, before, decides = "false") =>
    evaluate(jobIf("compare-verdict"), { "needs.compare-after.result": after, "needs.compare-before.result": before, "needs.compare-after.outputs.decides": decides });
  assert.equal(judges("success", "success"), true);
  assert.equal(judges("success", "skipped", "true"), true);
  for (const [after, before] of [["success", "failure"], ["success", "skipped"], ["success", "cancelled"], ["failure", "skipped"], ["skipped", "skipped"]]) {
    assert.equal(judges(after, before), false, `${after} ${before}`);
  }
  const only = "${{ needs.compare-after.outputs.decides == 'true' }}";
  assert.equal(step("compare-verdict", "verdict").env.AFTER_ONLY, only, "the verdict job judges the after arm again itself");
  assert.equal(stepNamed("compare-verdict", "Stop on an arm that uploaded no result").env.AFTER_ONLY, only);
  assert.equal(stepNamed("compare-verdict", "Download the before arm").if, "needs.compare-after.outputs.decides != 'true'");
  const passText = readFileSync(new URL("../../workflows/_measure-skill-edit-pass.yml", import.meta.url), "utf8");
  assert.match(passText, /\n {8}value: \$\{\{ jobs\.run-eval-subscription\.outputs\.decides \|\| jobs\.run-eval\.outputs\.decides \}\}\n/);
  assert.match(legText, /\n {8}value: \$\{\{ jobs\.run-eval\.outputs\.decides \}\}\n/);
  assert.match(legText, /\n {6}decides: \$\{\{ steps\.finalize\.outputs\.decides \}\}\n/);
  assert.match(finalizeActionText, /\n {2}decides: \{[^\n]*steps\.read\.outputs\.decides/);
});

test("judge-compare.sh judges the after arm alone only when that rules out a loss", () => {
  const work = mkdtempSync(join(tmpdir(), "compare-after-only-"));
  try {
    symlinkSync(fileURLToPath(new URL("../../..", import.meta.url)), join(work, ".base"));
    mkdirSync(join(work, "after"));
    for (const [passes, status, verdict] of [[3, 0, "PASS"], [2, 0, "PASS"], [1, 1, "UNDECIDED"]]) {
      const rows = [0, 1, 2].map((i) => ({ score: i < passes ? 1 : 0, costUsd: 0.1, graders: [{ name: "g1", passed: i < passes }] }));
      writeFileSync(join(work, "after/results.json"), JSON.stringify({ claudeVersion: "2.1.357", suite: { modelOverride: "sonnet", judgeModel: "opus" }, cases: [{ name: "p1-rules", arms: { with: rows } }] }));
      writeFileSync(join(work, "after/validity.txt"), "verdict: VALID\n");
      const sums = spawnSync("bash", ["-c", "sha256sum results.json validity.txt | tee manifest.sha256 | sha256sum"], { cwd: join(work, "after"), encoding: "utf8" });
      const output = join(work, `output-${passes}`);
      const env = { PATH: process.env.PATH, NODE_OPTIONS: "--preserve-symlinks --preserve-symlinks-main", AFTER_ONLY: "true", AFTER: join(work, "after"), AFTER_MANIFEST: sums.stdout.split(" ")[0], BASE: "a".repeat(40), HEAD_SHA: "b".repeat(40), GITHUB_RUN_ID: "7", RUN_URL: "https://github.com/o/r/actions/runs/7", RUNNER_TEMP: work, GITHUB_OUTPUT: output, GITHUB_STEP_SUMMARY: join(work, "summary") };
      const judged = (extra) => spawnSync("bash", [".base/.github/scripts/plugin-eval/judge-compare.sh"], { cwd: work, env: { ...env, ...extra }, encoding: "utf8" });
      assert.equal(judged({}).status, status, `${passes} of 3`);
      const written = readFileSync(output, "utf8");
      assert.match(written, new RegExp(`^verdict=${verdict}$`, "m"));
      assert.equal(written.includes("eval-pair verdict=no-loss"), verdict === "PASS");
      assert.equal(judged({ AFTER_MANIFEST: "0".repeat(64) }).status, 1, "a file the pass did not record stops the judge");
    }
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("compare mode leaves the suite legs out and formats the compare run name", () => {
  assert.match(text, /name: Check Key Credit\n(?: {4}#[^\n]*\n)* {4}if: >-\n {6}vars\.CLAUDE_EVALS_DISABLED == 'false' && github\.event_name == 'workflow_dispatch' && inputs\.mode != 'compare'\n/);
  assert.match(job("compare-prepare"), /if: >-\n {6}vars\.CLAUDE_EVALS_DISABLED == 'false'\n {6}&& github\.event_name == 'workflow_dispatch' && inputs\.mode == 'compare'\n/);
  const runName = /\nrun-name: >-\n((?: {2}.*\n)+)/.exec(text)[1].trim();
  const named = (mode, probes) =>
    evaluate(runName, { "github.event_name": "workflow_dispatch", "inputs.mode": mode, "inputs.probes": probes, "inputs.pr": "7", "inputs.head-sha": "abc", "inputs.target": "plugins/x" });
  assert.equal(named("compare", false), "eval-compare pr=7 head=abc target=plugins/x");
  assert.equal(named("compare", true), "eval-compare-probes pr=7 head=abc target=plugins/x", "a resumed session must not take a probes compare for the one an eval hold needs");
  assert.equal(named("suite", true), "");
});

test("a compare run records that compare mode refuses the pull request, after its dispatcher, input and head checks, and runs no arm", async () => {
  const { stepNamed, steps, outputs, jobIf } = workflowText(text);
  const names = steps("compare-prepare").map((s) => s.name);
  const at = (name) => names.indexOf(name);
  for (const check of ["Check the dispatcher is a trusted human", "Check the compare inputs", "Check the pull request head", "Check a listed human wrote the pull request"]) {
    assert.ok(at(check) >= 0 && at(check) < at("Build the arm patches"), check);
  }
  assert.ok(!names.includes("Check the evals switch"), "compare-prepare stays behind the switch and records no evals-disabled cause");
  const arms = stepNamed("compare-prepare", "Build the arm patches");
  assert.match(arms.text, /run: node \.base\/\.github\/capabilities\/plugin-eval\/build-compare-arms\.ts\n/);
  const buildArmsPath = fileURLToPath(new URL("../../capabilities/plugin-eval/build-compare-arms.ts", import.meta.url));
  const work = mkdtempSync(join(tmpdir(), "cannot-start-"));
  try {
    const runIn = (env) => {
      const output = join(work, `out-${Math.random().toString(36).slice(2)}`);
      writeFileSync(output, "");
      const result = spawnSync(process.execPath, [buildArmsPath], { cwd: work, env: { PATH: process.env.PATH, GITHUB_OUTPUT: output, ...env }, encoding: "utf8" });
      return { status: result.status, output: readFileSync(output, "utf8") };
    };
    mkdirSync(join(work, ".base/.github/scripts/plugin-eval"), { recursive: true });
    for (const [body, status, output] of [
      ["exit 0", 0, ""],
      ['echo refused=true >>"$GITHUB_OUTPUT"; exit 3', 0, "refused=true\ncannot-start=compare-refused\n"],
      ["exit 3", 3, ""],
      ['echo refused=tool-not-granted >>"$GITHUB_OUTPUT"; exit 4', 0, "refused=tool-not-granted\ncannot-start=compare-tool-not-granted\n"],
      ['echo refused=true >>"$GITHUB_OUTPUT"; exit 4', 4, "refused=true\n"],
      ["exit 4", 4, ""],
      ['echo refused=selection-not-granted >>"$GITHUB_OUTPUT"; exit 5', 0, "refused=selection-not-granted\ncannot-start=compare-selection-not-granted\n"],
      ['echo refused=tool-not-granted >>"$GITHUB_OUTPUT"; exit 5', 5, "refused=tool-not-granted\n"],
      ["exit 5", 5, ""],
      ["exit 1", 1, ""],
      ["exit 2", 2, ""],
    ]) {
      writeFileSync(join(work, ".base/.github/scripts/plugin-eval/compare-arms.sh"), `${body}\n`);
      assert.deepEqual(runIn({}), { status, output }, `compare-arms.sh: ${body}`);
    }
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  assert.equal(outputs("compare-prepare")["cannot-start"], "${{ steps.arms.outputs.cannot-start || steps.key-stopped.outputs.cannot-start }}");
  for (const name of ["compare-before", "compare-after"]) {
    const ctx = (cause) => ({
      "needs.compare-prepare.result": "success",
      "needs.compare-prepare.outputs.cannot-start": cause,
      "github.event_name": "workflow_dispatch",
    });
    assert.equal(evaluate(jobIf(name), ctx("")), true, name);
    assert.equal(evaluate(jobIf(name), ctx("compare-refused")), false, name);
    assert.equal(evaluate(jobIf(name), ctx("compare-tool-not-granted")), false, name);
    assert.equal(evaluate(jobIf(name), ctx("compare-selection-not-granted")), false, name);
    assert.equal(evaluate(jobIf(name), ctx("compare-key-stopped")), false, name);
  }
  const CANNOT_START_JOB = "Compare Cannot Start";
  const CANNOT_START_CAUSES = ["compare-refused", "compare-tool-not-granted", "compare-selection-not-granted", "compare-key-stopped"];
  assert.match(job("compare-cannot-start"), new RegExp(`^ {2}compare-cannot-start:\\n {4}name: ${CANNOT_START_JOB}\\n {4}needs: compare-prepare\\n`));
  assert.match(job("compare-cannot-start"), /\$GITHUB_STEP_SUMMARY/);
  assert.match(job("compare-cannot-start"), /\n {4}permissions: \{\}\n/);
  for (const cause of [...CANNOT_START_CAUSES, "evals-disabled", "", "other"]) {
    const ctx = { "needs.compare-prepare.result": "success", "needs.compare-prepare.outputs.cannot-start": cause };
    assert.equal(evaluate(jobIf("compare-cannot-start"), ctx), CANNOT_START_CAUSES.includes(cause), JSON.stringify(cause));
  }
  assert.equal(evaluate(jobIf("compare-cannot-start"), { "needs.compare-prepare.result": "failure", "needs.compare-prepare.outputs.cannot-start": "compare-refused" }), false);
});

test("a compare run whose arms may not use the subscription token records a stopped key from the arms' own key check", () => {
  const { steps, step, outputs } = workflowText(text);
  const names = steps("compare-prepare").map((s) => s.name);
  const key = step("compare-prepare", "key");
  const stopped = step("compare-prepare", "key-stopped");
  for (const before of ["Check a listed human wrote the pull request", "Build the arm patches"]) {
    assert.ok(names.indexOf(before) < names.indexOf(key.name), `${before} runs before the key check`);
  }
  assert.ok(names.indexOf(key.name) < names.indexOf(stopped.name));
  assert.match(key.text, /uses: melodic-software\/ci-workflows\/\.github\/actions\/select-model-credential@main\n/);
  const armStartStep = workflowText(readFileSync(new URL("../../workflows/_measure-skill-edit-pass.yml", import.meta.url), "utf8")).stepNamed("check-key-credit", "Read the key's credit history");
  const armStart = armStartStep.inputs;
  const setting = (s, name) => new RegExp(`\\n {8}${name}: (.*)\\n`).exec(s.text)?.[1];
  for (const name of ["continue-on-error", "timeout-minutes"]) {
    assert.ok(setting(armStartStep, name), `the arms' credit read sets ${name}`);
    assert.equal(setting(key, name), setting(armStartStep, name), `a failed or hung key check fails no more than the arms' own read: ${name}`);
  }
  const armKeyOff = workflowText(legText).step("run-eval", "credential-key").inputs["key-off"];
  const unquote = (v) => (typeof v === "string" ? v.replace(/^"(.*)"$/, "$1") : v);
  assert.deepEqual(
    Object.fromEntries(Object.entries(key.inputs).filter(([k]) => k !== "options-json").map(([k, v]) => [k, unquote(v)])),
    {
      leg: "key",
      role: unquote(armStart.role),
      "credential-set": "${{ secrets.EVALS_CLAUDE_API_KEY != '' }}",
      "key-off": unquote(armKeyOff),
      "key-job": unquote(armStart["key-job"]),
      "window-hours": unquote(armStart["window-hours"]),
      "reset-at": unquote(armStart["reset-at"]),
      "probe-minutes": unquote(armStart["probe-minutes"]),
    },
  );
  const keyCtx = (cause, proceed, human) => ({ "steps.arms.outputs.cannot-start": cause, "steps.author.outputs.proceed": proceed, "steps.human.outcome": human });
  assert.equal(evaluate(key.if, keyCtx("", "false", "skipped")), true, "an untrusted author's arms stay on the key");
  assert.equal(evaluate(key.if, keyCtx("", "true", "failure")), true, "a listed bot's arms stay on the key");
  assert.equal(evaluate(key.if, keyCtx("", "true", "success")), false, "a listed human's arms may move to the subscription token");
  assert.equal(evaluate(key.if, keyCtx("compare-refused", "false", "skipped")), false, "a refusal is recorded first");
  const stoppedCtx = (outcome, present) => ({ "steps.key.outcome": outcome, "steps.key.outputs.present": present });
  assert.equal(evaluate(stopped.if, stoppedCtx("success", "false")), true);
  assert.equal(evaluate(stopped.if, stoppedCtx("success", "true")), false);
  assert.equal(evaluate(stopped.if, stoppedCtx("skipped", "")), false);
  assert.equal(evaluate(stopped.if, stoppedCtx("failure", "")), false, "a key check that failed records no cause");
  const work = mkdtempSync(join(tmpdir(), "key-stopped-"));
  try {
    const output = join(work, "out");
    writeFileSync(output, "");
    const body = /\n {8}run: \|\n((?: {10}.*\n|\n)+)/.exec(stopped.text)[1].replace(/^ {10}/gm, "");
    const result = spawnSync("bash", ["-e", "-c", body], { cwd: work, env: { PATH: process.env.PATH, GITHUB_OUTPUT: output }, encoding: "utf8" });
    assert.equal(result.status, 0);
    assert.equal(readFileSync(output, "utf8"), "cannot-start=compare-key-stopped\n");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  const cause = outputs("compare-prepare")["cannot-start"];
  assert.equal(evaluate(cause, { "steps.arms.outputs.cannot-start": "", "steps.key-stopped.outputs.cannot-start": "compare-key-stopped" }), "compare-key-stopped");
  assert.equal(evaluate(cause, { "steps.arms.outputs.cannot-start": "compare-refused", "steps.key-stopped.outputs.cannot-start": "" }), "compare-refused");
  assert.equal(evaluate(cause, { "steps.arms.outputs.cannot-start": "", "steps.key-stopped.outputs.cannot-start": "" }), "");
});

test("cases input reaches stage-suites and run-eval through env, and rejects case+cases together", () => {
  assert.match(text, /\n {6}cases:\n {8}description: Exact case names, space-separated; stages a suite copy with only these cases\. Not with case\.\n {8}required: false\n {8}type: string\n {8}default: ""\n/);
  assert.match(step("Resolve leg options"), /OPTIONS_JSON: \$\{\{ inputs\.options-json \}\}\n/);
  assert.match(step("Validate and stage the suites"), /CASES: \$\{\{ steps\.opts\.outputs\.cases \}\}\n/);
  const runStep = step("Run the plugin eval");
  assert.match(runStep, /CASES: \$\{\{ steps\.opts\.outputs\.cases \}\}\n/);
  assert.match(runStep, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/run-plugin-eval\.sh\n/);
  const runGuard = /read -ra cases <<<"\$CASES"\n\s+if \[\[ -n "\$CASE" \]\] && \[\[ "\$\{#cases\[@\]\}" -gt 0 \]\]; then.*?\n\s+fi\n/s.exec(runEvalScript)[0];
  const allows = (env) => spawnSync("bash", ["-c", runGuard], { env, encoding: "utf8" });
  const both = allows({ CASE: "a*", CASES: "b" });
  assert.equal(both.status, 1);
  assert.match(both.stdout, /::error::/);
  assert.equal(allows({ CASE: "a*", CASES: "" }).status, 0);
  assert.equal(allows({ CASE: "", CASES: "b c" }).status, 0);
  for (const runBlock of (text + legText).matchAll(/\n {8}run: \|\n((?: {10}.*|\n)+)/g)) {
    assert.doesNotMatch(runBlock[1], /\$\{\{\s*inputs\./);
  }
});

test("a dispatched suite run takes its tool grant from the selected cases before any agent runs, without a credential", () => {
  assert.match(text, /\n {6}allow-tools:\n {8}description: >-\n(?: {10}.*\n)+ {8}required: false\n {8}type: string\n {8}default: ""\n/);
  const grant = step("Derive the tool grant from the selected cases");
  assert.match(grant, /if: inputs\.mode == 'suite' && steps\.stage\.outputs\.go == 'true' && steps\.opts\.outputs\.event-name == 'workflow_dispatch'\n/);
  assert.match(grant, /SUITES: \$\{\{ steps\.stage\.outputs\.suites \}\}\n/);
  assert.match(grant, /ALLOW_TOOLS: \$\{\{ steps\.opts\.outputs\.allow-tools \}\}\n/);
  assert.match(grant, /ENV_SCRUB: \$\{\{ steps\.opts\.outputs\.env-scrub \}\}\n/);
  assert.match(grant, /DISPATCHER: \$\{\{ github\.actor \}\}\n/);
  assert.match(grant, /--env-scrub "\$ENV_SCRUB" --dispatcher "\$DISPATCHER"/);
  assert.doesNotMatch(grant, /secrets\.|credential/);
  assert.match(step("Run the plugin eval"), /ALLOW_TOOLS: \$\{\{ steps\.grant\.outputs\.tools \}\}\n/);
  for (const later of ["Create the tool directories", "Probe that the policy denies those reads", "Run the plugin eval"]) {
    assert.ok(legText.indexOf("- name: Derive the tool grant") < legText.indexOf(`- name: ${later}`), later);
  }
});

test("the default branch is checked out with its history, and its stage hooks run before the runner is isolated", async () => {
  const { buildOptionOutputs, resolveLegOptions } = await import("../../capabilities/plugin-eval-leg/resolve-options.ts");
  assert.match(step("Check out the default branch"), /path: \.base\n {10}fetch-depth: 0\n {10}filter: blob:none\n {10}persist-credentials: false\n/);
  assert.match(step("Validate and stage the suites"), /RUN_STAGE_HOOKS: \$\{\{ steps\.opts\.outputs\.run-stage-hooks \}\}\n/);
  assert.equal(buildOptionOutputs(resolveLegOptions({ EVENT_NAME: "workflow_run" }))["run-stage-hooks"], "false");
  assert.equal(buildOptionOutputs(resolveLegOptions({ EVENT_NAME: "workflow_dispatch" }))["run-stage-hooks"], "true");
  assert.ok(legText.indexOf("- name: Validate and stage the suites") < legText.indexOf("- name: Isolate the runner"));
});

test("stage-suites.sh stages evals-selected when CASES is set on a non-deterministic run and passes --cases on a deterministic run", () => {
  const repoRoot = fileURLToPath(new URL("../../..", import.meta.url));
  const stageScript = fileURLToPath(new URL("./stage-suites.sh", import.meta.url));
  const work = mkdtempSync(join(tmpdir(), "stage-suites-"));
  try {
    symlinkSync(repoRoot, join(work, ".base"));
    const plugin = join(work, "root/plugins/demo");
    const copy = join(work, "copies/demo");
    const write = (rel, body) => {
      const full = join(plugin, rel);
      mkdirSync(join(full, ".."), { recursive: true });
      writeFileSync(full, body);
    };
    write(".claude-plugin/plugin.json", JSON.stringify({ name: "demo" }));
    write("evals/det/prompt.md", "Say hi.\n");
    write("evals/det/graders/says-hi.md", "---\ntype: regex\npattern: hi\n---\n");
    write("evals/judged/prompt.md", "Explain.\n");
    write("evals/judged/graders/clear.md", "---\ntype: llm\n---\nThe answer is clear.\n");

    const runStage = (env) => {
      const out = join(work, `gh-out-${Math.random().toString(36).slice(2)}`);
      writeFileSync(out, "");
      const res = spawnSync("bash", [stageScript], {
        cwd: work,
        env: { PATH: process.env.PATH, LIST: "plugins/demo", ROOT: "root", GITHUB_OUTPUT: out, PLUGIN_COPY_ROOT: join(work, "copies"), ...env },
        encoding: "utf8",
      });
      return { res, output: readFileSync(out, "utf8") };
    };

    const plain = runStage({ DETERMINISTIC: "false", CASES: "" });
    assert.equal(plain.res.status, 0, plain.res.stderr);
    assert.ok(plain.output.includes(`\n${copy}\tevals\n`), plain.output);
    assert.ok(existsSync(join(copy, "evals/det/prompt.md")), "the eval loads a copy outside the checkout");
    assert.ok(!existsSync(join(plugin, "evals-selected")));

    const selected = runStage({ DETERMINISTIC: "false", CASES: "judged" });
    assert.equal(selected.res.status, 0, selected.res.stderr);
    assert.ok(selected.output.includes(`\n${copy}\tevals-selected\n`), selected.output);
    assert.ok(existsSync(join(copy, "evals-selected/judged/graders/clear.md")));
    assert.ok(!existsSync(join(copy, "evals-selected/det")));

    const detSelected = runStage({ DETERMINISTIC: "true", CASES: "det" });
    assert.equal(detSelected.res.status, 0, detSelected.res.stderr);
    assert.ok(detSelected.output.includes(`\n${copy}\tevals-deterministic\n`), detSelected.output);
    assert.ok(existsSync(join(copy, "evals-deterministic/det/graders/says-hi.md")));
    assert.ok(!existsSync(join(copy, "evals-deterministic/judged")));

    write("evals/stage.sh", 'echo staged >"$(dirname "${BASH_SOURCE[0]}")/judged/made.txt"\n');
    const unhooked = runStage({ DETERMINISTIC: "false", CASES: "judged" });
    assert.equal(unhooked.res.status, 0, unhooked.res.stderr);
    assert.ok(!existsSync(join(plugin, "evals/judged/made.txt")), "stage.sh runs only when RUN_STAGE_HOOKS is true");
    const hooked = runStage({ DETERMINISTIC: "false", CASES: "judged", RUN_STAGE_HOOKS: "true" });
    assert.equal(hooked.res.status, 0, hooked.res.stderr);
    assert.ok(existsSync(join(plugin, "evals-selected/judged/made.txt")), "stage.sh runs before the suite is staged");
    write("evals/stage.sh", "exit 3\n");
    const failed = runStage({ DETERMINISTIC: "false", CASES: "judged", RUN_STAGE_HOOKS: "true" });
    assert.equal(failed.res.status, 1);
    assert.match(failed.res.stdout, /::error::plugins\/demo\/evals\/stage\.sh failed, so no eval runs/);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("a compare moves to the subscription token only when its pull request's author is a trusted actor and a listed human", async () => {
  const { step, steps, outputs } = workflowText(text);
  const gate = step("compare-prepare", "author");
  const human = step("compare-prepare", "human");
  assert.match(gate.text, /uses: melodic-software\/ci-workflows\/\.github\/actions\/check-trusted-trigger@main\n/);
  assert.equal(gate.if, "", "the author check runs on every compare");
  assert.equal(gate.inputs["pr-number"], "${{ inputs.pr }}");
  assert.equal(gate.inputs["standards-path"], "${{ steps.standards.outputs.path }}");
  const names = steps("compare-prepare").map((s) => s.name);
  assert.ok(names.indexOf("Check a listed human wrote the pull request") < names.indexOf("Build the arm patches"), "the author is settled before any arm is built");
  assert.match(job("compare-prepare"), /\n {6}actions: read\n/, "check-trusted-trigger reads this run's re-runner");
  const subscription = outputs("compare-prepare").subscription;
  for (const [proceed, humanOutcome, moves] of [
    ["true", "success", true],
    ["true", "failure", false],
    ["false", "skipped", false],
    ["", "skipped", false],
  ]) {
    const ctx = { "steps.author.outputs.proceed": proceed, "steps.human.outcome": humanOutcome };
    assert.equal(evaluate(human.if, ctx), proceed === "true", `proceed=${proceed}: the human check runs`);
    assert.equal(evaluate(subscription, ctx), moves, `proceed=${proceed} human=${humanOutcome}`);
  }
});

test("a compare on a pull request a bot wrote stays on the key", async () => {
  const { stepNamed, steps } = workflowText(text);
  const stop = stepNamed("compare-prepare", "Check a listed human wrote the pull request");
  assert.match(stop.text, /\n {8}continue-on-error: true\n/, "a bot's pull request still compares on the key");
  const names = steps("compare-prepare").map((s) => s.name);
  assert.ok(names.indexOf("Check the pull request author") < names.indexOf("Check a listed human wrote the pull request"));

  assert.match(stop.text, /run: node \.base\/\.github\/capabilities\/plugin-eval\/check-pr-human-author\.ts\n/);
  const authorScriptPath = fileURLToPath(new URL("../../capabilities/plugin-eval/check-pr-human-author.ts", import.meta.url));
  const repoRoot = fileURLToPath(new URL("../../..", import.meta.url));
  const library = await apiBudgetLibrary();
  const work = mkdtempSync(join(tmpdir(), "bot-author-"));
  try {
    symlinkSync(repoRoot, join(work, ".base"));
    mkdirSync(join(work, "bin"));
    const run = (reply) => {
      writeFileSync(join(work, "bin/gh"), `#!/usr/bin/env bash\n${reply}\n`, { mode: 0o755 });
      return spawnSync(process.execPath, [authorScriptPath], {
        cwd: work,
        env: { PATH: `${join(work, "bin")}:${process.env.PATH}`, API_BUDGET_SCRIPT: library, RUNNER_TEMP: work, PR: "7", GITHUB_REPOSITORY: "o/r", LIST: ".base/.github/scripts/lib/fixtures/standards/components/trusted-actors/trusted-actors.json" },
        encoding: "utf8",
      });
    };
    assert.equal(run("echo 153232337").status, 0, "our own login's pull request");
    const bot = run("echo 337595936");
    assert.equal(bot.status, 1, "our lanes bot's pull request");
    assert.match(bot.stdout, /::notice::bot-author:/);
    const unread = run("exit 1");
    assert.equal(unread.status, 1, "an unread author");
    assert.match(unread.stdout, /::notice::read-fault:/);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("both legs of a compare pass upload each run's final reply under the manifest, and a hill-climb pass uploads none", () => {
  const pass = workflowText(readFileSync(new URL("../../workflows/_measure-skill-edit-pass.yml", import.meta.url), "utf8"));
  const repoRoot = fileURLToPath(new URL("../../..", import.meta.url));
  const capturedTrace = join(repoRoot, "plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/axyiOf.jsonl");
  const reply = "compare-arm-reply-fixture";
  for (const id of ["run-eval", "run-eval-subscription"]) {
    assert.match(pass.job(id), /\n {4}uses: \$\/\.github\/workflows\/pr-run-plugin-evals-leg\.yml\b/, id);
    assert.match(pass.job(id), /\n {6}lane: \$\{\{ inputs\.lane \}\}\n/, id);
  }
  const read = actionStep(finalizeActionText, "Read the pass");
  assert.match(read, /LANE: \$\{\{ inputs\.lane \}\}\n/, "passes the lane to the step");
  assert.match(read, /\n {6}run: node \.base\/\.github\/capabilities\/plugin-eval-leg\/read-pass\.ts\n/);
  const readPassScript = fileURLToPath(new URL("../../capabilities/plugin-eval-leg/read-pass.ts", import.meta.url));
  for (const lane of ["eval-compare", "eval-hill-climb-pass"]) {
    const work = mkdtempSync(join(tmpdir(), "compare-replies-"));
    try {
      symlinkSync(repoRoot, join(work, ".base"));
      mkdirSync(join(work, "pass/run"), { recursive: true });
      const result = JSON.parse(readFileSync(new URL("./fixtures/dispatched-results.json", import.meta.url), "utf8"));
      const [withRun] = result.cases[0].arms.with;
      const [withoutRun] = result.cases[0].arms.without;
      const lines = readFileSync(capturedTrace, "utf8").trim().split("\n").map((line) => JSON.parse(line));
      lines.at(-1).result = reply;
      withRun.tracePath = join(work, "pass/run/with-trace.jsonl");
      writeFileSync(withRun.tracePath, lines.map((line) => JSON.stringify(line)).join("\n"));
      withoutRun.tracePath = join(work, "pass/run/deleted/trace.jsonl");
      writeFileSync(join(work, "pass/results.json"), JSON.stringify(result));
      const run = spawnSync(process.execPath, [readPassScript], {
        cwd: work,
        env: { PATH: process.env.PATH, NODE_OPTIONS: "--preserve-symlinks --preserve-symlinks-main", OUT: join(work, "pass"), STAGE: join(work, "upload"), PLUGIN: "testing", PASS: "compare-before", LANE: lane, GITHUB_OUTPUT: join(work, "output") },
        encoding: "utf8",
      });
      assert.equal(run.status, 0, `${lane}: ${run.stderr}`);
      assert.ok(!run.stdout.includes(reply) && !run.stderr.includes(reply), `${lane} prints no reply`);
      const kept = join(work, "upload/last-messages.jsonl");
      const manifest = readFileSync(join(work, "upload/manifest.sha256"), "utf8");
      if (lane === "eval-compare") {
        assert.ok(existsSync(kept), `writes last-messages.jsonl: ${run.stdout}${run.stderr}`);
        assert.deepEqual(
          readFileSync(kept, "utf8").trim().split("\n").map((line) => JSON.parse(line)),
          [
            { case: "una-author-elevated", arm: "with", run: 1, last_message: reply, tool_calls: { Read: 1 } },
            { case: "una-author-elevated", arm: "without", run: 1, last_message: null, tool_calls: null },
          ],
          "keeps the reply",
        );
        assert.match(manifest, / {2}\.\/last-messages\.jsonl\n/, "lists the replies in the manifest the verdict job checks");
      } else {
        assert.ok(!existsSync(kept), `${lane} keeps no reply`);
        assert.doesNotMatch(manifest, /last-messages/, lane);
      }
    } finally {
      rmSync(work, { recursive: true, force: true });
    }
  }
});

test("one step turns the model and judge names into full IDs before any step that uses them, and rejects anything else", () => {
  assert.match(text, /\n {6}model:\n(?: {8}[^\n]*\n)*? {8}required: false\n {8}type: string\n {8}default: ""\n/);
  const wf = workflowText(text);
  for (const id of ["run-eval", "run-eval-subscription"]) assert.equal(wf.jobInputs(id).model, "${{ inputs.model }}", id);

  const leg = workflowText(legText);
  const models = leg.step("run-eval", "models");
  const input = (name, fallback) => `\${{ steps.opts.outputs.event-name == 'workflow_dispatch' && steps.opts.outputs.${name} || env.${fallback} }}`;
  assert.equal(models.env.MODEL, input("model", "EVAL_MODEL"), "only a dispatch overrides the job setting");
  assert.equal(models.env.JUDGE_MODEL, "${{ steps.opts.outputs.event-name == 'workflow_dispatch' && steps.opts.outputs.judge-model || '' }}", "the script sees whether the judge was asked for");
  assert.deepEqual(Object.keys(models.env), ["MODEL", "JUDGE_MODEL"], "the lookup gets no credential");
  assert.doesNotMatch(models.text, /continue-on-error/, "a name that does not resolve stops the job");
  assert.match(models.text, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/resolve-models\.sh\n/);
  const at = (name) => legText.indexOf(`- name: ${name}\n`);
  assert.ok(at("Install the locked root toolchain") < at("Resolve the eval models"), "claude is installed first");
  assert.ok(at("Resolve the eval models") < at("Probe that the policy denies those reads"));
  for (const id of ["probe", "eval-pass", "eval"]) assert.equal(leg.step("run-eval", id).env.EVAL_MODEL, "${{ steps.models.outputs.model }}", id);
  for (const id of ["eval-pass", "eval"]) assert.equal(leg.step("run-eval", id).env.EVAL_JUDGE_MODEL, "${{ steps.models.outputs.judge-model }}", id);
  const orUnresolved = (output, name, fallback) => `\${{ steps.models.outputs.${output} || ${input(name, fallback).slice(4, -3)} }}`;
  const telemetry = leg.stepNamed("run-eval", "Publish eval leg telemetry");
  assert.equal(telemetry.env.EVAL_MODEL, orUnresolved("model", "model", "EVAL_MODEL"), "a leg with no results.json records the full ID, or the name asked for when no ID was resolved");
  assert.equal(telemetry.env.EVAL_JUDGE_MODEL, orUnresolved("judge-model", "judge-model", "EVAL_JUDGE_MODEL"));
  assert.doesNotMatch(telemetryActionText, /\bMODEL:/, "the action passes no other model name to the emitter");

  const work = mkdtempSync(join(tmpdir(), "eval-models-"));
  try {
    const output = join(work, "output");
    const resolve = (env) => {
      writeFileSync(output, "");
      const { status, stderr } = spawnSync("bash", [fileURLToPath(new URL("./resolve-models.sh", import.meta.url))], { env: { PATH: process.env.PATH, GITHUB_OUTPUT: output, ...env }, encoding: "utf8" });
      return { status, stderr, output: readFileSync(output, "utf8") };
    };
    const ids = resolve({ MODEL: "claude-sonnet-5-6", JUDGE_MODEL: "claude-opus-5-6" });
    assert.deepEqual([ids.status, ids.output], [0, "model=claude-sonnet-5-6\njudge-model=claude-opus-5-6\n"], ids.stderr);
    for (const bad of ["", "-flag", "opus;id", "claude opus", "a/b"]) {
      for (const env of [{ MODEL: bad, JUDGE_MODEL: "claude-opus-5-6" }, { MODEL: "claude-opus-5-6", JUDGE_MODEL: bad }]) {
        const result = resolve(env);
        assert.deepEqual([result.status, result.output], [1, ""], JSON.stringify(env));
        assert.match(result.stderr, /^::error::model_id: /);
      }
    }

    writeFileSync(join(work, "claude"), `#!/usr/bin/env bash\necho '{"type":"system","subtype":"init","model":"claude-'"\${!#}"'-0"}'\n`, { mode: 0o755 });
    const judge = (tested, asked = "") => {
      const result = resolve({ PATH: `${work}:${process.env.PATH}`, EVAL_JUDGE_MODEL: "opus", MODEL: tested, JUDGE_MODEL: asked });
      assert.equal(result.status, 0, result.stderr);
      return /^judge-model=claude-([a-z]+)-0$/m.exec(result.output)?.[1];
    };
    assert.equal(judge("sonnet"), "opus");
    assert.equal(judge("haiku"), "opus");
    assert.equal(judge("opus"), "sonnet", "the default never judges its own family");
    assert.equal(judge("claude-opus-1"), "sonnet", "another version of the judge is the same family");
    assert.equal(judge("opus", "opus"), "opus", "a judge that was asked for wins");
    assert.equal(judge("sonnet", "haiku"), "haiku");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("the effort dispatch input reaches both suite legs through env, keeps workflow_run locked to the default, and rejects invalid values", () => {
  assert.match(text, /\n {6}effort:\n(?: {8}[^\n]*\n)*? {8}required: false\n {8}type: string\n {8}default: ""\n/);
  const wf = workflowText(text);
  for (const id of ["run-eval", "run-eval-subscription"]) assert.equal(wf.jobInputs(id).effort, "${{ inputs.effort }}", id);
  const leg = workflowText(legText);
  const evalStep = leg.step("run-eval", "eval");
  assert.equal(leg.step("run-eval", "opts").env.OPTIONS_JSON, "${{ inputs.options-json }}");
  assert.equal(evalStep.env.EFFORT, "${{ steps.opts.outputs.effort }}");
  assert.match(evalStep.text, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/run-plugin-eval\.sh\n/);
  assert.match(runEvalScript, /--model "\$EVAL_MODEL"\n/);

  const guard = /judge_override=""\n[\s\S]*?\nfi\n/.exec(runEvalScript)[0];
  const probe = (env) => {
    const r = spawnSync("bash", ["-c", `${guard}\nprintf 'effort=%s\\n' "\${CLAUDE_CODE_EFFORT_LEVEL:-}"`], {
      env: { PATH: process.env.PATH, DISPATCH: "true", EFFORT: "", ...env },
      encoding: "utf8",
    });
    return { status: r.status, stdout: r.stdout.trim() };
  };
  for (const level of ["", "low", "medium", "high", "xhigh", "max"]) {
    assert.deepEqual(probe({ EFFORT: level }), { status: 0, stdout: `effort=${level}` }, level);
  }
  assert.deepEqual(probe({ DISPATCH: "false", EFFORT: "high" }), { status: 0, stdout: "effort=" }, "workflow_run ignores the dispatch input");
  for (const badEffort of ["auto", "HIGH", "ultra", "-x", "high;id"]) {
    const res = probe({ EFFORT: badEffort });
    assert.equal(res.status, 1, `rejects effort ${badEffort}`);
    assert.match(res.stdout, /^::error::/, badEffort);
  }
});

test("judge-model and calibrate mode ride the suite legs, and the calibration score lands in the scanned upload", () => {
  assert.match(text, /\n {6}judge-model:\n(?: {8}[^\n]*\n)*? {8}required: false\n {8}type: string\n {8}default: ""\n/);
  assert.match(text, /\n {8}options: \[suite, compare, calibrate\]\n/);
  const wf = workflowText(text);
  for (const id of ["run-eval", "run-eval-subscription"]) {
    assert.equal(wf.jobInputs(id).mode, "suite", id);
    assert.equal(wf.jobInputs(id)["judge-model"], "${{ inputs.judge-model }}", id);
    assert.equal(wf.jobInputs(id).calibrate, "${{ inputs.mode == 'calibrate' }}", id);
  }
  assert.doesNotMatch(text, /\nconcurrency:/, "calibrate runs share no group with any other run, like suite runs");

  const leg = workflowText(legText);
  assert.equal(leg.step("run-eval", "opts").env.OPTIONS_JSON, "${{ inputs.options-json }}");
  assert.equal(leg.step("run-eval", "eval").env.JUDGE_MODEL, "${{ steps.opts.outputs.judge-model && steps.models.outputs.judge-model }}");
  assert.equal(leg.step("run-eval", "eval").env.CALIBRATE, "${{ steps.opts.outputs.effective-calibrate }}");
  assert.equal(leg.step("run-eval", "stage").env.CALIBRATE, "${{ steps.opts.outputs.effective-calibrate }}");
  const score = actionStep(finalizeActionText, "Score the judge calibration");
  assert.match(score, /if: always\(\) && steps\.plan\.outputs\.score-calibration == 'true'\n/);
  assert.match(score, /OUT: \$\{\{ runner\.temp \}\}\/eval-results\n/);
  assert.match(score, /\n {6}run: bash \.base\/\.github\/scripts\/plugin-eval\/score-calibration\.sh\n/);
  assert.ok(legText.indexOf("- name: Run the plugin eval") < legText.indexOf("- name: Finalize eval leg results"));
  assert.ok(finalizeActionText.indexOf("- name: Score the judge calibration") < finalizeActionText.indexOf("- name: Scan the upload for credentials"));
});

test("compare mode cancels a superseded run's stages by a bounded key of pr, target and selection, while suite runs share no group", () => {
  assert.doesNotMatch(text, /\nconcurrency:/, "no workflow-level group, which can read only inputs: GitHub refuses one of 400 characters or more before any job starts");
  const { stepNamed, outputs } = workflowText(text);
  const inputs = stepNamed("compare-prepare", "Check the compare inputs");
  assert.equal(outputs("compare-prepare")["concurrency-group"], "${{ steps.inputs.outputs.concurrency-group }}");
  assert.match(inputs.text, /run: node \.base\/\.github\/capabilities\/plugin-eval\/check-compare-inputs\.ts\n/);
  const checkInputsPath = fileURLToPath(new URL("../../capabilities/plugin-eval/check-compare-inputs.ts", import.meta.url));
  const work = mkdtempSync(join(tmpdir(), "compare-group-"));
  try {
    const check = (dispatch) => {
      const ctx = Object.fromEntries(Object.entries({ case: "", cases: "", tag: "", ...dispatch }).map(([k, v]) => [`inputs.${k}`, v]));
      const env = Object.fromEntries(Object.entries(inputs.env).map(([k, v]) => [k, String(evaluate(v, ctx))]));
      const output = join(work, `out-${Math.random().toString(36).slice(2)}`);
      writeFileSync(output, "");
      const result = spawnSync(process.execPath, [checkInputsPath], { env: { PATH: process.env.PATH, GITHUB_OUTPUT: output, ...env }, encoding: "utf8" });
      return { status: result.status, stdout: result.stdout, output: readFileSync(output, "utf8") };
    };
    const group = (dispatch) => {
      const result = check(dispatch);
      assert.equal(result.status, 0, result.stdout);
      return /^concurrency-group=(.*)$/m.exec(result.output)[1];
    };
    const base = { pr: "21322", "head-sha": "a".repeat(40), target: "plugins/testing", "cost-cap-usd": "5", cases: "c1 c2" };
    const long = Array.from({ length: 40 }, (_, i) => `su-a-long-deterministic-case-name-${i}`).join(" ");
    assert.ok(long.length > 400);
    const key = group({ ...base, cases: long });
    assert.match(key, /^eval-compare-21322-[0-9a-f]{64}$/);
    for (const same of [{ "head-sha": "b".repeat(40) }, { target: "plugins/testing/" }, { "cost-cap-usd": "7" }]) {
      assert.equal(group({ ...base, ...same }), group(base), `${JSON.stringify(same)}: same pr, target, case, cases and tag`);
    }
    for (const other of [{ cases: "c1" }, { cases: "c2 c1" }, { tag: "smoke" }, { cases: "", case: "c1 c2" }, { cases: "", tag: "c1 c2" }, { target: "plugins/review" }, { pr: "21323" }, { probes: true }]) {
      assert.notEqual(group({ ...base, ...other }), group(base), JSON.stringify(other));
    }
    assert.notEqual(group({ ...base, cases: "", case: "p1-*" }), group({ ...base, cases: "", case: "p2-*" }), "two case globs");
    for (const wildcard of ["*", "**", "* ?"]) {
      const refused = check({ ...base, cases: "", case: wildcard, probes: true });
      assert.equal(refused.status, 1, wildcard);
      assert.match(refused.stdout, /^::error::a probes compare needs cases, tag, or a case that is more than wildcards/, wildcard);
      assert.equal(refused.output, "", wildcard);
    }
    for (const kept of [{ case: "*", probes: false }, { case: "p1-*", probes: true }, { case: "*", tag: "train", probes: true }]) {
      assert.equal(check({ ...base, cases: "", ...kept }).status, 0, JSON.stringify(kept));
    }
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  const suffixes = [];
  for (const id of ["compare-before", "compare-after", "compare-verdict", "compare-record"]) {
    const block = /\n {4}concurrency: \{ group: "(.*)", cancel-in-progress: (.*) \}\n/.exec(job(id));
    assert.ok(block, `${id} concurrency`);
    const ctx = (value) => ({ "needs.compare-prepare.outputs.concurrency-group": value, "github.run_id": "999" });
    const name = evaluate(block[1], ctx("eval-compare-7-abc"));
    assert.match(name, /^eval-compare-7-abc-[a-z]+$/, id);
    suffixes.push(name);
    assert.match(evaluate(block[1], ctx("")), /^999-/, `${id} falls back to the run id, never a shared group`);
    assert.equal(evaluate(block[2], {}), true, id);
  }
  assert.equal(new Set(suffixes).size, suffixes.length, "each stage has its own group, so a run's arms never cancel each other");
  for (const id of ["check-key-credit", "run-eval", "run-eval-subscription", "compare-cannot-start"]) {
    assert.doesNotMatch(job(id), /\n {4}concurrency:/, id);
  }
  assert.match(
    job("compare-prepare"),
    /\n {4}concurrency: \{ group: "eval-compare-prepare-\$\{\{ inputs\.pr \}\}", queue: max \}/,
    "one pull request's prepares run one at a time, so two runs of one selection join the arm groups in the order they queued",
  );
});

test("a compare run starts only on a pull request the do-not-merge label holds, and its record step does not read the hold", () => {
  const { stepNamed } = workflowText(text);
  const prepare = stepNamed("compare-prepare", "Check the pull request head");
  assert.equal(prepare.env.REQUIRE_HOLD, '"true"');
  assert.match(prepare.text, /run: bash \.base\/\.github\/scripts\/plugin-eval\/compare-head\.sh\n/);
  const record = stepNamed("compare-record", "Check the pull request head has not moved");
  assert.equal(record.env.REQUIRE_HOLD, undefined);
});

test("suite mode defaults ablation to none, wires ablation to both legs, and names a family for the model and the judge", () => {
  assert.match(text, /\n {6}ablation:\n(?: {8}[^\n]*\n)*? {8}type: choice\n {8}options: \[none, with-without\]\n {8}default: none\n/);
  const wf = workflowText(text);
  for (const id of ["run-eval", "run-eval-subscription"]) {
    assert.equal(wf.jobInputs(id).ablation, "${{ inputs.ablation }}", id);
  }
  const leg = workflowText(legText);
  assert.equal(leg.step("run-eval", "opts").env.OPTIONS_JSON, "${{ inputs.options-json }}");
  assert.equal(leg.step("run-eval", "eval").env.ABLATION, "${{ steps.opts.outputs.ablation }}");
  assert.match(legText, /\nenv:\n {2}EVAL_MODEL: sonnet\n {2}EVAL_JUDGE_MODEL: opus\n/);
});

test("eval leg emits, scans, and uploads automation-otel-evals telemetry under always() && !cancelled() with 7-day retention", () => {
  assert.match(step("Publish eval leg telemetry"), /if: always\(\)\n/);
  assert.match(step("Publish eval leg telemetry"), /uses: \$\/\.github\/actions\/publish-eval-leg-telemetry\n/);
  const emit = actionStep(telemetryActionText, "Emit eval telemetry");
  const scan = actionStep(telemetryActionText, "Scan eval telemetry for credentials");
  const upload = actionStep(telemetryActionText, "Upload eval telemetry");
  assert.match(emit, /if: always\(\) && !cancelled\(\)\n/);
  assert.match(emit, /LANE: \$\{\{ inputs\.lane \}\}\n/);
  assert.match(emit, /HANDOFF: \$\{\{ steps\.meta\.outputs\.handoff \}\}\n/);
  assert.match(emit, /HANDOFF_REASON: \$\{\{ steps\.meta\.outputs\.handoff-reason \}\}\n/);
  assert.match(emit, /EFFORT: \$\{\{ steps\.meta\.outputs\.effort \}\}\n/);
  assert.match(emit, /OUT_FILE: \$\{\{ runner\.temp \}\}\/automation-otel-evals\/telemetry\.jsonl\n/);
  assert.match(emit, /\n {6}run: node \.base\/\.github\/scripts\/plugin-eval\/emit-eval-otel\.mjs$/m);
  assert.match(scan, /if: always\(\) && !cancelled\(\) && steps\.eval-otel\.outcome == 'success'\n/);
  assert.match(scan, /uses: melodic-software\/ci-workflows\/\.github\/actions\/scan-upload@main\n/);
  assert.match(scan, /path: \$\{\{ runner\.temp \}\}\/automation-otel-evals\/$/m);
  assert.match(upload, /if: \(always\(\) && !cancelled\(\) && steps\.eval-otel\.outcome == 'success'\) && steps\.eval-otel-scan\.outputs\.clean == 'true'\n/);
  assert.match(upload, /name: automation-otel-evals-\$\{\{ github\.run_id \}\}-\$\{\{ github\.run_attempt \}\}-\$\{\{ steps\.meta\.outputs\.artifact-tag \}\}-\$\{\{ inputs\.leg \}\}\n/);
  assert.match(upload, /retention-days: 7\n/);
  assert.match(upload, /if-no-files-found: ignore$/m);
  assert.ok(telemetryActionText.indexOf("- name: Emit eval telemetry") < telemetryActionText.indexOf("- name: Scan eval telemetry for credentials"));
  assert.ok(telemetryActionText.indexOf("- name: Scan eval telemetry for credentials") < telemetryActionText.indexOf("- name: Upload eval telemetry"));
  const retention = JSON.parse(readFileSync(new URL("../../artifact-retention.json", import.meta.url), "utf8"));
  assert.equal(retention.families["automation-otel-evals-*"]?.["retention-days"], 7);
  assert.equal(retention.families["automation-otel-evals-*"]?.scan, "upload");
});

test("probes is a boolean that reaches both suite legs and both compare arms through env, and no pull request run", async () => {
  const { buildOptionOutputs, resolveLegOptions } = await import("../../capabilities/plugin-eval-leg/resolve-options.ts");
  assert.match(text, /\n {6}probes:\n {8}description: [^\n]+\n {8}required: false\n {8}type: boolean\n {8}default: false\n/);
  const wf = workflowText(text);
  for (const id of ["run-eval", "run-eval-subscription", "compare-before", "compare-after"]) {
    assert.equal(wf.jobInputs(id).probes, "${{ inputs.probes == true }}", id);
  }
  const pass = workflowText(readFileSync(new URL("../../workflows/_measure-skill-edit-pass.yml", import.meta.url), "utf8"));
  for (const id of ["run-eval", "run-eval-subscription"]) {
    assert.equal(pass.jobInputs(id)["options-json"], "${{ inputs.options-json }}", id);
  }
  const leg = workflowText(legText);
  assert.equal(leg.step("run-eval", "opts").env.OPTIONS_JSON, "${{ inputs.options-json }}");
  for (const id of ["stage", "eval"]) {
    assert.equal(leg.step("run-eval", id).env.PROBES, "${{ steps.opts.outputs.effective-probes }}", id);
    for (const [event, probes, want] of [["workflow_dispatch", true, "true"], ["workflow_dispatch", false, "false"], ["workflow_run", true, "false"]]) {
      assert.equal(buildOptionOutputs(resolveLegOptions({ MODE: "suite", EVENT_NAME: event, PROBES: String(probes) }))["effective-probes"], want, `${id} ${event} ${probes}`);
    }
  }
  for (const id of ["stage-pass", "eval-pass"]) {
    assert.equal(leg.step("run-eval", id).env.PROBES, "${{ steps.opts.outputs.probes }}", id);
  }
  assert.equal(leg.step("run-eval", "stage").env.ABLATION, "${{ steps.opts.outputs.ablation }}");
  assert.equal(leg.step("run-eval", "stage").env.ALLOW_TOOLS, "${{ steps.opts.outputs.allow-tools }}");
  assert.equal(wf.stepNamed("compare-prepare", "Build the arm patches").env.PROBES, "${{ inputs.probes == true }}");
});

test("a probes compare shows each arm's fire rates and leaves no record for a merge gate to read", () => {
  const judge = workflowText(text).step("compare-verdict", "verdict");
  assert.equal(judge.env.PROBES, "${{ inputs.probes == true }}");
  const command = /\n {8}run: (bash \.base\/\.github\/scripts\/plugin-eval\/judge-compare\.sh)\n/.exec(judge.text)[1];
  const work = mkdtempSync(join(tmpdir(), "compare-probes-"));
  try {
    symlinkSync(fileURLToPath(new URL("../../..", import.meta.url)), join(work, ".base"));
    const row = { score: 1, costUsd: 0, graders: [{ name: "skill-fired", passed: true }] };
    const manifest = {};
    for (const side of ["before", "after"]) {
      mkdirSync(join(work, side));
      writeFileSync(join(work, side, "results.json"), JSON.stringify({ claudeVersion: "2.1.357", suite: { modelOverride: "m", judgeModel: "m" }, cases: [{ name: "p-s-a", arms: { with: [row, row, row] } }] }));
      writeFileSync(join(work, side, "validity.txt"), "verdict: VALID\n");
      writeFileSync(join(work, side, "summary.md"), `| Case |\n\nInvocation probe fire rates, with-arm runs:\n\n| p:s | train | ${side} |\n\nResult: FAIL\n`);
      const sums = spawnSync("bash", ["-c", "sha256sum results.json validity.txt summary.md | tee manifest.sha256 | sha256sum"], { cwd: join(work, side), encoding: "utf8" });
      manifest[side] = sums.stdout.split(" ")[0];
    }
    for (const probes of ["true", "false"]) {
      const output = join(work, `output-${probes}`);
      const summary = join(work, `summary-${probes}`);
      const out = spawnSync("bash", ["-eo", "pipefail", "-c", command], {
        cwd: work,
        env: {
          PATH: process.env.PATH,
          NODE_OPTIONS: "--preserve-symlinks --preserve-symlinks-main",
          PROBES: probes,
          ADVISORY: "true",
          BEFORE: join(work, "before"),
          AFTER: join(work, "after"),
          BEFORE_MANIFEST: manifest.before,
          AFTER_MANIFEST: manifest.after,
          BASE: "a".repeat(40),
          HEAD_SHA: "b".repeat(40),
          GITHUB_RUN_ID: "7",
          RUN_URL: "https://github.com/o/r/actions/runs/7",
          RUNNER_TEMP: work,
          GITHUB_OUTPUT: output,
          GITHUB_STEP_SUMMARY: summary,
        },
        encoding: "utf8",
      });
      assert.equal(out.status, 0, out.stdout + out.stderr);
      const shown = readFileSync(summary, "utf8");
      const written = readFileSync(output, "utf8");
      assert.match(written, /^verdict=PASS$/m);
      assert.equal((written + shown).includes("eval-pair"), probes === "false", `probes=${probes}`);
      const rates = /#### The before arm\n\nInvocation probe fire rates[\s\S]*\| before \|[\s\S]*#### The after arm\n\nInvocation probe fire rates[\s\S]*\| after \|/;
      assert.equal(rates.test(shown), probes === "true", shown);
      assert.doesNotMatch(shown, /^Result: /m);
    }
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("the eval leg workflow calls ci-workflows check-upstream-status fail-open", () => {
  const gate = "melodic-software/ci-workflows/.github/actions/check-upstream-status@main";
  for (const name of ["pr-run-plugin-evals-leg.yml"]) {
    const wf = readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8");
    const steps = wf.split(gate).length - 1;
    assert.ok(steps >= 1, `${name} calls ${gate}`);
    const guarded = [...wf.matchAll(/id: upstream\n(?:\s+if: .*\n)?\s+continue-on-error: true\n/g)].length;
    assert.equal(guarded, steps, `${name}: each check-upstream-status step sets continue-on-error: true`);
    assert.doesNotMatch(wf, /degraded == 'false'|degraded != 'false'/, name);
  }
});
