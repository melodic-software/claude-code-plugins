import { readFileSync } from "node:fs";

import { checkCapabilities } from "../../plugin-mod-gate/mod-capabilities.mjs";
import { loadPolicy } from "../../plugin-mod-gate/mod-policy.mjs";

const readReports = (name) =>
  JSON.parse(readFileSync(new URL(`./${name}.json`, import.meta.url), "utf8")).reports;

export const livePolicy = loadPolicy(
  new URL("../../plugin-mod-gate/mod-policy.json", import.meta.url),
);
export const shipped = readReports("shipped-mods");
export const probes = readReports("probe-mods");
export const probeDir = (name) => `/checkout/${name}`;

const CAPTURED = "audio-own-file";
const NO_HOSTS = { named: [], unread: [] };

export const DECLARED = {
  modules: [{ file: "hooks/hooks.json", path: "hooks/register.ts" }],
  settingsEvents: new Set(),
  problems: [],
};
export const UNDECLARED = { modules: [], settingsEvents: new Set(), problems: [] };

export function reportOf({ calls = [], events = ["session.start"], hosts = NO_HOSTS } = {}) {
  const report = structuredClone(probes[CAPTURED]);
  const [module] = report.contents[0].modules;
  module.uses = { ...module.uses, calls, events, hosts };
  module.hooks = events.map((pattern) => ({ pattern }));
  return report;
}

export const check = (
  report,
  { policy = livePolicy, declared = DECLARED, pluginDir = probeDir(CAPTURED) } = {},
) => checkCapabilities({ plugin: "probe", pluginDir, declared, report, policy });
