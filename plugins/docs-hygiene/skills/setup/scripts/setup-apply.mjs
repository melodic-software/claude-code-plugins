#!/usr/bin/env node
import { pluginPath, pluginUrl } from "./plugin-root.mjs";

const { run } = await import(pluginUrl("lib/setup-apply.mjs").href);

run({
  plugin: "docs-hygiene",
  provenance: true,
  schema: pluginPath("schemas/docs-hygiene.schema.json"),
  reader: pluginPath("lib/parse-concern-value.sh"),
  fixedTemp: true,
});
