// test-scope: .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/scripts/lib/org-issue-fields.ts .github/scripts/lib/package.json .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs .github/scripts/lib/step-runtime.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import { blockerDedupeMarker, createBlockerIssuePublisher } from "./blocker-issue-publisher.ts";
import { DEFAULT_MERGE_QUEUE_POLICY } from "./config.ts";
import type { GitHubClient } from "./github-queue-reader.ts";

const DEFAULT_BLOCKER_POLICY = DEFAULT_MERGE_QUEUE_POLICY.releaseCircuitBreaker.blockerIssue;

interface RecordedCall {
  readonly method: string;
  readonly path: string;
  readonly body: unknown;
  readonly headers: Record<string, string> | undefined;
}

test("publishBlocker creates a locked Bug issue with bypass label, org fields, and dispatches triage", async () => {
  const calls: RecordedCall[] = [];
  const github: GitHubClient = async (method, path, body, headers) => {
    calls.push({ method, path, body, headers });
    if (method === "GET" && path.includes("/issues?")) {
      return [];
    }
    if (method === "POST" && path.endsWith("/issues")) {
      return { number: 22999, type: { name: "Bug" } };
    }
    return null;
  };

  const publisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github,
  });
  const result = await publisher.publishBlocker(
    {
      dedupeKey: "release-circuit-breaker:release/plugins",
      title: "Release circuit breaker tripped for PR #22430",
      body: "Check Plugins failed twice in merge_group.",
      fingerprint: "sha-abc123",
    },
    DEFAULT_BLOCKER_POLICY,
  );

  assert.deepEqual(result, {
    action: "created",
    issueNumber: 22999,
    locked: true,
    triageDispatched: true,
    warnings: [],
  });

  const createCall = calls.find((c) => c.method === "POST" && c.path.endsWith("/issues"));
  assert.ok(createCall);
  const createBody = createCall.body as {
    title: string;
    body: string;
    type: string;
    labels: string[];
  };
  assert.equal(createBody.type, "Bug");
  assert.equal(createBody.labels, undefined);

  const customCalls: RecordedCall[] = [];
  const customPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path, body, headers) => {
      customCalls.push({ method, path, body, headers });
      if (method === "GET" && path.includes("/issues?")) return [];
      if (method === "POST" && path.endsWith("/issues"))
        return { number: 23000, type: { name: "Bug" } };
      return null;
    },
  });
  await customPublisher.publishBlocker(
    {
      dedupeKey: "release-circuit-breaker:release/plugins",
      title: "Release circuit breaker tripped for PR #22431",
      body: "Check Plugins failed twice in merge_group.",
    },
    { ...DEFAULT_BLOCKER_POLICY, bypassLabel: "custom-bypass" },
  );
  const customCreate = customCalls.find((c) => c.method === "POST" && c.path.endsWith("/issues"));
  assert.ok(customCreate);
  assert.deepEqual((customCreate.body as { labels: string[] }).labels, ["custom-bypass"]);
  assert.ok(
    createBody.body.startsWith(blockerDedupeMarker("release-circuit-breaker:release/plugins")),
  );
  assert.ok(createBody.body.includes("<!-- merge-queue-blocker-fingerprint sha-abc123 -->"));

  const fieldsCall = calls.find((c) => c.path.endsWith("/issues/22999/issue-field-values"));
  assert.ok(fieldsCall);
  assert.equal(fieldsCall.headers?.["X-GitHub-Api-Version"], "2026-03-10");
  const fieldValues = (
    fieldsCall.body as { issue_field_values: { field_id: number; value: string }[] }
  ).issue_field_values;
  assert.equal(fieldValues.length, 2);
  assert.equal(fieldValues[0]?.value, "needs-triage");
  assert.equal(fieldValues[1]?.value, "critical");
  assert.ok(Number.isSafeInteger(fieldValues[0]?.field_id) && fieldValues[0].field_id > 0);
  assert.ok(Number.isSafeInteger(fieldValues[1]?.field_id) && fieldValues[1].field_id > 0);

  const lockIdx = calls.findIndex(
    (c) => c.method === "PUT" && c.path.endsWith("/issues/22999/lock"),
  );
  const dispatchIdx = calls.findIndex((c) =>
    c.path.endsWith("/actions/workflows/on-issue-triage.yml/dispatches"),
  );
  assert.ok(lockIdx >= 0 && dispatchIdx > lockIdx, "issue must be locked before triage dispatch");
  assert.deepEqual(calls[dispatchIdx]?.body, {
    ref: "main",
    inputs: { "issue-number": "22999" },
  });
});

