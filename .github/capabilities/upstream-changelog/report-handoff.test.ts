// test-scope: .github/capabilities/upstream-changelog/report-handoff.ts .github/capabilities/upstream-changelog/github-io.ts .github/workflows/_upstream-apply-changelog-leg.yml
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { formatHandoffNotice, main } from "./report-handoff.ts";

test("formatHandoffNotice formats key auth, key credit-stop, and subscription handoffs", () => {
  assert.deepEqual(
    formatHandoffNotice({ LEG: "key", RELEASE: "2.1.318", LANE_CLASS: "auth" }),
    {
      level: "warning",
      line: "the API refused ISSUE_LANE_CLAUDE_API_KEY (class auth); the owner must replace the secret, and apply-changelog-subscription runs release 2.1.318 on the subscription token",
    },
  );
  assert.deepEqual(
    formatHandoffNotice({
      LEG: "key",
      RELEASE: "2.1.318",
      LANE_CLASS: "credit-stop",
    }),
    {
      level: "warning",
      line: "ISSUE_LANE_CLAUDE_API_KEY hit a credit stop (class credit-stop); apply-changelog-subscription runs release 2.1.318 on the subscription token",
    },
  );
  assert.deepEqual(
    formatHandoffNotice({
      LEG: "subscription",
      RELEASE: "2.1.318",
      HANDOFF_REASON: "limit-stop",
    }),
    {
      level: "notice",
      line: "ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN handed off (limit-stop); apply-changelog-fallback runs release 2.1.318 on FALLBACK_CLAUDE_CODE_OAUTH_TOKEN",
    },
  );
  assert.equal(formatHandoffNotice({ LEG: "fallback", RELEASE: "2.1.318" }), null);
});

test("main writes step summary line matching stdout annotation", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-handoff-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const summary = path.join(dir, "summary.md");
  writeFileSync(summary, "");
  let stdout = "";
  t.mock.method(process.stdout, "write", (chunk: string) => {
    stdout += chunk;
    return true;
  });

  assert.equal(
    main({
      LEG: "key",
      RELEASE: "2.1.318",
      LANE_CLASS: "credit-stop",
      GITHUB_STEP_SUMMARY: summary,
    }),
    0,
  );
  assert.match(stdout, /^::warning::ISSUE_LANE_CLAUDE_API_KEY hit a credit stop/);
  assert.equal(readFileSync(summary, "utf8"), stdout.replace(/^::warning::/, ""));
});
