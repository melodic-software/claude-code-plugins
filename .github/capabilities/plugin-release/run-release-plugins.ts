import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary, runScript, setOutputs } from "../../scripts/lib/step-runtime.mjs";
import { createNodeFsPort, createNodeGitPort } from "../../scripts/plugin-bundles.ts";
import { createDistGitPublishPort, fetchDistCommit, redactSecret } from "./dist-git-adapter.ts";
import {
  DEFAULT_DIST_AUTHOR_EMAIL,
  DEFAULT_DIST_AUTHOR_NAME,
} from "./dist-publisher.ts";
import type { DistReleasePipelineResult } from "./dist-release-pipeline.ts";
import { createRepoFileDeleter, runDistReleasePipeline } from "./dist-release-pipeline.ts";

export interface ReleasePluginsEnv {
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly MAIN_SHA?: string | undefined;
  readonly REBUILD?: string | undefined;
  readonly BOOTSTRAP_DIST?: string | undefined;
  readonly DIST_PUBLISH?: string | undefined;
  readonly RELEASE_DATE?: string | undefined;
}

export interface ReleaseCommandResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
  readonly distSha?: string | null | undefined;
  readonly runnerLabel?: string | undefined;
}

export interface ReleasePluginsIo {
  readonly writeStdout?: ((text: string) => void) | undefined;
  readonly writeStderr?: ((text: string) => void) | undefined;
  readonly runDistPipeline?: ((env: ReleasePluginsEnv) => DistReleasePipelineResult) | undefined;
}

const RELEASED_LINE_RE = /^([^:]+): ([^ ]+) -> ([^ ]+)(?: \(([a-z]+)\))?/u;
const BUMP_NONE_LINE_RE = /^([^:]+): no release; deleted \d+ bump: none fragment\(s\):/u;

const envWithoutToken = (): NodeJS.ProcessEnv => {
  const { GH_TOKEN: _omit, ...rest } = process.env;
  return rest;
};

