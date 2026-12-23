// test-scope: .github/workflows/upstream-apply-changelog.yml .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-select.yml .github/workflows/_upstream-apply-changelog-leg.yml .github/workflows/_upstream-apply-changelog-scrub.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { keySwitch, launcherOutcomes, loadSelect, runs, selectPin, value } from "../lib/model-credential.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const TEXT = readFileSync(new URL("../../workflows/upstream-apply-changelog.yml", import.meta.url), "utf8");
const RELEASE_TEXT = readFileSync(new URL("../../workflows/on-claude-code-release.yml", import.meta.url), "utf8");
const SELECT_TEXT = readFileSync(new URL("../../workflows/_upstream-apply-changelog-select.yml", import.meta.url), "utf8");
const LEG_TEXT = readFileSync(new URL("../../workflows/_upstream-apply-changelog-leg.yml", import.meta.url), "utf8");
const SCRUB_TEXT = readFileSync(new URL("../../workflows/_upstream-apply-changelog-scrub.yml", import.meta.url), "utf8");
const wf = workflowText(TEXT);
const releaseWf = workflowText(RELEASE_TEXT);
const selectWf = workflowText(SELECT_TEXT);
const legWf = workflowText(LEG_TEXT);
const scrubWf = workflowText(SCRUB_TEXT);
const S = await loadSelect(selectPin(SELECT_TEXT));

const KEY = "ISSUE_LANE_CLAUDE_API_KEY";
const TOKEN = "ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN";
const FALLBACK = "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN";

const KEY_OFF = Object.fromEntries(["true", ""].map((set) => [set, keySwitch(legWf.step("apply-changelog", "key-switch"), set)]));

const CHAINS = [
  { caller: wf, gate: selectWf, legs: ["apply-changelog", "apply-changelog-subscription", "apply-changelog-fallback"], child: legWf, childJob: "apply-changelog", launcher: "run", record: true },
  { caller: releaseWf, gate: releaseWf, legs: ["verify-env-scrub", "verify-env-scrub-subscription", "verify-env-scrub-fallback"], child: scrubWf, childJob: "verify-env-scrub", launcher: "probe", record: false },
];

const OLD = ([key, sub]) => ({
  key: "needs.gate.outputs.proceed == 'true' && needs.gate.outputs.skip-key != 'true' && github.run_attempt == '1'",
  sub: `\${{ !cancelled() && needs.gate.outputs.proceed == 'true' && github.run_attempt == '1' && (needs.${key}.outputs.handoff == 'true' || needs.${key}.outputs.credential-present == 'false' || needs.gate.outputs.skip-key == 'true') }}`,
  fallback: `\${{ !cancelled() && needs.gate.outputs.proceed == 'true' && github.run_attempt == '1' && needs.${sub}.outputs.fallback-ready == 'true' && (needs.${sub}.outputs.handoff == 'true' || needs.${sub}.outputs.credential-present == 'false') }}`,
  subReason: `\${{ needs.${key}.outputs.handoff-reason || needs.${key}.outputs.credential-present == 'false' && 'no-key' || needs.gate.outputs.skip-key == 'true' && 'credit-stop' || '' }}`,
  fallbackReason: `\${{ needs.${sub}.outputs.handoff-reason || needs.${sub}.outputs.credential-present == 'false' && 'no-key' || '' }}`,
});

const legRan = (present, failAt) => present === "true" && failAt !== "before-run";
const ran = (present, failAt, outcome) =>
  present === "true" && failAt !== "before-run" ? { handoff: outcome.handoff, "handoff-reason": outcome.reason } : { handoff: "", "handoff-reason": "" };

function oldChain(chain, s) {
  const o = OLD(chain.legs);
  const ctx = { "github.run_attempt": "1", "needs.gate.outputs.proceed": s.proceed, "needs.gate.outputs.skip-key": { ok: "false", skip: "true", failed: "" }[s.gate] };
  const out = { started: [], legs: {} };
  const [key, sub, fb] = chain.legs;
  if (runs(o.key, ctx)) {
    out.started.push(key);
    const present = s.applies ? String(s.key) : "";
    const leg = ran(present, s.failAt, s.keyOutcome);
    out.legs[key] = { present };
    Object.assign(ctx, { [`needs.${key}.outputs.handoff`]: leg.handoff, [`needs.${key}.outputs.handoff-reason`]: leg["handoff-reason"], [`needs.${key}.outputs.credential-present`]: present });
  }
  if (runs(o.sub, ctx)) {
    out.started.push(sub);
    const present = s.applies ? String(s.sub) : "";
    const ready = s.applies ? String(s.fallback) : "";
    const leg = ran(present, s.failAt, s.subOutcome);
    out.legs[sub] = { present, "fallback-ready": ready, ...(chain.record && legRan(present, s.failAt) && { "fallback-reason": value(o.subReason, ctx) }) };
    Object.assign(ctx, { [`needs.${sub}.outputs.handoff`]: leg.handoff, [`needs.${sub}.outputs.handoff-reason`]: leg["handoff-reason"], [`needs.${sub}.outputs.credential-present`]: present, [`needs.${sub}.outputs.fallback-ready`]: ready });
  }
  if (runs(o.fallback, ctx)) {
    out.started.push(fb);
    const present = s.applies ? String(s.fallback) : "";
    out.legs[fb] = { present, ...(chain.record && legRan(present, s.failAt) && { "fallback-reason": value(o.fallbackReason, ctx) }) };
  }
  return out;
}

