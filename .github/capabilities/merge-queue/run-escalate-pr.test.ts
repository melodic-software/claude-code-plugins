// test-scope: .github/capabilities/merge-queue/run-escalate-pr.ts .github/capabilities/merge-queue/pr-escalation-publisher.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/scripts/lib/step-runtime.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import type { PrEscalationPort } from "./pr-escalation-publisher.ts";
import {
  parseEscalationPayload,
  renderEscalationBody,
  runEscalatePrCli,
} from "./run-escalate-pr.ts";

type EscalateRequest = Parameters<PrEscalationPort["escalatePr"]>[0];

function findRepoRoot(startUrl: string): string {
  let dir = dirname(fileURLToPath(startUrl));
  while (true) {
    if (existsSync(join(dir, "docs", "conventions", "pr-pipeline.yaml")) || existsSync(join(dir, ".git"))) {
      return dir;
    }
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const PIPELINE_YAML_PATH = join(
  findRepoRoot(import.meta.url),
  "docs",
  "conventions",
  "pr-pipeline.yaml",
);

test("runEscalatePrCli publishes sticky escalation comment and defaults to needs-session label from pipeline config", async () => {
  const captured: EscalateRequest[] = [];
  const publisher: PrEscalationPort = {
    async escalatePr(request) {
      captured.push(request);
      return Object.freeze({
        prNumber: request.prNumber,
        commentAction: "created",
        commentId: 901,
        label: request.label ?? "needs-session",
        labelAdded: true,
      });
    },
  };
  const stdout: string[] = [];
  const result = await runEscalatePrCli(
    {
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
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
  assert.equal(result.label, "needs-session");
  assert.equal(captured.length, 1);
  const [escalation] = captured;
  assert.ok(escalation);
  assert.equal(escalation.label, "needs-session");
  assert.equal(escalation.dedupeKey, "merge-queue-unblock-escalation");
  assert.equal(
    escalation.fingerprint,
    "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa:protected-files:failed_checks",
  );
  assert.match(escalation.body, /\.github\/workflows\/ci\.yml/);
  assert.match(escalation.body, /Test Node/);
  assert.match(escalation.body, /50079927212/);
  assert.equal(JSON.parse(stdout.join("")).commentId, 901);
});

test("runEscalatePrCli honors configurable merge-queue.unblock.escalation-label override", async () => {
  const dir = mkdtempSync(join(tmpdir(), "escalate-pr-cfg-"));
  try {
    const cfgPath = join(dir, "pr-pipeline.yaml");
    writeFileSync(
      cfgPath,
      "version: 2\nmerge-queue:\n  unblock:\n    escalation-label: needs-human\n",
      "utf8",
    );
    const captured: EscalateRequest[] = [];
    const publisher: PrEscalationPort = {
      async escalatePr(request) {
        captured.push(request);
        return Object.freeze({
          prNumber: request.prNumber,
          commentAction: "created",
          commentId: 902,
          label: request.label ?? "",
          labelAdded: true,
        });
      },
    };
    const result = await runEscalatePrCli(
      {
        GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
        PIPELINE_CONFIG_FILE: cfgPath,
        ESCALATION_JSON: JSON.stringify({
          prNumber: 22432,
          headBranch: "feat/huge",
          headSha: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
          reason: "files-truncated",
          protectedFiles: [],
          failingCheckNames: [],
          removalReason: "failed_checks",
          detail: "Changed files list was truncated.",
        }),
      },
      {
        publisher,
        writeStdout: () => {},
      },
    );
    assert.equal(result.label, "needs-human");
    assert.equal(captured[0]?.label, "needs-human");
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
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
