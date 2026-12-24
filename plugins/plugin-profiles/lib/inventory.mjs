import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { readJson } from "./atomic-file.mjs";
import { claudeCommand } from "./claude-command.mjs";
import { marketplaceOf } from "./profile-files.mjs";

export class InventoryError extends Error {}

const SCOPE_RANK = { local: 3, project: 2 };

function claude(args) {
  const what = `claude ${args.slice(0, 2).join(" ")}`;
  const { file, refusal } = claudeCommand();
  if (refusal) return new Error(`${what} could not start (${refusal})`);
  const result = spawnSync(file, args, { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
  if (result.error) return new Error(`${what} could not start (${result.error.code ?? result.error.message})`);
  if (result.status !== 0) return new Error(`${what} exited ${result.status}: ${`${result.stderr}${result.stdout}`.trim()}`);
  return result.stdout;
}

function parseJson(text, what) {
  if (text instanceof Error) throw new InventoryError(text.message);
  try {
    return JSON.parse(text);
  } catch (error) {
    throw new InventoryError(`${what} is not valid JSON (${error.message})`);
  }
}

function cliList(args, run = () => claude(args)) {
  const what = `claude ${args.join(" ")}`;
  const list = parseJson(run(), what);
  if (!Array.isArray(list)) throw new InventoryError(`${what} did not return a list`);
  return list;
}

export const recordsFromCli = (run) => cliList(["plugin", "list", "--json"], run);

export function knownMarketplaces(run) {
  const list = cliList(["plugin", "marketplace", "list", "--json"], run);
  return new Set(list.map((m) => m?.name).filter((name) => typeof name === "string"));
}

export function marketplaceLocation(configDir, name) {
  const path = join(configDir, "plugins", "known_marketplaces.json");
  const location = readJson(path)?.[name]?.installLocation;
  if (typeof location !== "string" || !location) throw new InventoryError(`${path} gives no installLocation for the ${name} marketplace`);
  return location;
}

export function installPlugin(id, run = claude) {
  const out = run(["plugin", "install", id, "--scope", "user"]);
  if (out instanceof Error) throw new InventoryError(out.message);
}

export function recordsFromDisk(configDir, read = (path) => readFileSync(path, "utf8")) {
  const path = join(configDir, "plugins", "installed_plugins.json");
  let text;
  try {
    text = read(path);
  } catch (error) {
    if (error.code === "ENOENT") return [];
    throw new InventoryError(`${path} cannot be read (${error.code ?? error.message})`);
  }
  const plugins = parseJson(text, path)?.plugins ?? {};
  return Object.entries(plugins).flatMap(([id, list]) => (Array.isArray(list) ? list : [list]).map((r) => ({ ...r, id })));
}

const nonEmpty = (value) => (Array.isArray(value) ? value.length > 0 : value != null && typeof value === "object" ? Object.keys(value).length > 0 : Boolean(value));

function skillsIn(root) {
  try {
    return readdirSync(join(root, "skills"), { withFileTypes: true })
      .filter((e) => e.isDirectory() && existsSync(join(root, "skills", e.name, "SKILL.md")))
      .map((e) => e.name)
      .sort();
  } catch {
    return [];
  }
}

function describe(id, record) {
  const installPath = (typeof record.installPath === "string" && record.installPath) || null;
  const inPlugin = (...parts) => (installPath ? join(installPath, ...parts) : "");
  const manifest = readJson(inPlugin(".claude-plugin", "plugin.json")) ?? {};
  const hooks = readJson(inPlugin("hooks", "hooks.json")) ?? {};
  const marketplace = marketplaceOf(id);
  const dependsOn = (Array.isArray(manifest.dependencies) ? manifest.dependencies : [])
    .map((dep) => (typeof dep === "string" ? { name: dep } : dep))
    .filter((dep) => typeof dep?.name === "string" && dep.name)
    .map(({ name, marketplace: from }) => (name.includes("@") ? name : `${name}@${typeof from === "string" && from ? from : marketplace}`));
  return {
    id,
    version: record.version ?? null,
    installPath,
    dependsOn,
    ships: {
      hooks: nonEmpty(hooks.hooks),
      mod: nonEmpty(hooks.modules),
      mcp: nonEmpty(manifest.mcpServers) || existsSync(inPlugin(".mcp.json")),
      lsp: nonEmpty(manifest.lspServers) || existsSync(inPlugin(".lsp.json")),
    },
    skills: installPath ? skillsIn(installPath) : [],
  };
}

export function recordsInScope({ projectDir, records }) {
  const here = resolve(projectDir);
  const best = new Map();
  for (const r of records) {
    if (typeof r?.id !== "string" || !r.id.includes("@")) continue;
    const rank = SCOPE_RANK[r.scope] ?? 1;
    if (rank > 1 && (typeof r.projectPath !== "string" || resolve(r.projectPath) !== here)) continue;
    if ((best.get(r.id)?.rank ?? 0) < rank) best.set(r.id, { rank, record: r });
  }
  return new Map([...best].map(([id, { record }]) => [id, record]));
}

export const inventory = (options) => new Map([...recordsInScope(options)].map(([id, record]) => [id, describe(id, record)]));
