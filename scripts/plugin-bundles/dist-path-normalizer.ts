import { parseBundleManifest } from "./bundle-manifest.ts";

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

export const buildDestinationToCanonicalMap = (
  manifestText: string,
  manifestLabel = "scripts/plugin-bundles.txt",
): ReadonlyMap<string, string> => {
  const manifest = parseBundleManifest(manifestText, manifestLabel);
  const map = new Map<string, string>();
  for (const entry of manifest.entries) {
    map.set(entry.destination, entry.canonical);
  }
  return map;
};

export const normalizeDistPath = (
  relPath: string,
  destinationToCanonical: ReadonlyMap<string, string>,
  distPrefix = ".dist/",
): string => {
  const normalizedPrefix = distPrefix.endsWith("/") ? distPrefix : `${distPrefix}/`;
  if (!relPath.startsWith(normalizedPrefix)) {
    return relPath;
  }
  const inner = relPath.slice(normalizedPrefix.length);
  return destinationToCanonical.get(inner) ?? inner;
};

export const normalizeReadPaths = (
  paths: readonly string[],
  destinationToCanonical: ReadonlyMap<string, string>,
  distPrefix = ".dist/",
): readonly string[] => {
  const unique = new Set<string>();
  for (const relPath of paths) {
    if (relPath.length === 0) {
      continue;
    }
    unique.add(normalizeDistPath(relPath, destinationToCanonical, distPrefix));
  }
  return [...unique].sort(compareCodePoints);
};
