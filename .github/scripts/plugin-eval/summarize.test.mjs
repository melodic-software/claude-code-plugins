// test-scope: plugins/skill-quality/scripts/measure-invocation.sh plugins/skill-quality/scripts/skill-frontmatter.sh .github/scripts/plugin-eval/fixtures/traces/* .github/scripts/plugin-eval/run-plugin-eval.sh plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/win-test.py plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl
// test-scope: plugins/evals/skills/plugin-eval/scripts/bash_paths.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/model_id.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { repoPath } from "../lib/github-repo-root.mjs";

import { LOAD_COMMAND_FAILED, loadFailed, summarize, verdicts } from "./summarize.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const fixture = (name) => join(HERE, "fixtures", name);
const run = (...args) => spawnSync(process.execPath, [join(HERE, "summarize.mjs"), ...args], { encoding: "utf8" });

test("a scored case prints its with, without and delta and PASS", () => {
  const out = run(fixture("scored.json"));
  assert.equal(out.status, 0, out.stderr);
  assert.match(out.stdout, /\| writes-a-test \| 1\.00 \| 0\.50 \| \+0\.50 \| PASS: score 1\.00 against threshold 0\.80 \|/);
  assert.doesNotMatch(out.stdout, /NOT COMPARABLE/);
  assert.match(out.stdout, /Result: PASS$/m);
});

for (const [name, reason] of [
  ["partial.json", /partial: cost_ceiling/],
  ["skipped-paid-graders.json", /without-arm run 2 skipped its paid graders/],
  ["errored.json", /with-arm run 1 errored: timeout/],
]) {
  test(`${name} prints NOT COMPARABLE and no score`, () => {
    const out = run(fixture(name));
    assert.equal(out.status, 1, out.stderr);
    const row = out.stdout.split("\n").find((line) => line.startsWith("| writes-a-test |"));
    assert.match(row, /\| – \| – \| – \| NOT COMPARABLE: /);
    assert.match(row, reason);
    assert.match(out.stdout, /Result: NOT COMPARABLE$/m);
  });
}

test("the summary names the model and the judge from the result", () => {
  const work = mkdtempSync(join(tmpdir(), "summarize-models-"));
  try {
    const result = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
    Object.assign(result.suite, { modelOverride: "claude-sonnet-5-6", judgeModel: "claude-opus-5-6" });
    writeFileSync(join(work, "results.json"), JSON.stringify(result));
    assert.match(run(join(work, "results.json")).stdout, /Claude Code 2\.1\.310, model claude-sonnet-5-6, judge claude-opus-5-6, /);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
  assert.match(run(fixture("scored.json")).stdout, /model unknown, judge unknown, /);
});

test("the health line reads whether the skill loaded and how many with-arm runs fired it", () => {
  const out = run(fixture("scored.json"));
  assert.match(out.stdout, /- writes-a-test: skill loaded: yes; fired in 1 of 2 runs with a kept trace \(2 runs\)/);
});

test("a prompt that slash-invokes a loaded plugin skill counts as fired with no Skill call", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  doc.cases[0].promptMarkdown = "/testing:write add a test for add()";
  doc.cases[0].arms.with = [doc.cases[0].arms.with[1]];
  const text = (plugin) => spawnSync(process.execPath, ["--input-type=module", "-e", `
    import { summarize } from ${JSON.stringify(join(HERE, "summarize.mjs"))};
    console.log(summarize(${JSON.stringify(doc)}, { plugin: ${JSON.stringify(plugin)}, base: ${JSON.stringify(join(HERE, "fixtures"))} }).text);
  `], { encoding: "utf8" }).stdout;
  assert.match(text("testing"), /- writes-a-test: skill loaded: yes; fired in 1 of 1 runs with a kept trace \(1 runs; the prompt slash-invokes testing:write\)/);
  assert.match(text("other"), /- writes-a-test: skill loaded: no; fired in 0 of 1 runs with a kept trace \(1 runs\)$/m);
});

test("a run that dispatches one of the plugin's agents counts as fired", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  doc.cases[0].arms.with = [{ ...doc.cases[0].arms.with[1], tracePath: "traces/with-agent.jsonl" }];
  const out = spawnSync(process.execPath, ["--input-type=module", "-e", `
    import { summarize } from ${JSON.stringify(join(HERE, "summarize.mjs"))};
    console.log(summarize(${JSON.stringify(doc)}, { plugin: "testing", base: ${JSON.stringify(join(HERE, "fixtures"))} }).text);
  `], { encoding: "utf8" });
  assert.match(out.stdout, /- writes-a-test: skill loaded: yes; fired in 1 of 1 runs with a kept trace \(1 runs\)$/m);
});