const renderReleaseStepSummary = (
  stdout: string,
  skippedNames: readonly string[],
  status: number,
  distSha?: string | null,
  runnerLabel = "scripts/release-plugins.sh",
): string => {
  const lines = ["### Release Publish Plugins: Build", ""];
  if (status !== 0) {
    lines.push(`- **Outcome:** Failed (\`${runnerLabel}\` exited ${status}).`);
    return lines.join("\n");
  }
  const released: { plugin: string; oldVer: string; newVer: string; bump: string }[] = [];
  const bumpNone: string[] = [];
  for (const raw of stdout.split(/\r?\n/u)) {
    const rel = RELEASED_LINE_RE.exec(raw);
    if (rel) {
      const [, plugin = "", oldVer = "", newVer = "", bump = "-"] = rel;
      released.push({ plugin, oldVer, newVer, bump });
      continue;
    }
    const bumpNonePlugin = BUMP_NONE_LINE_RE.exec(raw)?.[1];
    if (bumpNonePlugin) {
      bumpNone.push(bumpNonePlugin);
    }
  }
  if (released.length > 0) {
    lines.push(
      `- **Plugins released:** ${released.length}`,
      "",
      "| Plugin | Old | New | Bump |",
      "|---|---|---|---|",
      ...released.map((r) => `| \`${r.plugin}\` | ${r.oldVer} | ${r.newVer} | ${r.bump} |`),
    );
  } else if (distSha) {
    lines.push(`- **Outcome:** \`refs/heads/dist\` synchronized at \`${distSha.slice(0, 12)}\`.`);
  } else if (skippedNames.length === 0) {
    lines.push("- **Outcome:** No actionable fragments pending on `main` (0 plugins released).");
  } else {
    lines.push("- **Outcome:** 0 plugins released; all pending fragments failed validation.");
  }
  if (distSha && released.length > 0) {
    lines.push(`- **Published \`dist\` SHA:** \`${distSha}\``);
  }
  if (bumpNone.length > 0) {
    lines.push(
      `- **Deleted \`bump: none\` fragments:** ${bumpNone.map((p) => `\`${p}\``).join(", ")}`,
    );
  }
  if (skippedNames.length > 0) {
    lines.push(
      `- **Skipped (validation failed):** ${skippedNames.map((p) => `\`${p}\``).join(", ")}`,
    );
  }
  return lines.join("\n");
};

const defaultRunRelease = (): ReleaseCommandResult =>
  runScript("scripts/release-plugins.sh", [], { env: envWithoutToken() });

const defaultDistPipeline = (env: ReleasePluginsEnv): DistReleasePipelineResult => {
  const repoRoot = process.cwd();
  const date = env.RELEASE_DATE ?? new Date().toISOString().slice(0, 10);
  const adapterOptions = {
    repoRoot,
    token: env.GH_TOKEN,
    repository: env.GITHUB_REPOSITORY,
  };
  return runDistReleasePipeline(
    {
      fsPort: createNodeFsPort(repoRoot),
      gitPort: createNodeGitPort(repoRoot),
      publishPort: createDistGitPublishPort(adapterOptions),
      deleteFile: createRepoFileDeleter(repoRoot),
      ensureRefFetched: (remote, sha, distTipSha) =>
        fetchDistCommit(adapterOptions, remote, sha, distTipSha),
      runFragmentReleaser: (releaseDate) =>
        runScript("scripts/release-plugins.sh", ["--date", releaseDate], {
          cwd: repoRoot,
          env: envWithoutToken(),
        }),
    },
    {
      distDir: ".dist",
      date,
      bootstrapDist: env.BOOTSTRAP_DIST === "true",
      bootstrapOnly: env.BOOTSTRAP_DIST === "true" && env.REBUILD !== "true",
      authorName: DEFAULT_DIST_AUTHOR_NAME,
      authorEmail: DEFAULT_DIST_AUTHOR_EMAIL,
    },
  );
};

const executeReleaseStrategy = (
  env: ReleasePluginsEnv,
  runner: () => ReleaseCommandResult,
  io: ReleasePluginsIo,
  writeOut: (text: string) => void,
): ReleaseCommandResult => {
  const distRequested = env.DIST_PUBLISH === "true" || env.BOOTSTRAP_DIST === "true";
  if (!distRequested) {
    return runner();
  }
  const distRunner = io.runDistPipeline ?? defaultDistPipeline;
  let distResult: DistReleasePipelineResult;
  try {
    distResult = distRunner(env);
  } catch (error) {
    const rawMessage = error instanceof Error ? error.message : String(error);
    return {
      status: 1,
      stdout: "",
      stderr: `${redactSecret(rawMessage, env.GH_TOKEN)}\n`,
      runnerLabel: "dist-release-pipeline",
    };
  }
  if (distResult.mode === "fallback-no-dist") {
    writeOut(
      "::notice::Remote origin/dist does not exist yet; falling back to fragment-only release until bootstrap-dist runs.\n",
    );
    return runner();
  }
  if (distResult.mode === "fallback-unpinned") {
    writeOut(
      "::notice::Marketplace entries are not yet pinned to git-subdir SHAs; falling back to fragment-only release until cutover.\n",
    );
    return runner();
  }
  return {
    status: 0,
    stdout: distResult.stdout,
    stderr: distResult.stderr,
    distSha: distResult.distSha,
    runnerLabel: "dist-release-pipeline",
  };
};

export const runReleasePlugins = (
  env: ReleasePluginsEnv = process.env,
  runner: () => ReleaseCommandResult = defaultRunRelease,
  io: ReleasePluginsIo = {},
): number => {
  const writeOut = io.writeStdout ?? ((t) => process.stdout.write(t));
  const writeErr = io.writeStderr ?? ((t) => process.stderr.write(t));
  const tempDir = env.RUNNER_TEMP || "/tmp";
  fs.mkdirSync(tempDir, { recursive: true });
  const reportFile = path.join(tempDir, "release-report.txt");
  const errorsFile = path.join(tempDir, "release-errors.txt");

  const { status, stdout, stderr, distSha, runnerLabel } = executeReleaseStrategy(
    env,
    runner,
    io,
    writeOut,
  );
  fs.writeFileSync(reportFile, stdout, "utf8");
  fs.writeFileSync(errorsFile, stderr, "utf8");
  if (stdout) writeOut(stdout);
  if (stderr) writeErr(stderr);
  if (status !== 0) {
    appendSummary(
      renderReleaseStepSummary(stdout, [], status, null, runnerLabel),
      env.GITHUB_STEP_SUMMARY,
    );
    return status;
  }

  const skippedNames = stderr
    .split(/\r?\n/u)
    .map((line) => /^release-plugins\.sh: skipped ([^:]+):/u.exec(line)?.[1])
    .filter((name): name is string => Boolean(name));

  for (const name of skippedNames) {
    writeOut(
      `::warning::Skipped ${name}: a fragment under .changes/${name} failed validation, so it is not in this release. Fix the fragment on main.\n`,
    );
  }

  const releasedCount = stdout
    .split(/\r?\n/u)
    .filter((line) => line.includes(" -> ")).length;
  const skippedJoined = skippedNames.join(" ");

  setOutputs(
    {
      released: releasedCount,
      report: reportFile,
      skipped: skippedJoined,
      ...(distSha ? { "dist-sha": distSha } : {}),
    },
    env.GITHUB_OUTPUT,
  );

  if (releasedCount === 0 && skippedJoined === "" && !distSha) {
    writeOut(
      "::notice::No fragment on main asks for a release; nothing to write. A bump: none fragment waits for the next release.\n",
    );
  }

  appendSummary(
    renderReleaseStepSummary(stdout, skippedNames, 0, distSha, runnerLabel),
    env.GITHUB_STEP_SUMMARY,
  );
  return 0;
};

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = runReleasePlugins();
}
