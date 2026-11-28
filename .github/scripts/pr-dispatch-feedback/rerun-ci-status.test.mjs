// test-scope: .github/workflows/pr-dispatch-feedback.yml .github/scripts/pr-dispatch-feedback/rerun-ci-status.sh
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { evaluate } from "../lib/gate-expression.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const WORKFLOW = workflowText(readFileSync(new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url), "utf8"));
const SCRIPT = fileURLToPath(new URL("./rerun-ci-status.sh", import.meta.url));
const REPO = "melodic-software/claude-code-plugins";
const HEAD = "9831f30ca5cb4cb0a6ca94584c17555d01344a2d";
const ONE_DONE_AT_230123 = fileURLToPath(new URL(`./fixtures/head-runs-9831f30ca5-230123.json`, import.meta.url));
const BOTH_DONE_AT_230254 = fileURLToPath(new URL(`./fixtures/head-runs-9831f30ca5-230254.json`, import.meta.url));
const HOSTED = { LANE_PATH: ".github/workflows/pr-review-hosted.yml", LANE_DONE_AT: "2026-11-28T23:00:51Z", REVIEW_RUN_ID: "46199172111" };
const SECURITY = { LANE_PATH: ".github/workflows/pr-review-security-hosted.yml", LANE_DONE_AT: "2026-11-28T23:02:21Z", REVIEW_RUN_ID: "46199172141" };
const HEAD_RUNS = `repos/${REPO}/actions/runs?head_sha=${HEAD}&event=pull_request&per_page=100`;

const scriptOf = (text) =>
  text
    .split("\n")
    .slice(text.split("\n").findIndex((line) => line === "        run: |") + 1)
    .filter((line) => line.startsWith("          ") || line === "")
    .map((line) => line.slice(10))
    .join("\n");