function callerSection(jobText, section) {
  const match = new RegExp(`^ {4}${section}:\\n((?: {6}[^\\n]*\\n?)+)`, "m").exec(jobText);
  if (!match) return {};
  const entries = [];
  for (const line of match[1].trimEnd().split("\n")) {
    if (!/^ {6}(?! )/.test(line)) continue;
    const parsed = /^ {6}([\w-]+): (.*)$/.exec(line);
    assert.ok(parsed, `expected flat key: value line in ${section}: ${line}`);
    entries.push([parsed[1], parsed[2]]);
  }
  return Object.fromEntries(entries);
}

function newLeg({ chain, callerId, legName, ctx, s, outcome }) {
  const callerJob = chain.caller.job(callerId);
  const passedWith = callerSection(callerJob, "with");
  const passedSecrets = callerSection(callerJob, "secrets");
  const childCtx = {
    ...ctx,
    "inputs.leg": passedWith.leg ?? "",
    "inputs.prev-reason": passedWith["prev-reason"] ? value(passedWith["prev-reason"], ctx) : "",
    "secrets.AGENT_CREDENTIAL": passedSecrets.AGENT_CREDENTIAL ? value(passedSecrets.AGENT_CREDENTIAL, ctx) : "",
    "secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN": passedSecrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN ? value(passedSecrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN, ctx) : "",
  };
  assert.equal(childCtx["inputs.leg"], legName, `${callerId} credential leg`);
  const call = chain.child.step(chain.childJob, "credential");
  let outputs = {};
  if (s.applies) {
    const input = (name) => (call.inputs[name] === undefined ? "" : value(call.inputs[name], childCtx));
    outputs = S.leg({ leg: input("leg"), role: input("role"), credentialSet: input("credential-set"), fallbackSet: input("fallback-set"), keyOff: input("key-off"), selected: input("selected"), reason: input("reason") }).outputs;
  }
  const leg = ran(outputs.present ?? "", s.failAt, outcome);
  const stepCtx = { ...childCtx, ...prefixed("steps.credential.outputs", outputs), ...prefixed(`steps.${chain.launcher}.outputs`, leg) };
  const result = { outputs };
  if (legName !== "fallback") {
    const next = chain.child.step(chain.childJob, "next");
    assert.equal(next.if, "${{ always() }}", `${callerId} hands on whatever failed after its credential`);
    const nextCtx = { ...stepCtx, "cancelled()": s.failAt === "timeout" };
    const decided = runs(next.if, nextCtx) ? S.next({ state: value(next.inputs.state, stepCtx), handoff: value(next.inputs.handoff, stepCtx), handoffReason: value(next.inputs["handoff-reason"], stepCtx) }) : {};
    const jobOutputs = chain.child.outputs(chain.childJob);
    result.needs = Object.fromEntries(["next-leg", "next-reason"].map((name) => [`needs.${callerId}.outputs.${name}`, value(jobOutputs[name], { ...stepCtx, ...prefixed("steps.next.outputs", decided) })]));
  }
  return result;
}
const prefixed = (prefix, map) => Object.fromEntries(Object.entries(map).map(([k, v]) => [`${prefix}.${k}`, v]));

