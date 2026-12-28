import path from "node:path";

import type { BundleEntry, BundleManifest, BundlePart } from "./bundle-manifest.ts";
import {
  assertSafeRelativePath,
  expandBundleManifestWithParts,
  FALLBACK_MANIFEST_PATH,
  PLUGIN_NAME_RE,
  PRIMARY_MANIFEST_DIR,
  PRIMARY_MANIFEST_PATH,
  parseBundleManifest,
  parseBundleParts,
  resolveManifestPath,
  resolveManifestPaths,
  resolvePartsPath,
  resolvePartsPaths,
  resolvePrimaryManifestPaths,
} from "./bundle-manifest.ts";
import type { FsPort, GitPort } from "./ports.ts";

export const DEFAULT_OUT_DIR = ".dist";

export interface LoadedManifest {
  readonly manifestPath: string;
  readonly partsPath: string | null;
  readonly manifest: BundleManifest;
}

export interface CheckBundlesOptions {
  readonly manifestPath?: string;
  readonly partsPath?: string;
  readonly strictNoCommittedCopies?: boolean;
}

export interface CheckBundlesResult {
  readonly ok: boolean;
  readonly manifestPath: string;
  readonly entryCount: number;
  readonly errors: readonly string[];
}

export interface AssemblePluginsOptions {
  readonly plugins?: readonly string[];
  readonly manifestPath?: string;
  readonly partsPath?: string;
  readonly outDir?: string;
  readonly git?: GitPort;
}

export interface AssemblePluginResult {
  readonly plugin: string;
  readonly outPath: string;
  readonly sourceFilesCopied: number;
  readonly bundleFilesCopied: number;
}

