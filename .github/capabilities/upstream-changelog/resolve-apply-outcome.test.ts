// test-scope: .github/capabilities/upstream-changelog/resolve-apply-outcome.ts .github/capabilities/upstream-changelog/github-io.ts .github/workflows/upstream-apply-changelog.yml
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { main, resolveApplyOutcome } from "./resolve-apply-outcome.ts";

test("resolveApplyOutcome follows fallback -> subscription -> key precedence for staged manifest", () => {
  const keyOnly = resolveApplyOutcome({
    KEY_RESULT: "success",
    KEY_MANIFEST: "art-key|aaa|bbb",
    SUB_RESULT: "skipped",
    FB_RESULT: "skipped",
  });
  assert.deepEqual(keyOnly, {
    anyRan: true,
    stagedManifest: "art-key|aaa|bbb",
    stagedArtifact: "art-key",
    laneClass: "",
    recordFailure: true,
    failureSuffix: "",
  });

  const subOverKey = resolveApplyOutcome({
    KEY_RESULT: "success",
    KEY_MANIFEST: "art-key|aaa|bbb",
    SUB_RESULT: "success",
    SUB_MANIFEST: "art-sub|ccc|ddd",
    FB_RESULT: "skipped",
  });
  assert.equal(subOverKey.stagedManifest, "art-sub|ccc|ddd");
  assert.equal(subOverKey.stagedArtifact, "art-sub");

  const fbEmptyOverridesSub = resolveApplyOutcome({
    KEY_RESULT: "success",
    KEY_MANIFEST: "art-key|aaa|bbb",
    SUB_RESULT: "success",
    SUB_MANIFEST: "art-sub|ccc|ddd",
    FB_RESULT: "failure",
    FB_MANIFEST: "",
    FB_CLASS: "max-turns",
  });
  assert.equal(fbEmptyOverridesSub.stagedManifest, "");
  assert.equal(fbEmptyOverridesSub.stagedArtifact, "");
  assert.equal(fbEmptyOverridesSub.laneClass, "max-turns");
  assert.equal(fbEmptyOverridesSub.recordFailure, true);
  assert.equal(fbEmptyOverridesSub.failureSuffix, "-max-turns");
});

test("resolveApplyOutcome suppresses record-failure for transient classes and when no leg ran", () => {
  for (const transient of ["rate-limit", "overloaded", "credit-stop", "auth", "install-failed"]) {
    const out = resolveApplyOutcome({
      KEY_RESULT: "failure",
      KEY_CLASS: transient,
      SUB_RESULT: "skipped",
      FB_RESULT: "skipped",
    });
    assert.equal(out.recordFailure, false, transient);
  }

  const noneRan = resolveApplyOutcome({
    KEY_RESULT: "skipped",
    SUB_RESULT: "skipped",
    FB_RESULT: "skipped",
  });
  assert.equal(noneRan.anyRan, false);
  assert.equal(noneRan.recordFailure, false);
});

test("main writes flat outputs to GITHUB_OUTPUT", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-outcome-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const ghOut = path.join(dir, "gh-out");
  writeFileSync(ghOut, "");

  assert.equal(
    main({
      KEY_RESULT: "failure",
      KEY_CLASS: "timeout",
      SUB_RESULT: "skipped",
      FB_RESULT: "skipped",
      GITHUB_OUTPUT: ghOut,
    }),
    0,
  );
  assert.equal(
    readFileSync(ghOut, "utf8"),
    [
      "any-ran=true",
      "staged-manifest=",
      "staged-artifact=",
      "lane-class=timeout",
      "record-failure=true",
      "failure-suffix=",
      "",
    ].join("\n"),
  );
});
