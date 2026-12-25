import process from "node:process";

import { isMainModule, setOutputs } from "../../scripts/lib/step-runtime.mjs";

export interface PartitionFlags {
  readonly needsFfmpeg: boolean;
  readonly needsPlaywright: boolean;
  readonly needsLefthook: boolean;
  readonly needsRaw: string;
}

export function partitionNeedsPlaywright(needsRaw: string): boolean {
  return (
    needsRaw.includes("animation") ||
    needsRaw.includes("browser") ||
    needsRaw.includes("mediarender")
  );
}

export function computePartitionFlags(
  partitionNeedsJson: string,
  partitionKey: string,
): PartitionFlags {
  let parsed: unknown;
  try {
    parsed = JSON.parse(partitionNeedsJson || "{}");
  } catch {
    throw new Error(`invalid PARTITION_NEEDS JSON for partition ${partitionKey}`);
  }
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error(`PARTITION_NEEDS must be a JSON object for partition ${partitionKey}`);
  }
  const entry = (parsed as Record<string, unknown>)[partitionKey];
  const needsRaw = typeof entry === "string" ? entry : Array.isArray(entry) ? entry.join(",") : "";
  return {
    needsFfmpeg: needsRaw.includes("demovideo") || needsRaw.includes("mediarender"),
    needsPlaywright: partitionNeedsPlaywright(needsRaw),
    needsLefthook: needsRaw.includes("lefthook"),
    needsRaw,
  };
}

function partitionFlagsOutputs(flags: PartitionFlags): Record<string, string> {
  return {
    needs_ffmpeg: flags.needsFfmpeg ? "true" : "false",
    needs_playwright: flags.needsPlaywright ? "true" : "false",
    needs_lefthook: flags.needsLefthook ? "true" : "false",
  };
}

export function formatPartitionFlagsOutput(flags: PartitionFlags): string {
  return setOutputs(partitionFlagsOutputs(flags), "");
}

export function main(): number {
  const partitionKey = process.env.PARTITION ?? process.env.LEG ?? process.env.SHARD ?? "";
  const partitionNeedsJson = process.env.PARTITION_NEEDS ?? process.env.LEG_PLAN ?? "";
  const githubOutput = process.env.GITHUB_OUTPUT ?? "";

  try {
    const flags = computePartitionFlags(partitionNeedsJson, partitionKey);
    const out = setOutputs(partitionFlagsOutputs(flags), githubOutput);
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

if (isMainModule(import.meta.url)) {
  process.exit(main());
}
