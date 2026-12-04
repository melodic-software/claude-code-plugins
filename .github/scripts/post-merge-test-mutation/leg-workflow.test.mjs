import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { launcherOutcomes, loadSelect, runs, selectPin, value } from "../lib/model-credential.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const TEXT = readFileSync(new URL("../../workflows/post-merge-test-mutation.yml", import.meta.url), "utf8");
const LEG_TEXT = readFileSync(new URL("../../workflows/post-merge-test-mutation-leg.yml", import.meta.url), "utf8");
const wf = workflowText(TEXT);
const legWf = workflowText(LEG_TEXT);
const S = await loadSelect(selectPin(TEXT, LEG_TEXT));
const LEG_USES = "./.github/workflows/post-merge-test-mutation-leg.yml";

const KEY = "AUTOMATIONS_CLAUDE_API_KEY";
const TOKEN = "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN";
const FALLBACK = "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN";
const LEG_SECRET = { key: KEY, subscription: TOKEN, fallback: FALLBACK };
const SAME_REPO = "github.event.workflow_run.head_repository.full_name == github.repository";

const CHAINS = {
  generate: {
    upstream: "needs.prep.outputs.proceed == 'true'",
    context: (open) => ({ "needs.prep.outputs.proceed": open ? "true" : "", "needs.check-range.outputs.proceed": open ? "true" : "" }),
  },
  triage: {
    upstream: "needs.mutate.result == 'success' && needs.mutate.outputs.survivors != '' && needs.mutate.outputs.survivors != '0'",
    context: (open) => ({
      "needs.prep.outputs.proceed": "true",
      "needs.check-range.outputs.proceed": "true",
      "needs.mutate.result": open ? "success" : "failure",
      "needs.mutate.outputs.survivors": open ? "3" : "",
      "needs.run-mutants.result": open ? "success" : "failure",
      "needs.run-mutants.outputs.survivors": open ? "3" : "",
    }),
  },
};

const OLD = (stage) => {
  const [key, sub] = [stage, `${stage}-subscription`];
  const head = `!cancelled() && ${CHAINS[stage].upstream} && ${SAME_REPO}`;
  return {
    key: `\${{ ${head} }}`,
    sub: `\${{ ${head} && (needs.${key}.outputs.handoff == 'true' || needs.${key}.outputs.credential-present == 'false' || needs.key-credit.outputs.skip-${stage}-key == 'true') }}`,
    fallback: `\${{ ${head} && needs.${sub}.outputs.fallback-ready == 'true' && (needs.${sub}.outputs.handoff == 'true' || needs.${sub}.outputs.credential-present == 'false') }}`,
    subReason: `\${{ needs.${key}.outputs.handoff-reason || needs.key-credit.outputs.skip-${stage}-key == 'true' && 'credit-stop' || needs.${key}.outputs.credential-present == 'false' && 'no-key' || '' }}`,
    fallbackReason: `\${{ needs.${sub}.outputs.handoff-reason || 'no-key' }}`,
  };
};

const failOf = (s, legName) => (legName === "key" ? s.keyFail : s.legFail);

const legRan = (model, failAt) => model && failAt !== "before-run";
const ran = (model, failAt, outcome) => (legRan(model, failAt) ? { handoff: outcome.handoff, "handoff-reason": outcome.reason } : { handoff: "", "handoff-reason": "" });

const record = (failAt, { model, failed, ready, reason }) => ({
  model,
  failed,
  ...(ready !== undefined && legRan(model, failAt) && { "fallback-ready": ready }),
  ...(reason !== undefined && legRan(model, failAt) && { "fallback-reason": reason }),
});

const baseContext = (stage, s) => ({
  ...CHAINS[stage].context(s.head === "open"),
  "github.event.workflow_run.head_repository.full_name": "o/r",
  "github.repository": s.head === "other-repo" ? "x/y" : "o/r",
});

