import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendGithubKeyValues } from "./github-io.ts";

function sha256File(filePath: string): string {
  return createHash("sha256").update(readFileSync(filePath)).digest("hex");
}

export function hashScanOutput(outDir: string): Record<string, string> {
  const outputs: Record<string, string> = {
    plan: sha256File(path.join(outDir, "plan.json")),
  };
  const bundlePath = path.join(outDir, "branches.bundle");
  if (existsSync(bundlePath)) {
    outputs.bundle = sha256File(bundlePath);
  }
  return outputs;
}

export function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
): number {
  const outDir = env.OUT;
  if (!outDir) {
    process.stderr.write("OUT is required\n");
    return 1;
  }
  appendGithubKeyValues(env.GITHUB_OUTPUT, hashScanOutput(outDir));
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
