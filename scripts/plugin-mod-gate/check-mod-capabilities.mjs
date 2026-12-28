#!/usr/bin/env node
import { readFileSync } from "node:fs";

import { checkCapabilities } from "./mod-capabilities.mjs";
import { readDeclarations } from "./mod-declarations.mjs";
import { loadPolicy } from "./mod-policy.mjs";
import { pluginFiles } from "./plugin-files.mjs";

const [plugin, pluginDir, policyFile] = process.argv.slice(2);
if (!plugin || !pluginDir || !policyFile) {
  process.stderr.write(
    "usage: claude plugin validate --json --strict <plugin-dir> | check-mod-capabilities.mjs <plugin> <plugin-dir> <policy.json>\n",
  );
  process.exit(2);
}

function parseReport(text) {
  try {
    return JSON.parse(text);
  } catch {
    return null;
  }
}

try {
  const { isMod, failures, approved } = checkCapabilities({
    plugin,
    pluginDir,
    declared: readDeclarations(pluginFiles(pluginDir)),
    report: parseReport(readFileSync(0, "utf8")),
    policy: loadPolicy(policyFile),
  });
  for (const line of failures) process.stderr.write(`mod gate: ${line} (${policyFile})\n`);
  if (isMod && !failures.length) {
    const names = approved.map(({ kind, name }) => `${kind} ${name}`).join(", ");
    process.stdout.write(
      `${plugin}: mod gate passed; approved: ${names || "nothing restricted"}\n`,
    );
  }
  process.exitCode = failures.length ? 1 : 0;
} catch (error) {
  process.stderr.write(`mod gate: ${error.message}\n`);
  process.exitCode = 2;
}
