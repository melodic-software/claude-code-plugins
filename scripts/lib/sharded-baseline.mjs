/**
 * Reusable helpers for per-plugin sharded ratchet baseline directories.
 *
 * A sharded directory stores one `<shard><suffix>` file per plugin
 * (`plugins/<plugin>/...` -> `<plugin>`), routing non-plugin paths to
 * `_global<suffix>`. Parallel PRs touching disjoint plugins edit disjoint
 * baseline files and avoid merge-queue conflicts.
 */

import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  statSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { basename, dirname, join, relative, sep } from "node:path";

export const GLOBAL_SHARD = "_global";

function compareStrings(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

export function shardNameForPath(rel) {
  const parts = rel.split("/");
  if (parts.length >= 3 && parts[0] === "plugins" && parts[1]) {
    return parts[1];
  }
  return GLOBAL_SHARD;
}

export function isSingleFileMode(targetPath, suffix = ".txt") {
  if (existsSync(targetPath)) {
    return statSync(targetPath).isFile();
  }
  return targetPath.endsWith(suffix);
}

export function guardLegacyFlatBaseline(root, legacyRel, defaultDirRel, envOverride) {
  if (envOverride) return null;
  if (existsSync(join(root, legacyRel))) {
    return `${legacyRel}: legacy flat baseline ${legacyRel} exists alongside per-plugin ${defaultDirRel}/; remove ${legacyRel}`;
  }
  return null;
}

function displayPath(root, filePath) {
  const rel = relative(root, filePath).split(sep).join("/");
  return rel.startsWith("..") ? filePath : rel;
}

function loadSingleBaselineFile(filePath, options, expectedShard) {
  const { root, parseRow, suffix = ".txt", formatHint = "`<path> <count>`" } = options;
  const label = displayPath(root, filePath);
  const entries = new Map();
  const errors = [];
  const lines = readFileSync(filePath, "utf8").split(/\r?\n/);

  for (let i = 0; i < lines.length; i++) {
    const raw = lines[i];
    const row = raw.replace(/(?:^|\s+)#.*$/, "").trim();
    if (!row) continue;
    const parsed = parseRow(row, raw, i + 1, label);
    if (!parsed) {
      errors.push(`${label}: malformed row, want ${formatHint}: ${raw}`);
      continue;
    }
    if (expectedShard !== null) {
      const actualShard = shardNameForPath(parsed.path);
      if (actualShard !== expectedShard) {
        errors.push(
          `${label}:${i + 1}: row for ${parsed.path} belongs in ${actualShard}${suffix}, not ${basename(filePath)}`,
        );
        continue;
      }
    }
    if (entries.has(parsed.key)) {
      errors.push(`${label}:${i + 1}: duplicate row for ${parsed.path}`);
      continue;
    }
    entries.set(parsed.key, parsed.value);
  }
  return { entries, errors };
}

export function loadShardedBaseline(baselinePath, options) {
  const { root, suffix = ".txt" } = options;
  const entries = new Map();
  const emptyFiles = [];
  const errors = [];

  if (!existsSync(baselinePath)) {
    return { entries, emptyFiles, errors };
  }

  if (isSingleFileMode(baselinePath, suffix)) {
    const single = loadSingleBaselineFile(baselinePath, options, null);
    return { entries: single.entries, emptyFiles, errors: single.errors };
  }

  const names = readdirSync(baselinePath)
    .filter((name) => name.endsWith(suffix))
    .sort(compareStrings);
  for (const name of names) {
    const filePath = join(baselinePath, name);
    if (!statSync(filePath).isFile()) continue;
    const shard = name.slice(0, -suffix.length);
    const loaded = loadSingleBaselineFile(filePath, options, shard);
    errors.push(...loaded.errors);
    if (loaded.entries.size === 0 && loaded.errors.length === 0) {
      emptyFiles.push(displayPath(root, filePath));
      continue;
    }
    for (const [key, value] of loaded.entries) {
      if (entries.has(key)) {
        errors.push(`${displayPath(root, filePath)}: duplicate row for ${key}`);
        continue;
      }
      entries.set(key, value);
    }
  }
  return { entries, emptyFiles, errors };
}

function writeIfChanged(targetPath, content) {
  if (!existsSync(targetPath) || readFileSync(targetPath, "utf8") !== content) {
    writeFileSync(targetPath, content, "utf8");
  }
}

export function writeShardedBaseline(baselinePath, entries, options) {
  const { keyPath, formatSingle, formatShard, suffix = ".txt", changedShards = null } = options;
  if (isSingleFileMode(baselinePath, suffix)) {
    mkdirSync(dirname(baselinePath), { recursive: true });
    writeIfChanged(baselinePath, formatSingle(entries));
    return null;
  }

  mkdirSync(baselinePath, { recursive: true });
  const grouped = new Map();
  for (const [key, value] of entries) {
    const shard = shardNameForPath(keyPath(key));
    let bucket = grouped.get(shard);
    if (!bucket) {
      bucket = new Map();
      grouped.set(shard, bucket);
    }
    bucket.set(key, value);
  }

  for (const shard of [...grouped.keys()].sort(compareStrings)) {
    const target = join(baselinePath, `${shard}${suffix}`);
    if (changedShards !== null && !changedShards.has(shard) && existsSync(target)) {
      continue;
    }
    writeIfChanged(target, formatShard(shard, grouped.get(shard)));
  }

  for (const name of readdirSync(baselinePath).sort(compareStrings)) {
    if (!name.endsWith(suffix)) continue;
    const shard = name.slice(0, -suffix.length);
    if (!grouped.has(shard)) {
      unlinkSync(join(baselinePath, name));
    }
  }
  return grouped.size;
}
