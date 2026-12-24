// GENERATED from lib/git-hooks/manifest.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { createHash } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import path from "node:path";
import {
  assetName,
  assetPaths,
  copyMode,
  EVENTS,
  isNonSymlinkDir,
  LIB_NAME,
  lf,
  NAME_RE,
  REFRESH_BACKUP_DIR,
  REFRESH_BACKUP_LIB,
  readText,
  SCRIPT_RE,
  STAMP_RE,
  UsageError,
  VERSION_LINE_RE,
  VERSION_RE,
  writeIfChanged,
} from "./common.mjs";

export const LIB_PARTS = ["standards-check-lib.sh", "missing-tool.sh"];
const MAX_STAMP_TRIES = 1024;

function assetErrors(assets, where) {
  if (assets === undefined) return [];
  if (!Array.isArray(assets)) return [`${where}.assets must be a list of paths`];
  const bad = assets.filter((a) => typeof a !== "string" || !a || path.isAbsolute(a) || a.split(/[\\/]/).includes(".."));
  if (bad.length) return [`${where}.assets must be relative paths inside the plugin`];
  const names = assets.map(assetName);
  const reserved = [LIB_NAME, ...LIB_PARTS];
  if (new Set(names).size !== names.length || names.some((n) => reserved.includes(n))) {
    return [`${where}.assets need distinct base names other than ${reserved.join(", ")}`];
  }
  return [];
}

function entryErrors(entry, i) {
  const where = `entries[${i}]`;
  const errors = [];
  if (!NAME_RE.test(entry?.name ?? "")) errors.push(`${where}.name must match ${NAME_RE.source}`);
  if (!EVENTS.includes(entry?.event)) errors.push(`${where}.event must be one of ${EVENTS.join(", ")}`);
  if (!SCRIPT_RE.test(entry?.script ?? "")) errors.push(`${where}.script must be a .sh file name`);
  if (!Array.isArray(entry?.tools) || !entry.tools.every((t) => NAME_RE.test(t))) {
    errors.push(`${where}.tools must be a list of tool names`);
  }
  if (typeof entry?.rewrites !== "boolean") errors.push(`${where}.rewrites must be true or false`);
  else if (entry.rewrites && entry.event === "pre-push") errors.push(`${where}: a pre-push entry cannot rewrite`);
  if (entry?.resolved !== undefined && typeof entry.resolved !== "boolean") errors.push(`${where}.resolved must be true or false`);
  if (entry?.unskippable !== undefined && typeof entry.unskippable !== "boolean") {
    errors.push(`${where}.unskippable must be true or false`);
  }
  return [...errors, ...assetErrors(entry?.assets, where)];
}

const remotePathOk = (p) => /\.ya?ml$/.test(p) && !path.isAbsolute(p) && !p.split(/[\\/]/).includes("..");

function remoteErrors(remote) {
  if (remote === undefined) return [];
  const errors = [];
  if (!/^(https:\/\/|git@)\S+$/.test(remote?.git_url ?? "")) errors.push("remote.git_url must be an https or ssh git URL");
  if (!/^[A-Za-z0-9][A-Za-z0-9._/-]*$/.test(remote?.ref ?? "")) errors.push("remote.ref must be a branch or tag name");
  if (!remotePathOk(remote?.config ?? "")) errors.push("remote.config must be a relative .yml path inside the remote repository");
  if (remote?.aggregate !== undefined && !remotePathOk(String(remote.aggregate))) {
    errors.push("remote.aggregate must be a relative .yml path inside the remote repository");
  }
  return errors;
}

function earlierErrors(names) {
  if (names === undefined) return [];
  if (!Array.isArray(names) || !names.every((n) => typeof n === "string" && NAME_RE.test(n))) {
    return [`entries.json earlierNames must be a list of plugin names matching ${NAME_RE.source}`];
  }
  return new Set(names).size === names.length ? [] : ["entries.json names an earlier name twice"];
}

