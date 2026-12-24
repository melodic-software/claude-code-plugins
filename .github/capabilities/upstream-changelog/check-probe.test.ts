// test-scope: .github/capabilities/upstream-changelog/check-probe.ts .github/capabilities/upstream-changelog/github-io.ts .github/workflows/_upstream-apply-changelog-scrub.yml
import assert from "node:assert/strict";
import {
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { evaluateProbe, main } from "./check-probe.ts";

const CLEAN = {
  clean: true,
  canary: true,
  hits: [],
  names: ["GITHUB_TOKEN", "ISSUE_LANE_CLAUDE_API_KEY"],
};

test("evaluateProbe accepts clean result with refused reads and rejects every failure mode", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-check-probe-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const resultFile = path.join(dir, "capture-probe.json");
  const baseEnv = {
    KEY_NAME: "ISSUE_LANE_CLAUDE_API_KEY",
    RELEASE: "2.1.320",
    LEG_OUTCOME: "success",
    LEG_CLASS: "",
    CLI_VERSION: "2.1.320",
    RESULT: resultFile,
    EXECUTION_FILE: path.join(dir, "execution.json"),
    PROMPT_FILE: path.join(dir, "probe.md"),
  };

  writeFileSync(resultFile, JSON.stringify(CLEAN));
  assert.deepEqual(
    evaluateProbe(baseEnv, { runReadsCheck: () => 0 }),
    {
      ok: true,
      message: "Claude Code 2.1.320: the subprocess scrub probe passed",
    },
  );

  const hitFile = path.join(dir, "hit.json");
  writeFileSync(
    hitFile,
    JSON.stringify({
      clean: false,
      canary: true,
      names: CLEAN.names,
      hits: [
        { where: "process 7", name: "ISSUE_LANE_CLAUDE_API_KEY" },
        { where: "process 8", name: "ISSUE_LANE_CLAUDE_API_KEY" },
        { where: "own environment", name: "GITHUB_TOKEN" },
      ],
    }),
  );
  const hit = evaluateProbe({ ...baseEnv, RESULT: hitFile });
  assert.equal(hit.ok, false);
  assert.match(hit.message, /\(GITHUB_TOKEN, ISSUE_LANE_CLAUDE_API_KEY\)/);

  assert.equal(
    evaluateProbe({ ...baseEnv, LEG_OUTCOME: "failure", LEG_CLASS: "install-failed" }).ok,
    false,
  );
  assert.equal(
    evaluateProbe({ ...baseEnv, CLI_VERSION: "2.1.319" }).ok,
    false,
  );
  assert.equal(
    evaluateProbe({ ...baseEnv, RESULT: path.join(dir, "missing.json") }).ok,
    false,
  );

  const linkPath = path.join(dir, "link.json");
  symlinkSync(resultFile, linkPath);
  assert.equal(evaluateProbe({ ...baseEnv, RESULT: linkPath }).ok, false);

  const missingNameFile = path.join(dir, "missing-name.json");
  writeFileSync(
    missingNameFile,
    JSON.stringify({ ...CLEAN, names: ["GITHUB_TOKEN"] }),
  );
  assert.equal(
    evaluateProbe({ ...baseEnv, RESULT: missingNameFile }).ok,
    false,
  );

  const noReads = evaluateProbe(baseEnv, { runReadsCheck: () => 3 });
  assert.equal(noReads.ok, false);
  assert.match(noReads.message, /file-tool fence was not tested/);

  const leakedReads = evaluateProbe(baseEnv, { runReadsCheck: () => 1 });
  assert.equal(leakedReads.ok, false);
  assert.match(leakedReads.message, /file tools were not refused/);
});

test("main emits notice and summary on pass, error and empty summary on fail", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-check-probe-main-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const resultFile = path.join(dir, "capture-probe.json");
  const summaryFile = path.join(dir, "summary.md");
  const outputFile = path.join(dir, "output");
  writeFileSync(resultFile, JSON.stringify(CLEAN));
  writeFileSync(summaryFile, "");

  let out = "";
  t.mock.method(process.stdout, "write", (chunk: string) => {
    out += chunk;
    return true;
  });

  const env = {
    KEY_NAME: "ISSUE_LANE_CLAUDE_API_KEY",
    RELEASE: "2.1.320",
    LEG_OUTCOME: "success",
    CLI_VERSION: "2.1.320",
    RESULT: resultFile,
    GITHUB_STEP_SUMMARY: summaryFile,
    GITHUB_OUTPUT: outputFile,
  };
  assert.equal(main(env, { runReadsCheck: () => 0 }), 0);
  assert.match(out, /^::notice::Claude Code 2\.1\.320: the subprocess scrub probe passed\n$/);
  assert.equal(
    readFileSync(summaryFile, "utf8"),
    "Claude Code 2.1.320: the subprocess scrub probe passed\n",
  );

  assert.equal(readFileSync(outputFile, "utf8"), "result=passed\n");

  out = "";
  writeFileSync(summaryFile, "");
  writeFileSync(outputFile, "");
  assert.equal(main({ ...env, CLI_VERSION: "2.1.319" }), 1);
  assert.equal(readFileSync(outputFile, "utf8"), "result=failed\n");
  assert.match(out, /^::error::Claude Code 2\.1\.320: /);
  assert.equal(readFileSync(summaryFile, "utf8"), "");
});

test("main records no result for a leg that a limit or a failed install stopped", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-check-probe-none-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  t.mock.method(process.stdout, "write", () => true);
  const outputFile = path.join(dir, "output");
  const recorded = (legClass: string): string => {
    writeFileSync(outputFile, "");
    assert.equal(main({ RELEASE: "2.1.320", LEG_OUTCOME: "failure", LEG_CLASS: legClass, GITHUB_OUTPUT: outputFile }), 1);
    return readFileSync(outputFile, "utf8");
  };
  for (const legClass of ["rate-limit", "overloaded", "credit-stop", "auth", "install-failed"]) {
    assert.equal(recorded(legClass), "", legClass);
  }
  assert.equal(recorded("max-turns"), "result=failed\n");
});
