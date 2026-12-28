// test-scope: .github/capabilities/plugin-release/run-release-plugins.ts .github/capabilities/plugin-release/dist-release-pipeline.ts .github/capabilities/plugin-release/dist-git-adapter.ts .github/capabilities/plugin-release/dist-publisher.ts .github/capabilities/plugin-release/marketplace-projector.ts .github/capabilities/plugin-release/release-planner.ts .github/package.json .github/scripts/lib/step-runtime.mjs .github/scripts/plugin-bundles.ts scripts/plugin-bundles/package.json scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/tree-digest.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { runReleasePlugins } from "./run-release-plugins.ts";

test("runReleasePlugins captures released count, skipped plugins, warnings, and step summary", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-test-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const ghOut = path.join(temp, "github-output.txt");
  const summaryPath = path.join(temp, "summary.md");
  const outChunks: string[] = [];
  const errChunks: string[] = [];

  const rc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut, GITHUB_STEP_SUMMARY: summaryPath },
    () => ({
      status: 0,
      stdout: "alpha: 1.0.0 -> 1.0.1 (patch) from 1 fragment(s): .changes/alpha/fix.md\n",
      stderr: "release-plugins.sh: skipped gamma: invalid bump\n",
    }),
    {
      writeStdout: (chunk) => outChunks.push(chunk),
      writeStderr: (chunk) => errChunks.push(chunk),
    },
  );

  assert.equal(rc, 0);
  const outputs = fs.readFileSync(ghOut, "utf8");
  assert.match(outputs, /^released=1$/mu);
  assert.match(outputs, /^skipped=gamma$/mu);
  assert.match(outChunks.join(""), /::warning::Skipped gamma:/u);
  assert.match(errChunks.join(""), /skipped gamma/u);
  const summary = fs.readFileSync(summaryPath, "utf8");
  assert.match(summary, /Plugins released:\*\* 1/u);
  assert.match(summary, /\| `alpha` \| 1\.0\.0 \| 1\.0\.1 \| patch \|/u);
  assert.match(summary, /Skipped \(validation failed\):\*\* `gamma`/u);
});

test("runReleasePlugins emits notice when nothing released and nothing skipped, writes summary, and propagates failure exit code", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-empty-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const ghOut = path.join(temp, "github-output.txt");
  const emptySummary = path.join(temp, "empty-summary.md");
  const failSummary = path.join(temp, "fail-summary.md");
  const outChunks: string[] = [];

  const okRc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut, GITHUB_STEP_SUMMARY: emptySummary },
    () => ({ status: 0, stdout: "", stderr: "" }),
    { writeStdout: (c) => outChunks.push(c), writeStderr: () => {} },
  );
  assert.equal(okRc, 0);
  assert.match(outChunks.join(""), /::notice::No fragment on main asks for a release/u);
  assert.match(fs.readFileSync(emptySummary, "utf8"), /No actionable fragments pending on `main`/u);

  const failRc = runReleasePlugins(
    { RUNNER_TEMP: temp, GITHUB_OUTPUT: ghOut, GITHUB_STEP_SUMMARY: failSummary },
    () => ({ status: 2, stdout: "", stderr: "boom\n" }),
    { writeStdout: () => {}, writeStderr: () => {} },
  );
  assert.equal(failRc, 2);
  assert.match(fs.readFileSync(failSummary, "utf8"), /exited 2/u);
});

