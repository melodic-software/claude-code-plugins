// test-scope: .github/capabilities/upstream-changelog/run-write.ts .github/actions/run-upstream-write/action.yml
import assert from "node:assert/strict";
import { test } from "node:test";

import { buildWriteCommand, main } from "./run-write.ts";

test("buildWriteCommand resolves all four write modes and main fails closed on unknown mode", () => {
  assert.equal(buildWriteCommand({ WRITE_MODE: "native-push" }), null);
  assert.equal(buildWriteCommand({ GH_TOKEN: "tok", WRITE_MODE: "unknown" }), null);
  assert.equal(main({ WRITE_MODE: "native-push" }), 0);
  assert.equal(main({ GH_TOKEN: "tok", WRITE_MODE: "unknown" }), 1);

  const np = buildWriteCommand({
    GH_TOKEN: "tok",
    WRITE_MODE: "native-push",
    RELEASE: "2.1.0",
    BASE_SHA: "abc",
    MODE_ARG: "summary",
  });
  assert.equal(np?.script, ".base/.github/scripts/upstream-apply-changelog/native-baseline-publish.mjs");
  assert.equal(np?.arg, "push");
  assert.equal(np?.extraEnv.BASELINE_SUMMARY, "summary");

  const npub = buildWriteCommand({
    GH_TOKEN: "tok",
    WRITE_MODE: "native-publish",
    RELEASE: "2.1.0",
    MODE_ARG: "head1",
    REPORT: "rep",
  });
  assert.equal(npub?.arg, "publish");
  assert.equal(npub?.extraEnv.BASELINE_REPORT, "rep");

  const pb = buildWriteCommand({
    GH_TOKEN: "tok",
    WRITE_MODE: "push-branches",
    RELEASE: "2.1.0",
    BASE_SHA: "abc",
    MODE_ARG: "1",
    RUNNER_TEMP: "/tmp/r",
    GITHUB_WORKSPACE: "/ws",
  });
  assert.equal(pb?.arg, "push");
  assert.equal(pb?.extraEnv.REPO_DIR, "/ws/.base");

  const pub = buildWriteCommand({
    GH_TOKEN: "tok",
    WRITE_MODE: "publish",
    RELEASE: "2.1.0",
    BASE_SHA: "abc",
    MODE_ARG: "{}",
    RUNNER_TEMP: "/tmp/r",
  });
  assert.equal(pub?.arg, "publish");
  assert.equal(pub?.extraEnv.HEADS, "{}");
});
