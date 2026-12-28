export const PRIMARY_MANIFEST_PATH = "scripts/plugin-bundles.txt";
export const PRIMARY_MANIFEST_DIR = "scripts/plugin-bundles.d";
export const FALLBACK_MANIFEST_PATH = "scripts/shared-copies.txt";
export const PRIMARY_PARTS_PATH = "scripts/plugin-bundle-parts.txt";
export const LEGACY_PARTS_PATH = "scripts/shared-copy-parts.txt";
export const PLUGIN_NAME_RE = /^[a-z0-9][a-z0-9-]*$/u;

const WINDOWS_DRIVE_RE = /^[A-Za-z]:/u;

export interface BundleEntry {
  readonly canonical: string;
  readonly partOf?: string;
  readonly destination: string;
  readonly plugin: string;
  readonly pluginRelPath: string;
  readonly lineNumber: number;
  readonly sourceFile?: string;
}

export interface BundlePart {
  readonly canonical: string;
  readonly part: string;
  readonly lineNumber: number;
}

export interface BundleManifest {
  readonly entries: readonly BundleEntry[];
  readonly canonicals: readonly string[];
  readonly byPlugin: ReadonlyMap<string, readonly BundleEntry[]>;
  readonly byCanonical: ReadonlyMap<string, readonly BundleEntry[]>;
  readonly pluginsByCanonical: ReadonlyMap<string, readonly string[]>;
  readonly canonicalByDestination: ReadonlyMap<string, string>;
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

function posixDirname(relPath: string): string {
  const slash = relPath.lastIndexOf("/");
  return slash === -1 ? "" : relPath.slice(0, slash);
}

function posixBasename(relPath: string): string {
  const slash = relPath.lastIndexOf("/");
  return slash === -1 ? relPath : relPath.slice(slash + 1);
}

function joinDirAndBase(dir: string, base: string): string {
  return dir.length > 0 ? `${dir}/${base}` : base;
}

export type ListFilesFn = (relDir: string) => readonly string[];

function listPrimaryManifestDirFiles(
  exists: (relPath: string) => boolean,
  listFiles?: ListFilesFn,
): readonly string[] {
  if (!listFiles || !exists(PRIMARY_MANIFEST_DIR)) {
    return [];
  }
  const prefix = `${PRIMARY_MANIFEST_DIR}/`;
  return listFiles(PRIMARY_MANIFEST_DIR)
    .filter((relPath) => {
      if (!relPath.startsWith(prefix) || !relPath.endsWith(".txt")) {
        return false;
      }
      return !relPath.slice(prefix.length).includes("/");
    })
    .sort(compareCodePoints);
}

export function resolvePrimaryManifestPaths(
  exists: (relPath: string) => boolean,
  listFiles?: ListFilesFn,
): readonly string[] {
  const paths: string[] = [];
  if (exists(PRIMARY_MANIFEST_PATH)) {
    paths.push(PRIMARY_MANIFEST_PATH);
  }
  paths.push(...listPrimaryManifestDirFiles(exists, listFiles));
  return Object.freeze(paths);
}

export function resolveManifestPath(
  exists: (relPath: string) => boolean,
  listFiles?: ListFilesFn,
): string {
  const primary = resolvePrimaryManifestPaths(exists, listFiles);
  if (primary.length > 0) {
    return primary[0] ?? PRIMARY_MANIFEST_PATH;
  }
  return FALLBACK_MANIFEST_PATH;
}

export function resolveManifestPaths(
  exists: (relPath: string) => boolean,
  listFiles?: ListFilesFn,
): readonly string[] {
  const paths = [...resolvePrimaryManifestPaths(exists, listFiles)];
  if (exists(FALLBACK_MANIFEST_PATH)) {
    paths.push(FALLBACK_MANIFEST_PATH);
  }
  return Object.freeze(paths.length > 0 ? paths : [FALLBACK_MANIFEST_PATH]);
}

export function resolvePartsPath(exists: (relPath: string) => boolean): string | null {
  if (exists(PRIMARY_PARTS_PATH)) {
    return PRIMARY_PARTS_PATH;
  }
  if (exists(LEGACY_PARTS_PATH)) {
    return LEGACY_PARTS_PATH;
  }
  return null;
}

export function resolvePartsPaths(exists: (relPath: string) => boolean): readonly string[] {
  const paths: string[] = [];
  if (exists(PRIMARY_PARTS_PATH)) {
    paths.push(PRIMARY_PARTS_PATH);
  }
  if (exists(LEGACY_PARTS_PATH)) {
    paths.push(LEGACY_PARTS_PATH);
  }
  return Object.freeze(paths);
}

function stripInlineComment(rawLine: string): string {
  const trimmedStart = rawLine.trimStart();
  if (trimmedStart.startsWith("#")) {
    return "";
  }
  const commentIndex = rawLine.search(/[ \t]#/u);
  const withoutComment = commentIndex === -1 ? rawLine : rawLine.slice(0, commentIndex);
  return withoutComment.trim();
}

export function assertSafeRelativePath(
  candidate: string,
  label: string,
  sourceLabel: string,
  lineNumber: number,
): void {
  if (candidate.length === 0) {
    throw new Error(`${sourceLabel}:${lineNumber}: ${label} path must not be empty`);
  }
  if (candidate.startsWith("/") || candidate.endsWith("/")) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: ${label} path "${candidate}" must be a relative path without leading or trailing slash`,
    );
  }
  if (WINDOWS_DRIVE_RE.test(candidate) || candidate.includes("\\")) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: ${label} path "${candidate}" must use POSIX separators inside the repository`,
    );
  }
  const segments = candidate.split("/");
  for (const segment of segments) {
    if (segment === "" || segment === "." || segment === "..") {
      throw new Error(
        `${sourceLabel}:${lineNumber}: ${label} path "${candidate}" contains an invalid segment`,
      );
    }
  }
}