test("publishBlocker deduplicates open issues and skips duplicate fingerprint comments", async () => {
  const marker = blockerDedupeMarker("release-plugins");
  const fp = "<!-- merge-queue-blocker-fingerprint head-1 -->";
  const commentsPosted: unknown[] = [];

  const github: GitHubClient = async (method, path, body) => {
    if (method === "GET" && path.includes("/issues?")) {
      return [
        {
          number: 22800,
          state: "open",
          user: { login: "github-actions[bot]" },
          body: `${marker}\n${fp}\n\nInitial report`,
        },
      ];
    }
    if (method === "POST" && path.endsWith("/comments")) {
      commentsPosted.push(body);
      return { id: 1 };
    }
    if (method === "GET" && path.includes("/comments")) {
      return [];
    }
    return null;
  };

  const publisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github,
  });

  const sameFp = await publisher.publishBlocker(
    {
      dedupeKey: "release-plugins",
      title: "Ignored title",
      body: "Ignored",
      fingerprint: "head-1",
      updateComment: "Still broken",
    },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.deepEqual(sameFp, {
    action: "existing-open",
    issueNumber: 22800,
    commented: false,
    warnings: [],
  });
  assert.equal(commentsPosted.length, 0);

  const newFp = await publisher.publishBlocker(
    {
      dedupeKey: "release-plugins",
      title: "Ignored title",
      body: "Ignored",
      fingerprint: "head-2",
      updateComment: "New failure on head-2",
    },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.deepEqual(newFp, {
    action: "existing-open",
    issueNumber: 22800,
    commented: true,
    warnings: [],
  });
  assert.equal(commentsPosted.length, 1);
});

test("publishBlocker skips triage dispatch if lock fails, respects muted issues, and reopens completed ones", async () => {
  const dispatched: string[] = [];
  const lockFailPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path) => {
      if (method === "GET") return [];
      if (method === "POST" && path.endsWith("/issues")) return { number: 23001 };
      if (method === "PUT" && path.endsWith("/lock")) throw new Error("lock forbidden");
      if (path.includes("/dispatches")) dispatched.push(path);
      return null;
    },
  });
  const lockFailRes = await lockFailPublisher.publishBlocker(
    { dedupeKey: "k1", title: "T", body: "B" },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(lockFailRes.action, "created");
  if (lockFailRes.action === "created") {
    assert.equal(lockFailRes.locked, false);
    assert.equal(lockFailRes.triageDispatched, false);
    assert.equal(dispatched.length, 0);
    assert.ok(lockFailRes.warnings.some((w) => w.includes("lock")));
  }

  const mutedPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async () => [
      {
        number: 23002,
        state: "closed",
        state_reason: "not_planned",
        user: { login: "github-actions[bot]" },
        body: `${blockerDedupeMarker("k2")}\n\nOld`,
      },
    ],
  });
  const mutedRes = await mutedPublisher.publishBlocker(
    { dedupeKey: "k2", title: "T", body: "B" },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.deepEqual(mutedRes, { action: "muted", issueNumber: 23002, stateReason: "not_planned" });

  const patched: unknown[] = [];
  const reopenPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path, body) => {
      if (method === "GET" && path.includes("/issues?")) {
        return [
          {
            number: 23003,
            state: "closed",
            state_reason: "completed",
            user: { login: "github-actions[bot]" },
            body: `${blockerDedupeMarker("k3")}\n\nOld`,
          },
        ];
      }
      if (method === "PATCH") patched.push(body);
      return null;
    },
  });
  const reopenRes = await reopenPublisher.publishBlocker(
    { dedupeKey: "k3", title: "T", body: "B again" },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(reopenRes.action, "reopened");
  assert.deepEqual(patched, [{ state: "open", state_reason: "reopened" }]);
});

