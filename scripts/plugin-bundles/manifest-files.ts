import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";

import {
  FALLBACK_MANIFEST_PATH,
  PRIMARY_MANIFEST_DIR,
  PRIMARY_MANIFEST_PATH,
} from "./bundle-manifest.ts";

function compareCodePoints(a: string, b: string): number {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

function listPrimaryBundleManifestFiles(rootDir: string): readonly string[] {
  const paths: string[] = [];
  const rootFile = path.join(rootDir, ...PRIMARY_MANIFEST_PATH.split("/"));
  if (existsSync(rootFile)) {
    paths.push(PRIMARY_MANIFEST_PATH);
  }
  const dirFull = path.join(rootDir, ...PRIMARY_MANIFEST_DIR.split("/"));
  if (existsSync(dirFull)) {
    const names = readdirSync(dirFull, { withFileTypes: true })
      .filter((entry) => entry.isFile() && entry.name.endsWith(".txt"))
      .map((entry) => entry.name)
      .sort(compareCodePoints);
    for (const name of names) {
      paths.push(`${PRIMARY_MANIFEST_DIR}/${name}`);
    }
  }
  return Object.freeze(paths);
}

export function listAllBundleManifestFiles(
  rootDir: string,
  options: { readonly includeLegacy?: boolean } = {},
): readonly string[] {
  const paths = [...listPrimaryBundleManifestFiles(rootDir)];
  const includeLegacy = options.includeLegacy ?? true;
  if (includeLegacy) {
    const legacyFull = path.join(rootDir, ...FALLBACK_MANIFEST_PATH.split("/"));
    if (existsSync(legacyFull)) {
      paths.push(FALLBACK_MANIFEST_PATH);
    }
  }
  return Object.freeze(paths);
}

export function hasPrimaryBundleManifests(
  rootDir: string,
  options: { readonly requireActive?: boolean } = {},
): boolean {
  const primaryFiles = listPrimaryBundleManifestFiles(rootDir);
  if (primaryFiles.length === 0) {
    return false;
  }
  if (!options.requireActive) {
    return true;
  }
  for (const rel of primaryFiles) {
    const full = path.join(rootDir, ...rel.split("/"));
    const lines = readFileSync(full, "utf8").split(/\r?\n/u);
    if (lines.some((line) => line.replace(/#.*/u, "").trim().length > 0)) {
      return true;
    }
  }
  return false;
}
