// test-scope: .github/capabilities/package.json .github/capabilities/plugin-eval-leg/*.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { resolveLegOptions } from "../../capabilities/plugin-eval-leg/resolve-options.ts";
import { launcherOutcomes, loadSelect, runs, selectPin, value } from "../lib/model-credential.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const read = (name) => readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8");
const HILL = read("_measure-skill-edit-pass.yml");
const PROPOSE = read("_measure-skill-edit-propose.yml");
const BROWSER = read("pr-run-plugin-evals.yml");
const LEG = read("pr-run-plugin-evals-leg.yml");
const S = await loadSelect(selectPin(HILL, PROPOSE, BROWSER, LEG));
const ROLE_ERROR = /^::error::EVALS credentials not assigned or used up: /m;

function checkStop(stop, legName, present, outcomes, label) {
  let states = 0;
  for (const o of present ? outcomes : [{ handoff: "", reason: "" }]) {
    states++;
    const ctx = {
      "inputs.leg": legName,
      "steps.credential.outcome": "success",
      "steps.credential.outputs.present": String(present),
      "steps.judge.outputs.handoff": o.handoff,
    };
    assert.equal(runs(stop.if, ctx), !present || o.handoff === "true", `${label} present=${present} outcome=${o.reason || "finished"}`);
  }
  assert.equal(runs(stop.if, { "inputs.leg": legName, "steps.credential.outcome": "skipped" }), false, `${label}: a step that failed before the credential check is not blamed on it`);
  return states;
}

function stopScript(stop) {
  const match = /\n {8}run: node \.base\/\.github\/(capabilities\/plugin-eval-leg\/report-credential-stop\.ts) (key|subscription)\n/.exec(stop.text);
  assert.ok(match, `expected TS credential stop command in step ${stop.name}`);
  const scriptPath = fileURLToPath(new URL(`../../${match[1]}`, import.meta.url));
  const subcommand = match[2];
  return (env) => {
    const r = spawnSync(process.execPath, [scriptPath, subcommand], { env: { PATH: process.env.PATH, REASON: "credit-stop", ...env }, encoding: "utf8" });
    return { ok: r.status === 0, out: r.stdout };
  };
}

function keyStatesForGate({ call, next, outcomes, keySet, keyOff, gate }) {
  const ctx = { "steps.opts.outputs.credit-next-leg": S.start(gate)["next-leg"], "secrets.credential != ''": String(keySet) };
  const { outputs } = S.leg({ leg: "key", role: "evals", credentialSet: String(keySet), keyOff: String(keyOff), selected: value(call.inputs.selected, ctx) });
  const present = outputs.present === "true";
  assert.equal(present, keySet && !keyOff && !gate.skipKey, `key set=${keySet} off=${keyOff} skip=${gate.skipKey}`);
  const states = [];
  for (const o of present ? outcomes : [{ handoff: "", reason: "" }]) {
    const stepCtx = { "steps.credential.outputs.state": outputs.state, "steps.judge.outputs.handoff": o.handoff, "steps.judge.outputs.handoff-reason": o.reason };
    const { "next-leg": nextLeg } = S.next({ state: value(next.inputs.state, stepCtx), handoff: value(next.inputs.handoff, stepCtx), handoffReason: value(next.inputs["handoff-reason"], stepCtx) });
    const stopped = !present || o.handoff === "true";
    assert.equal(nextLeg === "subscription", !present || S.HANDOFF_REASONS.key.includes(o.reason), `next leg: present=${present} outcome=${o.reason}`);
    states.push({ present, outcome: o, stopped, nextLeg, label: `set=${keySet} off=${keyOff} skip=${gate.skipKey} outcome=${o.reason || "finished"}` });
  }
  return states;
}

