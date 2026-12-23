import { createHash } from "node:crypto";

import type { BundleManifest } from "./bundle-manifest.ts";

export const PLUGIN_MANIFEST_REL_PATH = ".claude-plugin/plugin.json";
export const DIGEST_EXCLUDED_REL_PATHS = new Set<string>(["CHANGELOG.md"]);

export interface TreeFileInput {
  readonly relPath: string;
  readonly executable: boolean;
  readonly content: Uint8Array;
}

export interface PluginTreeDigest {
  readonly plugin: string;
  readonly sha256: string;
  readonly fileDigests: ReadonlyMap<string, string>;
}

export interface PluginDigestDiff {
  readonly plugin: string;
  readonly status: "added" | "changed" | "removed";
  readonly priorDigest: string | null;
  readonly currentDigest: string | null;
  readonly changedFiles: readonly string[];
  readonly changedCanonicals: readonly string[];
}

function compareCodePoints(a: string, b: string): number {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

function canonicalizeJsonValue(value: unknown): unknown {
  if (Array.isArray(value)) {
    return value.map(canonicalizeJsonValue);
  }
  if (value !== null && typeof value === "object") {
    const sorted: Record<string, unknown> = {};
    const keys = Object.keys(value).sort(compareCodePoints);
    for (const key of keys) {
      sorted[key] = canonicalizeJsonValue((value as Record<string, unknown>)[key]);
    }
    return sorted;
  }
  return value;
}

export function normalizeManifestForDigest(bytes: Uint8Array): Uint8Array {
  const rawText = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
  const parsed: unknown = JSON.parse(rawText);
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error(`${PLUGIN_MANIFEST_REL_PATH} must contain a JSON object`);
  }
  const withoutVersion: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(parsed)) {
    if (key === "version") {
      continue;
    }
    withoutVersion[key] = value;
  }
  const canonicalJson = JSON.stringify(canonicalizeJsonValue(withoutVersion));
  return new TextEncoder().encode(canonicalJson);
}

function hashSingleFile(relPath: string, executable: boolean, bytes: Uint8Array): string {
  const hasher = createHash("sha256");
  hasher.update(relPath, "utf8");
  hasher.update("\0");
  hasher.update(executable ? "1" : "0");
  hasher.update("\0");
  hasher.update(bytes);
  return hasher.digest("hex");
}

export function computePluginTreeDigest(
  plugin: string,
  files: readonly TreeFileInput[],
): PluginTreeDigest {
  const filtered = files.filter((file) => !DIGEST_EXCLUDED_REL_PATHS.has(file.relPath));
  const sorted = [...filtered].sort((a, b) => compareCodePoints(a.relPath, b.relPath));

  const treeHasher = createHash("sha256");
  const fileDigests = new Map<string, string>();

  for (const file of sorted) {
    if (fileDigests.has(file.relPath)) {
      throw new Error(`Duplicate relative path in plugin "${plugin}": ${file.relPath}`);
    }
    const effectiveBytes =
      file.relPath === PLUGIN_MANIFEST_REL_PATH
        ? normalizeManifestForDigest(file.content)
        : file.content;
    const execMarker = file.executable ? "1" : "0";
    const fileHash = hashSingleFile(file.relPath, file.executable, effectiveBytes);
    fileDigests.set(file.relPath, fileHash);

    treeHasher.update(file.relPath, "utf8");
    treeHasher.update("\0");
    treeHasher.update(execMarker);
    treeHasher.update("\0");
    treeHasher.update(String(effectiveBytes.byteLength), "utf8");
    treeHasher.update("\0");
    treeHasher.update(effectiveBytes);
    treeHasher.update("\n");
  }

  return Object.freeze({
    plugin,
    sha256: treeHasher.digest("hex"),
    fileDigests,
  });
}

function resolveCausalCanonicals(
  plugin: string,
  changedFiles: readonly string[],
  manifest?: BundleManifest,
): readonly string[] {
  if (!manifest) {
    return Object.freeze([]);
  }
  const canonicals = new Set<string>();
  for (const relPath of changedFiles) {
    const canonical = manifest.canonicalByDestination.get(`plugins/${plugin}/${relPath}`);
    if (canonical !== undefined) {
      canonicals.add(canonical);
    }
  }
  return Object.freeze([...canonicals].sort(compareCodePoints));
}

export function diffPluginDigests(
  assembled: ReadonlyMap<string, PluginTreeDigest>,
  priorDist: ReadonlyMap<string, PluginTreeDigest>,
  manifest?: BundleManifest,
): readonly PluginDigestDiff[] {
  const pluginNames = [...new Set([...assembled.keys(), ...priorDist.keys()])].sort(
    compareCodePoints,
  );
  const diffs: PluginDigestDiff[] = [];

  for (const plugin of pluginNames) {
    const current = assembled.get(plugin);
    const prior = priorDist.get(plugin);

    if (current && !prior) {
      const changedFiles = [...current.fileDigests.keys()].sort(compareCodePoints);
      diffs.push(
        Object.freeze({
          plugin,
          status: "added",
          priorDigest: null,
          currentDigest: current.sha256,
          changedFiles: Object.freeze(changedFiles),
          changedCanonicals: resolveCausalCanonicals(plugin, changedFiles, manifest),
        }),
      );
      continue;
    }

    if (!current && prior) {
      const changedFiles = [...prior.fileDigests.keys()].sort(compareCodePoints);
      diffs.push(
        Object.freeze({
          plugin,
          status: "removed",
          priorDigest: prior.sha256,
          currentDigest: null,
          changedFiles: Object.freeze(changedFiles),
          changedCanonicals: Object.freeze([]),
        }),
      );
      continue;
    }

    if (current && prior && current.sha256 !== prior.sha256) {
      const allRelPaths = [
        ...new Set([...current.fileDigests.keys(), ...prior.fileDigests.keys()]),
      ].sort(compareCodePoints);
      const changedFiles = allRelPaths.filter(
        (relPath) => current.fileDigests.get(relPath) !== prior.fileDigests.get(relPath),
      );
      diffs.push(
        Object.freeze({
          plugin,
          status: "changed",
          priorDigest: prior.sha256,
          currentDigest: current.sha256,
          changedFiles: Object.freeze(changedFiles),
          changedCanonicals: resolveCausalCanonicals(plugin, changedFiles, manifest),
        }),
      );
    }
  }

  return Object.freeze(diffs);
}
