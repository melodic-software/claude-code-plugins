import { readFileSync } from "node:fs";

const EVERY_EVENT = "*";
const NAMESPACE_WILDCARD = ".*";
const NEGATION = "!";
const CLASSIC_NAMESPACE = "classic.";
const SETTINGS_GUARD_CAPABILITY = "blocking settings-hook event";

const PATTERN = /^[A-Za-z_]\w*\.(?:\*|[A-Za-z_]\w*)$/;
const CLASSIFIED_KINDS = Object.freeze(["calls", "hooks"]);

export const APPROVAL_KINDS = Object.freeze(["calls", "hooks", "hosts"]);

export const isStringList = (value) =>
  Array.isArray(value) && value.every((item) => typeof item === "string" && item !== "");

export const isRecord = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

function covers(pattern, name) {
  if (pattern === EVERY_EVENT || pattern === name) return true;
  return pattern.endsWith(NAMESPACE_WILDCARD) && name.startsWith(pattern.slice(0, -1));
}

export function reaches(used, restricted) {
  if (used.startsWith(NEGATION)) return !covers(used.slice(NEGATION.length), restricted);
  return covers(used, restricted) || covers(restricted, used);
}

export function restrictedCapability(policy, kind, name) {
  const rule = policy.restricted.find((candidate) =>
    candidate[kind].some((pattern) => reaches(name, pattern)),
  );
  if (rule) return rule.capability;
  const isClassicGuard =
    kind === "hooks" &&
    policy.settingsGuardEvents.some((event) => reaches(name, CLASSIC_NAMESPACE + event));
  return isClassicGuard ? SETTINGS_GUARD_CAPABILITY : undefined;
}

export function isUnclassified(policy, kind, name) {
  return (
    CLASSIFIED_KINDS.includes(kind) &&
    !restrictedCapability(policy, kind, name) &&
    !policy.unrestricted[kind].some((pattern) => covers(pattern, name))
  );
}

function requireKeys(record, keys, where) {
  if (!isRecord(record)) throw new Error(`${where} must be an object`);
  const unknown = Object.keys(record).filter((key) => !keys.includes(key));
  if (unknown.length) throw new Error(`${where} has unknown key(s): ${unknown.join(", ")}`);
}

function requireStringLists(record, keys, where) {
  for (const key of keys) {
    if (!isStringList(record[key])) throw new Error(`${where}.${key} must be a list of names`);
    if (new Set(record[key]).size !== record[key].length)
      throw new Error(`${where}.${key} repeats a name`);
  }
}

function requireUnrestricted(policy) {
  requireKeys(policy.unrestricted, CLASSIFIED_KINDS, "policy.unrestricted");
  requireStringLists(policy.unrestricted, CLASSIFIED_KINDS, "policy.unrestricted");
  for (const kind of CLASSIFIED_KINDS) {
    const where = `policy.unrestricted.${kind}`;
    const names = policy.unrestricted[kind];
    if (!names.length) throw new Error(`${where} must list at least one name`);
    for (const name of names) {
      if (!PATTERN.test(name))
        throw new Error(`${where} lists "${name}", which is neither noun.method nor noun.*`);
      const capability = restrictedCapability(policy, kind, name);
      if (capability)
        throw new Error(`${where} lists "${name}", which is also restricted (${capability})`);
    }
  }
}

function requireApproval(policy, plugin, approval) {
  const where = `mods.${plugin}`;
  requireKeys(approval, [...APPROVAL_KINDS, "settingsGuards", "reason"], where);
  requireStringLists(approval, [...APPROVAL_KINDS, "settingsGuards"], where);
  if (typeof approval.reason !== "string" || approval.reason.trim() === "")
    throw new Error(`${where}.reason must say why the plugin needs what it lists`);
  if (policy.guardPlugins.includes(plugin))
    throw new Error(`${where} approves a mod in a plugin that guardPlugins bars from mods`);
  for (const kind of APPROVAL_KINDS) {
    for (const name of approval[kind]) {
      if (!restrictedCapability(policy, kind, name))
        throw new Error(`${where}.${kind} lists "${name}", which nothing restricts; remove it`);
    }
  }
}

export function parsePolicy(text) {
  const policy = JSON.parse(text);
  requireKeys(
    policy,
    ["restricted", "unrestricted", "guardPlugins", "settingsGuardEvents", "mods"],
    "policy",
  );
  requireStringLists(policy, ["guardPlugins", "settingsGuardEvents"], "policy");
  if (!Array.isArray(policy.restricted) || !policy.restricted.length)
    throw new Error("policy.restricted must list at least one capability");
  policy.restricted.forEach((rule, index) => {
    const where = `restricted[${index}]`;
    requireKeys(rule, ["capability", ...APPROVAL_KINDS], where);
    requireStringLists(rule, APPROVAL_KINDS, where);
    if (typeof rule.capability !== "string" || rule.capability === "")
      throw new Error(`${where}.capability must be a name`);
  });
  requireUnrestricted(policy);
  if (!isRecord(policy.mods)) throw new Error("policy.mods must be an object");
  for (const [plugin, approval] of Object.entries(policy.mods))
    requireApproval(policy, plugin, approval);
  return policy;
}

export function loadPolicy(file) {
  try {
    return parsePolicy(readFileSync(file, "utf8"));
  } catch (error) {
    throw new Error(`${file}: ${error.message}`);
  }
}

export function approvalFor(policy, plugin) {
  return Object.hasOwn(policy.mods, plugin)
    ? policy.mods[plugin]
    : { calls: [], hooks: [], hosts: [], settingsGuards: [] };
}
