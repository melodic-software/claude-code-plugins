// test-scope: .github/capabilities/demotion-revert/issue-publisher.ts .github/scripts/lib/org-issue-fields.ts .github/scripts/lib/package.json .github/capabilities/demotion-revert/run-gate.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import {
  ISSUE_FIELDS_API_VERSION,
  ORG_ISSUE_FIELD_IDS,
} from "../../scripts/lib/org-issue-fields.ts";
import { createIssue, type GhRunner, runGhCommand, setIssueFields } from "./issue-publisher.ts";

test("createIssue builds gh args with type, labels, title, and body", () => {
  const seen: (readonly string[])[] = [];
  const runGh: GhRunner = (args) => {
    seen.push(args);
    return { status: 0, stdout: "42 Bug\n", stderr: "" };
  };
  const result = createIssue({
    repo: "o/r",
    type: "Bug",
    labels: ["recurring"],
    title: "Revert title",
    body: "Revert body",
    runGh,
  });
  assert.deepEqual(result, { ok: true, number: "42", returnedType: "Bug" });
  assert.equal(seen.length, 1);
  assert.ok(seen[0]?.includes("labels[]=recurring"));
  assert.ok(seen[0]?.includes("type=Bug"));
});

test("setIssueFields retries with Title-cased triage fields when GitHub refuses lowercase values", () => {
  const payloads: string[] = [];
  const headers: string[] = [];
  const runGh: GhRunner = (args, options) => {
    const hIdx = args.indexOf("-H");
    if (hIdx >= 0) headers.push(args[hIdx + 1] ?? "");
    const input = options?.input ?? "";
    payloads.push(input);
    if (input.includes('"value":"small"')) {
      return { status: 1, stdout: "", stderr: "" };
    }
    return { status: 0, stdout: "", stderr: "" };
  };

  const ok = setIssueFields({
    repo: "o/r",
    issueNumber: "7",
    fields: {
      workStatus: "needs-triage",
      priority: "critical",
      size: "small",
      risk: "low",
      uncertainty: "known",
    },
    runGh,
  });
  assert.equal(ok, true);
  assert.equal(payloads.length, 2);
  assert.deepEqual(headers, [
    `X-GitHub-Api-Version: ${ISSUE_FIELDS_API_VERSION}`,
    `X-GitHub-Api-Version: ${ISSUE_FIELDS_API_VERSION}`,
  ]);
  assert.deepEqual(JSON.parse(payloads[0] ?? "{}"), {
    issue_field_values: [
      { field_id: ORG_ISSUE_FIELD_IDS.workStatus, value: "needs-triage" },
      { field_id: ORG_ISSUE_FIELD_IDS.priority, value: "critical" },
      { field_id: ORG_ISSUE_FIELD_IDS.size, value: "small" },
      { field_id: ORG_ISSUE_FIELD_IDS.risk, value: "low" },
      { field_id: ORG_ISSUE_FIELD_IDS.uncertainty, value: "known" },
    ],
  });
  assert.deepEqual(JSON.parse(payloads[1] ?? "{}"), {
    issue_field_values: [
      { field_id: ORG_ISSUE_FIELD_IDS.workStatus, value: "needs-triage" },
      { field_id: ORG_ISSUE_FIELD_IDS.priority, value: "critical" },
      { field_id: ORG_ISSUE_FIELD_IDS.size, value: "Small" },
      { field_id: ORG_ISSUE_FIELD_IDS.risk, value: "Low" },
      { field_id: ORG_ISSUE_FIELD_IDS.uncertainty, value: "Known" },
    ],
  });
});

test("setIssueFields does not retry when only workStatus and priority are sent", () => {
  let calls = 0;
  const ok = setIssueFields({
    repo: "o/r",
    issueNumber: "7",
    fields: { workStatus: "needs-triage", priority: "critical" },
    runGh: () => {
      calls += 1;
      return { status: 1, stdout: "", stderr: "" };
    },
  });
  assert.equal(ok, false);
  assert.equal(calls, 1);
});

test("runGhCommand handles paginated stdout exceeding Node's 1 MiB default maxBuffer", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "gh-maxbuf-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const stub = path.join(dir, "gh");
  writeFileSync(
    stub,
    `#!/usr/bin/env bash\npython3 -c 'import sys; sys.stdout.write("x" * (2 * 1024 * 1024))'\n`,
    "utf8",
  );
  chmodSync(stub, 0o755);

  const res = runGhCommand(["api", "repos/o/r/issues"], {
    env: { ...process.env, PATH: `${dir}:${process.env.PATH ?? ""}`, RUNNER_TEMP: "" },
  });
  assert.equal(res.status, 0);
  assert.equal(res.stdout.length, 2 * 1024 * 1024);
});
