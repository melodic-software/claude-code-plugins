import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

function sha256File(filePath: string): string {
  return createHash("sha256").update(readFileSync(filePath)).digest("hex");
}

export function hashScanOutput(outDir: string): Record<string, string> {
  return { plan: sha256File(path.join(outDir, "plan.json")) };
}

export function main(env: Readonly<Record<string, string | undefined>> = process.env): number {
  const outDir = env.OUT;
  if (!outDir) {
    process.stderr.write("OUT is required\n");
    return 1;
  }
  setOutputs(hashScanOutput(outDir), env.GITHUB_OUTPUT, { singleLine: true });
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