function keyStates(legWf) {
  const opts = legWf.step("run-eval", "opts");
  assert.equal(opts.env.OPTIONS_JSON, "${{ inputs.options-json }}");
  assert.equal(opts.env.LEG_OPTIONS_JSON, "${{ inputs.leg-options-json }}");
  const call = legWf.step("run-eval", "credential-key");
  const next = legWf.step("run-eval", "next");
  assert.equal(next.if, "${{ always() && inputs.leg == 'key' }}", "the next leg is named even after a timed-out key leg");
  const outcomes = [{ handoff: "", reason: "" }, ...launcherOutcomes(S.handoffReason, "api-key", false)];
  assert.ok(outcomes.some((o) => o.reason === "credit-stop"), "a credit stop is among the outcomes");
  const combos = [true, false].flatMap((keySet) => [true, false].flatMap((keyOff) => [{ skipKey: false }, { skipKey: true }].map((gate) => ({ keySet, keyOff, gate }))));
  return combos.flatMap(({ keySet, keyOff, gate }) => keyStatesForGate({ call, next, outcomes, keySet, keyOff, gate }));
}

const legWf = workflowText(LEG);

test("pr-run-plugin-evals-leg.yml: the key leg runs only on a present key, and every stopped key reaches the stop step", () => {
  const stop = legWf.step("run-eval", "stop-key");
  const outcomes = [{ handoff: "", reason: "" }, ...launcherOutcomes(S.handoffReason, "api-key", false)];
  let states = 0;
  for (const present of [true, false]) states += checkStop(stop, "key", present, outcomes, "pr-run-plugin-evals-leg.yml");
  assert.ok(states > 4, `${states} states`);
  assert.equal(legWf.outputs("run-eval")["next-leg"], "${{ steps.next.outputs.next-leg }}");
  assert.equal(legWf.outputs("run-eval")["next-reason"], "${{ steps.next.outputs.next-reason }}");
});

function assertPassSubscriptionCase({ wf, stop, nextEnv, allow, disabled, state }) {
  const ctx = { "inputs.allow-subscription": allow, "vars.CLAUDE_EVALS_DISABLED": disabled };
  const gate = runs(wf.jobIf("check-key-credit"), ctx);
  const key = gate && runs(wf.jobIf("run-eval"), { ...ctx, "needs.check-key-credit.result": "success" });
  const on = disabled === "false";
  assert.equal(gate, on, `gate disabled=${disabled}`);
  assert.equal(key, on, `key disabled=${disabled}`);
  let keyResult = "success";
  if (state.stopped) {
    const { ok, out } = stop({ MODE: "pass", NEXT: value(nextEnv, { "inputs.mode": "pass", "steps.opts.outputs.allow-subscription": String(allow), "steps.next.outputs.next-leg": state.nextLeg }) });
    const moves = allow && state.nextLeg === "subscription";
    assert.equal(ok, moves, `stop allow=${allow} ${state.label}`);
    if (!moves) assert.match(out, ROLE_ERROR, `the stop names the role: ${state.label}`);
    keyResult = ok ? "success" : "failure";
  }
  const subscription = runs(wf.jobIf("run-eval-subscription"), {
    ...ctx,
    "needs.run-eval.result": key ? keyResult : "skipped",
    "needs.run-eval.outputs.allow-subscription": key ? String(allow) : "",
    "needs.run-eval.outputs.next-leg": key ? state.nextLeg : "",
  });
  assert.equal(subscription, on && allow && state.stopped && state.nextLeg === "subscription", `subscription allow=${allow} disabled=${disabled} ${state.label}`);
}

test("_measure-skill-edit-pass.yml: the subscription leg runs exactly when the key named it and the caller allows it", () => {
  const wf = workflowText(HILL);
  const stop = stopScript(legWf.step("run-eval", "stop-key"));
  const nextEnv = legWf.step("run-eval", "stop-key").env.NEXT;
  const states = keyStates(legWf);
  const cases = [true, false].flatMap((allow) => ["false", "true"].flatMap((disabled) => states.map((state) => ({ allow, disabled, state }))));
  for (const item of cases) assertPassSubscriptionCase({ wf, stop, nextEnv, ...item });
  assert.ok(cases.length > 32, `${cases.length} states`);
});

