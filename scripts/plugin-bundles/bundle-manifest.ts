export const PRIMARY_MANIFEST_PATH = "scripts/plugin-bundles.txt";
export const FALLBACK_MANIFEST_PATH = "scripts/shared-copies.txt";
export const PLUGIN_NAME_RE = /^[a-z0-9][a-z0-9-]*$/u;

const WINDOWS_DRIVE_RE = /^[A-Za-z]:/u;

export interface BundleEntry {
  readonly canonical: string;
  readonly destination: string;
  readonly plugin: string;
  readonly pluginRelPath: string;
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

export function resolveManifestPath(exists: (relPath: string) => boolean): string {
  if (exists(PRIMARY_MANIFEST_PATH)) {
    return PRIMARY_MANIFEST_PATH;
  }
  return FALLBACK_MANIFEST_PATH;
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
  return Object.freeze({ canonical, destination, plugin, pluginRelPath, lineNumber });
}

function appendToMapList<K, V>(map: Map<K, V[]>, key: K, value: V): void {
  const list = map.get(key);
  if (list) {
    list.push(value);
  } else {
    map.set(key, [value]);
  }
}

export function parseBundleManifest(
  content: string,
  sourceLabel = PRIMARY_MANIFEST_PATH,
): BundleManifest {
  const entries: BundleEntry[] = [];
  const canonicals: string[] = [];
  const byPluginMut = new Map<string, BundleEntry[]>();
  const byCanonicalMut = new Map<string, BundleEntry[]>();
  const canonicalByDestination = new Map<string, string>();
  const canonicalSet = new Set<string>();

  const lines = content.replace(/\r\n?/gu, "\n").split("\n");
  for (let index = 0; index < lines.length; index += 1) {
    const entry = parseManifestLine(lines[index] ?? "", index + 1, sourceLabel);
    if (!entry) {
      continue;
    }
    if (canonicalByDestination.has(entry.destination)) {
      throw new Error(
        `${sourceLabel}:${entry.lineNumber}: duplicate destination "${entry.destination}"`,
      );
    }
    if (canonicalSet.has(entry.destination) || canonicalByDestination.has(entry.canonical)) {
      throw new Error(
        `${sourceLabel}:${entry.lineNumber}: path cannot be both a canonical source and a bundle destination ("${entry.canonical} ${entry.destination}")`,
      );
    }

    entries.push(entry);
    canonicalByDestination.set(entry.destination, entry.canonical);
    if (!canonicalSet.has(entry.canonical)) {
      canonicalSet.add(entry.canonical);
      canonicals.push(entry.canonical);
    }
    appendToMapList(byPluginMut, entry.plugin, entry);
    appendToMapList(byCanonicalMut, entry.canonical, entry);
  }

  const pluginsByCanonical = new Map<string, readonly string[]>();
  for (const [canonical, list] of byCanonicalMut) {
    const uniquePlugins = [...new Set(list.map((entry) => entry.plugin))].sort(compareCodePoints);
    pluginsByCanonical.set(canonical, Object.freeze(uniquePlugins));
  }

  return Object.freeze({
    entries: Object.freeze(entries),
    canonicals: Object.freeze(canonicals),
    byPlugin: byPluginMut,
    byCanonical: byCanonicalMut,
    pluginsByCanonical,
    canonicalByDestination,
  });
}

export function renderPrintManifest(manifest: BundleManifest): string {
  const lines: string[] = [];
  for (const canonical of manifest.canonicals) {
    lines.push(`src\t${canonical}`);
    const copies = manifest.byCanonical.get(canonical) ?? [];
    for (const copy of copies) {
      lines.push(`copy\t${copy.destination}`);
    }
  }
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
}
