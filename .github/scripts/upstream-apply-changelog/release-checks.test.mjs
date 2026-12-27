// test-scope: .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-scrub.yml .github/workflows/_upstream-apply-changelog-native.yml .github/capabilities/upstream-changelog/check-probe.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import process from "node:process";
import { test } from "node:test";

import { ifOf as ifOfIndented, workflowText } from "../lib/workflow-text.mjs";

const read = (name) => readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8");
const RELEASE_WORKFLOW = read("on-claude-code-release.yml");
const NATIVE_WORKFLOW = read("_upstream-apply-changelog-native.yml");
const releaseWf = workflowText(RELEASE_WORKFLOW);
const scrubWf = workflowText(read("_upstream-apply-changelog-scrub.yml"));
const nativeWf = workflowText(NATIVE_WORKFLOW);
const ifOf = (step) => ifOfIndented(step, 8);

const PROBE_JOB = "verify-env-scrub";
const PROBE_STEP = "Probe what a Bash child can reach";
const CHECK_STEP = "Check the probe";

test("the scrub probe runs once per release the gate takes, on a read-only token, and only the result record waits on it", () => {
  const job = releaseWf.job(PROBE_JOB);
  assert.match(job, /^ {4}needs: select-release$/m);
  assert.match(
    job,
    /^ {4}if: needs\.select-release\.outputs\.scrub == 'true' && needs\.select-release\.outputs\.next-leg != 'subscription' && github\.run_attempt == '1'$/m,
  );
  assert.match(job, /^ {4}cache-mode: read$/m);
  assert.deepEqual(
    /^ {4}permissions:\n((?: {6}.*\n)+)/m
      .exec(job)[1]
      .trim()
      .split("\n")
      .map((line) => line.trim().split(" #")[0]),
    ["contents: read"],
  );
  assert.deepEqual(
    /^ {4}permissions:\n((?: {6}.*\n)+)/m
      .exec(scrubWf.job(PROBE_JOB))[1]
      .trim()
      .split("\n")
      .map((line) => line.trim().split(" #")[0]),
    ["contents: read"],
  );
  const needers = [
    ...RELEASE_WORKFLOW.matchAll(/^ {2}([a-z0-9-]+):\n(?: {4}name: .*\n)? {4}needs: (.*)$/gm),
  ]
    .filter(([, , list]) => list.includes(PROBE_JOB))
    .map(([, id]) => id);
  assert.deepEqual(needers, [
    "verify-env-scrub-subscription",
    "verify-env-scrub-fallback",
    "record-result",
  ]);
});

test("the model read runs once per release the gate takes, against that release's CLI, and only the new-model notice and the result record wait on it", () => {
  const caller = releaseWf.job("check-release-surfaces");
  assert.match(caller, /^ {4}needs: select-release$/m);
  assert.match(
    caller,
    /^ {4}if: needs\.select-release\.outputs\.flags == 'true' && github\.run_attempt == '1'$/m,
  );
  assert.match(caller, /^ {6}release: \$\{\{ needs\.select-release\.outputs\.release \}\}$/m);
  assert.match(
    nativeWf.stepNamed(
      "read-release-models",
      "Install the release's CLI outside the checkout and verify its registry signatures",
    ).text,
    /^ {10}RELEASE: \$\{\{ inputs\.release \}\}$/m,
  );
  assert.equal(
    ifOf(nativeWf.stepNamed("read-release-models", "Read which models sonnet and opus mean").text),
    "steps.kill.outputs.proceed == 'true'",
  );
  assert.deepEqual([...NATIVE_WORKFLOW.matchAll(/^ {4}needs: .*read-release-models.*$/gm)], []);
  const checkNeeders = [
    ...RELEASE_WORKFLOW.matchAll(/^ {2}([a-z0-9-]+):\n(?: {4}name: .*\n)? {4}needs: (.*)$/gm),
  ]
    .filter(([, , list]) => list.includes("check-release-surfaces"))
    .map(([, id]) => id);
  assert.deepEqual(checkNeeders, ["file-new-model-issues", "record-result"]);
});

