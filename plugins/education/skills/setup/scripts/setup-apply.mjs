#!/usr/bin/env node
import { pluginPath, pluginUrl } from "./plugin-root.mjs";

const { run, wholeFileReport } = await import(pluginUrl("lib/setup-apply.mjs").href);

run({
  plugin: "education",
  provenance: true,
  schema: pluginPath("schemas/education.schema.json"),
  reader: pluginPath("skills/explain/scripts/parse-concern-value.sh"),
  fixedTemp: true,
  report: wholeFileReport,
});
