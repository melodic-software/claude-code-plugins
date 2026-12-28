#!/usr/bin/env node
import { pluginPath, pluginUrl } from "./plugin-root.mjs";

const { run, wholeFileReport } = await import(pluginUrl("lib/setup-apply.mjs").href);

run({
  plugin: "session-flow",
  provenance: true,
  schema: pluginPath("schemas/session-flow.schema.json"),
  reader: pluginPath("skills/retro/scripts/parse-concern-value.sh"),
  report: wholeFileReport,
});
