// test-scope: .github/capabilities/demotion-revert/run-revert-filer.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import {
  chmodSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import {
  BOT_LOGIN_PATTERN,
  fileRevertDemotionIssue,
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
    REVERT_TITLE: `Re-land or confirm the revert of #42 at ${sha.slice(0, 12)}`,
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

test("fileRevertDemotionIssue sets Work status needs-triage and Priority critical, never needs-human", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "revert-filer-test-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const payloadFile = path.join(dir, "field-payload.json");
  const issueResponseFile = path.join(dir, "issue-response.json");
  writeFileSync(
    issueResponseFile,
    JSON.stringify({
      number: 42,
      state: "open",
      type: {
        color: "red",
        description: "An unexpected problem or behavior",
        is_enabled: true,
        name: "Bug",
      },
    }),
    "utf8",
  );
  const ghStub = path.join(dir, "gh");
  writeFileSync(
    ghStub,
    `#!/usr/bin/env bash
set -euo pipefail
case "$*" in
  *"repos/o/r/issues "*)
    jq_expr=""
    while [[ $# -gt 0 ]]; do
      if [[ "$1" == "--jq" && $# -ge 2 ]]; then
        jq_expr="$2"
        shift 2
        continue
      fi
      shift
    done
    if [[ -z "$jq_expr" ]]; then
      cat "${issueResponseFile}"
    else
      jq -r "$jq_expr" "${issueResponseFile}"
    fi
    ;;
  *"repos/o/r/issues/42/issue-field-values"*)
    cat >"${payloadFile}"
    if [[ "\${FAIL_FIELD_WRITE:-}" == "1" ]]; then
      exit 1
    fi
    ;;
  *)
    printf 'unexpected gh call: %s\\n' "$*" >&2
    exit 2
    ;;
esac
`,
    "utf8",
  );
  chmodSync(ghStub, 0o755);

  const sha = "0123456789abcdef0123456789abcdef01234567";
  const baseEnv = {
    ...process.env,
    PATH: `${dir}${path.delimiter}${process.env.PATH ?? ""}`,
    GITHUB_REPOSITORY: "o/r",
    RUN_SHA: sha,
    REVERT_TITLE: `Re-land or confirm the revert of #42 at ${sha.slice(0, 12)}`,
    REVERT_BODY: `<!-- babysit-merge-demotion sha=${sha} signal=revert -->\nbody`,
  };

  let out = "";
  t.mock.method(process.stdout, "write", (chunk: string | Uint8Array) => {
    out += String(chunk);
    return true;
  });

  const okCode = fileRevertDemotionIssue(baseEnv);
  assert.equal(okCode, 0);
  const posted = JSON.parse(readFileSync(payloadFile, "utf8")) as {
    issue_field_values: { field_id: number; value: string }[];
  };
  assert.deepEqual(posted, {
    issue_field_values: [
      { field_id: 48484079, value: "needs-triage" },
      { field_id: 49622037, value: "critical" },
    ],
  });
  assert.doesNotMatch(JSON.stringify(posted), /needs-human/u);

  out = "";
  const failCode = fileRevertDemotionIssue({
    ...baseEnv,
    FAIL_FIELD_WRITE: "1",
  });
  assert.equal(failCode, 1);
  assert.match(
    out,
    /::error::revert record #42 was filed without Work status needs-triage/u,
  );
});
