import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript } from "../../scripts/lib/step-runtime.mjs";

const DUCKDB_VERSION = "v1.5.5";
const DUCKDB_ASSETS: Record<string, { asset: string; sha256: string }> = {
  x64: {
    asset: "duckdb_cli-linux-amd64.gz",
    sha256: "c61f21485e6e41d3a0c28ce9904ea18346309cf427b4cf9479bc3564348dc885",
  },
  arm64: {
    asset: "duckdb_cli-linux-arm64.gz",
    sha256: "50c719e603a4e599d435e5321542458edc1cfc5f7eed65979fe9bc5ae4e3ba23",
  },
};

function run(cmd: string, args: readonly string[]): void {
  execFileSync(cmd, [...args], { stdio: "inherit" });
}

export function installToolchains(): void {
  run("npm", ["ci"]);
  run("bash", [".github/scripts/pr-require-checks/install-latest-claude.sh"]);
  run("npm", ["ci", "--prefix", "scripts/ci-deps"]);
  run("python", [
    "-m",
    "pip",
    "install",
    "--user",
    "--only-binary=:all:",
    "--require-hashes",
    "--requirement",
    ".github/requirements-ci.txt",
    "--requirement",
    "plugins/animation/requirements.txt",
  ]);
  run("python", [
    "plugins/harness-ops/skills/inventory/scripts/parser_reader.py",
    "--install",
  ]);
  run("node", [
    "node_modules/playwright/cli.js",
    "install",
    "--only-shell",
    "chromium",
  ]);
}

export function installDuckdb(runnerTemp: string): string {
  const archKey = (process.env.RUNNER_ARCH || process.arch).toLowerCase();
  const entry = DUCKDB_ASSETS[archKey === "aarch64" ? "arm64" : archKey];
  if (!entry) {
    throw new Error(`Unsupported DuckDB runner architecture '${archKey}'`);
  }
  const duckdbDir = path.join(runnerTemp, "duckdb");
  fs.mkdirSync(duckdbDir, { recursive: true });
  const archive = path.join(duckdbDir, "duckdb.gz");
  const binary = path.join(duckdbDir, "duckdb");
  run("curl", [
    "-fsSL",
    "--retry",
    "7",
    "--retry-all-errors",
    "-o",
    archive,
    `https://github.com/duckdb/duckdb/releases/download/${DUCKDB_VERSION}/${entry.asset}`,
  ]);
  execFileSync("sha256sum", ["-c", "-"], {
    input: `${entry.sha256}  ${archive}\n`,
    stdio: ["pipe", "inherit", "inherit"],
  });
  run("gunzip", [archive]);
  fs.chmodSync(binary, 0o755);
  return binary;
}

export function runRedReplay(
  runId: string,
  runnerTemp: string,
  runner: (script: string, args: readonly string[]) => number = (
    script,
    args,
  ) => runScript(script, args, { stdio: "inherit" }).status,
): number {
  const outDir = path.join(runnerTemp, "red-replay");
  const rc = runner("scripts/selection-audit.sh", [
    "red-replay",
    "--run-id",
    runId,
    "--out",
    outDir,
  ]);
  const reportFile = path.join(outDir, "report.md");
  if (fs.existsSync(reportFile)) {
    fs.copyFileSync(
      reportFile,
      path.join(outDir, `selection-red-replay-${runId}.md`),
    );
  }
  return rc;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cmd = process.argv[2] ?? "";
  const runnerTemp = process.env.RUNNER_TEMP || "/tmp";
  if (cmd === "install-toolchains") {
    installToolchains();
  } else if (cmd === "install-duckdb") {
    installDuckdb(runnerTemp);
  } else if (cmd === "red-replay") {
    process.exitCode = runRedReplay(process.env.RUN_ID || "", runnerTemp);
  } else {
    throw new Error(`Unknown selection-audit subcommand '${cmd}'`);
  }
}