test("_measure-skill-edit-pass.yml: the subscription leg runs only on a present token, and every token stop ends the pass with no fallback", () => {
  const wf = workflowText(HILL);
  const call = legWf.step("run-eval", "credential-subscription");
  const stop = legWf.step("run-eval", "stop-subscription");
  const judge = legWf.step("run-eval", "judge");
  assert.equal(call.inputs.leg, "subscription");
  assert.equal(call.inputs.role, "evals");
  assert.equal(legWf.step("run-eval", "opts").env.LEG_OPTIONS_JSON, "${{ inputs.leg-options-json }}");
  assert.equal(call.inputs.reason, "${{ steps.opts.outputs.prev-reason }}");
  assert.equal(call.inputs["fallback-set"], undefined, "no fallback token is read");
  assert.equal(judge.env.LEG, "${{ inputs.leg }}");
  const fallbackReady = value(judge.env.FALLBACK_READY, { "inputs.leg": "subscription" });
  assert.equal(fallbackReady, "true", "the token's stops are judged as stops, so they end the pass");
  const outcomes = [{ handoff: "", reason: "" }, ...launcherOutcomes(S.handoffReason, "subscription", fallbackReady === "true")];
  for (const reason of ["limit-stop", "credit-stop", "auth"]) assert.ok(outcomes.some((o) => o.reason === reason), `a ${reason} is among the outcomes`);
  assert.deepEqual(wf.ids, ["check-key-credit", "run-eval", "run-eval-subscription"], "no fallback job follows the token");
  assert.doesNotMatch(HILL + LEG, /FALLBACK_CLAUDE_CODE_OAUTH_TOKEN/, "no fallback token");
  assert.equal(wf.jobInputs("run-eval-subscription")["prev-reason"], "${{ needs.run-eval.outputs.next-reason }}");
  assert.match(wf.job("run-eval-subscription"), /\n {6}credential: \$\{\{ secrets\.EVALS_CLAUDE_CODE_OAUTH_TOKEN \}\}\n/);
  let states = 0;
  for (const tokenSet of [true, false]) {
    const { outputs } = S.leg({ leg: "subscription", role: "evals", credentialSet: value(call.inputs["credential-set"], { "secrets.credential": tokenSet ? "token" : "" }) });
    assert.equal(outputs.present, String(tokenSet));
    assert.equal(outputs["secret-name"], "EVALS_CLAUDE_CODE_OAUTH_TOKEN");
    states += checkStop(stop, "subscription", tokenSet, outcomes, `token set=${tokenSet}`);
  }
  assert.ok(states > 4, `${states} states`);
  const { ok, out } = stopScript(stop)({ MODE: "pass", KEY_REASON: "credit-stop", REASON: "limit-stop" });
  assert.equal(ok, false);
  assert.match(out, ROLE_ERROR);
  assert.match(out, /no fallback leg runs/);
});

function assertSuiteDispatchCase({ wf, stop, mode, ref, disabled, filter, state }) {
  const event = "workflow_dispatch";
  const filtered = Boolean(filter.CASES || filter.TAGS || (filter.CASE && filter.CASE !== "*"));
  const ctx = {
    "vars.CLAUDE_EVALS_DISABLED": disabled,
    "github.event_name": event,
    "github.ref": ref,
    "github.event.repository.default_branch": "main",
    "inputs.mode": mode,
  };
  const gate = runs(wf.jobIf("check-key-credit"), ctx);
  const key = gate && runs(wf.jobIf("run-eval"), { ...ctx, "github.run_attempt": "1", "needs.check-key-credit.result": "success" });
  const suite = mode === "suite";
  const where = `${event} ${mode} ${ref} disabled=${disabled} filter=${JSON.stringify(filter)} ${state.label}`;
  assert.equal(key, disabled === "false" && suite && ref === "refs/heads/main", `${where}: the key leg runs only on a default-branch suite dispatch`);
  assert.equal(gate, key, where);
  let keyResult = "success";
  if (key && state.stopped) {
    const { ok, out } = stop({ MODE: "suite", EVENT: event, NEXT: state.nextLeg, ...filter });
    const moves = state.nextLeg === "subscription" && filtered;
    assert.equal(ok, moves, `stop: ${where}`);
    if (!moves) assert.match(out, ROLE_ERROR, `the stop names the role: ${where}`);
    keyResult = ok ? "success" : "failure";
  }
  const subscription = runs(wf.jobIf("run-eval-subscription"), {
    ...ctx,
    "needs.run-eval.result": key ? keyResult : "skipped",
    "needs.run-eval.outputs.next-leg": key ? state.nextLeg : "",
  });
  assert.equal(subscription, key && suite && state.stopped && state.nextLeg === "subscription" && filtered, `${where}: the token leg follows only a stopped key on a suite dispatch that names its cases`);
}