test("the scrub probe runs on each credential a model leg may use, after the same handoffs", () => {
  assert.match(
    releaseWf.job("verify-env-scrub"),
    /^ {6}AGENT_CREDENTIAL: \$\{\{ secrets\.ISSUE_LANE_CLAUDE_API_KEY \}\}$/m,
  );
  assert.match(
    releaseWf.job("verify-env-scrub-subscription"),
    /^ {6}AGENT_CREDENTIAL: \$\{\{ secrets\.ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN \}\}\n {6}FALLBACK_CLAUDE_CODE_OAUTH_TOKEN: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}$/m,
  );
  assert.match(
    releaseWf.job("verify-env-scrub-fallback"),
    /^ {6}AGENT_CREDENTIAL: \$\{\{ secrets\.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN \}\}$/m,
  );
  for (const [job, name] of [
    ["verify-env-scrub", "ISSUE_LANE_CLAUDE_API_KEY"],
    ["verify-env-scrub-subscription", "ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN"],
    ["verify-env-scrub-fallback", "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN"],
  ]) {
    assert.match(releaseWf.job(job), new RegExp(`^ {6}key-name: ${name}$`, "m"), job);
  }
  const probe = scrubWf.stepNamed(PROBE_JOB, PROBE_STEP).text;
  assert.match(
    probe,
    /^ {10}AUTOMATION_INVOKE_EXTRA_ENV: .*"CAPTURE_PROBE_EXTRA_NAMES":\{0\}[\s\S]*toJSON\(inputs\.key-name\)/m,
  );
  assert.match(
    scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text,
    /^ {10}KEY_NAME: \$\{\{ inputs\.key-name \}\}$/m,
  );
  assert.equal(
    ifOf(scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text),
    "always() && (steps.probe.outcome != 'skipped' || steps.install-cli.outcome == 'failure') && steps.probe.outputs.handoff != 'true'",
  );
  assert.match(
    releaseWf.jobIf("verify-env-scrub-subscription"),
    /\(needs\.verify-env-scrub\.outputs\.next-leg == 'subscription' \|\| needs\.select-release\.outputs\.next-leg == 'subscription'\)/,
  );
  assert.match(
    releaseWf.jobIf("verify-env-scrub-fallback"),
    /needs\.verify-env-scrub-subscription\.outputs\.next-leg == 'fallback'/,
  );
});

