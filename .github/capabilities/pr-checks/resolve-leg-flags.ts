import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface LegFlags {
  readonly needsFfmpeg: boolean;
  readonly needsPlaywright: boolean;
  readonly needsLefthook: boolean;
  readonly cacheScope: string;
  readonly needsRaw: string;
}

export function computeCacheScope(needsRaw: string): string {
  const tokens = [
    ...new Set(
      needsRaw
        .split(/[,\s]+/u)
        .map((token) => token.trim().toLowerCase())
        .filter((token) => token.length > 0 && token !== "none"),
    ),
  ].sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
  return tokens.length > 0 ? tokens.join("-") : "base";
}

export function computeLegFlags(legPlanJson: string, legKey: string): LegFlags {
  let parsed: unknown;
  try {
    parsed = JSON.parse(legPlanJson || "{}");
  } catch {
    throw new Error(`invalid LEG_PLAN JSON for leg ${legKey}`);
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error(`LEG_PLAN must be a JSON object for leg ${legKey}`);
  }
  const entry = (parsed as Record<string, unknown>)[legKey];
  const needsRaw = typeof entry === "string" ? entry : Array.isArray(entry) ? entry.join(",") : "";
  return {
    needsFfmpeg: needsRaw.includes("demovideo") || needsRaw.includes("mediarender"),
    needsPlaywright:
      needsRaw.includes("animation") ||
      needsRaw.includes("browser") ||
      needsRaw.includes("mediarender"),
    needsLefthook: needsRaw.includes("lefthook"),
    cacheScope: computeCacheScope(needsRaw),
    needsRaw,
  };
}

export function formatLegFlagsOutput(flags: LegFlags): string {
  return `${[
    `needs_ffmpeg=${flags.needsFfmpeg ? "true" : "false"}`,
    `needs_playwright=${flags.needsPlaywright ? "true" : "false"}`,
    `needs_lefthook=${flags.needsLefthook ? "true" : "false"}`,
    `cache_scope=${flags.cacheScope}`,
  ].join("\n")}\n`;
}

export function main(): number {
  const legKey = process.env.LEG ?? process.env.SHARD ?? "";
  const legPlanJson = process.env.LEG_PLAN ?? "";
  const githubOutput = process.env.GITHUB_OUTPUT ?? "";

  try {
    const flags = computeLegFlags(legPlanJson, legKey);
    const out = setOutputs(
      {
        needs_ffmpeg: flags.needsFfmpeg ? "true" : "false",
        needs_playwright: flags.needsPlaywright ? "true" : "false",
        needs_lefthook: flags.needsLefthook ? "true" : "false",
        cache_scope: flags.cacheScope,
      },
      githubOutput,
    );
    if (!githubOutput) {
      process.stdout.write(out);
    }
    return 0;
  } catch (error) {
    const msg = error instanceof Error ? error.message : String(error);
    process.stderr.write(`::error::${msg}\n`);
    return 1;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
