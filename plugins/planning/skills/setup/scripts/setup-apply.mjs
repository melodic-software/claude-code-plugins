#!/usr/bin/env node
import { pluginPath, pluginUrl } from "./plugin-root.mjs";

const { run, wholeFileReport } = await import(pluginUrl("lib/setup-apply.mjs").href);

run({
  plugin: "planning",
  provenance: true,
  schema: pluginPath("schemas/planning.schema.json"),
  reader: pluginPath("skills/setup/scripts/parse-concern-value.sh"),
  exactKeyNames: true,
  report: wholeFileReport,
});