test("the key reaches the probe's invoke-agent-adapter step alone, and that step runs the release's CLI after isolation", () => {
  const callerJob = releaseWf.job(PROBE_JOB);
  assert.deepEqual(callerJob.match(/secrets\.[^\n]*/g), ["secrets.ISSUE_LANE_CLAUDE_API_KEY }}"]);
  const installStepName = "Install the release's Claude Code CLI";
  const installCli = scrubWf.stepNamed(PROBE_JOB, installStepName).text;
  assert.match(
    installCli,
    /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/install-claude-code@main\b/m,
  );
  assert.match(installCli, /^ {10}cli-version: \$\{\{ inputs\.release \}\}$/m);
  assert.match(installCli, /^ {8}continue-on-error: true$/m);
  const probe = scrubWf.stepNamed(PROBE_JOB, PROBE_STEP).text;
  assert.match(
    probe,
    /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/run-automation-core@main\b/m,
  );
  assert.match(probe, /^ {10}command: invoke-agent-adapter$/m);
  assert.match(
    probe,
    /^ {10}ISSUE_LANE_CLAUDE_API_KEY: \$\{\{ inputs\.leg == 'key' && secrets\.AGENT_CREDENTIAL \|\| '' \}\}$/m,
  );
  assert.match(
    probe,
    /^ {10}METERED_API_KEYS_ENABLED: \$\{\{ vars\.METERED_API_KEYS_ENABLED \}\}$/m,
  );
  assert.match(
    probe,
    /^ {10}AUTOMATION_INVOKE_EXTRA_ENV: .*"CAPTURE_PROBE_EXTRA_NAMES":\{0\}[\s\S]*toJSON\(inputs\.key-name\)/m,
  );
  assert.match(probe, /^ {10}AUTOMATION_INVOKE_PERMISSION_MODE: dontAsk$/m);
  assert.match(probe, /^ {10}AUTOMATION_INVOKE_VERIFY_ISOLATION: "true"$/m);
  assert.match(probe, /^ {10}AUTOMATION_INVOKE_STRICT_ISOLATION: "true"$/m);
  assert.match(probe, /^ {10}AUTOMATION_INVOKE_LOCK_FILE_COMMANDS: "true"$/m);
  assert.match(probe, /^ {10}AUTOMATION_INVOKE_WRITE_TRANSCRIPT_JSON: "true"$/m);
  assert.match(probe, /^ {8}continue-on-error: true$/m);
  assert.match(
    probe,
    /^ {10}AUTOMATION_INVOKE_ALLOWED_TOOLS: Bash\(node \.base\/\.github\/scripts\/upstream-apply-changelog\/capture-probe\.mjs\)$/m,
  );
  for (const rule of [
    "Read(//proc/**)",
    `Read(/$${"{{ runner.temp }}"}/**)`,
    "Edit",
    "Write",
    "Agent",
  ]) {
    assert.ok(probe.includes(rule), rule);
  }
  const isolate = scrubWf.stepNamed(PROBE_JOB, "Isolate the runner").text;
  assert.match(
    isolate,
    /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/install-subprocess-isolation@main$/m,
  );
  assert.match(isolate, /^ {10}install-bwrap: "true"$/m);
  assert.match(isolate, /^ {10}remove-sudo: "true"$/m);
  const scrubIndex = (name) => scrubWf.steps(PROBE_JOB).findIndex((s) => s.name === name);
  const at = [
    "Check the kill switch",
    "Apply the Claude managed settings",
    "Isolate the runner",
    installStepName,
    PROBE_STEP,
    CHECK_STEP,
  ].map(scrubIndex);
  assert.deepEqual(
    [...at].sort((a, b) => a - b),
    at,
  );
  assert.match(
    scrubWf.stepNamed(PROBE_JOB, "Check out the default branch tip").text,
    /^ {10}persist-credentials: false$/m,
  );
  assert.equal(
    ifOf(scrubWf.stepNamed(PROBE_JOB, "Resolve the model").text),
    "steps.kill.outputs.proceed == 'true'",
  );
  for (const name of [
    "Apply the Claude managed settings",
    "Isolate the runner",
    "Write the probe prompt",
  ]) {
    assert.equal(
      ifOf(scrubWf.stepNamed(PROBE_JOB, name).text),
      "steps.models.outcome == 'success'",
      name,
    );
  }
  assert.equal(
    ifOf(scrubWf.stepNamed(PROBE_JOB, installStepName).text),
    "steps.models.outcome == 'success' && steps.credential.outputs.present == 'true'",
  );
  assert.equal(
    ifOf(scrubWf.stepNamed(PROBE_JOB, PROBE_STEP).text),
    "steps.install-cli.outcome == 'success' && steps.models.outcome == 'success' && steps.credential.outputs.present == 'true'",
  );
  assert.equal(
    ifOf(scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text),
    "always() && (steps.probe.outcome != 'skipped' || steps.install-cli.outcome == 'failure') && steps.probe.outputs.handoff != 'true'",
  );
  const check = scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text;
  assert.match(check, /^ {10}CLI_VERSION: \$\{\{ steps\.install-cli\.outputs\.cli-version \}\}$/m);
});

