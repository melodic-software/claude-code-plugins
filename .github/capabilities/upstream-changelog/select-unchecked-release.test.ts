// test-scope: .github/capabilities/upstream-changelog/select-unchecked-release.ts .github/capabilities/upstream-changelog/preflight.ts .github/capabilities/upstream-changelog/github-io.ts .github/scripts/upstream-apply-changelog/upstream-apply-changelog.mjs .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-scrub.yml .github/workflows/_upstream-apply-changelog-native.yml
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { workflowText } from "../../scripts/lib/workflow-text.mjs";
import { main, selectRelease } from "./select-unchecked-release.ts";

const RELEASE = "2.1.350";
const ENV = { EVENT_NAME: "schedule", GITHUB_REPOSITORY: "o/r" };
const MAIN = { head_branch: "main", head_repository_id: 1, repository_id: 1 };
const FORK = { head_branch: "main", head_repository_id: 2, repository_id: 1 };

const npm = (version: unknown, status = 200): typeof fetch =>
  (async () => new Response(JSON.stringify({ version }), { status })) as typeof fetch;

function artifacts(passed: object[], failed: object[]) {
  const paths: string[] = [];
  const listArtifacts = async (url: string): Promise<unknown> => {
    paths.push(url);
    return { artifacts: url.endsWith(`name=on-claude-code-release-passed-${RELEASE}`) ? passed : failed };
  };
  return { paths, listArtifacts };
}

const upload = (workflowRun: object, expired = false): object => ({ expired, workflow_run: workflowRun });

const picked = async (passed: object[], failed: object[]): Promise<boolean> =>
  (await selectRelease(ENV, { fetchImpl: npm(RELEASE), listArtifacts: artifacts(passed, failed).listArtifacts })).proceed;

test("a schedule takes a release until it passes once or fails twice on main", async () => {
  assert.equal(await picked([], []), true);
  assert.equal(await picked([upload(MAIN)], []), false, "it passed");
  assert.equal(await picked([], [upload(MAIN)]), true, "one failure is tried again");
  assert.equal(await picked([], [upload(MAIN), upload(MAIN)]), false, "two failures stop it");
  assert.equal(await picked([upload(FORK)], []), true, "a fork's artifact is not a result");
  assert.equal(await picked([upload(MAIN, true)], []), true, "an expired artifact is not a result");
});

test("a schedule asks for both results of the npm latest release by name", async () => {
  const { paths, listArtifacts } = artifacts([], []);
  await selectRelease(ENV, { fetchImpl: npm(RELEASE), listArtifacts });
  assert.deepEqual(
    paths,
    ["passed", "failed"].map((result) => `/repos/o/r/actions/artifacts?per_page=100&name=on-claude-code-release-${result}-${RELEASE}`),
  );
});

test("a run started by hand checks its release again and reads nothing", async () => {
  const { paths, listArtifacts } = artifacts([upload(MAIN)], []);
  const manual = { ...ENV, EVENT_NAME: "workflow_dispatch", RELEASE_INPUT: RELEASE };
  assert.equal((await selectRelease(manual, { fetchImpl: npm("0"), listArtifacts })).proceed, true);
  assert.deepEqual(paths, []);
  await assert.rejects(selectRelease({ ...manual, RELEASE_INPUT: "latest" }), /MAJOR\.MINOR\.PATCH/);
});