function parsePluginTarget(
  destination: string,
  sourceLabel: string,
  lineNumber: number,
): { readonly plugin: string; readonly pluginRelPath: string } {
  const segments = destination.split("/");
  if (segments.length < 3 || segments[0] !== "plugins") {
    throw new Error(
      `${sourceLabel}:${lineNumber}: destination "${destination}" must target plugins/<plugin>/<path>`,
    );
  }
  const plugin = segments[1] ?? "";
  if (!PLUGIN_NAME_RE.test(plugin)) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: destination "${destination}" has invalid plugin name "${plugin}"`,
    );
  }
  const pluginRelPath = segments.slice(2).join("/");
  return { plugin, pluginRelPath };
}

function parseManifestLine(
  rawLine: string,
  lineNumber: number,
  sourceLabel: string,
): BundleEntry | null {
  const cleaned = stripInlineComment(rawLine);
  if (cleaned.length === 0) {
    return null;
  }
  const parts = cleaned.split(/[ \t]+/u);
  if (parts.length !== 2) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: expected "<canonical> <destination>", got "${cleaned}"`,
    );
  }
  const canonical = parts[0] ?? "";
  const destination = parts[1] ?? "";
  assertSafeRelativePath(canonical, "canonical", sourceLabel, lineNumber);
  assertSafeRelativePath(destination, "destination", sourceLabel, lineNumber);
  if (canonical === destination) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: canonical and destination must differ ("${canonical}")`,
    );
  }
  const { plugin, pluginRelPath } = parsePluginTarget(destination, sourceLabel, lineNumber);
  return Object.freeze({
    canonical,
    destination,
    plugin,
    pluginRelPath,
    lineNumber,
    sourceFile: sourceLabel,
  });
}

function appendToMapList<K, V>(map: Map<K, V[]>, key: K, value: V): void {
  const list = map.get(key);
  if (list) {
    list.push(value);
  } else {
    map.set(key, [value]);
  }
}

function parsePartLine(
  rawLine: string,
  lineNumber: number,
  sourceLabel: string,
): BundlePart | null {
  const cleaned = stripInlineComment(rawLine);
  if (cleaned.length === 0) {
    return null;
  }
  const tokens = cleaned.split(/[ \t]+/u);
  if (tokens.length !== 2) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: expected "<canonical> <part>", got "${cleaned}"`,
    );
  }
  const canonical = tokens[0] ?? "";
  const part = tokens[1] ?? "";
  assertSafeRelativePath(canonical, "canonical", sourceLabel, lineNumber);
  assertSafeRelativePath(part, "part", sourceLabel, lineNumber);
  if (canonical === part) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: canonical and part must differ ("${canonical}")`,
    );
  }
  if (posixDirname(part) !== posixDirname(canonical)) {
    throw new Error(
      `${sourceLabel}:${lineNumber}: part "${part}" must sit in the same folder as canonical "${canonical}"`,
    );
  }
  return Object.freeze({ canonical, part, lineNumber });
}

function buildPartsIndex(
  parts: readonly BundlePart[],
  sourceLabel: string,
): ReadonlyMap<string, readonly BundlePart[]> {
  const byCanonical = new Map<string, BundlePart[]>();
  const ownerByPart = new Map<string, string>();
  for (const row of parts) {
    assertSafeRelativePath(row.canonical, "canonical", sourceLabel, row.lineNumber);
    assertSafeRelativePath(row.part, "part", sourceLabel, row.lineNumber);
    if (row.canonical === row.part) {
      throw new Error(
        `${sourceLabel}:${row.lineNumber}: canonical and part must differ ("${row.canonical}")`,
      );
    }
    if (posixDirname(row.part) !== posixDirname(row.canonical)) {
      throw new Error(
        `${sourceLabel}:${row.lineNumber}: part "${row.part}" must sit in the same folder as canonical "${row.canonical}"`,
      );
    }
    if (ownerByPart.has(row.part)) {
      throw new Error(`${sourceLabel}:${row.lineNumber}: duplicate part "${row.part}"`);
    }
    ownerByPart.set(row.part, row.canonical);
    appendToMapList(byCanonical, row.canonical, row);
  }
  for (const [canonical, list] of byCanonical) {
    const parent = ownerByPart.get(canonical);
    if (parent !== undefined) {
      const lineNumber = list[0]?.lineNumber ?? 1;
      throw new Error(
        `${sourceLabel}:${lineNumber}: "${canonical}" is itself a part of "${parent}"; list its parts directly under "${parent}"`,
      );
    }
  }
  return byCanonical;
}

export function parseBundleParts(
  content: string,
  sourceLabel = PRIMARY_PARTS_PATH,
): readonly BundlePart[] {
  const parsed: BundlePart[] = [];
  const lines = content.replace(/\r\n?/gu, "\n").split("\n");
  for (let index = 0; index < lines.length; index += 1) {
    const row = parsePartLine(lines[index] ?? "", index + 1, sourceLabel);
    if (row !== null) {
      parsed.push(row);
    }
  }
  buildPartsIndex(parsed, sourceLabel);
  return Object.freeze(parsed);
}

interface ManifestBuilderState {
  readonly entries: BundleEntry[];
  readonly canonicals: string[];
  readonly byPlugin: Map<string, BundleEntry[]>;
  readonly byCanonical: Map<string, BundleEntry[]>;
  readonly canonicalByDestination: Map<string, string>;
  readonly canonicalSet: Set<string>;
}

function registerManifestEntry(
  state: ManifestBuilderState,
  entry: BundleEntry,
  sourceLabel: string,
  contextNote?: string,
): void {
  const entrySource = entry.sourceFile ?? sourceLabel;
  const suffix = contextNote ? ` (${contextNote})` : "";
  if (state.canonicalByDestination.has(entry.destination)) {
    throw new Error(
      `${entrySource}:${entry.lineNumber}: duplicate destination "${entry.destination}"${suffix}`,
    );
  }
  if (
    state.canonicalSet.has(entry.destination) ||
    state.canonicalByDestination.has(entry.canonical)
  ) {
    throw new Error(
      `${entrySource}:${entry.lineNumber}: path cannot be both a canonical source and a bundle destination ("${entry.canonical} ${entry.destination}")${suffix}`,
    );
  }

  state.entries.push(entry);
  state.canonicalByDestination.set(entry.destination, entry.canonical);
  if (!state.canonicalSet.has(entry.canonical)) {
    state.canonicalSet.add(entry.canonical);
    state.canonicals.push(entry.canonical);
  }
  appendToMapList(state.byPlugin, entry.plugin, entry);
  appendToMapList(state.byCanonical, entry.canonical, entry);
}

function finalizeManifest(state: ManifestBuilderState): BundleManifest {
  const pluginsByCanonical = new Map<string, readonly string[]>();
  for (const [canonical, list] of state.byCanonical) {
    const uniquePlugins = [...new Set(list.map((entry) => entry.plugin))].sort(compareCodePoints);
    pluginsByCanonical.set(canonical, Object.freeze(uniquePlugins));
  }

  return Object.freeze({
    entries: Object.freeze(state.entries),
    canonicals: Object.freeze(state.canonicals),
    byPlugin: state.byPlugin,
    byCanonical: state.byCanonical,
    pluginsByCanonical,
    canonicalByDestination: state.canonicalByDestination,
  });
}

export interface ExpandManifestOptions {
  readonly aliases?: ReadonlyMap<string, string>;
  readonly allowUnusedParts?: boolean;
}

export function expandBundleManifestWithParts(
  entries: readonly BundleEntry[],
  parts: readonly BundlePart[],
  partsSourceLabel = PRIMARY_PARTS_PATH,
  manifestSourceLabel = PRIMARY_MANIFEST_PATH,
  options: ExpandManifestOptions = {},
): BundleManifest {
  const partsByCanonical = buildPartsIndex(parts, partsSourceLabel);
  const state: ManifestBuilderState = {
    entries: [],
    canonicals: [],
    byPlugin: new Map(),
    byCanonical: new Map(),
    canonicalByDestination: new Map(),
    canonicalSet: new Set(),
  };
  const baseCanonicals = new Set<string>();
  const source = (name: string) => options.aliases?.get(name) ?? name;

  for (const entry of entries) {
    baseCanonicals.add(entry.canonical);
    registerManifestEntry(
      state,
      { ...entry, canonical: source(entry.canonical) },
      manifestSourceLabel,
    );
    const companionParts = partsByCanonical.get(entry.canonical) ?? [];
    for (const partRow of companionParts) {
      const partBase = posixBasename(partRow.part);
      const destination = joinDirAndBase(posixDirname(entry.destination), partBase);
      const pluginRelPath = joinDirAndBase(posixDirname(entry.pluginRelPath), partBase);
      const partEntry: BundleEntry = Object.freeze({
        canonical: source(partRow.part),
        partOf: source(partRow.canonical),
        destination,
        plugin: entry.plugin,
        pluginRelPath,
        lineNumber: entry.lineNumber,
        ...(entry.sourceFile === undefined ? {} : { sourceFile: entry.sourceFile }),
      });
      registerManifestEntry(state, partEntry, manifestSourceLabel, `part ${partRow.part}`);
    }
  }

  if (!options.allowUnusedParts) {
    for (const [canonical, list] of partsByCanonical) {
      if (!baseCanonicals.has(canonical)) {
        const lineNumber = list[0]?.lineNumber ?? 1;
        throw new Error(
          `${partsSourceLabel}:${lineNumber}: canonical "${canonical}" has no copy in ${manifestSourceLabel}`,
        );
      }
    }
  }

  return finalizeManifest(state);
}

export function parseBundleManifest(
  content: string,
  sourceLabel = PRIMARY_MANIFEST_PATH,
): BundleManifest {
  const parsedEntries: BundleEntry[] = [];
  const lines = content.replace(/\r\n?/gu, "\n").split("\n");
  for (let index = 0; index < lines.length; index += 1) {
    const entry = parseManifestLine(lines[index] ?? "", index + 1, sourceLabel);
    if (entry !== null) {
      parsedEntries.push(entry);
    }
  }
  return expandBundleManifestWithParts(parsedEntries, [], PRIMARY_PARTS_PATH, sourceLabel);
}

export function renderPrintManifest(manifest: BundleManifest): string {
  const lines: string[] = [];
  for (const canonical of manifest.canonicals) {
    lines.push(`src\t${canonical}`);
    const copies = manifest.byCanonical.get(canonical) ?? [];
    const owner = copies.find((copy) => copy.partOf !== undefined)?.partOf;
    if (owner !== undefined) {
      lines.push(`part-of\t${owner}`);
    }
    for (const copy of copies) {
      lines.push(`copy\t${copy.destination}`);
    }
  }
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
}