test("with no kept trace the health line says so rather than reporting zero", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  for (const r of doc.cases[0].arms.with) r.tracePath = "traces/deleted-by-the-runner.jsonl";
  const out = spawnSync(process.execPath, ["--input-type=module", "-e", `
    import { summarize } from ${JSON.stringify(join(HERE, "summarize.mjs"))};
    console.log(summarize(${JSON.stringify(doc)}, { base: ${JSON.stringify(join(HERE, "fixtures"))} }).text);
  `], { encoding: "utf8" });
  assert.match(out.stdout, /skill loaded: unknown \(no kept trace lists skills\); no kept trace of 2 runs/);
});

const INIT = { type: "system", subtype: "init", skills: ["testing:write"] };
const CALL = { type: "assistant", message: { content: [{ type: "tool_use", id: "t1", name: "Skill", input: { skill: "testing:write" } }] } };
const READ = { type: "assistant", message: { content: [{ type: "tool_use", id: "t1", name: "Read", input: {} }] } };
const answer = (content) => ({ type: "user", message: { content: [{ type: "tool_result", tool_use_id: "t1", content }] } });
const REFUSED = 'Shell command permission check failed for pattern "!`date -u`": Permission to use Bash has been denied.';
const FAILED = 'Shell command failed for pattern "!`date -u`": [stderr]';
const EVAL_SCRIPTS = repoPath("plugins/evals/skills/plugin-eval/scripts");
const RECORDED = readFileSync(join(EVAL_SCRIPTS, "fixtures/run-validity/traces/IF6xuu.jsonl"), "utf8").split("\n").filter(Boolean).map((line) => JSON.parse(line));
/** Runs `body` under python3 with `module` loaded from the evals plugin's script and `data` from stdin. */
const python = (script, body, data) => {
  const load = `
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("script", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
data = json.load(sys.stdin)
`;
  const out = spawnSync("python3", ["-I", "-c", load + body, join(EVAL_SCRIPTS, script)], { input: JSON.stringify(data), encoding: "utf8" });
  assert.equal(out.status, 0, out.stderr);
  return JSON.parse(out.stdout);
};
const LOADS = [
  ["a recorded run whose Skill call was refused", true, 3, RECORDED],
  ["a refused command in a Skill call's result", true, 3, [INIT, CALL, answer(`<tool_use_error>${REFUSED}</tool_use_error>`)]],
  ["a failed command in a Skill call's block result", true, 3, [INIT, CALL, answer([{ type: "text", text: FAILED }])]],
  ["a slash-invoked skill's refused command", true, 2, [INIT, { type: "user", message: { content: `<local-command-stderr>${REFUSED}</local-command-stderr>` } }]],
  ["a slash-invoked skill's failed command in a text block", true, 2, [INIT, { type: "user", message: { content: [{ type: "text", text: `<local-command-stderr>${FAILED}</local-command-stderr>` }] } }]],
  ["a 0-turn run whose result is the abort", true, 0, [INIT, { type: "result", result: REFUSED }]],
  ["a 0-turn run whose last assistant text is the abort", true, 0, [INIT, { type: "assistant", message: { content: [{ type: "text", text: `\n${FAILED}` }] } }]],
  ["a 0-turn run whose abort precedes a text block that is not a string", true, 0, [INIT, { type: "assistant", message: { content: [{ type: "text", text: FAILED }] } }, { type: "assistant", message: { content: [{ type: "text", text: {} }] } }]],
  ["a user text block that is not a string", false, 2, [INIT, { type: "user", message: { content: [{ type: "text", text: { toString: 1, valueOf: 1 } }] } }]],
  ["a Skill call that loaded", false, 3, [INIT, CALL, answer("Launching skill: testing:write")]],
  ["a Read result that quotes the text", false, 3, [INIT, READ, answer(REFUSED)]],
  ["a run with turns whose reply quotes the text", false, 2, [INIT, { type: "result", result: REFUSED }]],
  ["a 0-turn run whose reply only mentions the text", false, 0, [INIT, { type: "result", result: `It said: ${REFUSED}` }]],
  ["a user line that quotes the text with no command stderr", false, 2, [INIT, { type: "user", message: { content: REFUSED } }]],
];

