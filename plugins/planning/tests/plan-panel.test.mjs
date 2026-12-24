import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const source = readFileSync(join(here, "..", "workflows", "plan-panel.js"), "utf8");
const AsyncFunction = Object.getPrototypeOf(async () => {}).constructor;
const body = source.replace(/^export const meta\b/m, "const meta");

for (const banned of ["Date.now(", "Math.random(", "new Date()"]) {
  test(`script does not call ${banned}`, () => assert.ok(!source.includes(banned)));
}

const score = (draft, n) => ({
  draft,
  goal_fit: n,
  blast_radius: n,
  test_strategy: n,
  reversibility: n,
  rationale: "r",
});

function defaultReply(prompt, opts) {
  if (opts.label.startsWith("draft:"))
    return { plan: "plan from " + opts.label, key_ideas: ["idea " + opts.label] };
  if (opts.label.startsWith("judge:")) {
    const letters = [...prompt.matchAll(/<draft id="([A-Z])">/g)].map((m) => m[1]);
    return {
      scores: letters.map((l) => score(l, l === "B" ? 5 : 3)),
      dissent: "concern from " + opts.label,
    };
  }
  if (opts.label === "synthesize")
    return { plan: "final plan", grafted: [{ idea: "x", from: "A" }], dissent: ["open trade-off"] };
  throw new Error("unexpected label " + opts.label);
}

const replying = (prefix, value) => (p, o) =>
  o.label.startsWith(prefix) ? value : defaultReply(p, o);

async function run(args, { reply = defaultReply } = {}) {
  const calls = [];
  const logs = [];
  const agent = async (prompt, opts = {}) => {
    calls.push({ prompt, opts });
    return reply(prompt, opts);
  };
  const parallel = async (thunks) => Promise.all(thunks.map((t) => t().catch(() => null)));
  const pipeline = async () => {
    throw new Error("not used");
  };
  const fn = new AsyncFunction(
    "agent",
    "parallel",
    "pipeline",
    "phase",
    "log",
    "args",
    "budget",
    "workflow",
    body,
  );
  const result = await fn(
    agent,
    parallel,
    pipeline,
    () => {},
    (m) => logs.push(m),
    args,
    { total: null },
    null,
  );
  return { result, calls, logs };
}

const drafters = (c) => c.filter((x) => x.opts.label.startsWith("draft:"));
const judges = (c) => c.filter((x) => x.opts.label.startsWith("judge:"));
const fanout = (c) => [...drafters(c), ...judges(c)];
const synth = (c) => c.find((x) => x.opts.label === "synthesize");

const roles = (fanoutModel) =>
  Object.fromEntries(
    Object.entries({ worker: "medium", verifier: "high", orchestrator: "high" }).map(
      ([role, effort]) => [
        role,
        { single: { model: "inherit", effort }, fanout: { model: fanoutModel, effort } },
      ],
    ),
  );
const FRONTIER = roles("opus");
const NON_FRONTIER = roles("inherit");

test("missing task returns an error and dispatches nothing", async () => {
  const { result, calls } = await run({ context: "c" });
  assert.equal(result.error, "missing-task");
  assert.equal(calls.length, 0);
});

test("bare invocation (no args) dispatches nothing", async () => {
  const { result, calls } = await run(undefined);
  assert.equal(result.error, "missing-task");
  assert.equal(calls.length, 0);
});

test("frontier session: every drafter and judge gets opus; the synthesizer inherits", async () => {
  const { calls } = await run({ task: "t", roles: FRONTIER });
  assert.equal(drafters(calls).length, 4);
  assert.equal(judges(calls).length, 3);
  for (const c of fanout(calls)) assert.equal(c.opts.model, "opus", c.opts.label);
  assert.ok(!("model" in synth(calls).opts), "synthesizer carries no model option");
});

test("non-frontier session: fan-out agents omit model", async () => {
  const { calls } = await run({ task: "t", roles: NON_FRONTIER });
  for (const c of fanout(calls))
    assert.ok(!("model" in c.opts), c.opts.label + " carries no model option");
});

test("unknown session (no roles passed): fan-out agents get opus and the fallback is logged", async () => {
  const { calls, logs } = await run({ task: "t" });
  for (const c of fanout(calls)) assert.equal(c.opts.model, "opus", c.opts.label);
  assert.ok(!("model" in synth(calls).opts));
  assert.ok(logs.some((l) => l.includes("built-in fallbacks")));
});

test("every agent runs as the read-only planning:panel-worker", async () => {
  for (const roles of [FRONTIER, NON_FRONTIER, undefined]) {
    const { calls } = await run({ task: "t", roles });
    assert.equal(calls.length, 8);
    for (const c of calls) assert.equal(c.opts.agentType, "planning:panel-worker", c.opts.label);
  }
  const def = readFileSync(join(here, "..", "agents", "panel-worker.md"), "utf8");
  assert.match(def, /^name: panel-worker$/m);
  assert.match(def, /^tools: "Read, Grep, Glob"$/m);
});

