import process from "node:process";
import { pathToFileURL } from "node:url";

import { runScript, setOutputs } from "../../scripts/lib/step-runtime.mjs";

export type ToolchainLane = "bash" | "python";

export interface InstallPartitionToolchainsOptions {
  readonly lane: ToolchainLane;
  readonly partition: string;
  readonly partitionNeedsJson: string;
  readonly playwrightCacheHit?: string | undefined;
  readonly githubOutput?: string | undefined;
  readonly cwd?: string | undefined;
  readonly setupScript?: string | undefined;
  readonly log?: (line: string) => void;
}

export function resolvePartitionNeeds(partitionNeedsJson: string, partition: string): string | null {
  let parsed: unknown;
  try {
    parsed = JSON.parse(partitionNeedsJson);
  } catch {
    return null;
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    return null;
  }
  const value = (parsed as Record<string, unknown>)[partition];
  return typeof value === "string" ? value : null;
}

export function shouldMarkBrowserDownloaded(
  lane: ToolchainLane,
  partitionNeeds: string,
  playwrightCacheHit: string,
): boolean {
  if (playwrightCacheHit === "true") {
    return false;
  }
  if (lane === "bash") {
    return (
      partitionNeeds.includes("animation") ||
      partitionNeeds.includes("browser") ||
      partitionNeeds.includes("mediarender")
    );
  }
  return partitionNeeds.includes("animation") || partitionNeeds.includes("mediarender");
}

export function installPartitionToolchains(options: InstallPartitionToolchainsOptions): number {
  const {
    lane,
    partition,
    partitionNeedsJson,
    playwrightCacheHit = "",
    githubOutput,
    cwd = process.cwd(),
    setupScript = `.github/scripts/pr-require-checks/setup-${lane}-toolchains.sh`,
    log = console.log,
  } = options;

  const partitionNeeds = resolvePartitionNeeds(partitionNeedsJson, partition);
  if (partitionNeeds === null) {
    log(`::error::the plan names no toolchains for partition ${partition}`);
    return 1;
  }

  const res = runScript(setupScript, [partitionNeeds], {
    cwd,
    stdio: "inherit",
  });
  if (res.status !== 0) {
    return res.status;
  }

  if (shouldMarkBrowserDownloaded(lane, partitionNeeds, playwrightCacheHit)) {
    setOutputs({ browser_downloaded: "true" }, githubOutput);
  }
  return 0;
}

export function main(): number {
  const arg = process.argv[2];
  if (arg !== "bash" && arg !== "python") {
    console.error("usage: install-partition-toolchains.ts <bash|python>");
    return 2;
  }
  return installPartitionToolchains({
    lane: arg,
    partition: process.env.PARTITION ?? process.env.LEG ?? "",
    partitionNeedsJson: process.env.PARTITION_NEEDS ?? process.env.LEG_PLAN ?? "",
    playwrightCacheHit: process.env.PLAYWRIGHT_CACHE_HIT,
    githubOutput: process.env.GITHUB_OUTPUT,
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