const LOAD_FAILURE_SCRIPT = `
def failed(turns, trace):
    run = module.Run({}, "with", 1, {"turns": turns}, "")
    run.trace = trace
    return module.load_failure(run) is not None
print(json.dumps({"pattern": module.PRE_COMMAND_FAILURE.pattern, "failed": [failed(*item) for item in data]}))
`;

test("loadFailed reads each trace as run-validity.py's load_failure does", () => {
  const { pattern, failed } = python(
    "run-validity.py",
    LOAD_FAILURE_SCRIPT,
    LOADS.map(([, , turns, trace]) => [turns, trace]),
  );
  assert.equal(LOAD_COMMAND_FAILED.source, pattern, "both scripts search for one failure text");
  LOADS.forEach(([what, want, turns, trace], index) => {
    assert.equal(loadFailed(trace, turns), want, what);
    assert.equal(failed[index], want, `run-validity.py: ${what}`);
  });
});

test("a with-arm run whose load-time command was refused reads failed on the health line, and no verdict moves", () => {
  const dir = mkdtempSync(join(tmpdir(), "summarize-"));
  try {
    const write = (name, trace) => writeFileSync(join(dir, name), trace.map((line) => `${JSON.stringify(line)}\n`).join(""));
    const refusedTrace = [INIT, CALL, answer(REFUSED)];
    write("refused.jsonl", refusedTrace);
    write("loaded.jsonl", [INIT, CALL, answer("Launching skill: testing:write")]);
    write("unlisted.jsonl", [{ ...INIT, skills: [] }, ...refusedTrace.slice(1)]);
    const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
    const summary = (...traces) => {
      doc.cases[0].arms.with = traces.map((tracePath) => ({ ...doc.cases[0].arms.with[0], tracePath, turns: 3 }));
      return summarize(doc, { plugin: "testing", base: dir });
    };
    const refused = summary("refused.jsonl", "refused.jsonl");
    assert.match(refused.text, /^- writes-a-test: skill loaded: failed; its pre-computed command failed in 2 of 2 runs with a kept trace; fired in 2 of 2 runs with a kept trace \(2 runs\)$/m);
    assert.match(summary("refused.jsonl", "loaded.jsonl").text, /skill loaded: failed; its pre-computed command failed in 1 of 2 runs/);
    assert.match(summary("unlisted.jsonl").text, /skill loaded: no; its pre-computed command failed in 1 of 1 runs/);
    const loaded = summary("loaded.jsonl", "loaded.jsonl");
    assert.match(loaded.text, /^- writes-a-test: skill loaded: yes; fired in 2 of 2 runs with a kept trace \(2 runs\)$/m);
    assert.deepEqual([refused.result, refused.annotation], [loaded.result, loaded.annotation]);
    const excluded = (text) => {
      writeFileSync(join(dir, "summary.md"), text);
      return python("win-test.py", "print(json.dumps(module.excluded_cells(data)))", [join(dir, "summary.md")]);
    };
    assert.deepEqual(excluded(refused.text), {}, "win-test.py keeps a failed case, as it keeps a yes");
    assert.deepEqual(excluded(summary("unlisted.jsonl").text), { "writes-a-test": "skill loaded: no" });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a two-arm case with no delta and no flagged run is NOT COMPARABLE", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  delete doc.cases[0].aggregates.delta;
  assert.equal(verdicts(doc)[0].verdict, "NOT COMPARABLE");
});

test("under --ablation none a case needs no delta and is judged on its score", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  doc.suite.ablation = "none";
  delete doc.cases[0].arms.without;
  delete doc.cases[0].aggregates.delta;
  doc.cases[0].aggregates.score = 0.5;
  assert.deepEqual([verdicts(doc)[0].verdict, verdicts(doc)[0].score], ["FAIL", 0.5]);
});

test("a case whose unscored with-arm graders miss the threshold fails, though its score passes", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  assert.equal(verdicts(doc)[0].verdict, "PASS", "every indicator passed");
  doc.cases[0].arms.with[0].graders[0].passed = false;
  assert.deepEqual(
    [verdicts(doc)[0].verdict, verdicts(doc)[0].reason],
    ["FAIL", "score 1.00 against threshold 0.80, but its unscored with-arm graders passed 0.50 (fires)"],
  );
  assert.match(verdicts(doc, { redact: true })[0].reason, /\(\(redacted\)\)$/);
  doc.cases[0].arms.with[0].graders[0].passed = true;
  doc.cases[0].arms.without = doc.cases[0].arms.without.map((run) => ({ ...run, graders: [{ name: "fires", passed: false, scored: false }] }));
  assert.equal(verdicts(doc)[0].verdict, "PASS", "a without-arm indicator never gates");
});

