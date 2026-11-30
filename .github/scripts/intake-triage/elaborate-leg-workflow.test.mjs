import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { launcherOutcomes, loadSelect, runs, selectPin, value } from "../lib/model-credential.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const TEXT = readFileSync(new URL("../../workflows/intake-triage.yml", import.meta.url), "utf8");
const LEG_TEXT = readFileSync(new URL("../../workflows/intake-triage-elaborate-leg.yml", import.meta.url), "utf8");
const wf = workflowText(TEXT);
const legWf = workflowText(LEG_TEXT);
const S = await loadSelect(selectPin(TEXT, LEG_TEXT));
const LEG_USES = "./.github/workflows/intake-triage-elaborate-leg.yml";

const KEY = "INTAKE_CLAUDE_API_KEY";
const TOKEN = "INTAKE_CLAUDE_CODE_OAUTH_TOKEN";
const FALLBACK = "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN";
const LEG_SECRET = { key: KEY, subscription: TOKEN, fallback: FALLBACK };
const GATE = "elaborate-key-credit";
const HANDOFF = "elaborate-issue-handoff";
const LEGS = ["elaborate-issue", "elaborate-issue-subscription", "elaborate-issue-fallback"];
const LEG_NAMES = ["key", "subscription", "fallback"];

const PICKED = "!cancelled() && needs.elaborate-select.outputs.elaborate == 'true' && needs.elaborate-select.outputs.mode != 'size-decline'";
const OLD = {
  gate: `\${{ ${PICKED} }}`,
  key: `\${{ ${PICKED} && needs.elaborate-key-credit.outputs.skip-key != 'true' }}`,
  sub: `\${{ ${PICKED} && (needs.elaborate-issue.outputs.handoff == 'true' || needs.elaborate-issue.outputs.credential-present == 'false' || needs.elaborate-key-credit.outputs.skip-key == 'true') }}`,
  fallback: `\${{ ${PICKED} && needs.elaborate-issue-subscription.outputs.fallback-ready == 'true' && (needs.elaborate-issue-subscription.outputs.handoff == 'true' || needs.elaborate-issue-subscription.outputs.credential-present == 'false') }}`,
  skipRecord: "steps.credit.outputs.skip-key == 'true'",
  subReason: "${{ needs.elaborate-issue.outputs.handoff-reason || needs.elaborate-issue.outputs.credential-present == 'false' && 'no-key' || needs.elaborate-key-credit.outputs.skip-key == 'true' && 'credit-stop' || '' }}",
  fallbackReason: "${{ needs.elaborate-issue-subscription.outputs.handoff-reason || needs.elaborate-issue-subscription.outputs.credential-present == 'false' && 'no-key' || '' }}",
};

const skipRecordIf = () => {
  const found = wf.job(GATE).split(/\n(?= {6}- name: )/).filter((s) => /^ {6}- name: Report the skipped key leg$/m.test(s));
  assert.equal(found.length, 1, "the skipped key leg's record");
  return /^ {8}if: (.*)$/m.exec(found[0])[1];
};

const legRan = (present, failAt) => present === "true" && failAt !== "before-run";
const ran = (present, failAt, outcome) => (legRan(present, failAt) ? { handoff: outcome.handoff, "handoff-reason": outcome.reason } : { handoff: "", "handoff-reason": "" });
const prefixed = (prefix, map) => Object.fromEntries(Object.entries(map).map(([k, v]) => [`${prefix}.${k}`, v]));
const picked = (s) => ({ "needs.elaborate-select.outputs.elaborate": s.elaborate, "needs.elaborate-select.outputs.mode": s.mode });