function oldChain(stage, s) {
  const o = OLD(stage);
  const [key, sub, fb] = [stage, `${stage}-subscription`, `${stage}-fallback`];
  const ctx = { ...baseContext(stage, s), [`needs.key-credit.outputs.skip-${stage}-key`]: { ok: "false", skip: "true", failed: "" }[s.gate] };
  const out = { started: [], legs: {} };
  if (runs(o.key, ctx)) {
    out.started.push(key);
    const checked = s.keyFail !== "before-credential";
    const present = checked ? String(s.key) : "";
    const model = checked && s.key && ctx[`needs.key-credit.outputs.skip-${stage}-key`] !== "true";
    const leg = ran(model, s.keyFail, s.keyOutcome);
    out.legs[key] = record(s.keyFail, { model, failed: false });
    Object.assign(ctx, { [`needs.${key}.outputs.handoff`]: leg.handoff, [`needs.${key}.outputs.handoff-reason`]: leg["handoff-reason"], [`needs.${key}.outputs.credential-present`]: present });
  }
  const checked = s.legFail !== "before-credential";
  if (runs(o.sub, ctx)) {
    out.started.push(sub);
    const failed = checked && !s.sub && !s.fallback;
    const present = checked && !failed ? String(s.sub) : "";
    const ready = checked && !failed ? String(s.fallback) : "";
    const model = present === "true";
    const leg = ran(model, s.legFail, s.subOutcome);
    out.legs[sub] = record(s.legFail, { model, failed, ready, reason: value(o.subReason, ctx) });
    Object.assign(ctx, { [`needs.${sub}.outputs.handoff`]: leg.handoff, [`needs.${sub}.outputs.handoff-reason`]: leg["handoff-reason"], [`needs.${sub}.outputs.credential-present`]: present, [`needs.${sub}.outputs.fallback-ready`]: ready });
  }
  if (runs(o.fallback, ctx)) {
    out.started.push(fb);
    const failed = checked && !s.fallback;
    const model = checked && !failed;
    out.legs[fb] = record(s.legFail, { model, failed, reason: value(o.fallbackReason, ctx) });
  }
  return out;
}

const prefixed = (prefix, map) => Object.fromEntries(Object.entries(map).map(([k, v]) => [`${prefix}.${k}`, v]));
const callerMap = (id, section) => {
  const match = new RegExp(`^ {4}${section}:\\n((?: {6}.*\\n?)+)`, "m").exec(wf.job(id));
  return Object.fromEntries([...(match?.[1] ?? "").matchAll(/^ {6}([\w-]+): (.*)$/gm)].map(([, k, v]) => [k, v]));
};
const LEGS = ["key", "subscription", "fallback"];

function callContext(id, stage, legName, ctx) {
  const inputs = callerMap(id, "with");
  assert.equal(inputs.phase, stage, `${id} phase`);
  assert.equal(inputs.leg, legName, `${id} leg`);
  assert.equal(inputs["job-id"], id, `${id} names its own transcript and artifact`);
  assert.deepEqual(callerMap(id, "secrets"), { credential: `\${{ secrets.${LEG_SECRET[legName]} }}` }, `${id} passes only its own leg's secret`);
  const input = (name) => (inputs[name] === undefined ? "" : value(inputs[name], ctx));
  return {
    "inputs.phase": stage,
    "inputs.leg": legName,
    "inputs.selected": input("selected"),
    "inputs.reason": input("reason"),
    "inputs.fallback-set": inputs["fallback-set"] === undefined ? "false" : input("fallback-set"),
    "secrets.credential": value(callerMap(id, "secrets").credential, ctx),
  };
}