function earlierEntryErrors(rules, entries) {
  if (rules === undefined) return [];
  const names = new Set(entries.map((e) => e?.name));
  const shape = (r) => NAME_RE.test(r?.from ?? "") && Array.isArray(r.to) && r.to.length > 0 && r.to.every((t) => names.has(t));
  if (!Array.isArray(rules) || !rules.every(shape)) {
    return ["entries.json earlierEntries must be a list of { from: <entry name>, to: [<entry names this manifest lists>] }"];
  }
  if (rules.some((r) => names.has(r.from))) return ["entries.json earlierEntries names a current entry as from"];
  return new Set(rules.map((r) => r.from)).size === rules.length ? [] : ["entries.json earlierEntries names an old entry twice"];
}

function retiredErrors(retired, manifest) {
  if (retired === undefined) return [];
  const taken = new Set([...manifest.entries.map((e) => e?.name), ...(manifest.earlierEntries ?? []).map((r) => r?.from)]);
  const carries = (r) => r.carriedBy === undefined || manifest.entries.some((e) => e?.name === r.carriedBy && e.event === r.event);
  const shape = (r) =>
    NAME_RE.test(r?.name ?? "") && EVENTS.includes(r.event) && SCRIPT_RE.test(r.script ?? "") && !taken.has(r.name) && carries(r);
  if (!Array.isArray(retired) || !retired.every(shape) || new Set(retired.map((r) => r.name)).size !== retired.length) {
    return [
      "entries.json retiredEntries must be a list of { name, event, script, assets?, carriedBy? } for entries this manifest no longer lists or renames, carriedBy naming a current entry on the same event",
    ];
  }
  return retired.flatMap((r, i) => assetErrors(r.assets, `retiredEntries[${i}]`));
}

function ecosystemsErrors(ids) {
  if (ids === undefined) return [];
  if (!Array.isArray(ids) || ids.length === 0 || !ids.every((id) => typeof id === "string" && NAME_RE.test(id)) || new Set(ids).size !== ids.length) {
    return [`entries.json ecosystems must be a list of ecosystem ids matching ${NAME_RE.source}`];
  }
  return [];
}

export function validateEntries(manifest) {
  if (!Array.isArray(manifest?.entries) || manifest.entries.length === 0) {
    return ["entries.json needs a non-empty entries list"];
  }
  const errors = [
    ...manifest.entries.flatMap(entryErrors),
    ...remoteErrors(manifest.remote),
    ...earlierErrors(manifest.earlierNames),
    ...earlierEntryErrors(manifest.earlierEntries, manifest.entries),
    ...retiredErrors(manifest.retiredEntries, manifest),
    ...ecosystemsErrors(manifest.ecosystems),
  ];
  const names = manifest.entries.map((e) => e?.name);
  if (new Set(names).size !== names.length) errors.push("entries.json names an entry twice");
  return errors;
}

export function marketplaceRecord(root) {
  const market = path.resolve(root, "..", "..");
  const cache = path.dirname(market);
  if (path.basename(cache) !== "cache") return null;
  try {
    return JSON.parse(readText(path.join(path.dirname(cache), "known_marketplaces.json")) ?? "{}")?.[path.basename(market)] ?? null;
  } catch {
    return null;
  }
}

export function marketplaceClone(plugin) {
  const location = marketplaceRecord(plugin.root)?.installLocation;
  return typeof location === "string" ? [location] : [];
}

function marketplaceGitUrl(root, shipped) {
  const source = marketplaceRecord(root)?.source;
  let url;
  if (source?.source === "github" && /^[\w.-]+\/[\w.-]+$/.test(source.repo ?? "")) url = `https://github.com/${source.repo}`;
  else if (source?.source === "git" && typeof source.url === "string") url = source.url.replace(/\.git$/, "");
  if (!/^(https:\/\/|git@)\S+$/.test(url ?? "")) return undefined;
  const same = (u) => u.replace(/^git@([^:]+):/, "https://$1/").replace(/\/+$/, "").toLowerCase();
  return same(url) === same(shipped) ? shipped : url;
}

const withLibParts = (entry) => ({ ...entry, assets: [...(entry.assets ?? []), ...LIB_PARTS.map((part) => `lib/git-hooks/${part}`)] });