function oldChain(s) {
  const ctx = picked(s);
  const out = { started: [], legs: {} };
  const [key, sub, fb] = LEGS;
  if (runs(OLD.gate, ctx)) {
    out.started.push(GATE);
    const skip = { ok: "false", skip: "true", failed: "" }[s.gate];
    out.skipRecord = runs(OLD.skipRecord, { "steps.credit.outputs.skip-key": skip });
    ctx["needs.elaborate-key-credit.outputs.skip-key"] = skip;
  }
  if (runs(OLD.key, ctx)) {
    out.started.push(key);
    const present = s.reached ? String(s.key) : "";
    const leg = ran(present, s.failAt, s.keyOutcome);
    out.legs[key] = { present };
    Object.assign(ctx, { [`needs.${key}.outputs.handoff`]: leg.handoff, [`needs.${key}.outputs.handoff-reason`]: leg["handoff-reason"], [`needs.${key}.outputs.credential-present`]: present });
  }
  if (runs(OLD.sub, ctx)) {
    out.started.push(sub);
    const present = s.reached ? String(s.sub) : "";
    const ready = s.reached ? String(s.fallback) : "";
    const leg = ran(present, s.failAt, s.subOutcome);
    out.legs[sub] = { present, "fallback-ready": ready, ...(legRan(present, s.failAt) && { "fallback-reason": value(OLD.subReason, ctx) }) };
    Object.assign(ctx, { [`needs.${sub}.outputs.handoff`]: leg.handoff, [`needs.${sub}.outputs.handoff-reason`]: leg["handoff-reason"], [`needs.${sub}.outputs.credential-present`]: present, [`needs.${sub}.outputs.fallback-ready`]: ready });
  }
  if (runs(OLD.fallback, ctx)) {
    out.started.push(fb);
    const present = s.reached ? String(s.fallback) : "";
    out.legs[fb] = { present, ...(legRan(present, s.failAt) && { "fallback-reason": value(OLD.fallbackReason, ctx) }) };
  }
  return out;
}

const callerMap = (id, section) => {
  const match = new RegExp(`^ {4}${section}:\\n((?: {6}.*\\n?)+)`, "m").exec(wf.job(id));
  return Object.fromEntries([...(match?.[1] ?? "").matchAll(/^ {6}([\w-]+): (.*)$/gm)].map(([, k, v]) => [k, v]));
};

function callContext(id, legName, ctx) {
  const inputs = callerMap(id, "with");
  assert.equal(inputs.leg, legName, `${id} leg`);
  assert.equal(inputs["job-id"], id, `${id} names its own transcript`);
  assert.deepEqual(callerMap(id, "secrets"), { credential: `\${{ secrets.${LEG_SECRET[legName]} }}` }, `${id} passes only its own leg's secret`);
  const input = (name) => (inputs[name] === undefined ? "" : value(inputs[name], ctx));
  return {
    "inputs.leg": legName,
    "inputs.marker": input("marker"),
    "inputs.reason": input("reason"),
    "inputs.fallback-set": inputs["fallback-set"] === undefined ? "false" : input("fallback-set"),
    "secrets.credential": value(callerMap(id, "secrets").credential, ctx),
    "steps.models.outcome": "success",
  };
}

