import type { BundleManifest } from "./bundle-manifest.ts";
import { parseBundleManifest, resolveManifestPath } from "./bundle-manifest.ts";
import type { FsPort } from "./ports.ts";

export const DEFAULT_OUT_DIR = ".dist";

export interface LoadedManifest {
  readonly manifestPath: string;
  readonly manifest: BundleManifest;
}

export interface CheckBundlesOptions {
  readonly manifestPath?: string;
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
  readonly outDir?: string;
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
  const segments = relPath.split("/");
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

export function loadBundleManifest(fs: FsPort, explicitManifestPath?: string): LoadedManifest {
  const manifestPath = explicitManifestPath ?? resolveManifestPath((p) => fs.exists(p));
  const stat = fs.lstat(manifestPath);
  if (stat === null || stat.isSymbolicLink || !stat.isFile || hasSymlinkSegment(fs, manifestPath)) {
    throw new Error(`${manifestPath} is not a regular file inside the checkout (no symbolic link)`);
  }
  const content = fs.readTextFile(manifestPath);
  const manifest = parseBundleManifest(content, manifestPath);
  return { manifestPath, manifest };
}

function checkCanonicalSources(
  fs: FsPort,
  canonicals: readonly string[],
  errors: string[],
): void {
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
    if (stat === null || !stat.isFile || stat.isSymbolicLink) {
      errors.push(`target plugin "${plugin}" is missing ${pluginManifest}`);
    }
  }
}

function checkNoCommittedCopies(
  fs: FsPort,
  manifest: BundleManifest,
  errors: string[],
): void {
  for (const entry of manifest.entries) {
    if (fs.lstat(entry.destination) !== null) {
      errors.push(
        `committed bundle copy must not exist on main: ${entry.destination} (canonical: ${entry.canonical})`,
      );
    }
  }
}

export function checkBundles(fs: FsPort, options: CheckBundlesOptions = {}): CheckBundlesResult {
  const manifestPath = options.manifestPath ?? resolveManifestPath((p) => fs.exists(p));
  const errors: string[] = [];

  let manifest: BundleManifest;
  try {
    ({ manifest } = loadBundleManifest(fs, manifestPath));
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
    checkNoCommittedCopies(fs, manifest, errors);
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
    const stat = fs.lstat(`plugins/${name}/.claude-plugin/plugin.json`);
    return stat !== null && stat.isFile && !stat.isSymbolicLink;
  });
}

function resolveTargetPlugins(fs: FsPort, requested?: readonly string[]): readonly string[] {
  if (requested && requested.length > 0) {
    const unique = [...new Set(requested)].sort(compareCodePoints);
    for (const plugin of unique) {
      const manifestRel = `plugins/${plugin}/.claude-plugin/plugin.json`;
      const stat = fs.lstat(manifestRel);
      if (stat === null || !stat.isFile || stat.isSymbolicLink) {
        throw new Error(`unknown plugin "${plugin}": missing ${manifestRel}`);
      }
    }
    return unique;
  }
  return discoverPlugins(fs);
}

function copyPluginSourceTree(fs: FsPort, plugin: string, outPath: string): number {
  const pluginPrefix = `plugins/${plugin}/`;
  let copied = 0;
  for (const srcRel of fs.listFiles(`plugins/${plugin}`)) {
    const stat = fs.lstat(srcRel);
    if (stat === null) {
      continue;
    }
    if (stat.isSymbolicLink) {
      throw new Error(`refusing to assemble symbolic link in plugin source: ${srcRel}`);
    }
    if (!stat.isFile) {
      continue;
    }
    const pluginRel = srcRel.startsWith(pluginPrefix) ? srcRel.slice(pluginPrefix.length) : srcRel;
    fs.copyFile(srcRel, `${outPath}/${pluginRel}`, stat.mode);
    copied += 1;
  }
  return copied;
}

function overlayPluginBundles(
  fs: FsPort,
  plugin: string,
  manifest: BundleManifest,
  outPath: string,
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
    fs.copyFile(entry.canonical, `${outPath}/${entry.pluginRelPath}`, stat.mode);
    copied += 1;
  }
  return copied;
}

export function assemblePlugins(
  fs: FsPort,
  options: AssemblePluginsOptions = {},
): AssemblePluginsResult {
  const outDir = (options.outDir ?? DEFAULT_OUT_DIR).replace(/\/+$/u, "");
  if (outDir.length === 0) {
    throw new Error("outDir must not be empty");
  }
  const { manifestPath, manifest } = loadBundleManifest(fs, options.manifestPath);
  const targetPlugins = resolveTargetPlugins(fs, options.plugins);

  const results = targetPlugins.map((plugin) => {
    const outPath = `${outDir}/plugins/${plugin}`;
    fs.removeDir(outPath);
    fs.mkdir(outPath);
    const sourceFilesCopied = copyPluginSourceTree(fs, plugin, outPath);
    const bundleFilesCopied = overlayPluginBundles(fs, plugin, manifest, outPath);
    return Object.freeze({ plugin, outPath, sourceFilesCopied, bundleFilesCopied });
  });

  return Object.freeze({
    manifestPath,
    outDir,
    plugins: Object.freeze(results),
  });
}