function withDir(body) {
  const dir = mkdtempSync(join(tmpdir(), "rerun-ci-status-"));
  try {
    return body(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function standIns(dir, listing) {
  const answer = listing ? `[[ $route == '${HEAD_RUNS}' ]] && { $headers && printf 'HTTP/2.0 200 OK\\r\\n\\r\\n'; cat '${listing}'; exit 0; }\n` : "";
  writeFileSync(
    join(dir, "gh"),
    `#!/usr/bin/env bash\necho "$*" >>'${join(dir, "calls")}'\nheaders=false route=\nfor arg; do [[ $arg == -i ]] && headers=true; [[ $arg == repos/* ]] && route=$arg; done\n${answer}$headers && printf 'HTTP/2.0 404 Not Found\\r\\n\\r\\n'\necho '{"message":"Not Found"}'\nexit 1\n`,
    { mode: 0o755 },
  );
  writeFileSync(join(dir, "sleep"), "#!/usr/bin/env bash\nexit 0\n", { mode: 0o755 });
}

const calls = (dir) => (existsSync(join(dir, "calls")) ? readFileSync(join(dir, "calls"), "utf8").split("\n").filter(Boolean) : []);

function probe(dir, lane) {
  const output = join(dir, "pair.output");
  writeFileSync(output, "");
  const run = spawnSync("bash", ["-e", "-c", scriptOf(WORKFLOW.stepNamed("rerun-ci-status", "Look at the other review lane").text)], {
    env: { PATH: `${dir}:${process.env.PATH}`, GITHUB_REPOSITORY: REPO, GITHUB_OUTPUT: output, HEAD_SHA: HEAD, HEAD_RUNS_FILE: join(dir, "head-runs.json"), ...lane },
    encoding: "utf8",
  });
  assert.equal(run.status, 0, run.stdout + run.stderr);
  return { stdout: run.stdout, outputs: Object.fromEntries([...readFileSync(output, "utf8").matchAll(/^([a-z-]+)=(.*)$/gm)].map((m) => [m[1], m[2]])) };
}

function rerunScript(dir, lane, extra = {}) {
  return spawnSync("bash", [SCRIPT], {
    env: {
      PATH: `${dir}:${process.env.PATH}`,
      GITHUB_REPOSITORY: REPO,
      HEAD_SHA: HEAD,
      PR_NUMBER: "19879",
      REVIEW_ATTEMPT: "1",
      POLL_SECONDS: "60",
      POLL_LIMIT_SECONDS: "600",
      RATE_WAIT_SECONDS: "720",
      ...lane,
      ...extra,
    },
    encoding: "utf8",
  });
}

const PAIR_STOP = /^pr-review-(?:security-)?hosted\.yml (?:has not finished on [0-9a-f]{40}|finished on [0-9a-f]{40} after this lane); its completion re-runs ci-status\.$/m;

for (const [what, lane, listing, stops] of [
  ["pr-review-hosted.yml's completion, read while the security lane still ran", HOSTED, ONE_DONE_AT_230123, "pr-review-security-hosted.yml has not finished"],
  ["pr-review-hosted.yml's completion, read after the security lane finished later", HOSTED, BOTH_DONE_AT_230254, "pr-review-security-hosted.yml finished"],
  ["pr-review-security-hosted.yml's completion, the later of the pair", SECURITY, BOTH_DONE_AT_230254, ""],
]) {
  test(`the pair check before any setup decides as the re-run script does: ${what}`, () =>
    withDir((dir) => {
      standIns(dir, listing);
      const { stdout, outputs } = probe(dir, lane);
      assert.deepEqual(calls(dir), [`api ${HEAD_RUNS}`], "one listing read");
      assert.equal(outputs.later === "true", stops !== "", stops || "the later lane goes on");
      if (stops) assert.ok(stdout.startsWith(stops), stdout);
      const script = rerunScript(dir, lane);
      assert.equal(PAIR_STOP.test(script.stdout), stops !== "", script.stdout + script.stderr);
      if (stops) assert.equal(script.stdout, stdout, "with the script's own words");
    }));
}

test("of one review pair's two completions, exactly one goes on to read ci-status, on the listing the pair check read", () =>
  withDir((dir) => {
    const goingOn = [];
    for (const [lane, listing] of [
      [HOSTED, ONE_DONE_AT_230123],
      [SECURITY, BOTH_DONE_AT_230254],
    ]) {
      rmSync(join(dir, "calls"), { force: true });
      rmSync(join(dir, "head-runs.json"), { force: true });
      standIns(dir, listing);
      if (probe(dir, lane).outputs.later === "true") continue;
      rmSync(join(dir, "calls"));
      const script = rerunScript(dir, lane, { HEAD_RUNS_FILE: join(dir, "head-runs.json") });
      assert.notEqual(script.status, 0, "the stand-in gh answers no jobs listing");
      assert.match(script.stderr, /::error::could not read the jobs of run 46199171889; re-run this run\./);
      assert.ok(
        calls(dir).every((call) => call.startsWith(`api -i repos/${REPO}/actions/runs/46199171889/jobs?`)),
        `no second listing of the head's runs: ${calls(dir).join(", ")}`,
      );
      goingOn.push(lane.LANE_PATH);
    }
    assert.deepEqual(goingOn, [SECURITY.LANE_PATH]);
  }));

test("a pair check whose read fails decides nothing and leaves the listing to the re-run script", () =>
  withDir((dir) => {
    standIns(dir, "");
    assert.deepEqual(probe(dir, HOSTED).outputs, {});
    assert.ok(!existsSync(join(dir, "head-runs.json")));
    rmSync(join(dir, "calls"));
    rerunScript(dir, HOSTED, { HEAD_RUNS_FILE: join(dir, "head-runs.json") });
    assert.equal(calls(dir)[0], `api -i ${HEAD_RUNS}`, "the script reads the listing itself");
  }));

test("an approval relay skips the pair check: the script reads both lanes itself", () =>
  withDir((dir) => {
    standIns(dir, BOTH_DONE_AT_230254);
    assert.deepEqual(probe(dir, { LANE_PATH: ".github/workflows/pr-review-approved.yml", LANE_DONE_AT: "2026-11-28T23:03:00Z", REVIEW_RUN_ID: "1" }).outputs, {});
    assert.deepEqual(calls(dir), []);
  }));

test("a pair stop skips every later step of Rerun CI Status, and a pass skips none of the setup", () => {
  const steps = WORKFLOW.steps("rerun-ci-status").map(({ name }) => WORKFLOW.stepNamed("rerun-ci-status", name));
  assert.equal(steps[0].name, "Look at the other review lane", "the pair check is the first step");
  const stopped = {
    "steps.pair.outputs.later": "true",
    "steps.pair.outputs.read": "true",
    "steps.tip.outputs.sha": "",
    "steps.find.outputs.record": "",
    "steps.find.outputs.job-id": "",
    "steps.scan-upload.outputs.clean": "",
  };
  assert.deepEqual(
    steps.slice(1).filter((step) => step.if === "" || evaluate(step.if, stopped)).map(({ name }) => name),
    [],
  );
  const going = { ...stopped, "steps.pair.outputs.later": "", "steps.tip.outputs.sha": "a".repeat(40) };
  for (const name of ["Resolve main's tip", "Check out the re-run scripts", "Download standards", "Set up Node", "Check the kill switch", "Find the ci-status to re-run", "Log the API budget at the end"]) {
    const step = steps.find((each) => each.name === name);
    assert.ok(step.if === "" || evaluate(step.if, going), name);
  }
  assert.equal(steps.find(({ name }) => name === "Find the ci-status to re-run").env.HEAD_RUNS_FILE, steps[0].env.HEAD_RUNS_FILE, "the script reads the listing the pair check wrote");
});