test("effort is explicit everywhere: drafters, judges and synthesis medium by default", async () => {
  const { calls } = await run({ task: "t" });
  for (const c of drafters(calls)) assert.equal(c.opts.effort, "medium");
  for (const c of judges(calls)) assert.equal(c.opts.effort, "medium");
  assert.equal(synth(calls).opts.effort, "medium");
});

test("a malformed role variant falls back and is logged", async () => {
  const { calls, logs } = await run({
    task: "t",
    roles: { verifier: { fanout: { model: "claude-opus-5-5", effort: "high" } } },
  });
  for (const c of judges(calls)) assert.equal(c.opts.model, "opus");
  assert.ok(logs.some((l) => l.includes("roles.verifier.fanout")));
});

test("the judges pick the winner and the result carries scores, grafts and dissent", async () => {
  const { result, calls } = await run({ task: "add caching", context: "ctx" });
  assert.deepEqual(result.winner, { id: "B", angle: "risk-first" });
  assert.equal(result.plan, "final plan");
  assert.equal(result.synthesized, true);
  assert.equal(result.scores.find((s) => s.draft === "B").total, 20);
  assert.equal(result.scores.find((s) => s.draft === "A").judges, 3);
  assert.deepEqual(result.grafted, [{ idea: "x", from: "A" }]);
  assert.ok(result.dissent.includes("open trade-off"));
  assert.ok(result.dissent.includes("concern from judge:1"));
  for (const c of calls) assert.ok(c.prompt.includes("add caching") && c.prompt.includes("ctx"));
  assert.ok(synth(calls).prompt.includes('<winning_draft id="B">'));
});

test("null drafts are filtered and named", async () => {
  const { result, calls } = await run(
    { task: "t" },
    {
      reply: replying("draft:reuse-first", null),
    },
  );
  assert.deepEqual(result.nulls.drafts, ["reuse-first"]);
  assert.deepEqual(
    result.drafts.map((d) => d.angle),
    ["mvp-first", "risk-first", "testability-first"],
  );
  assert.ok(!judges(calls)[0].prompt.includes('<draft id="D">'));
});

test("every draft null returns an error and runs no judge", async () => {
  const { result, calls } = await run({ task: "t" }, { reply: replying("draft:", null) });
  assert.equal(result.error, "no-drafts");
  assert.equal(judges(calls).length, 0);
  assert.equal(synth(calls), undefined);
});

test("every judge null returns an error carrying the drafts", async () => {
  const { result, calls } = await run({ task: "t" }, { reply: replying("judge:", null) });
  assert.equal(result.error, "no-judges");
  assert.equal(result.drafts.length, 4);
  assert.equal(synth(calls), undefined);
});

test("a judge that skips or repeats a draft is not counted", async () => {
  const { result } = await run(
    { task: "t" },
    {
      reply: (p, o) => {
        if (o.label === "judge:1") return { scores: [score("A", 5)], dissent: "" };
        if (o.label === "judge:2")
          return {
            scores: [score("A", 5), score("A", 5), score("B", 1), score("C", 1), score("D", 1)],
            dissent: "",
          };
        return defaultReply(p, o);
      },
    },
  );
  assert.deepEqual(result.nulls.judges, ["judge:1", "judge:2"]);
  assert.equal(result.winner.id, "B");
  assert.equal(result.scores.find((s) => s.draft === "A").judges, 1);
});

test("empty score sheets from every judge return no-judges", async () => {
  const { result } = await run(
    { task: "t" },
    {
      reply: replying("judge:", { scores: [], dissent: "" }),
    },
  );
  assert.equal(result.error, "no-judges");
  assert.deepEqual(result.drafts[0].key_ideas, ["idea draft:mvp-first"]);
});

test("the result carries every draft in full", async () => {
  const { result } = await run({ task: "t" });
  assert.equal(result.drafts.length, 4);
  assert.equal(result.drafts[2].plan, "plan from draft:reuse-first");
  assert.deepEqual(result.drafts[2].key_ideas, ["idea draft:reuse-first"]);
});

test("the concurrency cap holds", async () => {
  let live = 0;
  let peak = 0;
  const { calls } = await run(
    { task: "t", angles: ["a", "b", "c", "d", "e"], judges: 4, maxConcurrent: 2 },
    {
      reply: async (p, o) => {
        live++;
        peak = Math.max(peak, live);
        await new Promise((r) => setImmediate(r));
        live--;
        return defaultReply(p, o);
      },
    },
  );
  assert.equal(drafters(calls).length, 5);
  assert.equal(judges(calls).length, 4);
  assert.ok(peak <= 2, `peak concurrency ${peak}`);
});

