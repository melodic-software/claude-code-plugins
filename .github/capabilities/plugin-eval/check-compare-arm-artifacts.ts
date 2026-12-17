import process from "node:process";

export interface CompareArmArtifactsEnv {
  readonly BEFORE_ID?: string | undefined;
  readonly AFTER_ID?: string | undefined;
}

export interface CompareArmArtifactsResult {
  readonly ok: boolean;
  readonly message?: string;
}

export function checkCompareArmArtifacts(
  env: CompareArmArtifactsEnv = process.env,
): CompareArmArtifactsResult {
  if (!env.BEFORE_ID || !env.AFTER_ID) {
    return {
      ok: false,
      message:
        "::error::an arm uploaded no result (its credential stopped or was empty); no record is posted",
    };
  }
  return { ok: true };
}

if (process.argv[1]?.endsWith("check-compare-arm-artifacts.ts")) {
  const result = checkCompareArmArtifacts();
  if (!result.ok) {
    process.stdout.write(`${result.message}\n`);
    process.exitCode = 1;
  }
}