function newLeg(id, stage, legName, ctx, failAt, outcome) {
  const legCtx = callContext(id, stage, legName, ctx);
  for (const other of LEGS) assert.equal(runs(legWf.step("leg", `credential-${other}`).if, legCtx), other === legName, `${id} runs only its own credential check`);
  const call = legWf.step("leg", `credential-${legName}`);
  assert.equal(call.inputs.leg, legName, `${id} credential leg`);
  let checked = {};
  let failed = false;
  let outputs = {};
  if (failAt !== "before-credential") {
    const input = (name) => (call.inputs[name] === undefined ? "" : value(call.inputs[name], legCtx));
    checked = S.leg({ leg: legName, role: input("role"), credentialSet: input("credential-set"), fallbackSet: input("fallback-set"), keyOff: input("key-off"), selected: input("selected"), reason: input("reason") }).outputs;
    const recorded = legWf.step("leg", "credential");
    const stepCtx = { ...legCtx, ...prefixed(`steps.credential-${legName}.outputs`, checked), [`steps.credential-${legName}.outcome`]: "success" };
    assert.ok(runs(recorded.if, stepCtx), `${id} records its credential`);
    outputs = { present: value(recorded.env.PRESENT, stepCtx), state: value(recorded.env.STATE, stepCtx), "fallback-ready": value(recorded.env.FALLBACK_READY, stepCtx), "fallback-reason": value(recorded.env.FALLBACK_REASON, stepCtx) };
    failed = runs(legWf.step("leg", "no-token").if, { ...legCtx, ...prefixed("steps.credential.outputs", outputs) });
    if (legName === "key") assert.equal(failed, false, `${id}, the key leg, never fails for a missing token`);
  }
  const model = outputs.present === "true";
  assert.ok(!(failed && model), `${id} fails only when its model does not run`);
  const leg = ran(model, failAt, outcome);
  const stepCtx = { ...legCtx, ...prefixed("steps.credential.outputs", outputs), ...prefixed("steps.run.outputs", leg) };
  const result = { outputs, model, failed, legCtx };
  const next = legWf.step("leg", "next");
  assert.match(next.text, /^ {8}continue-on-error: true$/m, `${id} next-leg call`);
  assert.equal(next.if, "${{ always() && inputs.leg != 'fallback' }}", `${id} hands on whatever failed after its credential`);
  if (legName !== "fallback") {
    assert.ok(runs(next.if, stepCtx), `${id} runs the next-leg pick`);
    const decided = S.next({ state: value(next.inputs.state, stepCtx), handoff: value(next.inputs.handoff, stepCtx), handoffReason: value(next.inputs["handoff-reason"], stepCtx) });
    const jobOutputs = legWf.outputs("leg");
    result.needs = Object.fromEntries(["next-leg", "next-reason"].map((name) => [`needs.${id}.outputs.${name}`, value(jobOutputs[name], { ...stepCtx, ...prefixed("steps.next.outputs", decided) })]));
  } else {
    assert.equal(runs(next.if, stepCtx), false, `${id}, the last leg, names no next leg`);
  }
  return result;
}

const recordReason = (r) => value(legWf.stepNamed("leg", "Record the leg").inputs["fallback-reason"], { ...r.legCtx, ...prefixed("steps.credential.outputs", r.outputs) });
const runReady = (r) => value(legWf.step("leg", "run").inputs["fallback-ready"], { ...r.legCtx, ...prefixed("steps.credential.outputs", r.outputs) });

function newChain(stage, s) {
  const [key, handoff, sub, fb] = [stage, `${stage}-handoff`, `${stage}-subscription`, `${stage}-fallback`];
  const gate = s.gate === "failed" ? {} : S.start({ skipKey: s.gate === "skip" });
  const gateOutputs = wf.outputs("check-key-credit");
  const ctx = {
    ...baseContext(stage, s),
    ...Object.fromEntries(["next-leg", "next-reason"].map((n) => [`needs.check-key-credit.outputs.${stage}-${n}`, value(gateOutputs[`${stage}-${n}`], prefixed(`steps.credit-${stage}.outputs`, gate))])),
    [`secrets.${KEY}`]: s.key ? "set" : "",
    [`secrets.${TOKEN}`]: s.sub ? "set" : "",
    [`secrets.${FALLBACK}`]: s.fallback ? "set" : "",
  };
  const out = { started: [], legs: {} };
  if (runs(wf.jobIf(key), ctx)) {
    out.started.push(key);
    const r = newLeg(key, stage, "key", ctx, failOf(s, "key"), s.keyOutcome);
    out.legs[key] = record(s.keyFail, r);
    Object.assign(ctx, r.needs);
  }
  const presence = runs(wf.jobIf(handoff), ctx);
  ctx[`needs.${handoff}.outputs.fallback-set`] = presence ? value(wf.step(handoff, "fallback").env.SET, ctx) : "";
  if (runs(wf.jobIf(sub), ctx)) {
    assert.ok(presence, `${handoff} checks the fallback token whenever ${sub} starts`);
    out.started.push(sub);
    const r = newLeg(sub, stage, "subscription", ctx, failOf(s, "subscription"), s.subOutcome);
    out.legs[sub] = record(s.legFail, { ...r, ready: runReady(r), reason: recordReason(r) });
    Object.assign(ctx, r.needs);
  }
  if (runs(wf.jobIf(fb), ctx)) {
    out.started.push(fb);
    const r = newLeg(fb, stage, "fallback", ctx, failOf(s, "fallback"), { handoff: "", reason: "" });
    out.legs[fb] = record(s.legFail, { ...r, reason: recordReason(r) });
  }
  return out;
}

const FAILS = ["before-credential", "before-run", "after-run"];