test("custom angles replace the defaults; one angle falls back to the defaults", async () => {
  const custom = await run({
    task: "t",
    angles: [{ name: "perf-first", focus: "latency" }, "security-first"],
  });
  assert.deepEqual(
    drafters(custom.calls).map((c) => c.opts.label),
    ["draft:perf-first", "draft:security-first"],
  );
  const one = await run({ task: "t", angles: ["solo"] });
  assert.equal(drafters(one.calls).length, 4);
});

test("a thrown dispatch is retried once", async () => {
  let thrown = 0;
  const { result } = await run(
    { task: "t" },
    {
      reply: (p, o) => {
        if (o.label === "draft:mvp-first" && thrown === 0) {
          thrown++;
          throw new Error("transient");
        }
        return defaultReply(p, o);
      },
    },
  );
  assert.equal(thrown, 1);
  assert.deepEqual(result.nulls.drafts, []);
});

test("a null synthesis returns the winning draft unsynthesized", async () => {
  const { result } = await run({ task: "t" }, { reply: replying("synthesize", null) });
  assert.equal(result.synthesized, false);
  assert.equal(result.plan, "plan from draft:risk-first");
});

test("string args are parsed as JSON", async () => {
  const { result } = await run(JSON.stringify({ task: "from a string" }));
  assert.equal(result.task, "from a string");
});

test("judges that agree are not split; judges that pick differently are", async () => {
  const agree = await run({ task: "t" });
  assert.deepEqual(agree.result.judge_winners, ["B", "B", "B"]);
  assert.equal(agree.result.judges_split, false);
  const split = await run(
    { task: "t" },
    {
      reply: replying("judge:2", {
        scores: ["A", "B", "C", "D"].map((l) => score(l, l === "C" ? 5 : 2)),
        dissent: "",
      }),
    },
  );
  assert.deepEqual(split.result.judge_winners, ["B", "C", "B"]);
  assert.equal(split.result.judges_split, true);
});

test("left_behind passes through from the synthesis", async () => {
  const lb = [{ idea: "y", from: "C", reason: "contradicts the winner" }];
  const { result, calls } = await run(
    { task: "t" },
    {
      reply: replying("synthesize", { plan: "p", grafted: [], left_behind: lb, dissent: [] }),
    },
  );
  assert.deepEqual(result.left_behind, lb);
  assert.ok(synth(calls).opts.schema.required.includes("left_behind"));
});

test("a caller rubric replaces the default in the judge prompt, schema and totals", async () => {
  const rubric = [
    { name: "security", text: "no new attack surface" },
    { name: "cost", text: "cheap to run" },
  ];
  const { result, calls } = await run(
    { task: "t", rubric },
    {
      reply: replying("judge:", {
        scores: ["A", "B", "C", "D"].map((l) => ({
          draft: l,
          security: l === "A" ? 5 : 1,
          cost: 4,
          rationale: "r",
        })),
        dissent: "",
      }),
    },
  );
  const j = judges(calls)[0];
  assert.ok(
    j.prompt.includes("security (no new attack surface)") && !j.prompt.includes("goal_fit"),
  );
  assert.deepEqual(j.opts.schema.properties.scores.items.required, [
    "draft",
    "security",
    "cost",
    "rationale",
  ]);
  assert.equal(result.winner.id, "A");
  assert.equal(result.scores.find((s) => s.draft === "A").total, 9);
  assert.deepEqual(result.rubric, rubric);
  assert.ok(synth(calls).prompt.includes("security (no new attack surface), cost (cheap to run)"));
});

test("an invalid rubric falls back to the default and is logged", async () => {
  for (const bad of [
    { name: "Bad Name", text: "x" },
    { name: null, text: "x" },
  ]) {
    const { result, logs } = await run({ task: "t", rubric: [bad, { name: "ok", text: "y" }] });
    assert.deepEqual(
      result.rubric.map((c) => c.name),
      ["goal_fit", "blast_radius", "test_strategy", "reversibility"],
    );
    assert.ok(logs.some((l) => l.includes("args.rubric")));
  }
});

test("a criterion named like a score field is refused, so it cannot corrupt the totals", async () => {
  const rubric = [
    { name: "judges", text: "x" },
    { name: "quality", text: "y" },
  ];
  const { result, logs } = await run(
    { task: "t", rubric },
    {
      reply: replying("judge:", {
        scores: ["A", "B", "C", "D"].map((l) => ({
          draft: l,
          judges: l === "A" ? 5 : 1,
          quality: l === "B" ? 4 : 1,
          rationale: "r",
        })),
        dissent: "",
      }),
    },
  );
  assert.ok(logs.some((l) => l.includes("args.rubric")));
  assert.deepEqual(
    result.rubric.map((c) => c.name),
    ["goal_fit", "blast_radius", "test_strategy", "reversibility"],
  );
  assert.ok(result.scores.every((s) => s.judges === 3));
});