export interface AssemblePluginsResult {
  readonly manifestPath: string;
  readonly outDir: string;
  readonly plugins: readonly AssemblePluginResult[];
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

function hasSymlinkSegment(fs: FsPort, relPath: string): boolean {
  const segments = relPath.split("/").filter(Boolean);
  let current = "";
  for (const segment of segments) {
    current = current ? `${current}/${segment}` : segment;
    const stat = fs.lstat(current);
    if (stat?.isSymbolicLink) {
      return true;
    }
  }
  return false;
}

export function normalizeAndValidateOutDir(rawOutDir: string, fs: FsPort): string {
  const trimmed = rawOutDir.trim();
  if (trimmed.length === 0) {
    throw new Error("outDir must not be empty");
  }
  if (trimmed.startsWith("/") || /^[A-Za-z]:/u.test(trimmed) || trimmed.includes("\\")) {
    throw new Error(
      `outDir must be a relative POSIX directory inside the repository: "${rawOutDir}"`,
    );
  }
  const normalized = path.posix.normalize(trimmed).replace(/\/+$/u, "");
  if (
    normalized === "" ||
    normalized === "." ||
    normalized === ".." ||
    normalized.startsWith("../")
  ) {
    throw new Error(
      `outDir "${rawOutDir}" must point to a dedicated subdirectory inside the repository`,
    );
  }
  if (normalized === "plugins" || normalized.startsWith("plugins/")) {
    throw new Error(`outDir "${rawOutDir}" overlaps source tree "plugins/"`);
  }
  const outPlugins = `${normalized}/plugins`;
  if (hasSymlinkSegment(fs, outPlugins)) {
    throw new Error(`outDir "${rawOutDir}" contains a symbolic link segment`);
  }
  return normalized;
}

function assertRegularFileNoSymlink(fs: FsPort, relPath: string): void {
  const stat = fs.lstat(relPath);
  if (stat === null || stat.isSymbolicLink || !stat.isFile || hasSymlinkSegment(fs, relPath)) {
    throw new Error(`${relPath} is not a regular file inside the checkout (no symbolic link)`);
  }
}

function isStandardManifestPath(manifestPath: string): boolean {
  return (
    manifestPath === PRIMARY_MANIFEST_PATH ||
    manifestPath === PRIMARY_MANIFEST_DIR ||
    manifestPath.startsWith(`${PRIMARY_MANIFEST_DIR}/`) ||
    manifestPath === FALLBACK_MANIFEST_PATH
  );
}

function isStandardManifestSelection(explicitManifestPath?: string | readonly string[]): boolean {
  if (explicitManifestPath === undefined) {
    return true;
  }
  if (typeof explicitManifestPath === "string") {
    return isStandardManifestPath(explicitManifestPath);
  }
  return explicitManifestPath.length > 0 && explicitManifestPath.every(isStandardManifestPath);
}

function selectPartsPaths(
  fs: FsPort,
  explicitManifestPath?: string | readonly string[],
  explicitPartsPath?: string,
): readonly string[] {
  if (explicitPartsPath !== undefined) {
    return [explicitPartsPath];
  }
  if (!isStandardManifestSelection(explicitManifestPath)) {
    return [];
  }
  const exists = (p: string) => fs.lstat(p) !== null;
  const listFiles = (dir: string) => fs.listFiles(dir);
  const hasPrimary = resolvePrimaryManifestPaths(exists, listFiles).length > 0;
  if (hasPrimary && exists(FALLBACK_MANIFEST_PATH)) {
    return resolvePartsPaths(exists);
  }
  const single = resolvePartsPath(exists);
  return single === null ? [] : [single];
}

function loadPartsList(fs: FsPort, partsPaths: readonly string[]): readonly BundlePart[] {
  const combined: BundlePart[] = [];
  for (const partsPath of partsPaths) {
    assertRegularFileNoSymlink(fs, partsPath);
    combined.push(...parseBundleParts(fs.readTextFile(partsPath), partsPath));
  }
  return combined;
}

function expandExplicitManifestSelection(
  fs: FsPort,
  explicitManifestPath: string | readonly string[],
): readonly string[] {
  if (typeof explicitManifestPath !== "string") {
    return explicitManifestPath;
  }
  const stat = fs.lstat(explicitManifestPath);
  if (stat?.isDirectory && !stat.isSymbolicLink) {
    const prefix = `${explicitManifestPath.replace(/\/+$/u, "")}/`;
    const files = fs
      .listFiles(explicitManifestPath)
      .filter(
        (relPath) =>
          relPath.startsWith(prefix) &&
          relPath.endsWith(".txt") &&
          !relPath.slice(prefix.length).includes("/"),
      )
      .sort(compareCodePoints);
    if (files.length === 0) {
      throw new Error(`${explicitManifestPath} contains no *.txt manifest files`);
    }
    return files;
  }
  return [explicitManifestPath];
}

export function sharedSources(fs: FsPort): ReadonlyMap<string, string> {
  const file = "package.json";
  const aliases = new Map<string, string>();
  if (!fs.exists(file)) return aliases;
  assertRegularFileNoSymlink(fs, file);
  const { imports } = JSON.parse(fs.readTextFile(file));
  for (const [key, target] of Object.entries(imports ?? {})) {
    if (
      !key.startsWith("#lib/") ||
      typeof target !== "string" ||
      !target.startsWith("./.shared-files/")
    )
      continue;
    const name = key.slice(1);
    const source = target.slice(2);
    assertSafeRelativePath(name, "alias", file, 1);
    assertSafeRelativePath(source, "source", file, 1);
    aliases.set(name, source);
  }
  return aliases;
}

function loadManifestFiles(
  fs: FsPort,
  manifestPaths: readonly string[],
  partsPaths: readonly string[],
  allowUnusedParts: boolean,
): LoadedManifest {
  const manifestPath = manifestPaths.join(" + ");
  const combinedEntries: BundleEntry[] = [];
  for (const candidatePath of manifestPaths) {
    assertRegularFileNoSymlink(fs, candidatePath);
    const parsed = parseBundleManifest(fs.readTextFile(candidatePath), candidatePath);
    combinedEntries.push(...parsed.entries);
  }
  const partsPath = partsPaths.length > 0 ? partsPaths.join(" + ") : null;
  const parts = loadPartsList(fs, partsPaths);
  const manifest = expandBundleManifestWithParts(
    combinedEntries,
    parts,
    partsPath ?? manifestPath,
    manifestPath,
    { allowUnusedParts, aliases: sharedSources(fs) },
  );
  return { manifestPath, partsPath, manifest };
}

function loadPrimaryBundleManifest(fs: FsPort, explicitPartsPath?: string): LoadedManifest | null {
  const exists = (p: string) => fs.lstat(p) !== null;
  const listFiles = (dir: string) => fs.listFiles(dir);
  const primaryPaths = resolvePrimaryManifestPaths(exists, listFiles);
  if (primaryPaths.length === 0) {
    return null;
  }
  const partsPaths = selectPartsPaths(fs, PRIMARY_MANIFEST_DIR, explicitPartsPath);
  const allowUnusedParts = explicitPartsPath === undefined && exists(FALLBACK_MANIFEST_PATH);
  return loadManifestFiles(fs, primaryPaths, partsPaths, allowUnusedParts);
}

export function loadBundleManifest(
  fs: FsPort,
  explicitManifestPath?: string | readonly string[],
  explicitPartsPath?: string,
): LoadedManifest {
  const exists = (p: string) => fs.lstat(p) !== null;
  const listFiles = (dir: string) => fs.listFiles(dir);
  const manifestPaths =
    explicitManifestPath === undefined
      ? resolveManifestPaths(exists, listFiles)
      : expandExplicitManifestSelection(fs, explicitManifestPath);
  const partsPaths = selectPartsPaths(fs, explicitManifestPath, explicitPartsPath);
  const hasPrimary = resolvePrimaryManifestPaths(exists, listFiles).length > 0;
  const dualStandardSplit =
    explicitManifestPath !== undefined &&
    isStandardManifestSelection(explicitManifestPath) &&
    explicitPartsPath === undefined &&
    hasPrimary &&
    exists(FALLBACK_MANIFEST_PATH);
  return loadManifestFiles(fs, manifestPaths, partsPaths, dualStandardSplit);
}

function checkCanonicalSources(fs: FsPort, canonicals: readonly string[], errors: string[]): void {
  for (const canonical of canonicals) {
    const stat = fs.lstat(canonical);
    if (stat === null) {
      errors.push(`missing canonical source: ${canonical}`);
      continue;
    }
    if (stat.isSymbolicLink || hasSymlinkSegment(fs, canonical)) {
      errors.push(`canonical source must not be a symlink: ${canonical}`);
      continue;
    }
    if (!stat.isFile) {
      errors.push(`canonical source is not a regular file: ${canonical}`);
    }
  }
}

function checkTargetPluginManifests(
  fs: FsPort,
  plugins: readonly string[],
  errors: string[],
): void {
  for (const plugin of plugins) {
    const pluginManifest = `plugins/${plugin}/.claude-plugin/plugin.json`;
    const stat = fs.lstat(pluginManifest);
    if (
      stat === null ||
      !stat.isFile ||
      stat.isSymbolicLink ||
      hasSymlinkSegment(fs, pluginManifest)
    ) {
      errors.push(`target plugin "${plugin}" is missing ${pluginManifest}`);
    }
  }
}

function checkNoCommittedCopies(fs: FsPort, manifest: BundleManifest, errors: string[]): void {
  for (const entry of manifest.entries) {
    if (fs.lstat(entry.destination) !== null) {
      errors.push(
        `committed bundle copy must not exist on main: ${entry.destination} (canonical: ${entry.canonical})`,
      );
    }
  }
}

export function checkBundles(fs: FsPort, options: CheckBundlesOptions = {}): CheckBundlesResult {
  const exists = (p: string) => fs.lstat(p) !== null;
  const listFiles = (dir: string) => fs.listFiles(dir);
  const fallbackLabel = options.manifestPath ?? resolveManifestPath(exists, listFiles);
  const errors: string[] = [];

  let manifest: BundleManifest;
  let manifestPath = fallbackLabel;
  try {
    ({ manifest, manifestPath } = loadBundleManifest(fs, options.manifestPath, options.partsPath));
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return Object.freeze({
      ok: false,
      manifestPath,
      entryCount: 0,
      errors: Object.freeze([message]),
    });
  }

  checkCanonicalSources(fs, manifest.canonicals, errors);
  checkTargetPluginManifests(fs, [...manifest.byPlugin.keys()].sort(compareCodePoints), errors);
  if (options.strictNoCommittedCopies) {
    const hasPrimary = resolvePrimaryManifestPaths(exists, listFiles).length > 0;
    const dualActive =
      options.manifestPath === undefined && hasPrimary && exists(FALLBACK_MANIFEST_PATH);
    if (dualActive) {
      const primary = loadPrimaryBundleManifest(fs, options.partsPath);
      if (primary !== null) {
        checkNoCommittedCopies(fs, primary.manifest, errors);
      }
    } else if (options.manifestPath !== undefined || hasPrimary) {
      checkNoCommittedCopies(fs, manifest, errors);
    }
  }

  return Object.freeze({
    ok: errors.length === 0,
    manifestPath,
    entryCount: manifest.entries.length,
    errors: Object.freeze(errors),
  });
}

function discoverPlugins(fs: FsPort): readonly string[] {
  const candidates = fs.listDirs("plugins");
  return candidates.filter((name) => {
    if (!PLUGIN_NAME_RE.test(name)) {
      return false;
    }
    const manifestRel = `plugins/${name}/.claude-plugin/plugin.json`;
    const stat = fs.lstat(manifestRel);
    if (!stat?.isFile || stat.isSymbolicLink) {
      return false;
    }
    return !hasSymlinkSegment(fs, manifestRel);
  });
}

function resolveTargetPlugins(fs: FsPort, requested?: readonly string[]): readonly string[] {
  if (!requested?.length) {
    return discoverPlugins(fs);
  }
  const unique = [...new Set(requested)].sort(compareCodePoints);
  for (const plugin of unique) {
    if (!PLUGIN_NAME_RE.test(plugin)) {
      throw new Error(
        `invalid plugin name "${plugin}": expected lowercase alphanumeric and hyphens`,
      );
    }
    const manifestRel = `plugins/${plugin}/.claude-plugin/plugin.json`;
    if (hasSymlinkSegment(fs, `plugins/${plugin}`)) {
      throw new Error(`refusing symbolic link in plugin path: plugins/${plugin}`);
    }
    const stat = fs.lstat(manifestRel);
    if (stat === null || !stat.isFile || stat.isSymbolicLink) {
      throw new Error(`unknown plugin "${plugin}": missing ${manifestRel}`);
    }
  }
  return unique;
}

function listPluginSourceFiles(fs: FsPort, plugin: string, git?: GitPort): readonly string[] {
  const pluginDir = `plugins/${plugin}`;
  if (git?.isGitRepo()) {
    return git.listTrackedFiles(pluginDir);
  }
  return fs.listFiles(pluginDir);
}

interface PlannedPluginFile {
  readonly srcRel: string;
  readonly mode: number;
}

interface PluginAssemblyPlan {
  readonly files: ReadonlyMap<string, PlannedPluginFile>;
  readonly sourceFilesCopied: number;
  readonly bundleFilesCopied: number;
}

function bytesEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.byteLength !== b.byteLength) {
    return false;
  }
  for (let i = 0; i < a.byteLength; i += 1) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}

