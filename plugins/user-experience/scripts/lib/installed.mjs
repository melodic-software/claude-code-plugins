// GENERATED from lib/installed.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { existsSync, realpathSync, statSync } from "node:fs";
import { join, resolve } from "node:path";

const NO_MARKETPLACE = ["inline", "skills-dir", "synced"];

const isDir = (p) => existsSync(p) && statSync(p).isDirectory();

/** Plugin ids in effect here: a project or local record enabled for this project, or any other scope
 * (user, managed) enabled. A fresh local install reads `enabled: true, projectEnabled: false` with this
 * project as `projectPath`; the CLI may emit `projectPath: null`. */
function enabledPlugins(records, projectDir) {
  const here = resolve(projectDir);
  const forHere = (r) => r.projectEnabled || (r.enabled && r.projectPath != null && resolve(r.projectPath) === here);
  return new Set(records.filter((r) => (["project", "local"].includes(r.scope) ? forHere(r) : r.enabled)).map((r) => r.id));
}

/** The marketplace of the record installed at pluginRoot, or null. Each record resolves in its own
 * try, so a missing or unreadable installPath skips only that record. */
function ownMarketplace(records, pluginRoot) {
  const real = (p) => (process.platform === "win32" ? realpathSync.native(p).toLowerCase() : realpathSync.native(p));
  const root = real(pluginRoot);
  for (const r of records) {
    try {
      if (r.installPath && real(r.installPath) === root) return r.id.slice(r.id.lastIndexOf("@") + 1);
    } catch {
    }
  }
  return null;
}

/** Server name to connected (true or false) from `claude mcp list` lines shaped `name: target - status`. */
function mcpStatus(text) {
  const status = new Map();
  for (const line of text.split("\n")) {
    const m = line.match(/^(.+?): .* - (.*)$/);
    if (m) status.set(m[1], /Connected$/.test(m[2]) && !/Not connected$/i.test(m[2]));
  }
  return status;
}

/** `vendorCopies` maps a qualified detect to the other ids its own vendor publishes the plugin under,
 * any of which counts as installed. The same plugin name from any other marketplace but this plugin's
 * own, whose plugins have rows of their own, is uncertain. */
export function installed(rows, { pluginRoot, home, projectDir, projectMcpServers, pluginList, mcpList, vendorCopies = {} }) {
  const pluginText = pluginList();
  if (pluginText instanceof Error) return { installed: null, reason: pluginText.message };
  let plugins, own;
  try {
    const records = JSON.parse(pluginText);
    plugins = enabledPlugins(records, projectDir);
    own = ownMarketplace(records, pluginRoot);
  } catch (e) {
    return { installed: null, reason: `unreadable plugin list: ${e.message}` };
  }
  const mcpText = mcpList();
  if (mcpText instanceof Error) return { installed: null, reason: mcpText.message };
  const listed = mcpStatus(mcpText);
  const servers = [...listed.keys(), ...projectMcpServers];
  const server = (row) => servers.find((s) => s === row.detect || s.endsWith(`:${row.detect}`));
  const skillDirs = [join(home, ".claude/skills"), join(projectDir, ".claude/skills")];
  const resolved = own && !NO_MARKETPLACE.includes(own);
  const nameOf = (id) => id.slice(0, id.lastIndexOf("@"));
  const ids = [...plugins].filter((id) => typeof id === "string");
  const names = new Set(ids.map(nameOf));
  const qualified = new Map(rows.filter((r) => r.detect.includes("@")).map((r) => [nameOf(r.detect), r.detect]));
  const uncertain = {};
  const barePlugin = (row) => row.kind === "plugin" || (row.kind === "skill" && /^\/[^:]+:/.test(row.id));
  const byName = (row) => {
    if (!names.has(row.detect)) return false;
    if (!qualified.has(row.detect)) return true;
    uncertain[row.id] = `${row.detect} also used by ${qualified.get(row.detect)}`;
    return false;
  };
  const byId = (row) => {
    if ([row.detect, ...(vendorCopies[row.detect] ?? [])].some((id) => plugins.has(id))) return true;
    const name = nameOf(row.detect);
    const other = ids.find((id) => nameOf(id) === name && !(resolved && id === `${name}@${own}`));
    if (other) uncertain[row.id] = `${name} is installed as ${other}, not ${row.detect}`;
    return false;
  };

  const present = (row) => {
    if (row.detect.includes("@")) return byId(row);
    if (barePlugin(row)) return resolved ? plugins.has(`${row.detect}@${own}`) : byName(row);
    if (row.kind === "mcp") return server(row) !== undefined;
    if (row.kind === "skill") return skillDirs.some((d) => isDir(join(d, row.detect)));
    return false;
  };
  const reach = (row) => {
    if (row.kind === "mcp") return listed.get(server(row)) ?? null;
    return row.account === "none" ? true : null;
  };
  const found = rows.filter(present);
  return {
    installed: [...new Set(found.map((r) => r.id))],
    reachable: Object.fromEntries(found.map((r) => [r.id, reach(r)])),
    ...(!resolved && { reason: `own marketplace unresolved (${own ?? "no record at this plugin's path"}); matched by name` }),
    ...(Object.keys(uncertain).length && { uncertain }),
  };
}