test("runReleasePlugins falls back when dist is absent or unpinned, emits dist-sha on bootstrap, and records dist pipeline throws cleanly", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "release-plugins-dist-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const ghOut = path.join(temp, "github-output.txt");
  const summaryPath = path.join(temp, "summary.md");
  const outChunks: string[] = [];
  let runnerCalls = 0;

  const fallbackRc = runReleasePlugins(
    {
      RUNNER_TEMP: temp,
      GITHUB_OUTPUT: ghOut,
      GITHUB_STEP_SUMMARY: summaryPath,
      DIST_PUBLISH: "true",
    },
    () => {
      runnerCalls += 1;
      return {
        status: 0,
        stdout: "alpha: 1.0.0 -> 1.0.1 (patch) from 1 fragment(s): .changes/alpha/fix.md\n",
        stderr: "",
      };
    },
    {
      writeStdout: (chunk) => outChunks.push(chunk),
      writeStderr: () => {},
      runDistPipeline: () => ({
        mode: "fallback-no-dist",
        distSha: null,
        releasedCount: 0,
        stdout: "",
        stderr: "",
      }),
    },
  );
  assert.equal(fallbackRc, 0);
  assert.equal(runnerCalls, 1);
  assert.match(outChunks.join(""), /falling back to fragment-only release/u);

  const unpinnedRc = runReleasePlugins(
    {
      RUNNER_TEMP: temp,
      GITHUB_OUTPUT: ghOut,
      GITHUB_STEP_SUMMARY: summaryPath,
      DIST_PUBLISH: "true",
    },
    () => {
      runnerCalls += 1;
      return { status: 0, stdout: "", stderr: "" };
    },
    {
      writeStdout: (chunk) => outChunks.push(chunk),
      writeStderr: () => {},
      runDistPipeline: () => ({
        mode: "fallback-unpinned",
        distSha: null,
        releasedCount: 0,
        stdout: "",
        stderr: "",
      }),
    },
  );
  assert.equal(unpinnedRc, 0);
  assert.equal(runnerCalls, 2);
  assert.match(outChunks.join(""), /not yet pinned to git-subdir SHAs/u);

  const distSha = "3333333333333333333333333333333333333333";
  const distOut = path.join(temp, "github-output-dist.txt");
  const distSummary = path.join(temp, "summary-dist.md");
  const bootRc = runReleasePlugins(
    {
      RUNNER_TEMP: temp,
      GITHUB_OUTPUT: distOut,
      GITHUB_STEP_SUMMARY: distSummary,
      BOOTSTRAP_DIST: "true",
    },
    () => {
      throw new Error("legacy runner should not run during bootstrap");
    },
    {
      writeStdout: () => {},
      writeStderr: () => {},
      runDistPipeline: () => ({
        mode: "bootstrapped",
        distSha,
        releasedCount: 0,
        stdout: `Bootstrapped refs/heads/dist at ${distSha} (96 plugins).\n`,
        stderr: "",
      }),
    },
  );
  assert.equal(bootRc, 0);
  const emitted = fs.readFileSync(distOut, "utf8");
  assert.match(emitted, /^released=0$/mu);
  assert.match(emitted, new RegExp(`^dist-sha=${distSha}$`, "mu"));
  assert.match(fs.readFileSync(distSummary, "utf8"), /refs\/heads\/dist/u);

  const throwSummary = path.join(temp, "summary-throw.md");
  const errChunks: string[] = [];
  const secretToken = "ghs_super_secret_dist_token";
  const throwRc = runReleasePlugins(
    {
      RUNNER_TEMP: temp,
      GITHUB_OUTPUT: distOut,
      GITHUB_STEP_SUMMARY: throwSummary,
      DIST_PUBLISH: "true",
      GH_TOKEN: secretToken,
    },
    () => {
      throw new Error("legacy runner should not run on dist pipeline error");
    },
    {
      writeStdout: () => {},
      writeStderr: (chunk) => errChunks.push(chunk),
      runDistPipeline: () => {
        throw new Error(`push failed using ${secretToken}`);
      },
    },
  );
  assert.equal(throwRc, 1);
  assert.equal(errChunks.join("").includes(secretToken), false);
  assert.match(errChunks.join(""), /\[REDACTED\]/u);
  assert.equal(
    fs.readFileSync(path.join(temp, "release-errors.txt"), "utf8").includes(secretToken),
    false,
  );
  assert.match(fs.readFileSync(throwSummary, "utf8"), /dist-release-pipeline.*exited 1/u);
});
