import process from "node:process";
import { pathToFileURL } from "node:url";

export interface CompareArmArtifactsEnv {
  readonly BEFORE_ID?: string | undefined;
  readonly AFTER_ID?: string | undefined;
  readonly AFTER_ONLY?: string | undefined;
}

export interface CompareArmArtifactsResult {
  readonly ok: boolean;
  readonly message?: string;
}

export function checkCompareArmArtifacts(
  env: CompareArmArtifactsEnv = process.env,
): CompareArmArtifactsResult {
  if (!env.AFTER_ID || (!env.BEFORE_ID && env.AFTER_ONLY !== "true")) {
    return {
      ok: false,
      message:
        "::error::an arm uploaded no result (its credential stopped or was empty); no record is posted",
    };
  }
  return { ok: true };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = checkCompareArmArtifacts();
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}
