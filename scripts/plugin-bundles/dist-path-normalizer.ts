import fs from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { createNodeFsPort } from "./adapters.ts";
import { loadBundleManifest } from "./assembler.ts";
import {
  expandBundleManifestWithParts,
  FALLBACK_MANIFEST_PATH,
  PRIMARY_MANIFEST_PATH,
  PRIMARY_PARTS_PATH,
  parseBundleManifest,
  parseBundleParts,
  resolvePrimaryManifestPaths,
} from "./bundle-manifest.ts";

export const DEFAULT_DIST_PREFIXES: readonly string[] = Object.freeze([
  ".dist/test-root/",
  ".dist/",
]);

const compareCodePoints = (a: string, b: string): number => {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
};

export const parsePrintManifestToDestMap = (
  printManifestText: string,
): ReadonlyMap<string, string> => {
  const map = new Map<string, string>();
  let currentSrc = "";
  for (const rawLine of printManifestText.split(/\r?\n/u)) {
    if (rawLine.length === 0) {
      continue;
    }
    const tab = rawLine.indexOf("\t");
    if (tab === -1) {
      continue;
    }
    const kind = rawLine.slice(0, tab);
    const value = rawLine.slice(tab + 1);
    if (kind === "src") {
      currentSrc = value;
    } else if (kind === "copy" && currentSrc.length > 0 && value.length > 0) {
      map.set(value, currentSrc);
    }
  }
  return map;
};

export const parseDestMapTsv = (tsvText: string): ReadonlyMap<string, string> => {
  const map = new Map<string, string>();
  for (const rawLine of tsvText.split(/\r?\n/u)) {
    const tab = rawLine.indexOf("\t");
    if (tab <= 0) {
      continue;
    }
    const dest = rawLine.slice(0, tab);
    const canonical = rawLine.slice(tab + 1);
    if (canonical.length > 0) {
      map.set(dest, canonical);
    }
  }
  return map;
};

export const buildDestinationToCanonicalMap = (
  manifestText: string,
  manifestLabel = PRIMARY_MANIFEST_PATH,
  partsText?: string,
  partsLabel = PRIMARY_PARTS_PATH,
): ReadonlyMap<string, string> => {
  const baseManifest = parseBundleManifest(manifestText, manifestLabel);
  const manifest =
    partsText === undefined
      ? baseManifest
      : expandBundleManifestWithParts(
          baseManifest.entries,
          parseBundleParts(partsText, partsLabel),
          partsLabel,
          manifestLabel,
        );
  const map = new Map<string, string>();
  for (const entry of manifest.entries) {
    map.set(entry.destination, entry.canonical);
  }
  return map;
};

export const stripDistPrefix = (
  relPath: string,
  distPrefixes: readonly string[] = DEFAULT_DIST_PREFIXES,
): string | null => {
  for (const prefix of distPrefixes) {
    const normalizedPrefix = prefix.endsWith("/") ? prefix : `${prefix}/`;
    if (relPath.startsWith(normalizedPrefix)) {
      return relPath.slice(normalizedPrefix.length);
    }
  }
  return null;
};

export const normalizeDistPath = (
  relPath: string,
  destinationToCanonical: ReadonlyMap<string, string>,
  distPrefixes: readonly string[] = DEFAULT_DIST_PREFIXES,
): string => {
  const inner = stripDistPrefix(relPath, distPrefixes);
  if (inner === null) {
    return relPath;
  }
  const source = destinationToCanonical.get(inner) ?? inner;
  return source.startsWith(".shared-files/") ? "shared-files.json" : source;
};

export const normalizeReadPaths = (
  paths: readonly string[],
  destinationToCanonical: ReadonlyMap<string, string>,
  distPrefixes: readonly string[] = DEFAULT_DIST_PREFIXES,
): readonly string[] => {
  const unique = new Set<string>();
  for (const relPath of paths) {
    if (relPath.length === 0) {
      continue;
    }
    unique.add(normalizeDistPath(relPath, destinationToCanonical, distPrefixes));
  }
  return [...unique].sort(compareCodePoints);
};

const emitDistMapForRoot = (rootDir: string): string => {
  const fsPort = createNodeFsPort(rootDir);
  const hasPrimary =
    resolvePrimaryManifestPaths(
      (relPath) => fsPort.exists(relPath),
      (relDir) => fsPort.listFiles(relDir),
    ).length > 0;
  if (!hasPrimary && !fsPort.exists(FALLBACK_MANIFEST_PATH)) {
    return "";
  }
  const { manifest } = loadBundleManifest(fsPort);
  const lines = manifest.entries
    .map((entry) => `${entry.destination}\t${entry.canonical}`)
    .sort(compareCodePoints);
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
};

const parseCliOption = (argv: readonly string[], flag: string): string | undefined => {
  const idx = argv.indexOf(flag);
  return idx >= 0 ? argv[idx + 1] : undefined;
};

export const runNormalizerCli = (argv: readonly string[]): number => {
  if (argv.includes("--dist-map")) {
    const rootDir = parseCliOption(argv, "--root") ?? process.cwd();
    process.stdout.write(emitDistMapForRoot(rootDir));
    return 0;
  }
  if (argv.includes("--normalize-stdin")) {
    const mapFile = parseCliOption(argv, "--dist-map-file");
    const destMap =
      mapFile !== undefined && fs.existsSync(mapFile)
        ? parseDestMapTsv(fs.readFileSync(mapFile, "utf8"))
        : new Map<string, string>();
    const stdinLines = fs.readFileSync(0, "utf8").split(/\r?\n/u);
    const normalized = normalizeReadPaths(stdinLines, destMap);
    if (normalized.length > 0) {
      process.stdout.write(`${normalized.join("\n")}\n`);
    }
    return 0;
  }
  process.stderr.write(
    "usage: dist-path-normalizer.ts (--dist-map [--root DIR] | --normalize-stdin [--dist-map-file FILE])\n",
  );
  return 2;
};

const selfPath = fs.realpathSync(fileURLToPath(import.meta.url));
if (
  process.argv[1] &&
  fs.existsSync(process.argv[1]) &&
  fs.realpathSync(path.resolve(process.argv[1])) === selfPath
) {
  process.exitCode = runNormalizerCli(process.argv.slice(2));
}