export function loadPlugin(root) {
  let name = path.basename(path.resolve(root));
  let version = null;
  try {
    const meta = JSON.parse(readFileSync(path.join(root, ".claude-plugin", "plugin.json"), "utf8"));
    name = meta.name || name;
    if (typeof meta.version === "string" && VERSION_RE.test(meta.version)) version = meta.version;
  } catch {
  }
  if (!NAME_RE.test(name)) throw new UsageError(`plugin name "${name}" must match ${NAME_RE.source}`);
  const file = path.join(root, "git-hooks", "entries.json");
  const text = readText(file);
  if (text === null) throw new UsageError(`${name}: no git-hooks/entries.json`);
  let manifest;
  try {
    manifest = JSON.parse(text);
  } catch (err) {
    throw new UsageError(`${name}: entries.json is not valid JSON: ${err.message}`);
  }
  const errors = validateEntries(manifest);
  if (manifest.earlierNames?.includes?.(name)) errors.push("entries.json earlierNames lists the plugin's own name");
  if (errors.length) throw new UsageError(`${name}: ${errors.join("; ")}`);
  const libText = readText(path.join(root, "lib", "git-hooks", LIB_NAME));
  if (libText === null) throw new UsageError(`${name}: lib/git-hooks/${LIB_NAME} is missing`);
  const gitUrl = manifest.remote && marketplaceGitUrl(root, manifest.remote.git_url);
  return {
    name,
    version,
    root,
    entries: manifest.entries.map(withLibParts),
    remote: gitUrl ? { ...manifest.remote, git_url: gitUrl } : manifest.remote,
    remoteDefault: manifest.remote?.git_url,
    earlierNames: manifest.earlierNames ?? [],
    earlierEntries: manifest.earlierEntries ?? [],
    retiredEntries: (manifest.retiredEntries ?? []).map(withLibParts),
    libText,
  };
}

function hashParts(parts) {
  const h = createHash("sha256");
  for (const [i, part] of parts.entries()) h.update(i ? "\0" : "").update(part);
  return h.digest("hex");
}

export function stampHash(scriptText, libText, assetTexts = []) {
  return hashParts([scriptText, libText, ...assetTexts].map(lf));
}

export function sourceScript(plugin, entry) {
  const text = readText(path.join(plugin.root, "git-hooks", entry.script));
  if (text === null) throw new UsageError(`${plugin.name}: git-hooks/${entry.script} is missing`);
  return text;
}

export function sourceAssets(plugin, entry) {
  return (entry.assets ?? []).map((asset) => {
    const text = readText(path.join(plugin.root, asset));
    if (text === null) throw new UsageError(`${plugin.name}: asset ${asset} is missing`);
    return { name: assetName(asset), text };
  });
}

export const sourceHash = (plugin, entry) =>
  stampHash(
    sourceScript(plugin, entry),
    plugin.libText,
    sourceAssets(plugin, entry).map((a) => a.text),
  );

export function renderCopy(plugin, entry, scriptText) {
  const lines = lf(scriptText).split("\n");
  const stamp = `# ${plugin.name} ${entry.name} sha256:${sourceHash(plugin, entry)}`;
  const header = plugin.version ? [lines[0], stamp, `# plugin-version: ${plugin.version}`] : [lines[0], stamp];
  return [...header, ...lines.slice(1)].join("\n");
}

export function writeEntryCopy(plugin, entry, dir, onAfterLib = null) {
  const script = sourceScript(plugin, entry);
  const libFile = path.join(dir, LIB_NAME);
  const support = [
    { file: libFile, text: plugin.libText },
    ...sourceAssets(plugin, entry).map((a) => ({ file: path.join(dir, a.name), text: a.text })),
  ];
  const exec = [];
  const plainFiles = [];
  let changed = false;
  for (const { file, text } of support) {
    const mode = copyMode(text);
    changed = writeIfChanged(file, text, mode) || changed;
    (mode & 0o100 ? exec : plainFiles).push(file);
    if (file === libFile && onAfterLib) onAfterLib(file);
  }
  const scriptFile = path.join(dir, entry.script);
  changed = writeIfChanged(scriptFile, renderCopy(plugin, entry, script), 0o755) || changed;
  exec.push(scriptFile);
  return { exec, plainFiles, changed };
}

export const installStatus = (before, changed) => (before === "missing" ? "installed" : changed ? "refreshed" : "unchanged");