function newLeg(id, legName, ctx, s, outcome) {
  const legCtx = callContext(id, legName, ctx);
  for (const other of LEG_NAMES) assert.equal(runs(legWf.step("leg", `credential-${other}`).if, legCtx), other === legName, `${id} runs only its own credential check`);
  const call = legWf.step("leg", `credential-${legName}`);
  assert.equal(call.inputs.leg, legName, `${id} credential leg`);
  let outputs = {};
  if (s.reached) {
    const input = (name) => (call.inputs[name] === undefined ? "" : value(call.inputs[name], legCtx));
    const checked = S.leg({ leg: legName, role: input("role"), credentialSet: input("credential-set"), fallbackSet: input("fallback-set"), keyOff: input("key-off"), selected: input("selected"), reason: input("reason") }).outputs;
    const recorded = legWf.step("leg", "credential");
    const stepCtx = { ...legCtx, ...prefixed(`steps.credential-${legName}.outputs`, checked), [`steps.credential-${legName}.outcome`]: "success" };
    assert.ok(runs(recorded.if, stepCtx), `${id} records its credential`);
    outputs = { present: value(recorded.env.PRESENT, stepCtx), state: value(recorded.env.STATE, stepCtx), "fallback-ready": value(recorded.env.FALLBACK_READY, stepCtx), "fallback-reason": value(recorded.env.FALLBACK_REASON, stepCtx) };
  }
  const leg = ran(outputs.present ?? "", s.failAt, outcome);
  const stepCtx = { ...legCtx, ...prefixed("steps.credential.outputs", outputs), ...prefixed("steps.run.outputs", leg) };
  const result = { outputs, legCtx };
  const next = legWf.step("leg", "next");
  assert.match(next.text, /^ {8}continue-on-error: true$/m, `${id}'s next-leg call never fails the job`);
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

function newChain(s) {
  const ctx = {
    ...picked(s),
    [`secrets.${KEY}`]: s.key ? "set" : "",
    [`secrets.${TOKEN}`]: s.sub ? "set" : "",
    [`secrets.${FALLBACK}`]: s.fallback ? "set" : "",
  };
  const out = { started: [], legs: {} };
  const [key, sub, fb] = LEGS;
  if (runs(wf.jobIf(GATE), ctx)) {
    out.started.push(GATE);
    const gate = s.gate === "failed" ? {} : S.start({ skipKey: s.gate === "skip" });
    const credit = prefixed("steps.credit.outputs", gate);
    out.skipRecord = runs(skipRecordIf(), credit);
    const gateOutputs = wf.outputs(GATE);
    Object.assign(ctx, Object.fromEntries(["next-leg", "next-reason"].map((n) => [`needs.${GATE}.outputs.${n}`, value(gateOutputs[n], credit)])));
  }
  if (runs(wf.jobIf(key), ctx)) {
    out.started.push(key);
    const r = newLeg(key, "key", ctx, s, s.keyOutcome);
    out.legs[key] = { present: r.outputs.present ?? "" };
    Object.assign(ctx, r.needs);
  }
  const presence = runs(wf.jobIf(HANDOFF), ctx);
  ctx[`needs.${HANDOFF}.outputs.fallback-set`] = presence ? value(wf.step(HANDOFF, "fallback").env.SET, ctx) : "";
  if (runs(wf.jobIf(sub), ctx)) {
    assert.ok(presence, `${HANDOFF} checks the fallback token whenever ${sub} starts`);
    out.started.push(sub);
    const r = newLeg(sub, "subscription", ctx, s, s.subOutcome);
    out.legs[sub] = { present: r.outputs.present ?? "", "fallback-ready": s.reached ? runReady(r) : "", ...(legRan(r.outputs.present, s.failAt) && { "fallback-reason": recordReason(r) }) };
    Object.assign(ctx, r.needs);
  }
  if (runs(wf.jobIf(fb), ctx)) {
    out.started.push(fb);
    const r = newLeg(fb, "fallback", ctx, s, { handoff: "", reason: "" });
    out.legs[fb] = { present: r.outputs.present ?? "", ...(legRan(r.outputs.present, s.failAt) && { "fallback-reason": recordReason(r) }) };
  }
  return out;
}

function* states() {
  for (const elaborate of ["true", ""])
    for (const mode of ["elaborate", "size-decline"])
      for (const gate of ["ok", "skip", "failed"])
        for (const reached of [true, false])
          for (const key of [true, false])
            for (const sub of [true, false])
              for (const fallback of [true, false])
                for (const failAt of ["none", "before-run", "after-run"])
                  for (const keyOutcome of launcherOutcomes(S.handoffReason, "api-key", false))
                    for (const subOutcome of launcherOutcomes(S.handoffReason, "subscription", fallback))
                      yield { elaborate, mode, gate, reached, key, sub, fallback, failAt, keyOutcome, subOutcome };
}

test("each elaborate leg job calls the leg workflow, and only the handoff job reads the fallback token, as a presence check", () => {
  for (const id of LEGS) {
    assert.match(wf.job(id), new RegExp(`\\n {4}uses: ${LEG_USES.replace(/[./]/g, "\\$&")} `), id);
    assert.doesNotMatch(wf.job(id), /secrets: inherit|\n {4}(runs-on|steps):/, id);
  }
  const handoff = wf.job(HANDOFF);
  assert.match(handoff, /\n {4}permissions: \{\}\n/);
  assert.deepEqual([...handoff.matchAll(/secrets\.\w+[^\n]*/g)].map((m) => m[0]), [`secrets.${FALLBACK} != '' }}`]);
  assert.equal(wf.jobIf(HANDOFF), wf.jobIf(LEGS[1]), "the handoff job runs exactly when the subscription call does");
  assert.doesNotMatch(LEG_TEXT, /secrets\.(?!credential\b)/, "the leg reads only the one secret its caller passes");
  assert.doesNotMatch(LEG_TEXT, /cancel-in-progress/, "a called workflow's concurrency group would carry the caller's name");
  for (const name of ["next-leg", "next-reason", "elaborated"]) {
    assert.match(LEG_TEXT, new RegExp(`\\n {6}${name}:\\n {8}value: \\$\\{\\{ jobs\\.leg\\.outputs\\.${name} \\}\\}\\n`), `the leg passes ${name} up to its caller`);
  }
});

test("the elaborate chain starts the same legs with the same credential decisions as before select-model-credential", () => {
  let count = 0;
  const started = new Set();
  for (const s of states()) {
    count++;
    const before = oldChain(s);
    const after = newChain(s);
    assert.deepEqual(after, before, JSON.stringify(s));
    started.add(before.started.filter((id) => id !== GATE).join(","));
  }
  for (const shape of ["", LEGS[0], LEGS.slice(0, 2).join(","), LEGS.join(","), LEGS[1], LEGS.slice(1).join(",")]) {
    assert.ok(started.has(shape), `reached ${shape || "no leg"}`);
  }
  assert.ok(count > 1000, `${count} states`);
});

test("a step that fails after a handoff still starts the next leg, as the old job outputs did", () => {
  const s = { elaborate: "true", mode: "elaborate", gate: "ok", reached: true, key: true, sub: true, fallback: true, failAt: "after-run", keyOutcome: { handoff: "true", reason: "credit-stop" }, subOutcome: { handoff: "true", reason: "limit-stop" } };
  assert.deepEqual(newChain(s).started, [GATE, ...LEGS]);
  assert.deepEqual(newChain(s), oldChain(s));
});

test("each leg fails without an elaboration exactly when its inline job did", () => {
  const fail = legWf.stepNamed("leg", "Fail without an elaboration").if;
  const inline = {
    key: (c) => c["steps.prompt.outcome"] !== "skipped" && c["steps.upload.outcome"] !== "success" && c["steps.run.outputs.handoff"] !== "true",
    subscription: (c) => c["steps.context.outcome"] === "success" && c["steps.upload.outcome"] !== "success" && c["steps.run.outputs.handoff"] !== "true" && c["steps.credential.outputs.present"] !== "false",
    fallback: (c) => c["steps.context.outcome"] === "success" && c["steps.upload.outcome"] !== "success",
  };
  let count = 0;
  for (const leg of LEG_NAMES)
    for (const context of ["success", "skipped"])
      for (const present of ["true", "false"])
        for (const upload of ["success", "skipped"])
          for (const handoff of ["true", ""]) {
            if (leg === "fallback" && handoff === "true") continue;
            const prompt = context === "success" && present === "true" ? "success" : "skipped";
            const c = { "inputs.leg": leg, "steps.context.outcome": context, "steps.prompt.outcome": prompt, "steps.credential.outputs.present": present, "steps.upload.outcome": upload, "steps.run.outputs.handoff": handoff };
            assert.equal(runs(fail, c), inline[leg](c), JSON.stringify(c));
            count++;
          }
  assert.ok(count >= 40, `${count} states`);
});
