// test-scope: .github/actions/check-trusted-trigger/fixtures/api-run-reconciler-schedule.json .github/actions/check-trusted-trigger/fixtures/trusted-actors.json .github/workflows/post-merge-test-mutation.yml
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { afterEach, test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { readOutputs } from "../../actions/check-kill-switch/fixtures/read-outputs.mjs";
import { evaluateScheduleRerun, main } from "./check-schedule-rerun.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const FIXTURES = path.resolve(HERE, "../../actions/check-trusted-trigger/fixtures");
const REAL_SCHEDULE_RUN = JSON.parse(readFileSync(path.join(FIXTURES, "api-run-reconciler-schedule.json"), "utf8"));
const TRUSTED_FIXTURE = JSON.parse(readFileSync(path.join(FIXTURES, "trusted-actors.json"), "utf8"));
const TRUSTED_HUMAN = TRUSTED_FIXTURE.actors.find((actor) => actor.kind === "human");
const TRUSTED_BOT = TRUSTED_FIXTURE.actors.find((actor) => actor.kind === "bot");
const TRUSTED_LIST = {
  humans: new Set(TRUSTED_FIXTURE.actors.filter((actor) => actor.kind === "human").map((actor) => actor.id)),
  ids: new Set(TRUSTED_FIXTURE.actors.map((actor) => actor.id)),
};

const dirs = [];
afterEach(() => {
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function fakeGitHub(runPayload) {
  return async (method, route) => {
    if (method === "GET" && route === `/repos/${REAL_SCHEDULE_RUN.repository.full_name}/actions/runs/${REAL_SCHEDULE_RUN.id}`) {
      return runPayload;
    }
    throw new Error(`unexpected route: ${method} ${route}`);
  };
}

test("schedule re-run by a listed human proceeds using real schedule run shape", async () => {
  const rerunPayload = {
    ...REAL_SCHEDULE_RUN,
    run_attempt: 2,
    triggering_actor: { login: TRUSTED_HUMAN.login, id: TRUSTED_HUMAN.id, type: "User" },
  };
  const result = await evaluateScheduleRerun({
    eventName: "schedule",
    repository: REAL_SCHEDULE_RUN.repository.full_name,
    runId: String(REAL_SCHEDULE_RUN.id),
    runAttempt: "2",
    list: TRUSTED_LIST,
    deniedIds: new Set([TRUSTED_BOT.id]),
    github: fakeGitHub(rerunPayload),
  });
  assert.deepEqual(result, { proceed: "true", reason: "ok" });
});

test("schedule re-run by a listed bot or denied actor stops fail-closed", async () => {
  const botRerun = {
    ...REAL_SCHEDULE_RUN,
    run_attempt: 2,
    triggering_actor: { login: TRUSTED_BOT.login, id: TRUSTED_BOT.id, type: "Bot" },
  };
  assert.deepEqual(
    await evaluateScheduleRerun({
      eventName: "schedule",
      repository: REAL_SCHEDULE_RUN.repository.full_name,
      runId: String(REAL_SCHEDULE_RUN.id),
      runAttempt: "2",
      list: TRUSTED_LIST,
      github: fakeGitHub(botRerun),
    }),
    { proceed: "false", reason: "untrusted-rerunner" },
  );

  const deniedHumanRerun = {
    ...REAL_SCHEDULE_RUN,
    run_attempt: 2,
    triggering_actor: { login: TRUSTED_HUMAN.login, id: TRUSTED_HUMAN.id, type: "User" },
  };
  assert.deepEqual(
    await evaluateScheduleRerun({
      eventName: "schedule",
      repository: REAL_SCHEDULE_RUN.repository.full_name,
      runId: String(REAL_SCHEDULE_RUN.id),
      runAttempt: "2",
      list: TRUSTED_LIST,
      deniedIds: new Set([TRUSTED_HUMAN.id]),
      github: fakeGitHub(deniedHumanRerun),
    }),
    { proceed: "false", reason: "untrusted-rerunner" },
  );
});

test("main loads trusted-actors.json from STANDARDS_DIR and writes GITHUB_OUTPUT", async () => {
  const dir = tempDir("schedule-rerun-");
  dirs.push(dir);
  const standardsDir = path.join(dir, "standards");
  const actorsDir = path.join(standardsDir, "components/trusted-actors");
  mkdirSync(actorsDir, { recursive: true });
  writeFileSync(path.join(actorsDir, "trusted-actors.json"), JSON.stringify(TRUSTED_FIXTURE));
  const outputPath = path.join(dir, "github-output");
  writeFileSync(outputPath, "");

  const rerunPayload = {
    ...REAL_SCHEDULE_RUN,
    run_attempt: 2,
    triggering_actor: { login: TRUSTED_HUMAN.login, id: TRUSTED_HUMAN.id, type: "User" },
  };
  const result = await main({
    env: {
      GITHUB_EVENT_NAME: "schedule",
      GITHUB_REPOSITORY: REAL_SCHEDULE_RUN.repository.full_name,
      GITHUB_RUN_ID: String(REAL_SCHEDULE_RUN.id),
      GITHUB_RUN_ATTEMPT: "2",
      STANDARDS_DIR: standardsDir,
      DENIED_ACTOR_IDS: String(TRUSTED_BOT.id),
      GITHUB_OUTPUT: outputPath,
    },
    github: fakeGitHub(rerunPayload),
  });
  assert.deepEqual(result, { proceed: "true", reason: "ok" });
  assert.deepEqual(readOutputs(readFileSync(outputPath, "utf8")), { proceed: "true", reason: "ok" });
});

test("post-merge-test-mutation.yml sparse-checks out lib/ and wires workflow_dispatch + schedule re-run gates", () => {
  const workflow = readFileSync(path.resolve(HERE, "../../workflows/post-merge-test-mutation.yml"), "utf8");
  const checkRange = workflow.slice(workflow.indexOf("  check-range:"), workflow.indexOf("  check-key-credit:"));
  assert.match(checkRange, /\/\.github\/scripts\/lib\//);
  assert.match(checkRange, /\/\.github\/scripts\/post-merge-test-mutation\/check-schedule-rerun\.mjs/);
  assert.match(checkRange, /id: who\n\s+if: steps\.kill\.outputs\.proceed == 'true' && github\.event_name == 'workflow_dispatch'/);
  assert.match(
    checkRange,
    /id: who-rerun\n\s+if: steps\.kill\.outputs\.proceed == 'true' && github\.event_name == 'schedule' && github\.run_attempt != '1'/,
  );
  assert.match(
    checkRange,
    /\(steps\.who\.outcome == 'skipped' \|\| steps\.who\.outputs\.proceed == 'true'\)\n\s+&& \(steps\.who-rerun\.outcome == 'skipped' \|\| steps\.who-rerun\.outputs\.proceed == 'true'\)/,
  );
});
