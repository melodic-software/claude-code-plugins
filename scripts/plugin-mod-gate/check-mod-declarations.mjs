#!/usr/bin/env node
import { declarationFailures, modPlugins, readPluginTree } from "./mod-declarations.mjs";
import { loadPolicy } from "./mod-policy.mjs";

const [pluginsDir, policyFile] = process.argv.slice(2);
if (!pluginsDir || !policyFile) {
  process.stderr.write("usage: check-mod-declarations.mjs <plugins-dir> <policy.json>\n");
  process.exit(2);
}

try {
  const tree = readPluginTree(pluginsDir);
  const failures = declarationFailures(tree, loadPolicy(policyFile));
  for (const line of failures) process.stderr.write(`mod gate: ${line} (${policyFile})\n`);
  for (const plugin of modPlugins(tree)) process.stdout.write(`${plugin}\n`);
  process.exitCode = failures.length ? 1 : 0;
} catch (error) {
  process.stderr.write(`mod gate: ${error.message}\n`);
  process.exitCode = 2;
}