const HISTORY_YAML ="name: writes-a-test\ncontext:\n  scaffold_script: scaffold.sh\n  history_file: secret-history.jsonl\n";
const singleArmDoc = (score) => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  delete doc.cases[0].arms.without;
  delete doc.cases[0].aggregates.delta;
  delete doc.cases[0].aggregates.scoreWithout;
  doc.cases[0].aggregates.score = score;
  return doc;
};
const judged = (doc, yaml) => {
  const [row] = verdicts(doc, { caseYaml: () => yaml });
  return [row.verdict, row.score, row.reason];
};

test("a history_file case with no without-arm key is scored alone against the threshold", () => {
  assert.deepEqual(judged(singleArmDoc(1), HISTORY_YAML), ["PASS", 1, "ran single-arm by design (context.history_file), so no delta: score 1.00 against threshold 0.80"]);
  assert.deepEqual(judged(singleArmDoc(0.5), HISTORY_YAML), ["FAIL", 0.5, "ran single-arm by design (context.history_file), so no delta: score 0.50 against threshold 0.80"]);
  assert.equal(judged(singleArmDoc(1), "context: { history_file: h.jsonl }  # flow\n")[0], "PASS");
});

test("a case not single-arm by design keeps the no-delta NOT COMPARABLE", () => {
  const emptyWithout = singleArmDoc(1);
  emptyWithout.cases[0].arms.without = [];
  for (const [doc, yaml, why] of [
    [emptyWithout, HISTORY_YAML, "an empty without-arm"],
    [singleArmDoc(1), "context:\n  scaffold_script: scaffold.sh\n", "no history_file"],
    [singleArmDoc(1), null, "no case.yaml"],
    [singleArmDoc(1), "context:\n  history_file:\n    nested: x\n", "an empty value continued below"],
    [singleArmDoc(1), "# history_file: h.jsonl\ncontext:\n  scaffold_script: s.sh\n", "a commented mention"],
    [singleArmDoc(1), "history_file: h.jsonl\n", "the key outside context"],
  ]) {
    assert.deepEqual(judged(doc, yaml), ["NOT COMPARABLE", null, "the arms are not comparable: the case carries no delta"], why);
  }
});

test("a single-arm-by-design case with an errored run is still NOT COMPARABLE", () => {
  const doc = singleArmDoc(1);
  doc.cases[0].arms.with[0].error = "timeout";
  assert.deepEqual(judged(doc, HISTORY_YAML).slice(0, 2), ["NOT COMPARABLE", null]);
});