function collectPluginSourceFiles(
  fs: FsPort,
  plugin: string,
  files: Map<string, PlannedPluginFile>,
  git?: GitPort,
): number {
  const pluginPrefix = `plugins/${plugin}/`;
  let copied = 0;
  for (const srcRel of listPluginSourceFiles(fs, plugin, git)) {
    const stat = fs.lstat(srcRel);
    if (stat === null) {
      continue;
    }
    if (stat.isSymbolicLink || hasSymlinkSegment(fs, srcRel)) {
      throw new Error(`refusing to assemble symbolic link in plugin source: ${srcRel}`);
    }
    if (!stat.isFile) {
      continue;
    }
    const pluginRel = srcRel.startsWith(pluginPrefix) ? srcRel.slice(pluginPrefix.length) : srcRel;
    files.set(pluginRel, { srcRel, mode: stat.mode & 0o777 });
    copied += 1;
  }
  return copied;
}

function collectPluginBundleFiles(
  fs: FsPort,
  plugin: string,
  manifest: BundleManifest,
  files: Map<string, PlannedPluginFile>,
): number {
  const bundleEntries = manifest.byPlugin.get(plugin) ?? [];
  let copied = 0;
  for (const entry of bundleEntries) {
    const stat = fs.lstat(entry.canonical);
    if (
      stat === null ||
      stat.isSymbolicLink ||
      !stat.isFile ||
      hasSymlinkSegment(fs, entry.canonical)
    ) {
      throw new Error(
        `cannot assemble "${entry.destination}": canonical "${entry.canonical}" is missing or not a regular file`,
      );
    }
    files.set(entry.pluginRelPath, { srcRel: entry.canonical, mode: stat.mode & 0o777 });
    copied += 1;
  }
  return copied;
}

