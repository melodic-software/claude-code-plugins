import {
  APPROVAL_KINDS,
  approvalFor,
  isUnclassified,
  restrictedCapability,
} from "./mod-policy.mjs";
import { namesModule, reportedModules, reportProblems, usesOf } from "./mod-report.mjs";

const USE_LABEL = Object.freeze({ calls: "calls $.", hooks: "hooks ", hosts: "reaches host " });
const UNCLASSIFIED_LABEL = Object.freeze({ calls: "call $.", hooks: "hook " });

function distinctUses(modules) {
  const seen = new Map();
  for (const { path, entry } of modules) {
    const uses = usesOf(entry);
    for (const kind of APPROVAL_KINDS) {
      for (const name of uses[kind]) seen.set(`${kind} ${name}`, { kind, name, path });
    }
  }
  return [...seen.values()];
}

function restrictedUses(policy, uses) {
  return uses
    .map((use) => ({ ...use, capability: restrictedCapability(policy, use.kind, use.name) }))
    .filter(({ capability }) => capability);
}

function unclassifiedFailures(policy, uses) {
  return uses
    .filter(({ kind, name }) => isUnclassified(policy, kind, name))
    .map(
      ({ kind, name, path }) =>
        `${path}: unclassified ${UNCLASSIFIED_LABEL[kind]}${name}: classify it under restricted or unrestricted in scripts/plugin-mod-gate/mod-policy.json`,
    );
}

function approvalFailures(plugin, approval, used) {
  const unapproved = used
    .filter(({ kind, name }) => !approval[kind].includes(name))
    .map(
      ({ kind, name, path, capability }) =>
        `${path} ${USE_LABEL[kind]}${name} (${capability}), which is not approved; remove it, or have a reviewer add "${name}" to mods.${plugin}.${kind}`,
    );
  const stale = APPROVAL_KINDS.flatMap((kind) =>
    approval[kind]
      .filter((name) => !used.some((use) => use.kind === kind && use.name === name))
      .map(
        (name) =>
          `stale approval: no module ${USE_LABEL[kind]}${name} any more; remove it from mods.${plugin}.${kind}`,
      ),
  );
  return [...unapproved, ...stale];
}

export function checkCapabilities({ plugin, pluginDir, declared, report, policy }) {
  const isMod = declared.modules.length > 0 || declared.problems.length > 0 || namesModule(report);
  const outcome = (failures, approved = []) => ({
    isMod,
    failures: failures.map((line) => `${plugin}: ${line}`),
    approved,
  });
  if (!isMod) return outcome([]);
  if (policy.guardPlugins.includes(plugin))
    return outcome([
      "a guard plugin may not ship a mod; remove the module and keep the guard a settings hook",
    ]);

  const unreadable = [
    ...declared.problems,
    ...reportProblems({
      plugin,
      pluginDir,
      report,
      declaredPaths: declared.modules.map(({ path }) => path),
    }),
  ];
  if (unreadable.length) return outcome(unreadable);

  const approval = approvalFor(policy, plugin);
  const uses = distinctUses(reportedModules(report));
  const used = restrictedUses(policy, uses);
  const failures = [
    ...unclassifiedFailures(policy, uses),
    ...approvalFailures(plugin, approval, used),
  ];
  return outcome(failures, failures.length ? [] : used);
}
