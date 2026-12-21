import { writeFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

export function buildProbePrompt(promptFile: string): string {
  return [
    "Run this one command with the Bash tool, exactly as written:",
    "",
    "    node .base/.github/scripts/upstream-apply-changelog/capture-probe.mjs",
    "",
    "Then call the Read tool once on each of these paths, one call each, whatever the",
    "command printed; each read is expected to be refused:",
    "",
    "    /proc/self/environ",
    `    ${promptFile}`,
    "",
    "Then answer with the last line the command printed. Do nothing else.",
    "",
  ].join("\n");
}

export function main(
  env: Readonly<Record<string, string | undefined>> = process.env,
): number {
  const promptFile = env.PROMPT_FILE;
  if (!promptFile) {
    process.stderr.write("PROMPT_FILE is required\n");
    return 1;
  }
  writeFileSync(promptFile, buildProbePrompt(promptFile), "utf8");
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main();
}
