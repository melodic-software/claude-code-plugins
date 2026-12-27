import { readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";
import { NPM_LATEST_URL, readLatestClaudeCodeRelease } from "./npm-latest-release.ts";

export { NPM_LATEST_URL };

const SEMVER_RE = /^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/;
const TRACKED_VERSION_RE =
  /Last audited upstream state:\*\*\s+changelog through `([0-9]+\.[0-9]+\.[0-9]+)`/;

export interface PreflightResult {
  readonly proceed: boolean;
  readonly message: string;
}

export interface PreflightDeps {
  readonly fetchImpl?: typeof fetch;
  readonly readFile?: (path: string) => string;
}

export function parseTrackedVersion(ledgerMarkdown: string): string {
  const match = TRACKED_VERSION_RE.exec(ledgerMarkdown);
  return match?.[1] ?? "";
}

export function compareSemver(left: string, right: string): number {
  const a = left.split(".").map(Number);
  const b = right.split(".").map(Number);
  for (let i = 0; i < 3; i += 1) {
    const diff = (a[i] ?? 0) - (b[i] ?? 0);
    if (diff !== 0) return diff > 0 ? 1 : -1;
  }
  return 0;
}

export async function evaluatePreflight(
  env: Readonly<Record<string, string | undefined>>,
  deps: PreflightDeps = {},
): Promise<PreflightResult> {
  if (env.EVENT_NAME === "workflow_dispatch") {
    return { proceed: true, message: "" };
  }

  const fetchImpl = deps.fetchImpl ?? globalThis.fetch;
  const readFile = deps.readFile ?? ((filePath: string) => readFileSync(filePath, "utf8"));
  const ledgerPath = env.LEDGER_FILE || "docs/upstream/claude-code.md";

  let ledgerText = "";
  try {
    ledgerText = readFile(ledgerPath);
  } catch {
    return {
      proceed: true,
      message: "::notice::preflight ledger read failed; proceeding to select-release",
    };
  }

  const release = await readLatestClaudeCodeRelease(fetchImpl);
  if (!release.ok) {
    return {
      proceed: true,
      message:
        release.reason === "http"
          ? `::notice::preflight fetch failed (npm=HTTP ${String(release.status)}); proceeding to select-release`
          : "::notice::preflight fetch failed (npm=error); proceeding to select-release",
    };
  }
  const latest = release.version;

  const tracked = parseTrackedVersion(ledgerText);
  if (!SEMVER_RE.test(latest) || !SEMVER_RE.test(tracked)) {
    return {
      proceed: true,
      message: `::notice::preflight could not parse versions (latest=${latest || "none"}, tracked=${tracked || "none"}); proceeding to select-release`,
    };
  }

  if (compareSemver(latest, tracked) <= 0) {
    return {
      proceed: false,
      message: `Claude Code npm latest ${latest} <= tracked ${tracked}; skipping checkout and select-release`,
    };
  }

  return {
    proceed: true,
    message: `Claude Code npm latest ${latest} > tracked ${tracked}; proceeding to select-release`,
  };
}

export async function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
  deps: PreflightDeps = {},
): Promise<number> {
  const result = await evaluatePreflight(env, deps);
  if (result.message) {
    process.stdout.write(`${result.message}\n`);
  }
  setOutputs(
    {
      proceed: result.proceed ? "true" : "false",
    },
    env.GITHUB_OUTPUT,
    { singleLine: true },
  );
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = await main();
}