export function readStamp(copyText) {
  const lines = lf(copyText).split("\n");
  const m = STAMP_RE.exec(lines[1] ?? "");
  if (!m) return null;
  const verMatch = VERSION_LINE_RE.exec(lines[2] ?? "");
  const version = verMatch?.[1] ?? null;
  const bodyStart = verMatch ? 3 : 2;
  return { plugin: m[1], name: m[2], hash: m[3], version, body: [lines[0], ...lines.slice(bodyStart)].join("\n") };
}

function mtimeMs(file) {
  try {
    return statSync(file).mtimeMs;
  } catch {
    return Number.NaN;
  }
}

function* combinations(items, size, from = 0) {
  if (size === 0) {
    yield [];
    return;
  }
  for (let i = from; i <= items.length - size; i++) {
    for (const rest of combinations(items, size - 1, i + 1)) yield [items[i], ...rest];
  }
}

function stampedOverFewerAssets(file, stamp, lib, assets) {
  const scriptTime = mtimeMs(file);
  const omittable = assets.filter((a) => mtimeMs(a.file) <= scriptTime);
  const bytes = (text) => Buffer.from(lf(text));
  const required = [stamp.body, lib].map(bytes);
  const assetBytes = new Map(assets.map((a) => [a, bytes(a.text)]));
  let tries = 0;
  for (let count = 1; count <= omittable.length; count++) {
    for (const leftOut of combinations(omittable, count)) {
      if (tries++ === MAX_STAMP_TRIES) return false;
      const kept = assets.filter((a) => !leftOut.includes(a));
      if (hashParts([...required, ...kept.map((a) => assetBytes.get(a))]) === stamp.hash) return true;
    }
  }
  return false;
}

function matchesStampWithLib(file, stamp, lib, assets) {
  if (stampHash(stamp.body, lib, assets.map((a) => a.text)) === stamp.hash) return true;
  return stampedOverFewerAssets(file, stamp, lib, assets);
}

export function isSafeBackupName(name) {
  return Boolean(name) && name !== "." && name !== ".." && !name.includes("/") && !name.includes("\\");
}

function readBackupFile(backupDir, name) {
  if (!isSafeBackupName(name)) return null;
  const target = path.join(backupDir, name);
  if (path.dirname(target) !== backupDir) return null;
  return readText(target);
}

function matchesRefreshBackup({ dir, file, stamp, entry, currentLib, currentAssets }) {
  const backupDir = path.join(dir, REFRESH_BACKUP_DIR);
  if (isNonSymlinkDir(backupDir)) {
    const backupLib = readBackupFile(backupDir, LIB_NAME) ?? currentLib;
    const backedUp = (entry.assets ?? []).map((a) => {
      const name = assetName(a);
      return { file: path.join(dir, name), text: readBackupFile(backupDir, name) };
    });
    const hasText = (a) => a.text !== null;
    if (matchesStampWithLib(file, stamp, backupLib, backedUp.filter(hasText))) return true;
    const merged = backedUp.map((a) => ({ file: a.file, text: a.text ?? readText(a.file) })).filter(hasText);
    if (matchesStampWithLib(file, stamp, backupLib, merged)) return true;
  }
  const backupLib = readText(path.join(dir, REFRESH_BACKUP_LIB));
  return backupLib !== null && matchesStampWithLib(file, stamp, backupLib, currentAssets);
}

export function copyState(file, entry, currentHash) {
  const text = readText(file);
  if (text === null) return "missing";
  const stamp = readStamp(text);
  const dir = path.dirname(file);
  const lib = readText(path.join(dir, LIB_NAME));
  const assets = assetPaths(dir, entry)
    .map((f) => ({ file: f, text: readText(f) }))
    .filter((a) => a.text !== null);
  if (!stamp || lib === null) return "modified";
  if (stampHash(stamp.body, lib, assets.map((a) => a.text)) !== stamp.hash) {
    if (stampedOverFewerAssets(file, stamp, lib, assets)) return "stale";
    if (matchesRefreshBackup({ dir, file, stamp, entry, currentLib: lib, currentAssets: assets })) return "stale";
    return "modified";
  }
  return stamp.hash === currentHash ? "ok" : "stale";
}