test("pr-run-plugin-evals.yml: a suite dispatch runs the key first and the subscription leg only after the key named it", () => {
  const wf = workflowText(BROWSER);
  const stop = stopScript(legWf.step("run-eval", "stop-key"));
  const keyStatesList = keyStates(legWf);
  const filters = [{}, { CASE: "a-case" }, { CASES: "a b" }, { TAGS: "t" }, { CASE: "*" }];
  const cases = ["suite", "compare"].flatMap((mode) =>
    ["refs/heads/main", "refs/heads/feat/x"].flatMap((ref) =>
      ["false", "true"].flatMap((disabled) => filters.flatMap((filter) => keyStatesList.map((state) => ({ mode, ref, disabled, filter, state })))),
    ),
  );
  for (const item of cases) assertSuiteDispatchCase({ wf, stop, ...item });
  assert.ok(cases.length > 64, `${cases.length} states`);
});

test("pr-run-plugin-evals.yml: the subscription leg refuses an off-default ref or a run with no case filter before any step that reads the token", () => {
  const steps = legWf.steps("run-eval");
  const refuse = legWf.stepNamed("run-eval", "Refuse a run off the default branch or without a case filter");
  const refuseIdx = steps.findIndex((s) => s.name === refuse.name);
  const reads = steps.findIndex((s) => /secrets\.credential/.test(s.text));
  assert.ok(refuseIdx >= 0 && reads > refuseIdx, "the refusal runs before any step that reads the credential");
  for (const earlier of steps.slice(0, refuseIdx + 1)) {
    assert.doesNotMatch(earlier.text, /secrets\./, earlier.name);
  }
  assert.equal(refuse.if, "inputs.mode == 'suite' && inputs.leg == 'subscription'");
  const opts = legWf.step("run-eval", "opts");
  assert.equal(opts.env.OPTIONS_JSON, "${{ inputs.options-json }}");
  assert.equal(opts.env.LEG_OPTIONS_JSON, "${{ inputs.leg-options-json }}");
  assert.deepEqual(refuse.env, {
    REF: "${{ github.ref }}",
    DEFAULT_BRANCH: "${{ github.event.repository.default_branch }}",
    CASE: "${{ steps.opts.outputs.case }}",
    CASES: "${{ steps.opts.outputs.cases }}",
    TAGS: "${{ steps.opts.outputs.tags }}",
  });
  const match = /\n {8}run: node \.base\/\.github\/(capabilities\/plugin-eval-leg\/check-subscription-guard\.ts)\n/.exec(refuse.text);
  assert.ok(match, "runs check-subscription-guard.ts");
  const guardPath = fileURLToPath(new URL(`../../${match[1]}`, import.meta.url));
  const verdict = (env) => {
    const r = spawnSync(process.execPath, [guardPath], { env: { PATH: process.env.PATH, REF: "refs/heads/main", DEFAULT_BRANCH: "main", CASE: "", CASES: "", TAGS: "", ...env }, encoding: "utf8" });
    return { ok: r.status === 0, out: r.stdout };
  };
  for (const ok of [{ CASE: "p1-*" }, { CASES: "c1 c2" }, { TAGS: "interview" }]) assert.ok(verdict(ok).ok, JSON.stringify(ok));
  const refused = [{}, { CASE: "*" }, { CASE: " ** " }, { CASE: "?" }, { CASES: "  " }, { TAGS: " " }, { REF: "refs/heads/feat/x", CASES: "c1" }, { REF: "refs/tags/v1", TAGS: "t" }];
  for (const env of refused) {
    const { ok, out } = verdict(env);
    assert.ok(!ok, JSON.stringify(env));
    assert.match(out, /^::error::/, JSON.stringify(env));
  }
});

