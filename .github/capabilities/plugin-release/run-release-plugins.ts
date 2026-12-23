import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary, runScript, setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface ReleasePluginsEnv {
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
}

export interface ReleaseCommandResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
}

const RELEASED_LINE_RE = /^([^:]+): ([^ ]+) -> ([^ ]+)(?: \(([a-z]+)\))?/u;
const BUMP_NONE_LINE_RE = /^([^:]+): no release; deleted \d+ bump: none fragment\(s\):/u;

function renderReleaseStepSummary(
  stdout: string,
  skippedNames: readonly string[],
  status: number,
): string {
  const lines = ["### Release Publish Plugins: Build", ""];
  if (status !== 0) {
    lines.push(`- **Outcome:** Failed (\`scripts/release-plugins.sh\` exited ${status}).`);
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
  } else if (skippedNames.length === 0) {
    lines.push("- **Outcome:** No actionable fragments pending on `main` (0 plugins released).");
  } else {
    lines.push("- **Outcome:** 0 plugins released; all pending fragments failed validation.");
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
}

function defaultRunRelease(): ReleaseCommandResult {
  return runScript("scripts/release-plugins.sh");
}

export function runReleasePlugins(
  env: ReleasePluginsEnv = process.env,
  runner: () => ReleaseCommandResult = defaultRunRelease,
  io: {
    readonly writeStdout?: (text: string) => void;
    readonly writeStderr?: (text: string) => void;
  } = {},
): number {
  const writeOut = io.writeStdout ?? ((t) => process.stdout.write(t));
  const writeErr = io.writeStderr ?? ((t) => process.stderr.write(t));
  const tempDir = env.RUNNER_TEMP || "/tmp";
  fs.mkdirSync(tempDir, { recursive: true });
  const reportFile = path.join(tempDir, "release-report.txt");
  const errorsFile = path.join(tempDir, "release-errors.txt");

  const { status, stdout, stderr } = runner();
  fs.writeFileSync(reportFile, stdout, "utf8");
  fs.writeFileSync(errorsFile, stderr, "utf8");
  if (stdout) writeOut(stdout);
  if (stderr) writeErr(stderr);
  if (status !== 0) {
    appendSummary(renderReleaseStepSummary(stdout, [], status), env.GITHUB_STEP_SUMMARY);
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
    },
    env.GITHUB_OUTPUT,
  );

  if (releasedCount === 0 && skippedJoined === "") {
    writeOut(
      "::notice::No fragment on main asks for a release; nothing to write. A bump: none fragment waits for the next release.\n",
    );
  }

  appendSummary(renderReleaseStepSummary(stdout, skippedNames, 0), env.GITHUB_STEP_SUMMARY);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = runReleasePlugins();
}
