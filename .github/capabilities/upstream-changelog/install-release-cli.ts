import { execFileSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

const SEMVER_RE = /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/;
const REGISTRY = "https://registry.npmjs.org/";
const INSTALL_TIMEOUT_MS = 4 * 60 * 1000;
const AUDIT_TIMEOUT_MS = 2 * 60 * 1000;

export interface RunNpmCommand {
  readonly args: readonly string[];
  readonly timeoutMs: number;
}

export interface InstallReleaseCliDeps {
  readonly runNpm?: (command: RunNpmCommand) => void;
}

function defaultRunNpm(command: RunNpmCommand): void {
  execFileSync("npm", [...command.args], {
    stdio: "inherit",
    timeout: command.timeoutMs,
  });
}

export function installReleaseCli(
  options: {
    readonly release: string;
    readonly prefixDir: string;
  },
  deps: InstallReleaseCliDeps = {},
): void {
  const { release, prefixDir } = options;
  if (!SEMVER_RE.test(release)) {
    throw new Error(`invalid release version: ${release}`);
  }
  mkdirSync(prefixDir, { recursive: true });
  const packageJson = {
    allowScripts: {
      [`@anthropic-ai/claude-code@${release}`]: true,
    },
  };
  writeFileSync(
    path.join(prefixDir, "package.json"),
    `${JSON.stringify(packageJson)}\n`,
    "utf8",
  );

  const runNpm = deps.runNpm ?? defaultRunNpm;
  runNpm({
    args: [
      "install",
      `--registry=${REGISTRY}`,
      "--save-exact",
      "--no-audit",
      "--no-fund",
      "--prefix",
      prefixDir,
      `@anthropic-ai/claude-code@${release}`,
    ],
    timeoutMs: INSTALL_TIMEOUT_MS,
  });
  runNpm({
    args: [
      "audit",
      "signatures",
      `--registry=${REGISTRY}`,
      "--prefix",
      prefixDir,
    ],
    timeoutMs: AUDIT_TIMEOUT_MS,
  });
}

export function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
  deps: InstallReleaseCliDeps = {},
): number {
  const release = env.RELEASE ?? "";
  const prefixDir = env.PREFIX ?? "";
  if (!release || !prefixDir) {
    process.stderr.write("RELEASE and PREFIX are required\n");
    return 1;
  }
  installReleaseCli({ release, prefixDir }, deps);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
