// test-scope: .github/capabilities/merge-queue/pr-escalation-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import type { GitHubClient } from "./github-queue-reader.ts";
import {
  createPrEscalationPublisher,
  escalationFingerprintMarker,
  escalationStickyMarker,
} from "./pr-escalation-publisher.ts";

test("escalatePr creates sticky comment and adds needs-human label when absent", async () => {
  const calls: { method: string; path: string; body: unknown }[] = [];
  const github: GitHubClient = async (method, path, body) => {
    calls.push({ method, path, body });
    if (method === "GET" && path.includes("/comments")) return [];
    if (method === "POST" && path.endsWith("/comments")) return { id: 777 };
    if (method === "GET" && path.includes("/labels")) return [{ name: "bug" }];
    return null;
  };

  const publisher = createPrEscalationPublisher({
    repository: "melodic-software/claude-code-plugins",
    github,
  });

  const result = await publisher.escalatePr({
    prNumber: 22510,
    dedupeKey: "merge-queue-ejection",
    fingerprint: "sha-111",
    body: "PR touched protected files and could not be auto-unblocked.",
  });

  assert.deepEqual(result, {
    prNumber: 22510,
    commentAction: "created",
    commentId: 777,
    label: "needs-human",
    labelAdded: true,
  });

  const postComment = calls.find((c) => c.method === "POST" && c.path.endsWith("/comments"));
  assert.ok(postComment);
  const bodyText = (postComment.body as { body: string }).body;
  assert.ok(bodyText.includes(escalationStickyMarker("merge-queue-ejection")));
  assert.ok(bodyText.includes(escalationFingerprintMarker("sha-111")));

  const addLabel = calls.find((c) => c.method === "POST" && c.path.endsWith("/labels"));
  assert.deepEqual(addLabel?.body, { labels: ["needs-human"] });
});

test("escalatePr skips comment write when fingerprint matches and updates sticky comment when fingerprint changes", async () => {
  const marker = escalationStickyMarker("merge-queue-ejection");
  const fpOld = escalationFingerprintMarker("sha-111");
  const mutations: { method: string; path: string; body: unknown }[] = [];

  const github: GitHubClient = async (method, path, body) => {
    if (method !== "GET") {
      mutations.push({ method, path, body });
    }
    if (method === "GET" && path.includes("/comments")) {
      return [
        {
          id: 901,
          user: { login: "github-actions[bot]" },
          body: `${marker}\n${fpOld}\n\nOld text\n`,
        },
      ];
    }
    return null;
  };

  const publisher = createPrEscalationPublisher({
    repository: "melodic-software/claude-code-plugins",
    github,
  });

  const unchanged = await publisher.escalatePr({
    prNumber: 22510,
    dedupeKey: "merge-queue-ejection",
    fingerprint: "sha-111",
    body: "Same incident",
    existingLabels: ["Needs-Human"],
  });
  assert.deepEqual(unchanged, {
    prNumber: 22510,
    commentAction: "unchanged",
    commentId: 901,
    label: "needs-human",
    labelAdded: false,
  });
  assert.equal(mutations.length, 0);

  const updated = await publisher.escalatePr({
    prNumber: 22510,
    dedupeKey: "merge-queue-ejection",
    fingerprint: "sha-222",
    body: "New failure on sha-222",
    existingLabels: ["needs-human"],
  });
  assert.deepEqual(updated, {
    prNumber: 22510,
    commentAction: "updated",
    commentId: 901,
    label: "needs-human",
    labelAdded: false,
  });
  assert.equal(mutations.length, 1);
  assert.equal(mutations[0]?.method, "PATCH");
  assert.equal(
    mutations[0]?.path,
    "/repos/melodic-software/claude-code-plugins/issues/comments/901",
  );
});

test("escalatePr ignores comments from non-bot actors and supports custom label", async () => {
  const calls: { method: string; path: string }[] = [];
  const publisher = createPrEscalationPublisher({
    repository: "melodic-software/claude-code-plugins",
    escalationLabel: "needs-owner-decision",
    github: async (method, path) => {
      calls.push({ method, path });
      if (method === "GET" && path.includes("/comments")) {
        return [
          {
            id: 55,
            user: { login: "outside-user" },
            body: `${escalationStickyMarker("stranded")}\n\nSpoofed`,
          },
        ];
      }
      if (method === "POST" && path.endsWith("/comments")) return { id: 56 };
      return null;
    },
  });

  const res = await publisher.escalatePr({
    prNumber: 42,
    dedupeKey: "stranded",
    body: "Stranded PR",
    existingLabels: [],
  });
  assert.equal(res.commentAction, "created");
  assert.equal(res.commentId, 56);
  assert.equal(res.label, "needs-owner-decision");
  assert.equal(res.labelAdded, true);
  assert.equal(
    calls.some((c) => c.method === "PATCH"),
    false,
  );
});

test("escalatePr validates prNumber, anchors marker matching on line 1, filters blank botLogins, supports empty label opt-out, and sanitizes double hyphens", async () => {
  const calls: { method: string; path: string }[] = [];
  const publisher = createPrEscalationPublisher({
    repository: "melodic-software/claude-code-plugins",
    botLogins: ["", "github-actions[bot]"],
    github: async (method, path) => {
      calls.push({ method, path });
      if (method === "GET" && path.includes("/comments")) {
        return [
          {
            id: 60,
            user: null,
            body: `${escalationStickyMarker("stranded")}\n\nNull user`,
          },
          {
            id: 61,
            user: { login: "github-actions[bot]" },
            body: `Quoted log line:\n${escalationStickyMarker("stranded")}\n`,
          },
        ];
      }
      if (method === "POST" && path.endsWith("/comments")) return { id: 62 };
      return null;
    },
  });

  await assert.rejects(
    () =>
      publisher.escalatePr({
        prNumber: 0,
        dedupeKey: "stranded",
        body: "Bad PR",
      }),
    RangeError,
  );

  const res = await publisher.escalatePr({
    prNumber: 77,
    dedupeKey: "stranded",
    body: "Real escalation",
    label: "",
  });
  assert.equal(res.commentAction, "created");
  assert.equal(res.commentId, 62);
  assert.equal(res.label, "");
  assert.equal(res.labelAdded, false);
  assert.equal(
    calls.some((c) => c.path.endsWith("/labels")),
    false,
  );

  assert.equal(
    escalationStickyMarker("a--b-->c"),
    "<!-- merge-queue-escalation key=a-b-c -->",
  );
  assert.throws(() => escalationStickyMarker("---"), /at least one identifier character/u);
});
