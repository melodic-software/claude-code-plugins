import { dirname, posix, relative, sep } from "node:path";

import {
  APPROVAL_KINDS,
  approvalFor,
  isRecord,
  isStringList,
  restrictedCapability,
} from "./mod-policy.mjs";

const USE_LABEL = Object.freeze({ calls: "calls $.", hooks: "hooks " });

const listOf = (value) => (Array.isArray(value) ? value : []);

function pluginRelative(root, file) {
  return relative(root, file).split(sep).join(posix.sep);
}

function reportedModules(report) {
  if (typeof report?.manifest?.file !== "string") return [];
  const root = dirname(dirname(report.manifest.file));
  return [report.manifest, ...listOf(report.contents)].flatMap((bucket) =>
    listOf(bucket?.modules).map((entry) => ({
      path:
        typeof entry?.module === "string" && typeof bucket.file === "string"
          ? posix.join(pluginRelative(root, dirname(bucket.file)), entry.module)
          : "(unnamed module)",
      entry,
    })),
  );
}

function usesOf({ uses, hooks } = {}) {
  const patterns = Array.isArray(hooks) ? hooks.map((hook) => hook?.pattern) : null;
  if (!isStringList(uses?.calls) || !isStringList(uses?.events) || !isStringList(patterns))
    return null;
  return { calls: uses.calls, hooks: [...uses.events, ...patterns] };
}

function unreadableFailures(declared, report, modules) {
  if (!isRecord(report))
    return ["`claude plugin validate --json` returned no JSON report, so its mod is unchecked"];
  const reported = new Set(modules.map(({ path }) => path));
  const expected = new Set([
    ...declared.modules.map(({ path }) => path),
    ...listOf(report.provides?.modules).map((entry) => entry?.path ?? "(unnamed module)"),
  ]);
  return [
    ...declared.problems,
    ...[...expected]
      .filter((path) => !reported.has(path))
      .map(
        (path) =>
          `the validate report lists no capabilities for ${path}; fix the errors it reports, and declare the module in hooks/hooks.json, where validate reads it`,
      ),
    ...modules
      .filter(({ entry }) => !usesOf(entry ?? undefined))
      .map(
        ({ path }) =>
          `the validate report for ${path} lacks uses.calls, uses.events or hooks[].pattern; if Claude Code changed the report, update scripts/plugin-mod-gate/mod-capabilities.mjs`,
      ),
  ];
}

function restrictedUses(policy, modules) {
  const seen = new Map();
  for (const { path, entry } of modules) {
    const uses = usesOf(entry);
    for (const kind of APPROVAL_KINDS) {
      for (const name of uses[kind]) {
        const capability = restrictedCapability(policy, kind, name);
        if (capability) seen.set(`${kind} ${name}`, { kind, name, path, capability });
      }
    }
  }
  return [...seen.values()];
}

export function checkCapabilities({ plugin, declared, report, policy }) {
  const modules = reportedModules(report);
  const isMod =
    declared.modules.length > 0 ||
    declared.problems.length > 0 ||
    modules.length > 0 ||
    listOf(report?.provides?.modules).length > 0;
  if (!isMod) return { isMod, failures: [], approved: [] };

  const unreadable = unreadableFailures(declared, report, modules);
  if (unreadable.length)
    return { isMod, failures: unreadable.map((line) => `${plugin}: ${line}`), approved: [] };

  const approval = approvalFor(policy, plugin);
  const used = restrictedUses(policy, modules);
  const isApproved = ({ kind, name }) => approval[kind].includes(name);
  const failures = used
    .filter((use) => !isApproved(use))
    .map(
      ({ kind, name, path, capability }) =>
        `${plugin}: ${path} ${USE_LABEL[kind]}${name} (${capability}), which is not approved; remove it, or have a reviewer add "${name}" to mods.${plugin}.${kind}`,
    );
  for (const kind of APPROVAL_KINDS) {
    for (const name of approval[kind]) {
      if (!used.some((use) => use.kind === kind && use.name === name))
        failures.push(
          `${plugin}: stale approval: no module ${USE_LABEL[kind]}${name} any more; remove it from mods.${plugin}.${kind}`,
        );
    }
  }
  return { isMod, failures, approved: used.filter(isApproved) };
}
