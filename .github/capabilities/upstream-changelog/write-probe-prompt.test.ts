// test-scope: .github/capabilities/upstream-changelog/write-probe-prompt.ts .github/workflows/_upstream-apply-changelog-scrub.yml
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { buildProbePrompt, main } from "./write-probe-prompt.ts";

test("buildProbePrompt includes capture-probe.mjs, /proc/self/environ, and prompt path", () => {
  const prompt = buildProbePrompt("/tmp/probe.md");
  assert.ok(
    prompt.includes(
      "    node .base/.github/scripts/upstream-apply-changelog/capture-probe.mjs\n",
    ),
  );
  assert.ok(prompt.includes("    /proc/self/environ\n"));
  assert.ok(prompt.includes("    /tmp/probe.md\n"));
});

test("main writes prompt file and fails when PROMPT_FILE is unset", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-probe-prompt-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const promptFile = path.join(dir, "probe.md");

  assert.equal(main({ PROMPT_FILE: promptFile }), 0);
  assert.equal(readFileSync(promptFile, "utf8"), buildProbePrompt(promptFile));
  assert.equal(main({}), 1);
});