test("closeResolvedBlocker closes open blocker issues on recovery and respects autoCloseOnMerge=false", async () => {
  const calls: { method: string; path: string; body: unknown }[] = [];
  const publisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path, body) => {
      calls.push({ method, path, body });
      if (method === "GET") {
        return [
          {
            number: 22999,
            state: "open",
            user: { login: "github-actions[bot]" },
            body: `${blockerDedupeMarker("release-plugins")}\n\nBlocked`,
          },
        ];
      }
      return null;
    },
  });

  const disabled = await publisher.closeResolvedBlocker(
    { dedupeKey: "release-plugins", resolutionComment: "Merged" },
    { ...DEFAULT_BLOCKER_POLICY, autoCloseOnMerge: false },
  );
  assert.deepEqual(disabled, { action: "disabled", closedIssues: [], warnings: [] });
  assert.equal(calls.length, 0);

  const closed = await publisher.closeResolvedBlocker(
    { dedupeKey: "release-plugins", resolutionComment: "Release PR #22430 merged cleanly." },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.deepEqual(closed, { action: "closed", closedIssues: [22999], warnings: [] });
  assert.ok(
    calls.some(
      (c) =>
        c.method === "PATCH" &&
        c.path.endsWith("/issues/22999") &&
        (c.body as { state: string }).state === "closed",
    ),
  );
});

test("publishBlocker warns when Issue Type is missing, handles pull_request: null and mixed open/muted matches, and tolerates reopen label failures", async () => {
  const missingTypePublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path) => {
      if (method === "GET") return [];
      if (method === "POST" && path.endsWith("/issues")) return { number: 23010 };
      return null;
    },
  });
  const missingTypeRes = await missingTypePublisher.publishBlocker(
    { dedupeKey: "missing-type", title: "T", body: "B" },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(missingTypeRes.action, "created");
  if (missingTypeRes.action === "created") {
    assert.ok(missingTypeRes.warnings.some((w) => w.includes('without Issue Type "Bug"')));
  }

  const mixedPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path) => {
      if (method === "GET" && path.includes("/issues?")) {
        return [
          {
            number: 23011,
            state: "closed",
            state_reason: "not_planned",
            pull_request: null,
            user: { login: "github-actions[bot]" },
            body: `${blockerDedupeMarker("mixed-key")}\n\nMuted old`,
          },
          {
            number: 23012,
            state: "open",
            pull_request: null,
            user: { login: "github-actions[bot]" },
            body: `${blockerDedupeMarker("mixed-key")}\n\nOpen newer`,
          },
        ];
      }
      return null;
    },
  });
  const mixedRes = await mixedPublisher.publishBlocker(
    { dedupeKey: "mixed-key", title: "T", body: "B" },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(mixedRes.action, "existing-open");
  if (mixedRes.action === "existing-open") {
    assert.equal(mixedRes.issueNumber, 23012);
  }

  const reopenLabelFailPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path) => {
      if (method === "GET" && path.includes("/issues?")) {
        return [
          {
            number: 23020,
            state: "closed",
            state_reason: "completed",
            pull_request: null,
            user: { login: "github-actions[bot]" },
            body: `${blockerDedupeMarker("reopen-label-fail")}\n\nClosed`,
          },
        ];
      }
      if (method === "POST" && path.endsWith("/labels")) {
        throw new Error("label 422");
      }
      return null;
    },
  });
  const reopenRes = await reopenLabelFailPublisher.publishBlocker(
    { dedupeKey: "reopen-label-fail", title: "T", body: "B" },
    { ...DEFAULT_BLOCKER_POLICY, bypassLabel: "custom-bypass" },
  );
  assert.equal(reopenRes.action, "reopened");
  if (reopenRes.action === "reopened") {
    assert.equal(reopenRes.locked, true);
    assert.equal(reopenRes.triageDispatched, true);
    assert.ok(reopenRes.warnings.some((w) => w.includes("could not add labels")));
  }
});

test("closeResolvedBlocker reports failed when open blocker close errors, and marker sanitization rejects empty/punctuation-only keys and collapses double hyphens", async () => {
  const failingCloser = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method) => {
      if (method === "GET") {
        return [
          {
            number: 23030,
            state: "open",
            user: { login: "github-actions[bot]" },
            body: `${blockerDedupeMarker("close-fail")}\n\nBlocked`,
          },
        ];
      }
      throw new Error("500 server error");
    },
  });
  const res = await failingCloser.closeResolvedBlocker(
    { dedupeKey: "close-fail", resolutionComment: "   " },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(res.action, "failed");
  assert.deepEqual(res.closedIssues, []);
  assert.equal(res.warnings.length, 1);

  assert.equal(
    blockerDedupeMarker("foo--bar-->baz"),
    "<!-- merge-queue-blocker key=foo-bar-baz -->",
  );
  assert.throws(() => blockerDedupeMarker("---"), /at least one identifier character/u);
  assert.throws(() => blockerDedupeMarker("!!!"), /at least one identifier character/u);
});

