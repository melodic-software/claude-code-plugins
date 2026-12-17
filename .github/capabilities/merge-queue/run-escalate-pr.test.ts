// test-scope: .github/capabilities/merge-queue/run-escalate-pr.ts .github/capabilities/merge-queue/pr-escalation-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/actions/log-api-budget/rate-guard.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import type { EscalatePrRequest, PrEscalationPort } from "./pr-escalation-publisher.ts";
import {
  parseEscalationPayload,
  renderEscalationBody,
  runEscalatePrCli,
} from "./run-escalate-pr.ts";

test("runEscalatePrCli publishes sticky escalation comment and needs-human label", async () => {
  const captured: EscalatePrRequest[] = [];
  const publisher: PrEscalationPort = {
    async escalatePr(request) {
      captured.push(request);
      return Object.freeze({
        prNumber: request.prNumber,
        commentAction: "created",
        commentId: 901,
        label: "needs-human",
        labelAdded: true,
      });
    },
  };
  const stdout: string[] = [];
  const result = await runEscalatePrCli(
    {
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      WR_RUN_URL: "https://github.com/melodic-software/claude-code-plugins/actions/runs/50079927212",
      ESCALATION_JSON: JSON.stringify({
        prNumber: 22431,
        headBranch: "feat/ci-tweak",
        headSha: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        reason: "protected-files",
        protectedFiles: [".github/workflows/ci.yml"],
        failingCheckNames: ["Test Node"],
        removalReason: "failed_checks",
        detail: "PR #22431 touches protected file(s): .github/workflows/ci.yml",
      }),
    },
    {
      publisher,
      writeStdout: (text) => stdout.push(text),
    },
  );

  assert.equal(result.prNumber, 22431);
  assert.equal(result.commentAction, "created");
  assert.equal(captured.length, 1);
  assert.equal(captured[0].dedupeKey, "merge-queue-unblock-escalation");
  assert.equal(
    captured[0].fingerprint,
    "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa:protected-files:failed_checks",
  );
  assert.match(captured[0].body, /\.github\/workflows\/ci\.yml/);
  assert.match(captured[0].body, /Test Node/);
  assert.match(captured[0].body, /50079927212/);
  assert.equal(JSON.parse(stdout.join("")).commentId, 901);
});

test("parseEscalationPayload rejects invalid payloads and renderEscalationBody handles files-truncated", () => {
  assert.throws(() => parseEscalationPayload("{}"), /prNumber/);
  assert.throws(
    () => parseEscalationPayload(JSON.stringify({ prNumber: 5, reason: "other" })),
    /Unsupported escalation reason/,
  );

  const payload = parseEscalationPayload(
    JSON.stringify({
      prNumber: 9,
      headBranch: "feat/huge",
      headSha: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      reason: "files-truncated",
      protectedFiles: [],
      failingCheckNames: [],
      removalReason: "failed_checks",
      detail: "Changed files list was truncated.",
    }),
  );
  const body = renderEscalationBody(payload, "");
  assert.match(body, /files-truncated/);
  assert.match(body, /Changed files list was truncated/);
});