test("pr-run-plugin-evals.yml: the subscription leg keeps the cost ceiling, --no-publish, the kill switch and no fallback, and its stop ends the run", () => {
  const wf = workflowText(BROWSER);
  const job = wf.job("run-eval-subscription");
  const run = legWf.step("run-eval", "eval");
  assert.equal(run.env.CLAUDE_CODE_OAUTH_TOKEN, "${{ inputs.leg == 'subscription' && secrets.credential || '' }}");
  assert.equal(legWf.step("run-eval", "opts").env.OPTIONS_JSON, "${{ inputs.options-json }}");
  assert.equal(run.env.MAX_COST, "${{ steps.opts.outputs.max-cost-usd }}");
  assert.match(run.text, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/run-plugin-eval\.sh\n/);
  const runEvalScript = readFileSync(new URL("./run-plugin-eval.sh", import.meta.url), "utf8");
  assert.match(runEvalScript, /--no-publish\n/);
  assert.match(runEvalScript, /--max-cost-usd "\$MAX_COST"\n/);
  assert.match(runEvalScript, /if ! \[\[ \$MAX_COST =~ \^\[1-9\]\[0-9\]\*\$ \]\] \|\| \(\(MAX_COST > 12\)\); then\n/);
  assert.match(legWf.stepNamed("run-eval", "Check the kill switch").text, /uses: \$\/\.github\/actions\/check-kill-switch\n/);
  assert.ok(wf.jobIf("run-eval-subscription").startsWith("${{ !cancelled() && vars.CLAUDE_EVALS_DISABLED == 'false' && "));
  assert.match(job, /\n {4}needs: run-eval\n/, "the token follows the key leg");
  assert.match(job, /\n {6}credential: \$\{\{ secrets\.EVALS_CLAUDE_CODE_OAUTH_TOKEN \}\}\n/);
  assert.doesNotMatch(job, /secrets\.EVALS_CLAUDE_API_KEY|FALLBACK_CLAUDE_CODE_OAUTH_TOKEN/, "the token alone, with no leg after it");
  assert.doesNotMatch(BROWSER + LEG, /FALLBACK_CLAUDE_CODE_OAUTH_TOKEN|run-eval-fallback/);
  const call = legWf.step("run-eval", "credential-subscription");
  const { "options-json": _opts, ...callOptions } = call.inputs;
  assert.deepEqual(callOptions, { leg: "subscription", role: "evals", "credential-set": "${{ secrets.credential != '' }}", reason: "${{ steps.opts.outputs.prev-reason }}" });
  const judge = legWf.step("run-eval", "judge");
  assert.equal(judge.env.LEG, "${{ inputs.leg }}");
  assert.equal(value(judge.env.FALLBACK_READY, { "inputs.leg": "subscription" }), "true", "the token's stops are judged as stops, so they end the run");
  const stop = legWf.step("run-eval", "stop-subscription");
  const outcomes = [{ handoff: "", reason: "" }, ...launcherOutcomes(S.handoffReason, "subscription", true)];
  assert.ok(outcomes.some((o) => o.reason === "limit-stop"), "a limit stop is among the outcomes");
  let states = 0;
  for (const tokenSet of [true, false]) {
    const { outputs } = S.leg({ leg: "subscription", role: "evals", credentialSet: value(call.inputs["credential-set"], { "secrets.credential": tokenSet ? "token" : "" }) });
    assert.equal(outputs.present, String(tokenSet));
    states += checkStop(stop, "subscription", tokenSet, outcomes, `token set=${tokenSet}`);
  }
  assert.ok(states > 4, `${states} states`);
  const { ok, out } = stopScript(stop)({ MODE: "suite", KEY_REASON: "no-key", REASON: "no-token" });
  assert.equal(ok, false);
  assert.match(out, ROLE_ERROR);
  assert.match(out, /EVALS_CLAUDE_API_KEY stopped \(no-key\) and EVALS_CLAUDE_CODE_OAUTH_TOKEN stopped \(no-token\)/);
});