test("a read that fails stops the run and starts no check", async () => {
  const dir = mkdtempSync(path.join(tmpdir(), "select-unchecked-release-"));
  try {
    const output = path.join(dir, "output");
    const listArtifacts = async (): Promise<unknown> => {
      throw new Error("GET artifacts answered 502");
    };
    for (const deps of [{ fetchImpl: npm("", 503) }, { fetchImpl: npm("next") }, { fetchImpl: npm(RELEASE), listArtifacts }]) {
      writeFileSync(output, "");
      assert.equal(await main({ ...ENV, GITHUB_OUTPUT: output }, deps), 1);
      assert.equal(readFileSync(output, "utf8"), "");
    }
    assert.equal(await main({ ...ENV, GITHUB_OUTPUT: output }, { fetchImpl: npm(RELEASE), listArtifacts: artifacts([], []).listArtifacts }), 0);
    assert.equal(readFileSync(output, "utf8"), `proceed=true\nrelease=${RELEASE}\n`);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const workflow = (name: string) => workflowText(readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8"));

test("the result is passed only when both checks passed, and failed only when a check ran and failed", () => {
  const caller = workflow("on-claude-code-release.yml");
  for (const [file, job] of [["_upstream-apply-changelog-scrub.yml", "verify-env-scrub"], ["_upstream-apply-changelog-native.yml", "check-claude-function-flags"]] as const) {
    assert.equal(workflow(file).outputs(job).passed, "${{ steps.check.outcome == 'success' }}", file);
  }
  const { env, text } = caller.stepNamed("record-result", "Write the result");
  for (const job of ["verify-env-scrub", "verify-env-scrub-subscription", "verify-env-scrub-fallback"]) {
    assert.ok(env.SCRUB_PASSED.includes(`needs.${job}.outputs.passed == 'true'`), job);
  }
  assert.equal(
    workflow("_upstream-apply-changelog-scrub.yml").outputs("verify-env-scrub").failed,
    `\${{ steps.check.outcome == 'failure' && !contains(fromJSON('["rate-limit","overloaded","credit-stop","auth","install-failed"]'), steps.probe.outputs.lane-class) }}`,
  );
  for (const job of ["verify-env-scrub", "verify-env-scrub-subscription", "verify-env-scrub-fallback"]) {
    assert.ok(env.SCRUB_FAILED.includes(`needs.${job}.outputs.failed == 'true'`), job);
  }
  assert.equal(workflow("_upstream-apply-changelog-native.yml").outputs("check-claude-function-flags").failed, "${{ steps.check.outcome == 'failure' }}");
  assert.equal(env.FLAGS_PASSED, "${{ needs.check-release-surfaces.outputs.passed == 'true' }}");
  assert.equal(env.FLAGS_FAILED, "${{ needs.check-release-surfaces.outputs.failed == 'true' }}");
  const script = text.slice(text.indexOf("run: |\n") + 7).replace(/^ {10}/gm, "");
  const dir = mkdtempSync(path.join(tmpdir(), "record-result-"));
  try {
    const output = path.join(dir, "output");
    for (const [scrub, scrubFailed, flags, flagsFailed, result] of [
      ["true", "false", "true", "false", "passed"],
      ["false", "true", "true", "false", "failed"],
      ["false", "true", "false", "false", "failed"],
      ["true", "false", "false", "true", "failed"],
      ["false", "false", "false", "true", "failed"],
      ["true", "false", "false", "false", "unfinished"],
      ["false", "false", "true", "false", "unfinished"],
      ["", "", "", "", "unfinished"],
    ]) {
      writeFileSync(output, "");
      const run = spawnSync("bash", ["-e", "-c", script], {
        encoding: "utf8",
        env: { PATH: process.env.PATH, RUNNER_TEMP: dir, GITHUB_OUTPUT: output, RELEASE, SCRUB_PASSED: scrub, SCRUB_FAILED: scrubFailed, FLAGS_PASSED: flags, FLAGS_FAILED: flagsFailed },
      });
      assert.equal(run.status, 0, run.stderr);
      assert.equal(readFileSync(output, "utf8"), `result=${result}\n`);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
  assert.equal(caller.stepNamed("record-result", "Upload the result").inputs.name, "on-claude-code-release-${{ steps.result.outputs.result }}-${{ needs.select-release.outputs.release }}");
  assert.equal(caller.stepNamed("record-result", "Upload the result").if, "steps.result.outputs.result != 'unfinished'");
  assert.equal(caller.stepNamed("record-result", "Fail when a check did not pass").if, "steps.result.outputs.result != 'passed'");
});
