import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

const DEFAULT_DAILY_CAP = 3;

export interface PrepareGateDeps {
  readonly runChangelogStatus?: () => string;
  readonly readLanesConfig?: (filePath: string) => string;
}

export function resolveDailyCap(configText: string): number {
  const parsed = JSON.parse(configText) as {
    lanes?: Record<string, { "daily-cap"?: unknown } | undefined>;
  };
  const cap = parsed.lanes?.["upstream-apply-changelog"]?.["daily-cap"];
  return typeof cap === "number" && Number.isInteger(cap) && cap >= 1 ? cap : DEFAULT_DAILY_CAP;
}

export function prepareGate(
  env: Readonly<Record<string, string | undefined>>,
  deps: PrepareGateDeps = {},
): number {
  const runChangelogStatus =
    deps.runChangelogStatus ??
    (() => {
      const resolved = execFileSync(
        "bash",
        [
          "scripts/ensure-assembled-plugins.sh",
          "--resolve",
          "plugins/harness-ops/skills/changelog/scripts/changelog-status.sh",
        ],
        { encoding: "utf8" },
      ).trim();
      return execFileSync(
        "bash",
        [
          resolved || "plugins/harness-ops/skills/changelog/scripts/changelog-status.sh",
          "--ledger",
          "docs/upstream/claude-code.md",
          "--cap-releases",
          "1000",
          "--cap-items",
          "1000000",
        ],
        { encoding: "utf8", maxBuffer: 16 * 1024 * 1024 },
      );
    });
  const readLanesConfig =
    deps.readLanesConfig ?? ((filePath: string) => readFileSync(filePath, "utf8"));

  if (env.EVENT_NAME === "schedule") {
    const statusFile = env.STATUS_FILE;
    if (!statusFile) {
      throw new Error("STATUS_FILE is required when EVENT_NAME is schedule");
    }
    writeFileSync(statusFile, runChangelogStatus(), "utf8");
  }

  const configPath = env.LANES_CONFIG || ".github/automation-lanes.json";
  const dailyCap = resolveDailyCap(readLanesConfig(configPath));
  setOutputs({ DAILY_CAP: String(dailyCap) }, env.GITHUB_ENV, { singleLine: true });
  return dailyCap;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  prepareGate(process.env);
}