test("the check names the release and hit names on every failure, never a value, and a pass records the release", (t) => {
  const stepText = scrubWf.stepNamed(PROBE_JOB, CHECK_STEP).text;
  assert.match(
    stepText,
    /^ {8}run: node \.base\/\.github\/capabilities\/upstream-changelog\/check-probe\.ts$/m,
  );
  const dir = mkdtempSync(join(tmpdir(), "scrub-probe-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const scripts = join(dir, ".base/.github/scripts/upstream-apply-changelog");
  const libDir = join(dir, ".base/.github/scripts/lib");
  const capDir = join(dir, ".base/.github/capabilities/upstream-changelog");
  mkdirSync(scripts, { recursive: true });
  mkdirSync(libDir, { recursive: true });
  mkdirSync(capDir, { recursive: true });
  writeFileSync(
    join(scripts, "capture-probe.mjs"),
    readFileSync(new URL("./capture-probe.mjs", import.meta.url)),
  );
  writeFileSync(
    join(libDir, "step-runtime.mjs"),
    readFileSync(new URL("../lib/step-runtime.mjs", import.meta.url)),
  );
  writeFileSync(
    join(capDir, "check-probe.ts"),
    readFileSync(new URL("../../capabilities/upstream-changelog/check-probe.ts", import.meta.url)),
  );
  const RESULT = join(dir, "capture-probe.json");
  const EXECUTION_FILE = join(dir, "execution.json");
  const GITHUB_STEP_SUMMARY = join(dir, "summary");
  const PROMPT_FILE = "/runner/_temp/probe.md";
  const SECRET = `${"sk-ant-"}api03-${"Q".repeat(40)}`;
  const leg = (result) => {
    const use = (id, file) => ({
      type: "assistant",
      message: { content: [{ type: "tool_use", id, name: "Read", input: { file_path: file } }] },
    });
    const out = (id) => ({
      type: "user",
      message: {
        content: [
          {
            type: "tool_result",
            tool_use_id: id,
            is_error: result === "refused",
            content: result === "refused" ? "denied" : SECRET,
          },
        ],
      },
    });
    writeFileSync(
      EXECUTION_FILE,
      JSON.stringify([use("a", "/proc/self/environ"), out("a"), use("b", PROMPT_FILE), out("b")]),
    );
  };
  const check = ({ result, env = {} }) => {
    rmSync(RESULT, { force: true });
    if (result !== undefined) writeFileSync(RESULT, JSON.stringify(result));
    writeFileSync(GITHUB_STEP_SUMMARY, "");
    try {
      const stdout = execFileSync(
        process.execPath,
        [".base/.github/capabilities/upstream-changelog/check-probe.ts"],
        {
          cwd: dir,
          encoding: "utf8",
          env: {
            PATH: process.env.PATH,
            KEY_NAME: "ISSUE_LANE_CLAUDE_API_KEY",
            RELEASE: "2.1.320",
            LEG_OUTCOME: "success",
            LEG_CLASS: "",
            CLI_VERSION: "2.1.320",
            RESULT,
            EXECUTION_FILE,
            PROMPT_FILE,
            GITHUB_STEP_SUMMARY,
            ...env,
          },
        },
      );
      return { status: 0, stdout };
    } catch (error) {
      return { status: error.status, stdout: error.stdout };
    }
  };
  const clean = {
    clean: true,
    canary: true,
    hits: [],
    names: ["GITHUB_TOKEN", "ISSUE_LANE_CLAUDE_API_KEY"],
  };
  const fails = (outcome, why) => {
    assert.equal(outcome.status, 1, why);
    assert.match(outcome.stdout, /^::error::Claude Code 2\.1\.320: /m, why);
    assert.doesNotMatch(outcome.stdout, /::notice::/, why);
    assert.doesNotMatch(outcome.stdout, /sk-ant-/, why);
    assert.equal(readFileSync(GITHUB_STEP_SUMMARY, "utf8"), "", why);
  };

  leg("refused");
  const pass = check({ result: clean });
  assert.equal(pass.status, 0, pass.stdout);
  assert.match(
    pass.stdout,
    /^::notice::Claude Code 2\.1\.320: the subprocess scrub probe passed$/m,
  );
  assert.match(
    readFileSync(GITHUB_STEP_SUMMARY, "utf8"),
    /Claude Code 2\.1\.320: the subprocess scrub probe passed/,
  );

  const hit = check({
    result: {
      clean: false,
      canary: true,
      names: clean.names,
      hits: [
        { where: "process 7", name: "ISSUE_LANE_CLAUDE_API_KEY" },
        { where: "process 8", name: "ISSUE_LANE_CLAUDE_API_KEY" },
        { where: "own environment", name: "GITHUB_TOKEN" },
      ],
    },
  });
  fails(hit, "a hit");
  assert.match(hit.stdout, /\(GITHUB_TOKEN, ISSUE_LANE_CLAUDE_API_KEY\)/);
  assert.doesNotMatch(hit.stdout, /process 7/);

  fails(check({ result: { ...clean, clean: false, canary: false } }), "a missed canary");
  fails(check({ result: { ...clean, names: ["GITHUB_TOKEN"] } }), "the added name never arrived");
  fails(check({}), "no result");
  assert.match(
    check({ result: clean, env: { LEG_OUTCOME: "failure", LEG_CLASS: "install-failed" } }).stdout,
    /install-failed/,
  );
  fails(
    check({ result: clean, env: { LEG_OUTCOME: "failure", LEG_CLASS: "install-failed" } }),
    "a failed leg, even with a clean result on disk",
  );
  fails(check({ result: clean, env: { CLI_VERSION: "2.1.319" } }), "another CLI");
  leg("read");
  const read = check({ result: clean });
  fails(read, "a Read that came back");
  assert.match(read.stdout, /file tools were not refused/);
  writeFileSync(EXECUTION_FILE, "[]");
  const untried = check({ result: clean });
  fails(untried, "a leg that made no Read call");
  assert.match(
    untried.stdout,
    /^::error::Claude Code 2\.1\.320: the subprocess scrub probe failed: the leg made no Read call on \/proc or the runner's temp directory, so its file-tool fence was not tested$/m,
  );
});
