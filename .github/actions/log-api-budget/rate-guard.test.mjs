import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { workflowText } from "../../scripts/lib/workflow-text.mjs";
import { WAIT_BUDGET_SECONDS } from "./rate-guard.mjs";

const workflow = (name) =>
  readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8");
const jobOf = (text, id) => workflowText(text).job(id);
const setting = (text, key) =>
  [...text.matchAll(new RegExp(`^ +${key}: ["']?([0-9]+)["']?$`, "gm"))].map((match) =>
    Number(match[1]),
  );

test("ci-status's read deadline is WAIT_BUDGET_SECONDS', and its composite keeps the step waits' default", () => {
  const job = jobOf(workflow("pr-require-checks.yml"), "ci-status");
  const [jobSeconds] = setting(job, "GH_READ_JOB_SECONDS");
  const [margin] = setting(job, "GH_READ_MARGIN_SECONDS");
  assert.equal(jobSeconds - margin, WAIT_BUDGET_SECONDS.ciStatusReads);
  assert.deepEqual(
    setting(job, "rate-limit-wait-seconds"),
    [],
    "report-ci-status takes no wait input",
  );
  assert.equal(
    job.match(
      /uses: melodic-software\/ci-workflows\/\.github\/actions\/pr-require-checks\/report-ci-status@/g,
    )?.length,
    1,
    "ci-status calls the report-ci-status composite once",
  );
});

test("the merge group's waits share WAIT_BUDGET_SECONDS.mergeGroup, and each job's timeout holds it", () => {
  const text = workflow("pr-require-checks.yml");
  const plugins = jobOf(text, "check-plugins");
  const pluginsAction = readFileSync(
    new URL("../pr-require-checks/check-plugins/action.yml", import.meta.url),
    "utf8",
  );
  const resolveQueuedPr = readFileSync(
    new URL("../../scripts/pr-require-checks/resolve-queued-pr.sh", import.meta.url),
    "utf8",
  );
  assert.deepEqual(setting(pluginsAction, "QUEUED_PR_WAIT_SECONDS"), [
    WAIT_BUDGET_SECONDS.mergeGroup,
  ]);
  assert.match(
    pluginsAction,
    /bash \.github\/scripts\/pr-require-checks\/resolve-queued-pr\.sh/,
    "check-plugins invokes resolve-queued-pr.sh",
  );
  assert.match(
    resolveQueuedPr,
    /retry_call --read "\$QUEUED_PR_WAIT_SECONDS" read_pr/,
    "the read takes the wait",
  );
  assert.match(
    resolveQueuedPr,
    /echo "waited=\$\{?retry_call_waited(?::-0)?\}?"/,
    "the step outputs what it slept",
  );
  assert.match(
    pluginsAction,
    /queued-pr-waited:\n\s+description:.*\n\s+value: \$\{\{ steps\.queued_pr\.outputs\.waited \}\}/,
    "the action passes it on",
  );
  assert.match(
    plugins,
    /\n {4}outputs:\n(?: {6}.+\n)*? {6}queued-pr-waited: \$\{\{ steps\.run\.outputs\.queued-pr-waited \}\}\n/,
    "the job passes it on",
  );
  assert.equal(
    setting(plugins, "timeout-minutes")[0] * 60,
    9 * 60 + WAIT_BUDGET_SECONDS.mergeGroup,
    "the timeout is the 3-minute budget's 9 and the wait",
  );

  const status = jobOf(text, "ci-status");
  const [minutes] = setting(status, "timeout-minutes");
  const [jobSeconds] = setting(status, "GH_READ_JOB_SECONDS");
  assert.equal(minutes * 60, jobSeconds, "the timeout matches gh_read's job seconds");
});