function buildPluginAssemblyPlan(
  fs: FsPort,
  plugin: string,
  manifest: BundleManifest,
  git?: GitPort,
): PluginAssemblyPlan {
  const files = new Map<string, PlannedPluginFile>();
  const sourceFilesCopied = collectPluginSourceFiles(fs, plugin, files, git);
  const bundleFilesCopied = collectPluginBundleFiles(fs, plugin, manifest, files);
  return { files, sourceFilesCopied, bundleFilesCopied };
}

function clearConflictingAncestors(
  fs: FsPort,
  outPath: string,
  pluginRel: string,
  checkedParents: Set<string>,
): boolean {
  const parts = pluginRel.split("/");
  let cur = outPath;
  for (let i = 0; i < parts.length - 1; i += 1) {
    cur = `${cur}/${parts[i]}`;
    if (checkedParents.has(cur)) {
      continue;
    }
    checkedParents.add(cur);
    const stat = fs.lstat(cur);
    if (stat && (!stat.isDirectory || stat.isSymbolicLink)) {
      fs.removeDir(cur);
      return true;
    }
  }
  return false;
}

function clearOutputTypeConflicts(
  fs: FsPort,
  outPath: string,
  files: ReadonlyMap<string, PlannedPluginFile>,
): void {
  const rootStat = fs.lstat(outPath);
  if (rootStat && (!rootStat.isDirectory || rootStat.isSymbolicLink)) {
    fs.removeDir(outPath);
    return;
  }
  const checkedParents = new Set<string>();
  for (const pluginRel of files.keys()) {
    if (clearConflictingAncestors(fs, outPath, pluginRel, checkedParents)) {
      continue;
    }
    const destRel = `${outPath}/${pluginRel}`;
    const destStat = fs.lstat(destRel);
    if (destStat && (destStat.isDirectory || destStat.isSymbolicLink)) {
      fs.removeDir(destRel);
    }
  }
}

