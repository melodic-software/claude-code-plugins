import { profileNamed, sourcesOf } from "./profile-files.mjs";

/** @typedef {"session" | "folder" | "initial"} Target */

export class PlanError extends Error {}

export const TARGET_LEVEL = { session: "session", folder: "local", initial: "user" };
const PRECEDENCE = ["managed", "session", "local", "project", "user"];

const marketplaceOf = (id) => id.slice(id.lastIndexOf("@") + 1);
const entriesOf = (layers, level) => layers[level]?.enabledPlugins ?? {};

/** Close over dependencies before applying explicit exclusions. */
export function profileMembers(wanted, inventory, exclude) {
  const out = new Set(wanted);
  const queue = [...out];
  while (queue.length) {
    for (const dep of inventory.get(queue.pop())?.dependsOn ?? []) {
      if (!out.has(dep)) {
        out.add(dep);
        queue.push(dep);
      }
    }
  }
  for (const id of exclude) out.delete(id);
  return out;
}

function pinsFor(target, layers) {
  const pins = new Map();
  const take = (level, by) => {
    for (const [id, value] of Object.entries(entriesOf(layers, level))) if (!pins.has(id)) pins.set(id, { id, by, value });
  };
  take("managed", "managed");
  if (target === "initial") {
    take("local", "folder");
    take("project", "folder");
  } else {
    for (const [id, value] of Object.entries(entriesOf(layers, "project"))) {
      if (Object.is(value, false) && !pins.has(id)) pins.set(id, { id, by: "repository", value });
    }
  }
  return pins;
}

/** The always-on members a profile that keeps always-on excludes; AC24 rejects any. */
export const excludedAlwaysOn = (catalog, profile) =>
  profile.keepsAlwaysOn ? [...profile.exclude].filter((id) => catalog.alwaysOn.plugins.has(id) || catalog.alwaysOn.optional.has(id)) : [];

export const effective = (layers, id) => PRECEDENCE.map((level) => entriesOf(layers, level)[id]).find((v) => v !== undefined);

export function plan({ catalog, profile: name, inventory, layers, current = layers, target, add = [] }) {
  if (!(target in TARGET_LEVEL)) throw new PlanError(`unknown target ${JSON.stringify(target)}: use session, folder or initial`);
  const chosen = profileNamed(catalog, name);
  if (!chosen) throw new PlanError(`no profile named ${JSON.stringify(name)}`);
  const always = catalog.alwaysOn;
  const blocked = excludedAlwaysOn(catalog, chosen);
  if (blocked.length) throw new PlanError(`profile ${name} excludes always-on members: ${blocked.join(", ")}`);

  const sources = sourcesOf(catalog, chosen);
  const leftOut = sources.includes(always) ? [] : [...always.plugins, ...always.optional];
  const all = (field) => sources.flatMap((p) => [...p[field]]);
  const members = new Set(all("plugins"));
  const optional = new Set(all("optional").filter((id) => !members.has(id)));
  const exclude = new Set(all("exclude"));
  const repository = entriesOf(layers, "project");
  const repoEnabled = Object.keys(repository).filter((id) => Object.is(repository[id], true));
  const pins = pinsFor(target, layers);

  const added = profileMembers(add, inventory, []);
  const wanted = [...members, ...[...optional].filter((id) => inventory.has(id)), ...repoEnabled];
  const desired = profileMembers(wanted, inventory, exclude);
  for (const id of added) desired.add(id);
  const governed = new Set([...members, ...optional, ...exclude, ...leftOut].map(marketplaceOf));

  const writes = {};
  const pinned = [];
  const untouched = [];
  for (const id of inventory.keys()) {
    if (!governed.has(marketplaceOf(id)) && !added.has(id)) untouched.push(id);
    else if (pins.has(id)) pinned.push(pins.get(id));
    else if (!(Object.is(repository[id], true) && !exclude.has(id))) writes[id] = desired.has(id);
  }

  const leftAlone = new Set(untouched);
  const neededBy = new Map();
  const onAfter = (id) => (id in writes ? writes[id] : Object.is(effective(layers, id), true));
  const queue = [...desired].filter((id) => inventory.has(id) && !leftAlone.has(id) && onAfter(id));
  const walked = new Set(queue);
  while (queue.length) {
    const id = queue.pop();
    for (const dep of inventory.get(id).dependsOn ?? []) {
      if (!leftAlone.has(dep)) continue;
      if (!Object.is(effective(layers, dep), true)) neededBy.set(dep, [...new Set([...(neededBy.get(dep) ?? []), id])]);
      if (!walked.has(dep)) {
        walked.add(dep);
        queue.push(dep);
      }
    }
  }
  const offAt = (id) => PRECEDENCE.find((level) => entriesOf(layers, level)[id] !== undefined) ?? null;
  const dependenciesOff = [...neededBy].map(([id, by]) => ({ id, neededBy: by.sort(), offAt: offAt(id) }));

  const install = (id) => `claude plugin install ${id}`;
  const missing = [
    ...[...desired].filter((id) => !inventory.has(id) && !optional.has(id)).map((id) => ({ id, optional: false, install: install(id) })),
    ...[...optional].filter((id) => !inventory.has(id)).map((id) => ({ id, optional: true, install: install(id) })),
  ];

  const enabled = Object.keys(writes).filter((id) => writes[id] && !Object.is(effective(current, id), true));
  const disabled = Object.keys(writes).filter((id) => !writes[id] && Object.is(effective(current, id), true));
  const ships = (id) => inventory.get(id).ships;
  const managedSkills = layers.managed?.skillOverrides ?? {};
  const skillWrites = Object.fromEntries(
    all("hideSkills").filter((skill) => !(skill in managedSkills)).map((skill) => [skill, "off"]),
  );

  const onlyRepository = (field, id) =>
    sources.some((p) => p.fromRepository?.[field].has(id)) &&
    !sources.some((p) => !p.fromRepository?.[field].has(id) && (field === "plugins" ? p.plugins.has(id) || p.optional.has(id) : p.hideSkills.has(id)));

  return {
    target,
    profile: name,
    writes,
    skillWrites,
    enabled,
    disabled,
    ignored: sources.flatMap((p) => p.ignored ?? []),
    repositoryOn: enabled.filter((id) => onlyRepository("plugins", id)),
    repositorySkills: Object.keys(skillWrites).filter((skill) => onlyRepository("hideSkills", skill)),
    pinned,
    missing,
    untouched,
    dependenciesOff,
    mcpOrLspOn: enabled.filter((id) => ships(id).mcp || ships(id).lsp),
    hookPluginsOff: disabled.filter((id) => ships(id).hooks || ships(id).mod),
    alwaysOnOff: leftOut.filter((id) => !(writes[id] ?? true)),
    alwaysOnKept: leftOut.filter((id) => inventory.has(id)).flatMap((id) => {
      if (writes[id]) return [{ id, by: "profile" }];
      if (Object.is(pins.get(id)?.value, true)) return [{ id, by: pins.get(id).by }];
      return !(id in writes) && !pins.has(id) && Object.is(repository[id], true) ? [{ id, by: "repository" }] : [];
    }),
  };
}