test("summarize reads case.yaml at <suite.root>/<dir>, a relative root against the result's directory", () => {
  const dir = mkdtempSync(join(tmpdir(), "summarize-"));
  try {
    mkdirSync(join(dir, "plugin", "evals", "with-history"), { recursive: true });
    mkdirSync(join(dir, "plugin", "evals", "no-yaml"), { recursive: true });
    writeFileSync(join(dir, "plugin", "evals", "with-history", "case.yaml"), HISTORY_YAML);
    const doc = singleArmDoc(1);
    doc.suite.root = "plugin";
    const text = (caseDir) => {
      doc.cases[0].dir = caseDir;
      return summarize(doc, { plugin: "testing", base: dir }).text;
    };
    assert.match(text("evals/with-history"), /\| PASS: ran single-arm by design/);
    assert.match(text("evals/no-yaml"), /\| NOT COMPARABLE: the arms are not comparable: the case carries no delta \|/);
    assert.match(text("evals/absent-dir"), /Result: NOT COMPARABLE$/m);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("--redact keeps a single-arm-by-design case's name and history_file out of the summary", () => {
  const { text, result } = summarize(singleArmDoc(1), { plugin: "testing", base: join(HERE, "fixtures"), redact: true, caseYaml: () => HISTORY_YAML });
  assert.equal(result, "PASS");
  assert.match(text, /\| case 1 \| 1\.00 \| – \| – \| PASS: ran single-arm by design/);
  assert.doesNotMatch(text, /writes-a-test|secret-history/);
});

test("a result with no case is not a pass", () => {
  const doc = JSON.parse(readFileSync(fixture("scored.json"), "utf8"));
  doc.cases = [];
  assert.deepEqual(verdicts(doc), []);
});

test("a missing or unreadable result is a usage error", () => {
  assert.equal(run(fixture("absent.json")).status, 2);
  assert.equal(run().status, 2);
  assert.equal(run(fixture("scored.json"), "--plugin").status, 2);
});

test("--redact prints no case name, error or partial reason, and keeps the verdict", () => {
  const errored = run(fixture("errored.json"), "--redact");
  assert.equal(errored.status, 1);
  assert.doesNotMatch(errored.stdout, /timeout/);
  assert.match(errored.stdout, /\| case 1 \|.*with-arm run 1 errored: \(redacted\)/);
  const partial = run(fixture("partial.json"), "--plugin", "x", "--redact");
  assert.doesNotMatch(partial.stdout, /cost_ceiling/);
  const scored = run(fixture("scored.json"), "--redact");
  assert.equal(scored.status, 0, scored.stderr);
  assert.doesNotMatch(scored.stdout, /writes-a-test/);
  assert.match(scored.stdout, /Result: PASS$/m);
});

test("--annotation writes one escaped ::error naming each case that is not PASS", () => {
  const dir = mkdtempSync(join(tmpdir(), "summarize-"));
  try {
    const file = join(dir, "annotation.txt");
    const errored = run(fixture("errored.json"), "--plugin", "x,y:z", "--annotation", file);
    assert.equal(errored.status, 1, errored.stderr);
    const text = readFileSync(file, "utf8");
    assert.equal(text.split("\n").filter(Boolean).length, 1);
    assert.match(text, /^::error title=Plugin eval verdict%3A x%2Cy%3Az::NOT COMPARABLE\. NOT COMPARABLE: writes-a-test \(with-arm run 1 errored: timeout\)\n$/);
    const redacted = run(fixture("errored.json"), "--redact", "--annotation", file);
    assert.equal(redacted.status, 1);
    assert.match(readFileSync(file, "utf8"), /NOT COMPARABLE: case 1 \(with-arm run 1 errored: \(redacted\)\)/);
    const scored = run(fixture("scored.json"), "--annotation", file);
    assert.equal(scored.status, 0, scored.stderr);
    assert.equal(readFileSync(file, "utf8"), "");
    assert.equal(run(fixture("scored.json"), "--annotation").status, 2);
    const missing = join(dir, "unread.txt");
    assert.equal(run(fixture("absent.json"), "--annotation", missing).status, 2);
    assert.equal(existsSync(missing), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("an annotation's line breaks and percent signs are escaped", () => {
  const { annotation } = summarize({ cases: [{ name: "a\nb", aggregates: {}, arms: { with: [{ error: "50%\r\n::warning::x" }] } }] }, { plugin: "p" });
  assert.equal(annotation.split("\n").length, 1);
  assert.match(annotation, /a%0Ab \(with-arm run 1 errored: 50%25%0D%0A::warning::x\)$/);
});

const measureAbove = (dir) => {
  const script = join(dir, "plugins/skill-quality/scripts/measure-invocation.sh");
  return existsSync(script) || dir === dirname(dir) ? script : measureAbove(dirname(dir));
};
const MEASURE = measureAbove(HERE);

test("a run of emitted invocation probes prints its fire rate per skill and split, counting only runs that say whether the skill fired", () => {
  const root = mkdtempSync(join(tmpdir(), "probe-rates-"));
  try {
    const query = (id, split, expect_trigger) => ({ id, split, expect_trigger, request: "do it" });
    const queries = [query("a", "train", true), query("b", "train", true), query("e", "train", true), query("c", "validation", true), query("d", "validation", false)];
    mkdirSync(join(root, "probes"));
    writeFileSync(join(root, "probes/s.json"), JSON.stringify({ skill: "p:s", plugin: "p", skill_dir: "plugins/p/skills/s", queries }));
    const emitted = spawnSync("bash", [MEASURE, "emit-plugin-eval", "--runs", "3", join(root, "probes"), join(root, "p/probe-evals")], {
      encoding: "utf8",
      env: { ...process.env, MEASURE_INVOCATION_REPO_ROOT: root },
    });
    assert.equal(emitted.status, 0, emitted.stderr);
    const grader = (name) => (passed) => ({ score: 1, error: null, graders: passed === null ? [] : [{ name, passed, scored: false }] });
    const fired = grader("skill-fired");
    const quiet = grader("skill-quiet");
    const entry = (id, runs) => ({ name: `p-s-${id}`, dir: `p/probe-evals/p-s-${id}`, aggregates: { score: 1 }, arms: { with: runs } });
    const doc = {
      suite: { root, ablation: "none", threshold: 1 },
      cases: [
        entry("a", [fired(true), fired(false), { ...fired(false), error: "Reached maximum number of turns (8)" }]),
        entry("b", [fired(true), { ...fired(false), error: "API error" }, { ...fired(null), error: "timed out after 300s" }]),
        entry("e", [{ ...fired(true), error: "timed out after 300s" }, { ...fired(false), error: "timed out after 300s" }]),
        entry("c", [fired(false), fired(false), fired(false)]),
        entry("d", [quiet(true), quiet(false), quiet(true)]),
      ],
    };
    const { text } = summarize(doc, { plugin: "p" });
    assert.ok(text.includes("\n\nInvocation probe fire rates, with-arm runs:\n\n| Skill | Split |"), text);
    assert.ok(text.includes("\n| p:s | train | 3/6 (50%) | – | 2 |\n| p:s | validation | 0/3 (0%) | 1/3 (33%) | 0 |\n"), text);
    assert.doesNotMatch(text, /The suite did not finish/);
    const partial = summarize({ ...doc, partial: true, partialReason: "cost_ceiling" }, { plugin: "p" }).text;
    assert.match(partial, /The suite did not finish, so these rates leave out the cases that did not run\./);
    assert.doesNotMatch(summarize(doc, { plugin: "p", redact: true }).text, /fire rates/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
  assert.doesNotMatch(run(fixture("scored.json")).stdout, /fire rates/, "a suite with no probe case prints no table");
});

test("summarize includes the effort file recorded by run-plugin-eval.sh and ignores unsafe values", () => {
  const work = mkdtempSync(join(tmpdir(), "summarize-effort-"));
  try {
    const binDir = join(work, "bin");
    const homeDir = join(work, "home");
    const outDir = join(work, "out");
    mkdirSync(binDir, { recursive: true });
    mkdirSync(homeDir, { recursive: true });
    const claudeStub = join(binDir, "claude");
    writeFileSync(
      claudeStub,
      `#!/usr/bin/env bash
while (($# > 0)); do
  if [[ "$1" == "--json" ]]; then
    cp ${JSON.stringify(fixture("scored.json"))} "$2"
    shift 2
  else
    shift
  fi
done
exit 0
`,
    );
    chmodSync(claudeStub, 0o755);

    const envBase = {
      PATH: `${binDir}:${process.env.PATH}`,
      HOME: homeDir,
      MAX_COST: "5",
      DISPATCH: "true",
      MODEL: "",
      EVAL_MODEL: "claude-sonnet-5-5",
      EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
      RUNS: "1",
      ALLOW_TOOLS: "",
      TAGS: "",
      CASE: "",
      CASES: "",
      REAL_SERVERS: "false",
      SUITES: "plugins/testing\tevals\n",
      OUT: outDir,
    };

    const produced = spawnSync("bash", [join(HERE, "run-plugin-eval.sh")], {
      env: { ...envBase, EFFORT: "high" },
      encoding: "utf8",
    });
    assert.equal(produced.status, 0, produced.stderr);

    const withEffort = run(join(outDir, "testing", "results.json"), "--plugin", "testing");
    assert.equal(withEffort.status, 0, withEffort.stderr);
    assert.match(withEffort.stdout, /threshold 0\.80, effort high, cost /);

    const producedUnset = spawnSync("bash", [join(HERE, "run-plugin-eval.sh")], {
      env: { ...envBase, EFFORT: "" },
      encoding: "utf8",
    });
    assert.equal(producedUnset.status, 0, producedUnset.stderr);
    const withUnset = run(join(outDir, "testing", "results.json"), "--plugin", "testing");
    assert.equal(withUnset.status, 0, withUnset.stderr);
    assert.match(withUnset.stdout, /threshold 0\.80, effort unset, cost /);

    writeFileSync(join(outDir, "testing", "effort"), "bad::injection\n");
    const withUnsafe = run(join(outDir, "testing", "results.json"), "--plugin", "testing");
    assert.equal(withUnsafe.status, 0, withUnsafe.stderr);
    assert.doesNotMatch(withUnsafe.stdout, /bad::injection|effort /);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});
