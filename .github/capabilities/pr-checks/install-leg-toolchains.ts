import { spawnSync } from "node:child_process";
import { appendFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

export type ToolchainLane = "bash" | "python";

export interface InstallLegToolchainsOptions {
  readonly lane: ToolchainLane;
  readonly leg: string;
  readonly legPlanJson: string;
  readonly playwrightCacheHit?: string | undefined;
  readonly githubOutput?: string | undefined;
  readonly cwd?: string | undefined;
  readonly setupScript?: string | undefined;
  readonly log?: (line: string) => void;
}

export function resolveLegNeeds(legPlanJson: string, leg: string): string | null {
  let parsed: unknown;
  try {
    parsed = JSON.parse(legPlanJson);
  } catch {
    return null;
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    return null;
  }
  const value = (parsed as Record<string, unknown>)[leg];
  return typeof value === "string" ? value : null;
}

export function shouldMarkBrowserDownloaded(
  lane: ToolchainLane,
  legNeeds: string,
  playwrightCacheHit: string,
): boolean {
  if (playwrightCacheHit === "true") {
    return false;
  }
  if (lane === "bash") {
    return (
      legNeeds.includes("animation") ||
      legNeeds.includes("browser") ||
      legNeeds.includes("mediarender")
    );
  }
  return legNeeds.includes("animation");
}

export function installLegToolchains(options: InstallLegToolchainsOptions): number {
  const {
    lane,
    leg,
    legPlanJson,
    playwrightCacheHit = "",
    githubOutput,
    cwd = process.cwd(),
    setupScript = `.github/scripts/pr-require-checks/setup-${lane}-toolchains.sh`,
    log = console.log,
  } = options;

  const legNeeds = resolveLegNeeds(legPlanJson, leg);
  if (legNeeds === null) {
    log(`::error::the plan names no toolchains for leg ${leg}`);
    return 1;
  }

  const res = spawnSync("bash", [setupScript, legNeeds], {
    cwd,
    stdio: "inherit",
  });
  if (res.status !== 0) {
    return res.status ?? 1;
  }

  if (shouldMarkBrowserDownloaded(lane, legNeeds, playwrightCacheHit) && githubOutput) {
    appendFileSync(githubOutput, "browser_downloaded=true\n");
  }
  return 0;
}

export function main(): number {
  const arg = process.argv[2];
  if (arg !== "bash" && arg !== "python") {
    console.error("usage: install-leg-toolchains.ts <bash|python>");
    return 2;
  }
  return installLegToolchains({
    lane: arg,
    leg: process.env.LEG ?? "",
    legPlanJson: process.env.LEG_PLAN ?? "",
    playwrightCacheHit: process.env.PLAYWRIGHT_CACHE_HIT,
    githubOutput: process.env.GITHUB_OUTPUT,
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