function collectNestedDirs(fs: FsPort, dirRel: string, collected: string[]): void {
  for (const child of fs.listDirs(dirRel)) {
    const childRel = `${dirRel}/${child}`;
    collected.push(childRel);
    collectNestedDirs(fs, childRel, collected);
  }
}

function pruneDirEntries(
  fs: FsPort,
  dirRel: string,
  desiredDestPaths: ReadonlySet<string>,
  desiredDirs: ReadonlySet<string>,
): void {
  const entries = fs.listEntries?.(dirRel) ?? [];
  for (const entry of entries) {
    const childRel = `${dirRel}/${entry}`;
    const stat = fs.lstat(childRel);
    if (stat?.isDirectory && !stat.isSymbolicLink) {
      if (desiredDirs.has(childRel)) {
        pruneDirEntries(fs, childRel, desiredDestPaths, desiredDirs);
      } else {
        fs.removeDir(childRel);
      }
    } else if (!desiredDestPaths.has(childRel)) {
      fs.removeDir(childRel);
    }
  }
}

function pruneStaleOutput(
  fs: FsPort,
  outPath: string,
  desiredDestPaths: ReadonlySet<string>,
): void {
  const desiredDirs = new Set<string>([outPath]);
  for (const destRel of desiredDestPaths) {
    let dir = path.posix.dirname(destRel);
    while (dir.length > outPath.length && dir.startsWith(`${outPath}/`)) {
      desiredDirs.add(dir);
      dir = path.posix.dirname(dir);
    }
  }
  if (fs.listEntries) {
    pruneDirEntries(fs, outPath, desiredDestPaths, desiredDirs);
    return;
  }
  for (const existingRel of fs.listFiles(outPath)) {
    if (!desiredDestPaths.has(existingRel)) {
      fs.removeDir(existingRel);
    }
  }
  const existingDirs: string[] = [];
  collectNestedDirs(fs, outPath, existingDirs);
  existingDirs.sort((a, b) => b.split("/").length - a.split("/").length || compareCodePoints(b, a));
  for (const dirRel of existingDirs) {
    if (!desiredDirs.has(dirRel)) {
      fs.removeDir(dirRel);
    }
  }
}

