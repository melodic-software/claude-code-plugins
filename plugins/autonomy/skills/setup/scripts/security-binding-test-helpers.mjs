import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const scriptsDir = dirname(fileURLToPath(import.meta.url));
export const checker = join(scriptsDir, "check-security-binding.mjs");
export const fixturesDir = resolve(scriptsDir, "..", "evals", "fixtures", "security-binding");
export const manifest = JSON.parse(
  readFileSync(join(scriptsDir, "check-security-binding.fixtures.test.manifest.json"), "utf8"),
);

export function runCheckerOn(baseName, edit) {
  const dir = mkdtempSync(join(tmpdir(), "security-binding-"));
  try {
    const binding = JSON.parse(readFileSync(join(fixturesDir, baseName), "utf8"));
    edit(binding);
    const file = join(dir, "binding.json");
    writeFileSync(file, JSON.stringify(binding));
    return spawnSync(
      process.execPath,
      [
        checker,
        file,
        "--probe-evidence-root",
        fixturesDir,
        "--credential-roots",
        manifest.fixtures[baseName].credential_roots,
      ],
      { encoding: "utf8" },
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
