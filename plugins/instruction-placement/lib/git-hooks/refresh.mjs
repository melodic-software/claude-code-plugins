// GENERATED from lib/git-hooks/refresh.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { closeSync, lstatSync, mkdirSync, mkdtempSync, openSync, renameSync, rmSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import {
  assetName,
  compareVersions,
  isDeclined,
  LIB_NAME,
  REFRESH_BACKUP_DIR,
  REFRESH_BACKUP_LIB,
  readText,
  symlinkOnPath,
} from "./common.mjs";
import { detect, entryPaths, hooksDirOwned, list, unsafeTarget } from "./detection.mjs";
import { readStamp } from "./manifest.mjs";

const LOCK_NAME = ".plugin-refresh.lock";
const STALE_LOCK_MS = 60_000;

function acquireLock(hooksDir) {
  const lockFile = path.join(hooksDir, LOCK_NAME);
  mkdirSync(hooksDir, { recursive: true });
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const fd = openSync(lockFile, "wx");
      writeFileSync(fd, `${process.pid}\n`);
      closeSync(fd);
      return () => rmSync(lockFile, { force: true });
    } catch (err) {
      if (err.code !== "EEXIST") return null;
      try {
        if (Date.now() - statSync(lockFile).mtimeMs > STALE_LOCK_MS) {
          rmSync(lockFile, { force: true });
          continue;
        }
      } catch {
      }
      return null;
    }
  }
  return null;
}

function isRefreshableEntry(info, plugin, entry, { copies, row, resuming }) {
  if (isDeclined(info, plugin, entry)) return false;
  const mine = copies.filter((c) => c.entryId === entry.name);
  if (mine.length === 0 || mine.some((c) => c.scope !== "local")) return false;
  if (resuming && row?.state === "ok") {
    return mine.every((c) => {
      const stamp = readStamp(readText(c.file) ?? "");
      return Boolean(stamp?.version) && compareVersions(stamp.version, plugin.version) === 0;
    });
  }
  return mine.every((c) => {
    const stamp = readStamp(readText(c.file) ?? "");
    return Boolean(stamp?.version) && compareVersions(stamp.version, plugin.version) < 0;
  });
}

function canRefreshEntries(info, plugin, rows, resuming) {
  if (!plugin.version || rows.length === 0) return false;
  if (rows.some((r) => r.retired)) return false;
  if (!rows.some((r) => r.state === "stale")) return false;
  const allowedStates = resuming ? ["stale", "ok"] : ["stale"];
  if (!rows.every((r) => allowedStates.includes(r.state))) return false;
  const copies = list(info, plugin);
  const rowByEntry = new Map(rows.map((r) => [r.entry, r]));
  return plugin.entries.every((entry) =>
    isRefreshableEntry(info, plugin, entry, { copies, row: rowByEntry.get(entry.name), resuming }),
  );
}

function refreshPluginDir(info, plugin, manager) {
  const firstPaths = entryPaths(info, plugin, plugin.entries[0], "local", manager);
  return { anchor: firstPaths.anchor, dir: path.dirname(firstPaths.script) };
}

function unsafeRefreshBackup(anchor, dir) {
  const backupDir = path.join(dir, REFRESH_BACKUP_DIR);
  if (symlinkOnPath(anchor, backupDir)) return true;
  try {
    if (!lstatSync(backupDir).isDirectory()) return true;
  } catch {
  }
  return Boolean(symlinkOnPath(anchor, path.join(dir, REFRESH_BACKUP_LIB)));
}

function isRefreshBlocked(info, plugin, manager) {
  if (manager === "conflict" || manager === "husky" || hooksDirOwned(info, "local", manager)) return true;
  if (plugin.entries.some((entry) => unsafeTarget(info, plugin, entry, "local", manager))) return true;
  const { anchor, dir } = refreshPluginDir(info, plugin, manager);
  return unsafeRefreshBackup(anchor, dir);
}

function isNonSymlinkDir(file) {
  try {
    const st = lstatSync(file);
    return st.isDirectory() && !st.isSymbolicLink();
  } catch {
    return false;
  }
}

function hasRefreshBackup(dir) {
  return isNonSymlinkDir(path.join(dir, REFRESH_BACKUP_DIR)) || readText(path.join(dir, REFRESH_BACKUP_LIB)) !== null;
}