function* states() {
  for (const head of ["open", "closed", "other-repo"])
    for (const gate of ["ok", "skip", "failed"])
      for (const key of [true, false])
        for (const sub of [true, false])
          for (const fallback of [true, false])
            for (const keyFail of FAILS)
              for (const legFail of FAILS)
                for (const keyOutcome of launcherOutcomes(S.handoffReason, "api-key", false).slice(0, head === "open" ? undefined : 1))
                  for (const subOutcome of launcherOutcomes(S.handoffReason, "subscription", fallback).slice(0, head === "open" ? undefined : 1))
                    yield { head, gate, key, sub, fallback, keyFail, legFail, keyOutcome, subOutcome };
}

test("each leg job calls the leg workflow, and only the handoff jobs read the fallback token, as a presence check", () => {
  for (const stage of Object.keys(CHAINS)) {
    for (const id of [stage, `${stage}-subscription`, `${stage}-fallback`]) {
      assert.match(wf.job(id), new RegExp(`\\n {4}uses: ${LEG_USES.replace(/[./]/g, "\\$&")} `), id);
      assert.doesNotMatch(wf.job(id), /secrets: inherit|\n {4}(runs-on|steps):/, id);
    }
    const handoff = wf.job(`${stage}-handoff`);
    assert.match(handoff, /\n {4}permissions: \{\}\n/);
    assert.deepEqual([...handoff.matchAll(/secrets\.\w+[^\n]*/g)].map((m) => m[0]), [`secrets.${FALLBACK} != '' }}`]);
  }
  assert.doesNotMatch(LEG_TEXT, /secrets\.(?!credential\b)/, "the leg reads only the one secret its caller passes");
  assert.doesNotMatch(LEG_TEXT, /cancel-in-progress/, "a called workflow's concurrency group would carry the caller's name");
  for (const name of ["next-leg", "next-reason", "stop-class", "mode", "artifact-id", "sha256"]) {
    assert.match(LEG_TEXT, new RegExp(`\\n {6}${name}:\\n {8}value: \\$\\{\\{ jobs\\.leg\\.outputs\\.${name} \\}\\}\\n`), `the leg passes ${name} up to its caller`);
  }
});

for (const stage of Object.keys(CHAINS)) {
  test(`the ${stage} chain starts the same legs with the same credential decisions as before select-model-credential`, () => {
    let count = 0;
    const started = new Set();
    const failed = new Set();
    for (const s of states()) {
      count++;
      const before = oldChain(stage, s);
      const after = newChain(stage, s);
      assert.deepEqual(after, before, JSON.stringify(s));
      started.add(before.started.join(","));
      for (const [id, leg] of Object.entries(before.legs)) if (leg.failed) failed.add(id);
    }
    const legs = [stage, `${stage}-subscription`, `${stage}-fallback`];
    for (const shape of ["", legs[0], legs.slice(0, 2).join(","), legs.join(",")]) {
      assert.ok(started.has(shape), `reached ${shape || "no leg"}`);
    }
    assert.ok(failed.has(legs[1]), "an empty subscription and fallback token fails the subscription leg");
    assert.ok(count > 1000, `${count} states`);
  });
}

const one = { head: "open", key: true, sub: true, fallback: true, keyOutcome: { handoff: "", reason: "" }, subOutcome: { handoff: "", reason: "" } };

test("a step that fails after a handoff still starts the next leg, as the old job outputs did", () => {
  const s = { ...one, gate: "ok", keyFail: "after-run", legFail: "after-run", keyOutcome: { handoff: "true", reason: "credit-stop" }, subOutcome: { handoff: "true", reason: "limit-stop" } };
  for (const stage of Object.keys(CHAINS)) {
    assert.deepEqual(newChain(stage, s).started, [stage, `${stage}-subscription`, `${stage}-fallback`]);
    assert.deepEqual(newChain(stage, s), oldChain(stage, s));
  }
});

test("a key job that fails before its credential still hands a credit-gated chain to the subscription leg, for credit-stop", () => {
  const s = { ...one, gate: "skip", keyFail: "before-credential", legFail: "none", subOutcome: { handoff: "false", reason: "" } };
  for (const stage of Object.keys(CHAINS)) {
    const sub = `${stage}-subscription`;
    const after = newChain(stage, s);
    assert.deepEqual(after.started, [stage, sub]);
    assert.equal(after.legs[sub]["fallback-reason"], "credit-stop");
    assert.deepEqual(after, oldChain(stage, s));
  }
});
