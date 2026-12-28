#!/usr/bin/env node
import { bundledPlugins } from "./plugin-files.mjs";

const [root] = process.argv.slice(2);
if (!root) {
  process.stderr.write("usage: list-bundled-plugins.mjs <repo-root>\n");
  process.exit(2);
}

try {
  for (const plugin of bundledPlugins(root)) process.stdout.write(`${plugin}\n`);
} catch (error) {
  process.stderr.write(`mod gate: ${error.message}\n`);
  process.exitCode = 2;
}
