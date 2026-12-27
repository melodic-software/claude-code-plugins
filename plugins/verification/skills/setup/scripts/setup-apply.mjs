#!/usr/bin/env node
import { pluginPath, pluginUrl } from "./plugin-root.mjs";

const { run } = await import(pluginUrl("lib/setup-apply.mjs").href);

run({
  plugin: "verification",
  provenance: true,
  schema: pluginPath("schemas/verification.schema.json"),
  reader: pluginPath("lib/parse-concern-value.sh"),
  ref: true,
});
