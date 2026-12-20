// GENERATED from lib/git-hooks/refresh.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { closeSync, existsSync, mkdirSync, openSync, rmSync, statSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { compareVersions, isDeclined, LIB_NAME, REFRESH_BACKUP_LIB, readText, writeIfChanged } from "./common.mjs";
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

function isRefreshBlocked(info, plugin, manager) {
  if (manager === "conflict" || manager === "husky" || hooksDirOwned(info, "local", manager)) return true;
  return plugin.entries.some((entry) => unsafeTarget(info, plugin, entry, "local", manager));
}

function refreshBackupPath(info, plugin, manager) {
  const firstPaths = entryPaths(info, plugin, plugin.entries[0], "local", manager);
  return path.join(path.dirname(firstPaths.script), REFRESH_BACKUP_LIB);
}

function prepareLibBackup(info, plugin, manager) {
  const backupFile = refreshBackupPath(info, plugin, manager);
  const priorLib = readText(path.join(path.dirname(backupFile), LIB_NAME));
  if (priorLib !== null && !existsSync(backupFile)) {
    writeIfChanged(backupFile, priorLib, 0o644);
  }
  return backupFile;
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
  const resuming = readText(refreshBackupPath(info, plugin, manager)) !== null;
  if (!canRefreshEntries(info, plugin, before, resuming)) return noop;
  const release = acquireLock(info.hooksDir);
  if (!release) return noop;
  const staleEntries = new Set(before.filter((r) => r.state === "stale").map((r) => r.entry));
  let refreshedNames = [];
  try {
    const backupFile = prepareLibBackup(info, plugin, manager);
    const applied = copyStaleEntries(info, plugin, manager, staleEntries, { copy, onAfterLib });
    refreshedNames = applied.refreshedNames;
    if (!applied.failed) rmSync(backupFile, { force: true });
  } finally {
    release();
  }
  const after = verify(info, plugin, { tools: false });
  const remaining = after.filter((r) => DRIFT.includes(r.state));
  const lines = formatRefreshLines(info, plugin, refreshedNames, remaining, driftLine);
  return { refreshed: refreshedNames.length > 0, entries: refreshedNames, remaining, lines };
}