function newChain(chain, s) {
  const gate = s.gate === "failed" ? {} : S.start({ skipKey: s.gate === "skip" });
  const gateOutputs = chain.gate.outputs("select-release");
  const ctx = {
    "github.run_attempt": "1",
    "needs.select-release.outputs.proceed": s.proceed,
    "needs.select-release.outputs.scrub": s.proceed,
    ...Object.fromEntries(["next-leg", "next-reason"].map((n) => [`needs.select-release.outputs.${n}`, value(gateOutputs[n], prefixed("steps.credit.outputs", gate))])),
    [`secrets.${KEY}`]: s.key ? "set" : "",
    [`secrets.${TOKEN}`]: s.sub ? "set" : "",
    [`secrets.${FALLBACK}`]: s.fallback ? "set" : "",
    "steps.key-switch.outputs.key-off": KEY_OFF[s.meteredEnabled ?? "true"],
  };
  const out = { started: [], legs: {} };
  const [key, sub, fb] = chain.legs;
  const record = (id, outputs, withReady, withReason) => ({
    present: outputs.present ?? "",
    ...(withReady && { "fallback-ready": outputs["fallback-ready"] ?? "" }),
    ...(withReason && chain.record && legRan(outputs.present, s.failAt) && { "fallback-reason": outputs["fallback-reason"] ?? "" }),
  });
  if (runs(chain.caller.jobIf(key), ctx)) {
    out.started.push(key);
    const r = newLeg({ chain, callerId: key, legName: "key", ctx, s, outcome: s.keyOutcome });
    out.legs[key] = record(key, r.outputs, false, false);
    Object.assign(ctx, r.needs);
  }
  if (runs(chain.caller.jobIf(sub), ctx)) {
    out.started.push(sub);
    const r = newLeg({ chain, callerId: sub, legName: "subscription", ctx, s, outcome: s.subOutcome });
    out.legs[sub] = record(sub, r.outputs, true, true);
    Object.assign(ctx, r.needs);
  }
  if (runs(chain.caller.jobIf(fb), ctx)) {
    out.started.push(fb);
    out.legs[fb] = record(fb, newLeg({ chain, callerId: fb, legName: "fallback", ctx, s, outcome: { handoff: "", reason: "" } }).outputs, false, true);
  }
  return out;
}

function* cartesian(axes, prefix = []) {
  if (axes.length === 0) {
    yield prefix;
    return;
  }
  const [head, ...rest] = axes;
  for (const item of head) {
    yield* cartesian(rest, [...prefix, item]);
  }
}

function* states() {
  const keyOutcomes = launcherOutcomes(S.handoffReason, "api-key", false);
  const axes = [["true", ""], ["ok", "skip", "failed"], [true, false], [true, false], [true, false], [true, false], ["none", "before-run", "after-run", "timeout"], keyOutcomes];
  for (const [proceed, gate, applies, key, sub, fallback, failAt, keyOutcome] of cartesian(axes)) {
    for (const subOutcome of launcherOutcomes(S.handoffReason, "subscription", fallback)) {
      yield { proceed, gate, applies, key, sub, fallback, failAt, keyOutcome, subOutcome };
    }
  }
}

for (const chain of CHAINS) {
  test(`${chain.legs[0]}'s chain starts the same legs with the same credential decisions as before select-model-credential`, () => {
    let count = 0;
    const started = new Set();
    for (const s of states()) {
      count++;
      const before = oldChain(chain, s);
      const after = newChain(chain, s);
      assert.deepEqual(after, before, JSON.stringify(s));
      started.add(before.started.join(","));
    }
    for (const shape of ["", chain.legs[0], chain.legs.slice(0, 2).join(","), chain.legs.join(","), chain.legs[1], chain.legs.slice(1).join(",")]) {
      assert.ok(started.has(shape), `reached ${shape || "no leg"}`);
    }
    assert.ok(count > 1000, `${count} states`);
  });
}

test("a step that fails after a handoff still starts the next leg, as the old job outputs did", () => {
  const s = { proceed: "true", gate: "ok", applies: true, key: true, sub: true, fallback: true, failAt: "after-run", keyOutcome: { handoff: "true", reason: "credit-stop" }, subOutcome: { handoff: "false", reason: "" } };
  for (const chain of CHAINS) assert.deepEqual(newChain(chain, s).started, chain.legs.slice(0, 2));
});

test("unset or non-true METERED_API_KEYS_ENABLED fails closed on the metered key leg", () => {
  const s = { proceed: "true", gate: "ok", applies: true, key: true, sub: true, fallback: true, failAt: "none", keyOutcome: { handoff: "false", reason: "" }, subOutcome: { handoff: "false", reason: "" }, meteredEnabled: "" };
  for (const chain of CHAINS) {
    const out = newChain(chain, s);
    assert.equal(out.legs[chain.legs[0]].present, "false", `${chain.legs[0]} fails closed when METERED_API_KEYS_ENABLED is unset`);
    assert.equal(out.started.includes(chain.legs[1]), true, `${chain.legs[1]} runs fallback subscription leg`);
  }
});

test("a job that hits its own timeout after a handoff still starts the next leg, as the old job outputs did", () => {
  const s = { proceed: "true", gate: "ok", applies: true, key: true, sub: true, fallback: true, failAt: "timeout", keyOutcome: { handoff: "true", reason: "credit-stop" }, subOutcome: { handoff: "false", reason: "" } };
  for (const chain of CHAINS) assert.deepEqual(newChain(chain, s).started, chain.legs.slice(0, 2));
});
