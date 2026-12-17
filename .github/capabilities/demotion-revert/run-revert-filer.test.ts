import assert from "node:assert/strict";
import { test } from "node:test";

import {
  BOT_LOGIN_PATTERN,
  shouldReportRedMain,
  validateRevertHandoff,
} from "./run-revert-filer.ts";

test("shouldReportRedMain admits only unrecovered, unexcused non-app red PR Require Checks runs on main", () => {
  const base = {
    name: "PR Require Checks",
    event: "schedule",
    conclusion: "failure",
    branch: "main",
    repo: "o/r",
    repository: "o/r",
    recovered: "false",
    excused: "false",
    senderId: "123",
    appSenderId: "999",
  };
  assert.equal(shouldReportRedMain(base), true);
  assert.equal(
    shouldReportRedMain({ ...base, event: "workflow_dispatch" }),
    true,
  );
  assert.equal(shouldReportRedMain({ ...base, event: "push" }), false);
  assert.equal(shouldReportRedMain({ ...base, recovered: "true" }), false);
  assert.equal(shouldReportRedMain({ ...base, excused: "true" }), false);
  assert.equal(shouldReportRedMain({ ...base, senderId: "999" }), false);
  assert.equal(shouldReportRedMain({ ...base, branch: "feat" }), false);
  assert.equal(shouldReportRedMain({ ...base, repo: "fork/r" }), false);
});

test("validateRevertHandoff accepts well-formed revert records and rejects malformed inputs", () => {
  const sha = "0123456789abcdef0123456789abcdef01234567";
  const commit = "fedcba9876543210fedcba9876543210fedcba98";
  const validEnv = {
    RUN_SHA: sha,
    REVERT_TITLE: `Restore unattended merging after revert of #42 at ${sha.slice(0, 12)}`,
    REVERT_BODY: `<!-- babysit-merge-demotion sha=${sha} signal=revert -->\nbody`,
    REVERT_COMMITS: commit,
  };
  assert.equal(validateRevertHandoff(validEnv), 0);
  assert.equal(validateRevertHandoff({ ...validEnv, RUN_SHA: "short" }), 1);
  assert.equal(validateRevertHandoff({ ...validEnv, REVERT_COMMITS: "" }), 1);
  assert.equal(
    validateRevertHandoff({ ...validEnv, REVERT_TITLE: "Post-merge revert" }),
    1,
  );
  assert.equal(BOT_LOGIN_PATTERN.test("melodic-bot[bot]"), true);
  assert.equal(BOT_LOGIN_PATTERN.test("not-a-bot"), false);
});
