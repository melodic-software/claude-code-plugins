import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";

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
  const res = spawnSync("bash", ["scripts/release-plugins.sh"], {
    encoding: "utf8",
    maxBuffer: 32 * 1024 * 1024,
  });
  return {
    status: res.status ?? 1,
    stdout: res.stdout ?? "",
    stderr: res.stderr ?? "",
  };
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

  if (env.GITHUB_OUTPUT) {
    fs.appendFileSync(
      env.GITHUB_OUTPUT,
      `released=${String(releasedCount)}\nreport=${reportFile}\nskipped=${skippedJoined}\n`,
      "utf8",
    );
  }

  if (releasedCount === 0 && skippedJoined === "") {
    writeOut(
      "::notice::No fragment on main asks for a release; nothing to write. A bump: none fragment waits for the next release.\n",
    );
  }

  return 0;
}

if (process.argv[1]?.endsWith("run-release-plugins.ts")) {
  process.exitCode = runReleasePlugins();
}
