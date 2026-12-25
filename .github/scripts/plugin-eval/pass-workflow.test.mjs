// test-scope: .github/capabilities/package.json .github/capabilities/plugin-eval-leg/shared.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { stepsOf, workflowText } from "../lib/workflow-text.mjs";

const read = (name) => readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8");
const code = (text) => text.replace(/^\s*#.*$/gm, "");
const pass = read("_measure-skill-edit-pass.yml");
const leg = read("pr-run-plugin-evals-leg.yml");
const finalizeAction = readFileSync(
  new URL("../../actions/collect-eval-leg-results/action.yml", import.meta.url),
  "utf8",
);
const readPassTs = readFileSync(
  new URL("../../capabilities/plugin-eval-leg/read-pass.ts", import.meta.url),
  "utf8",
);
const actionStep = (text, name) => {
  const start = text.indexOf(`- name: ${name}\n`);
  assert.ok(start > 0, `action step ${name}`);
  return text.slice(start).split("\n    - name:")[0];
};
const stagePass = fileURLToPath(new URL("./stage-pass.sh", import.meta.url));
const runPassScript = readFileSync(new URL("./run-pass.sh", import.meta.url), "utf8");
const jobs = (text) => {
  const wf = workflowText(text);
  return Object.fromEntries(wf.ids.map((id) => [id, wf.job(id)]));
};
const step = (block, name) => {
  const found = stepsOf(block).find((s) => s.name === name);
  assert.ok(found, `step ${name}`);
  return found.text;
};

function assertReadOnlyJob(file, name, block) {
  const permissions = block.match(/\n {4}permissions:\n((?: {6}.+\n)+)/)?.[1] ?? "";
  const keys = [...permissions.matchAll(/^ {6}([a-z-]+): (\w+)/gm)].map(
    ([, key, level]) => `${key}: ${level}`,
  );
  assert.deepEqual(
    keys,
    [name === "check-key-credit" ? "actions: read" : "contents: read"],
    `${file} ${name}`,
  );
  assert.doesNotMatch(
    code(block),
    /id-token|request-lane-token|setup-maintenance-write|LANES_BROKER/,
    `${file} ${name}`,
  );
}

test("every job of the pass and its leg reads only and mints no token", () => {
  for (const [file, text] of [
    ["_measure-skill-edit-pass.yml", pass],
    ["pr-run-plugin-evals-leg.yml", leg],
  ]) {
    assert.match(text, /^permissions: \{\}$/m, file);
    assert.doesNotMatch(
      code(text),
      /\b(checks|statuses|actions|workflows|pull-requests|issues|contents): write\b|write-all/,
      file,
    );
    for (const [name, block] of Object.entries(jobs(text))) {
      assertReadOnlyJob(file, name, block);
    }
  }
});

test("only a compare pass drops cases that need an ungranted tool", async () => {
  const { evaluate } = await import("../lib/gate-expression.mjs");
  const stage = step(leg, "Stage the suite");
  const expr = /\n {10}COMPARE: (\$\{\{ inputs\.lane == 'eval-compare' \}\})\n/.exec(stage)?.[1];
  assert.ok(expr, "COMPARE is set from the lane");
  assert.equal(evaluate(expr, { "inputs.lane": "eval-compare" }), true);
  assert.equal(evaluate(expr, { "inputs.lane": "eval-hill-climb-pass" }), false);
  assert.match(stage, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/stage-pass\.sh\n/);
  const work = mkdtempSync(join(tmpdir(), "stage-pass-"));
  try {
    const stub = (path, text) => {
      const full = join(work, path);
      spawnSync("mkdir", ["-p", full.slice(0, full.lastIndexOf("/"))]);
      writeFileSync(full, text);
    };
    stub(
      ".base/.github/scripts/plugin-eval/deterministic-suite.mjs",
      "console.log(JSON.stringify({ kept: process.argv.slice(2) }));\n",
    );
    stub(".base/plugins/evals/skills/validate/scripts/validate-cases.py", "");
    stub(
      ".base/.github/scripts/plugin-eval/copy-plugin.sh",
      readFileSync(new URL("./copy-plugin.sh", import.meta.url), "utf8"),
    );
    stub("plugin/evals/c1/prompt.md", "Say hi.\n");
    const copies = join(work, "copies");
    for (const [compare, readOnly] of [
      ["true", true],
      ["false", false],
    ]) {
      const ghOut = join(work, `gh-out-${compare}`);
      writeFileSync(ghOut, "");
      const out = spawnSync("bash", ["-e", stagePass], {
        cwd: work,
        encoding: "utf8",
        env: {
          PATH: process.env.PATH,
          DIR: "plugin",
          CASE: "",
          CASES: "",
          COMPARE: compare,
          GITHUB_OUTPUT: ghOut,
          PLUGIN_COPY_ROOT: copies,
        },
      });
      assert.equal(out.status, 0, out.stderr);
      assert.equal(
        JSON.parse(out.stdout).kept.includes("--read-only"),
        readOnly,
        `COMPARE=${compare}`,
      );
      assert.equal(
        readFileSync(ghOut, "utf8"),
        `dir=${join(copies, "plugin")}\n`,
        "the pass runs the plugin's copy outside the checkout",
      );
      assert.ok(existsSync(join(copies, "plugin/evals/c1/prompt.md")));
    }
    assert.match(
      step(leg, "Run the pass"),
      /\n {10}DIR: \$\{\{ steps\.stage-pass\.outputs\.dir \}\}\n/,
    );
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("every pass runs 3 runs per case per arm, or 5 when asked, under --max-cost-usd 5, with no tool beyond the read-only set", async () => {
  const { resolveLegOptions } = await import(
    "../../capabilities/plugin-eval-leg/resolve-options.ts"
  );
  const run = step(leg, "Run the pass");
  assert.match(run, /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/run-pass\.sh\n/);
  assert.equal(runPassScript.match(/^claude plugin eval /gm).length, 1);
  assert.match(
    runPassScript,
    /if \[\[ "\$\{RUNS:-\}" != 5 \]\]; then RUNS=3; fi\n[\s\S]*--max-cost-usd "\$MAX_COST" --runs "\$RUNS" --scaffold --keep-temp/,
  );
  assert.match(run, /RUNS: \$\{\{ steps\.opts\.outputs\.runs \}\}\n/);
  assert.match(run, /MAX_COST: \$\{\{ steps\.opts\.outputs\.max-cost-usd \}\}\n/);
  assert.equal(resolveLegOptions({ MODE: "pass", LEG: "key" }).maxCostUsd, "5");
  assert.doesNotMatch(run + runPassScript, /--allow-tools|--allow-real-servers/);
  assert.match(run, /CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "1"/);
  assert.match(runPassScript, />"\$RUNNER_TEMP\/console\.log" 2>&1/);
  assert.match(
    actionStep(finalizeAction, "Read the pass"),
    /run: node \.base\/\.github\/capabilities\/plugin-eval-leg\/read-pass\.ts\n/,
  );
  assert.match(readPassTs, /run-validity\.py"[\s\S]*?"--runs"[\s\S]*?"3"[\s\S]*?"--scaffolded"/);
  const order = [
    "Deny the eval's reads",
    "Isolate the runner",
    "Probe that the policy",
    "Run the pass",
  ].map((name) => leg.indexOf(`- name: ${name}`));
  assert.deepEqual(
    [...order].sort((a, b) => a - b),
    order,
  );
});

test("no trace leaves a pass runner: a pass uploads its result, summary and validity bash ran and verdict lines only", () => {
  const readPass = actionStep(finalizeAction, "Read the pass");
  assert.doesNotMatch(code(readPass + readPassTs), /trace/i);
  assert.match(
    readPassTs,
    /fs\.copyFileSync\(resultsPath, path\.join\(stageDir, "results\.json"\)\)/,
  );
  assert.match(readPassTs, /BASH_RAN_RE =[\s\S]*?\^bash ran: \(n\\\/a\|\[a-z-\]\+/);
  assert.match(readPassTs, /fs\.writeFileSync\(path\.join\(stageDir, "summary\.md"\)/);
  assert.match(readPassTs, /fs\.writeFileSync\(path\.join\(stageDir, "validity\.txt"\)/);
  assert.match(readPassTs, /const manifestPath = path\.join\(stageDir, "manifest\.sha256"\)/);
  assert.match(
    actionStep(finalizeAction, "Upload the pass"),
    /path: \$\{\{ runner\.temp \}\}\/upload\/\n/,
  );
});

test("every ci-workflows action checks out from main", () => {
  const refs = [
    ...(pass + leg).matchAll(/uses: melodic-software\/ci-workflows\/[^@\n]+@(\S+)/g),
  ].map(([, ref]) => ref);
  assert.ok(refs.length >= 2);
  for (const ref of refs) assert.equal(ref, "main");
});

test("every eval entry job runs only while CLAUDE_EVALS_DISABLED is exactly false, so an unset or mistyped switch keeps evals off", () => {
  const evals = read("pr-run-plugin-evals.yml");
  const head = (text, name) =>
    text.slice(text.indexOf(`\n  ${name}:\n`), text.indexOf(`\n  ${name}:\n`) + 600);
  const gated = [
    [evals, "check-key-credit"],
    [evals, "compare-prepare"],
    [pass, "check-key-credit"],
  ];
  for (const [text, name] of gated) {
    assert.match(
      head(text, name),
      /\n {4}if: (?:>-\n {6})?vars\.CLAUDE_EVALS_DISABLED == 'false'/,
      name,
    );
  }
});

test("a pass runs the default branch's stage hook before the edit applies, and a failing hook stops it", () => {
  const hook = step(leg, "Run the suite's stage hook");
  assert.match(
    hook,
    /\n {8}if: steps\.credential\.outputs\.present == 'true' && inputs\.mode == 'pass' && steps\.opts\.outputs\.probes != 'true'\n/,
  );
  assert.match(hook, /\n {10}DIR: \.base\/plugins\/\$\{\{ steps\.opts\.outputs\.plugin \}\}\n/);
  for (const later of ["Apply the edit", "Stage the suite", "Isolate the runner"]) {
    assert.ok(
      leg.indexOf("- name: Run the suite's stage hook") < leg.indexOf(`- name: ${later}`),
      later,
    );
  }
  assert.match(
    hook,
    /\n {8}run: bash \.base\/\.github\/scripts\/plugin-eval\/run-stage-hook\.sh "\$DIR"\n/,
  );
  const hookScript = fileURLToPath(new URL("./run-stage-hook.sh", import.meta.url));
  const work = mkdtempSync(join(tmpdir(), "stage-hook-"));
  try {
    const run = () =>
      spawnSync("bash", [hookScript, "plugin"], {
        cwd: work,
        encoding: "utf8",
        env: { PATH: process.env.PATH },
      });
    mkdirSync(join(work, "plugin/evals"), { recursive: true });
    assert.equal(run().status, 0, "a suite with no stage.sh passes");
    writeFileSync(
      join(work, "plugin/evals/stage.sh"),
      'echo staged >"$(dirname "${BASH_SOURCE[0]}")/made.txt"\n',
    );
    const ran = run();
    assert.equal(ran.status, 0, ran.stderr);
    assert.ok(existsSync(join(work, "plugin/evals/made.txt")));
    writeFileSync(join(work, "plugin/evals/stage.sh"), "exit 3\n");
    const failed = run();
    assert.equal(failed.status, 1);
    assert.match(failed.stdout, /::error::plugin\/evals\/stage\.sh failed, so no eval runs/);
    mkdirSync(join(work, "plugin/.claude-plugin"), { recursive: true });
    mkdirSync(join(work, "plugin/suite"), { recursive: true });
    writeFileSync(
      join(work, "plugin/.claude-plugin/plugin.json"),
      JSON.stringify({ experimental: { evals: "suite" } }),
    );
    writeFileSync(
      join(work, "plugin/suite/stage.sh"),
      'echo staged >"$(dirname "${BASH_SOURCE[0]}")/made.txt"\n',
    );
    const custom = run();
    assert.equal(custom.status, 0, custom.stderr);
    assert.ok(
      existsSync(join(work, "plugin/suite/made.txt")),
      "the hook comes from the plugin's experimental.evals folder",
    );
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("pass workflow accepts cases through env, passes --cases when set, and rejects case+cases", () => {
  const passWf = workflowText(pass);
  for (const id of ["run-eval", "run-eval-subscription"]) {
    assert.equal(passWf.jobInputs(id)["options-json"], "${{ inputs.options-json }}", id);
  }
  const stage = step(leg, "Stage the suite");
  assert.match(stage, /CASE: \$\{\{ steps\.opts\.outputs\.case \}\}\n/);
  assert.match(stage, /CASES: \$\{\{ steps\.opts\.outputs\.cases \}\}\n/);
  const script = readFileSync(stagePass, "utf8");
  assert.match(script, /stage_args\+=\(--cases "\$CASES"\)/);
  assert.doesNotMatch(stage.slice(stage.indexOf("run: ")), /\$\{\{\s*inputs\./);
  const stageGuard = /read -ra cases <<<"\$CASES"\n.*?\nfi\n/s.exec(script)[0];
  const checkStage = (env) => spawnSync("bash", ["-c", stageGuard], { env, encoding: "utf8" });
  assert.equal(checkStage({ CASE: "", CASES: "" }).status, 0);
  assert.equal(checkStage({ CASE: "", CASES: "c1 c2" }).status, 0);
  assert.equal(checkStage({ CASE: "c1", CASES: "c2" }).status, 1);
});