function syncPluginOutput(fs: FsPort, outPath: string, plan: PluginAssemblyPlan): void {
  clearOutputTypeConflicts(fs, outPath, plan.files);
  fs.mkdir(outPath);
  const desiredDestPaths = new Set<string>();
  for (const [pluginRel, entry] of plan.files) {
    const destRel = `${outPath}/${pluginRel}`;
    desiredDestPaths.add(destRel);
    const existingStat = fs.lstat(destRel);
    if (
      existingStat?.isFile &&
      !existingStat.isSymbolicLink &&
      (existingStat.mode & 0o777) === entry.mode &&
      bytesEqual(fs.readFile(destRel), fs.readFile(entry.srcRel))
    ) {
      continue;
    }
    fs.copyFile(entry.srcRel, destRel, entry.mode);
  }
  pruneStaleOutput(fs, outPath, desiredDestPaths);
}

export function assemblePlugins(
  fs: FsPort,
  options: AssemblePluginsOptions = {},
): AssemblePluginsResult {
  const outDir = normalizeAndValidateOutDir(options.outDir ?? DEFAULT_OUT_DIR, fs);
  const { manifestPath, manifest } = loadBundleManifest(
    fs,
    options.manifestPath,
    options.partsPath,
  );
  const isFullAssembly = !options.plugins?.length;
  const targetPlugins = resolveTargetPlugins(fs, options.plugins);
  const outPluginsDir = `${outDir}/plugins`;
  fs.mkdir(outPluginsDir);

  const results = targetPlugins.map((plugin) => {
    const outPath = `${outPluginsDir}/${plugin}`;
    const plan = buildPluginAssemblyPlan(fs, plugin, manifest, options.git);
    syncPluginOutput(fs, outPath, plan);
    return Object.freeze({
      plugin,
      outPath,
      sourceFilesCopied: plan.sourceFilesCopied,
      bundleFilesCopied: plan.bundleFilesCopied,
    });
  });

  if (isFullAssembly) {
    const targetSet = new Set(targetPlugins);
    const existingTop = fs.listEntries ? fs.listEntries(outPluginsDir) : fs.listDirs(outPluginsDir);
    for (const existingEntry of existingTop) {
      if (!targetSet.has(existingEntry)) {
        fs.removeDir(`${outPluginsDir}/${existingEntry}`);
      }
    }
  }

  return Object.freeze({
    manifestPath,
    outDir,
    plugins: Object.freeze(results),
  });
}