test("publishBlocker syncBody updates issue title and body on open fingerprint changes and closed reopens", async () => {
  const marker = blockerDedupeMarker("release-circuit-breaker:release/plugins");
  const patches: { path: string; body: unknown }[] = [];

  const openPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, apiPath, body) => {
      if (method === "GET" && apiPath.includes("/issues?")) {
        return [
          {
            number: 24001,
            state: "open",
            user: { login: "github-actions[bot]" },
            body: `${marker}\n<!-- merge-queue-blocker-fingerprint base1:head1:ejection -->\n\nOld base1 body`,
          },
        ];
      }
      if (method === "GET" && apiPath.includes("/comments")) {
        return [];
      }
      if (method === "PATCH") {
        patches.push({ path: apiPath, body });
      }
      return null;
    },
  });

  const openRes = await openPublisher.publishBlocker(
    {
      dedupeKey: "release-circuit-breaker:release/plugins",
      title: "Updated title on base2",
      body: "New base2 body",
      fingerprint: "base2:head2:ejection",
      updateComment: "Retripped on base2",
      syncBody: true,
    },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(openRes.action, "existing-open");
  assert.equal(patches.length, 1);
  const openPatchBody = patches[0]?.body as { title: string; body: string };
  assert.equal(openPatchBody.title, "Updated title on base2");
  assert.ok(openPatchBody.body.includes("New base2 body"));
  assert.ok(
    openPatchBody.body.includes("<!-- merge-queue-blocker-fingerprint base2:head2:ejection -->"),
  );

  const reopenPatches: { path: string; body: unknown }[] = [];
  const reopenPublisher = createBlockerIssuePublisher({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, apiPath, body) => {
      if (method === "GET" && apiPath.includes("/issues?")) {
        return [
          {
            number: 24002,
            state: "closed",
            state_reason: "completed",
            user: { login: "github-actions[bot]" },
            body: `${marker}\n<!-- merge-queue-blocker-fingerprint old -->\n\nStale Monday body`,
          },
        ];
      }
      if (method === "PATCH") {
        reopenPatches.push({ path: apiPath, body });
      }
      return null;
    },
  });

  const reopenRes = await reopenPublisher.publishBlocker(
    {
      dedupeKey: "release-circuit-breaker:release/plugins",
      title: "Wednesday release blocked",
      body: "Fresh Wednesday body",
      fingerprint: "base3:head3:ejection",
      syncBody: true,
    },
    DEFAULT_BLOCKER_POLICY,
  );
  assert.equal(reopenRes.action, "reopened");
  assert.equal(reopenPatches.length, 1);
  const patchBody = reopenPatches[0]?.body as {
    state: string;
    state_reason: string;
    title: string;
    body: string;
  };
  assert.equal(patchBody.state, "open");
  assert.equal(patchBody.state_reason, "reopened");
  assert.equal(patchBody.title, "Wednesday release blocked");
  assert.ok(patchBody.body.includes("Fresh Wednesday body"));
});

test("publishBlocker reads closed issues newest first and files a new blocker when no page holds the marker", async () => {
  const filler = Array.from({ length: 100 }, () => ({ pull_request: {} }));
  const publish = async (matchPage: number) => {
    const pages: string[] = [];
    const publisher = createBlockerIssuePublisher({
      repository: "melodic-software/claude-code-plugins",
      github: async (method, path) => {
        if (method === "GET" && path.includes("state=closed")) {
          pages.push(path);
          if (pages.length !== matchPage) return filler;
          const user = { login: "github-actions[bot]" };
          return [{ number: 7, state: "closed", user, body: blockerDedupeMarker("deep") }];
        }
        if (method === "GET") return [];
        return path.endsWith("/issues") ? { number: 8, type: { name: "Bug" } } : null;
      },
    });
    const request = { dedupeKey: "deep", title: "T", body: "B" };
    const { action } = await publisher.publishBlocker(request, DEFAULT_BLOCKER_POLICY);
    return { action, reads: pages.length, first: pages[0] };
  };

  const found = await publish(3);
  assert.equal(found.action, "reopened");
  assert.equal(found.reads, 3);
  assert.match(String(found.first), /&sort=created&direction=desc&/u);
  assert.equal((await publish(0)).action, "created");
});
