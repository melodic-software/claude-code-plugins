import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript, setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface ReleasePluginsEnv {
  readonly RUNNER_TEMP?: string | undefined;
  readonly GITHUB_OUTPUT?: string | undefined;
}

export interface ReleaseCommandResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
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

  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = runReleasePlugins();
}