function uniqueAssetNames(plugin) {
  const names = new Set();
  for (const entry of plugin.entries) {
    for (const asset of entry.assets ?? []) {
      const name = assetName(asset);
      if (name && name !== "." && name !== ".." && !name.includes("/") && !name.includes("\\")) {
        names.add(name);
      }
    }
  }
  return [...names];
}

function prepareRefreshBackup(dir, plugin) {
  const backupDir = path.join(dir, REFRESH_BACKUP_DIR);
  if (isNonSymlinkDir(backupDir)) return backupDir;
  const tmpDir = mkdtempSync(path.join(dir, `${REFRESH_BACKUP_DIR}.tmp-`));
  let committed = false;
  try {
    const priorLib = readText(path.join(dir, REFRESH_BACKUP_LIB)) ?? readText(path.join(dir, LIB_NAME));
    if (priorLib !== null) {
      writeFileSync(path.join(tmpDir, LIB_NAME), priorLib, { flag: "wx", mode: 0o644 });
    }
    for (const name of uniqueAssetNames(plugin)) {
      const text = readText(path.join(dir, name));
      if (text === null) continue;
      const dst = path.join(tmpDir, name);
      if (path.dirname(dst) !== tmpDir) continue;
      writeFileSync(dst, text, { flag: "wx", mode: 0o644 });
    }
    renameSync(tmpDir, backupDir);
    committed = true;
    return backupDir;
  } finally {
    if (!committed) rmSync(tmpDir, { recursive: true, force: true });
  }
}

function removeRefreshBackup(dir) {
  const backupDir = path.join(dir, REFRESH_BACKUP_DIR);
  if (isNonSymlinkDir(backupDir)) rmSync(backupDir, { recursive: true, force: true });
  const legacyLib = path.join(dir, REFRESH_BACKUP_LIB);
  try {
    if (!lstatSync(legacyLib).isSymbolicLink()) rmSync(legacyLib, { force: true });
  } catch {
  }
}

function copyStaleEntries(info, plugin, manager, staleEntries, { copy, onAfterLib }) {
  const refreshedNames = [];
  let failed = false;
  for (const entry of plugin.entries) {
    if (!staleEntries.has(entry.name)) continue;
    const status = copy(info, plugin, entry, {
      scope: "local",
      manager,
      force: false,
      judged: "stale",
      preserveDecline: true,
      onAfterLib,
    });
    if (status === "refreshed" || status === "unchanged") refreshedNames.push(entry.name);
    else failed = true;
  }
  return { refreshedNames, failed };
}

function formatRefreshLines(info, plugin, refreshedNames, remaining, driftLine) {
  const lines = [];
  if (refreshedNames.length) {
    const suffix = remaining.length === 0 ? "verify ok" : "verify drift";
    lines.push(`${plugin.name}: refreshed ${refreshedNames.join(", ")} in ${path.basename(info.top)} (${suffix})`);
  }
  for (const row of remaining) lines.push(driftLine(plugin, row));
  return lines;
}

export function refreshStale(info, plugin, opts) {
  const { copy, verify, driftLine, DRIFT, onAfterLib } = opts;
  const before = verify(info, plugin, { tools: false });
  const fallback = before.filter((r) => DRIFT.includes(r.state)).map((r) => driftLine(plugin, r));
  const noop = { refreshed: false, entries: [], remaining: [], lines: fallback };
  const { manager } = detect(info);
  if (isRefreshBlocked(info, plugin, manager)) return noop;
  const { dir } = refreshPluginDir(info, plugin, manager);
  const resuming = hasRefreshBackup(dir);
  if (!canRefreshEntries(info, plugin, before, resuming)) return noop;
  const release = acquireLock(info.hooksDir);
  if (!release) return noop;
  const staleEntries = new Set(before.filter((r) => r.state === "stale").map((r) => r.entry));
  let refreshedNames = [];
  try {
    prepareRefreshBackup(dir, plugin);
    const applied = copyStaleEntries(info, plugin, manager, staleEntries, { copy, onAfterLib });
    refreshedNames = applied.refreshedNames;
    if (!applied.failed) removeRefreshBackup(dir);
  } finally {
    release();
  }
  const after = verify(info, plugin, { tools: false });
  const remaining = after.filter((r) => DRIFT.includes(r.state));
  const lines = formatRefreshLines(info, plugin, refreshedNames, remaining, driftLine);
  return { refreshed: refreshedNames.length > 0, entries: refreshedNames, remaining, lines };
}