function assertEditOutcome({ stop, collect, stepCtx, prompt, present, modelRuns, outcome }) {
  const finished = modelRuns && outcome.handoff !== "true";
  const after = {
    ...stepCtx,
    "steps.run-key.outcome": modelRuns ? (finished ? "success" : "failure") : "skipped",
    "steps.run-key.outputs.handoff": outcome.handoff,
    "steps.run-key.outputs.structured-output-file": finished ? "out.json" : "",
  };
  assert.equal(runs(stop.if, after), prompt === "success" && (!present || outcome.handoff === "true"), `stop: ${JSON.stringify(after)}`);
  assert.equal(runs(collect.if, after), finished, `collect: ${JSON.stringify(after)}`);
}

function checkEditCombination({ call, run, stop, collect, outcomes, keySet, keyOff, skipKey, prompt }) {
  const start = S.start({ skipKey });
  const ctx = { "needs.check-key-credit.outputs.next-leg": start["next-leg"], "steps.prompt.outcome": prompt };
  const { outputs } = S.leg({ leg: "key", role: "evals", credentialSet: String(keySet), keyOff: String(keyOff), selected: value(call.inputs.selected, ctx) });
  const present = outputs.present === "true";
  assert.equal(present, keySet && !keyOff && !skipKey);
  const stepCtx = { ...ctx, "steps.key.outputs.present": outputs.present };
  const modelRuns = runs(run.if, stepCtx);
  assert.equal(modelRuns, present && prompt === "success", `key=${keySet} off=${keyOff} skip=${skipKey} prompt=${prompt}`);
  const cases = modelRuns ? outcomes : [{ handoff: "", reason: "" }];
  for (const outcome of cases) assertEditOutcome({ stop, collect, stepCtx, prompt, present, modelRuns, outcome });
  return cases.length;
}

test("_measure-skill-edit-propose.yml: generate-edit runs on the API key alone, and a stopped key fails the job", () => {
  const wf = workflowText(PROPOSE);
  const job = "generate-edit";
  const call = wf.step(job, "key");
  const run = wf.step(job, "run-key");
  const stop = wf.step(job, "stop");
  const collect = wf.step(job, "collect");
  assert.doesNotMatch(wf.job(job), /CLAUDE_CODE_OAUTH_TOKEN|subscription-token|fallback-token/, "no subscription credential in the job");
  const outcomes = [{ handoff: "", reason: "" }, ...launcherOutcomes(S.handoffReason, "api-key", false)];
  const combos = [];
  for (const keySet of [true, false])
    for (const keyOff of [true, false])
      for (const skipKey of [false, true])
        for (const prompt of ["success", "failure"]) combos.push([keySet, keyOff, skipKey, prompt]);
  const states = combos.reduce((n, [keySet, keyOff, skipKey, prompt]) => n + checkEditCombination({ call, run, stop, collect, outcomes, keySet, keyOff, skipKey, prompt }), 0);
  assert.ok(states > 16, `${states} states`);
});

test("every eval leg call records its caller's job id, and both suite legs share one set of dispatch options", () => {
  const LEG_FIELDS = new Set(["leg", "job-id", "credit-next-leg", "credit-next-reason", "credit-marker", "prev-reason", "options-json", "leg-options-json"]);
  for (const file of [BROWSER, HILL]) {
    const wf = workflowText(file);
    const shared = ["run-eval", "run-eval-subscription"].map((id) => {
      const inputs = wf.jobInputs(id);
      assert.equal(resolveLegOptions({ LEG: inputs.leg, LEG_OPTIONS_JSON: JSON.stringify(inputs) }).jobId, id);
      return Object.fromEntries(Object.entries(inputs).filter(([key]) => !LEG_FIELDS.has(key)));
    });
    assert.deepEqual(shared[0], shared[1]);
  }
});
