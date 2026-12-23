export const CANONICAL_MARKETPLACE_REPO_URL =
  "https://github.com/melodic-software/claude-code-plugins.git";
export const CANONICAL_DIST_REF = "dist";

const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;
const SEMVER_RE = /^\d+\.\d+\.\d+$/u;
const HTTPS_GIT_URL_RE = /^https:\/\/[^/\s]+\/[^/\s]+\/[^/\s]+\.git$/u;

export interface GitSubdirSource {
  readonly source: "git-subdir";
  readonly url: string;
  readonly path: string;
  readonly ref: string;
  readonly sha: string;
}

export interface PluginManifestForProjection {
  readonly name: string;
  readonly description: string;
  readonly version: string;
  readonly displayName?: string;
  readonly author?: unknown;
  readonly homepage?: string;
  readonly repository?: unknown;
  readonly license?: string;
  readonly keywords: readonly string[];
  readonly metadata?: {
    readonly category?: string;
  };
}

export interface ExistingCatalogEntry {
  readonly name: string;
  readonly source?: unknown;
  readonly defaultEnabled?: boolean;
  readonly relevance?: unknown;
  readonly [key: string]: unknown;
}

export interface ProjectedMarketplaceEntry {
  readonly name: string;
  readonly source: GitSubdirSource;
  readonly description: string;
  readonly displayName?: string;
  readonly author?: unknown;
  readonly homepage?: string;
  readonly repository?: unknown;
  readonly license?: string;
  readonly keywords: readonly string[];
  readonly version: string;
  readonly category: string;
  readonly tags: readonly string[];
  readonly defaultEnabled?: boolean;
  readonly relevance?: unknown;
  readonly [key: string]: unknown;
}

export interface ProjectEntryOptions {
  readonly sha: string;
  readonly repoUrl?: string;
  readonly ref?: string;
  readonly existingEntry?: ExistingCatalogEntry;
}

export interface MarketplaceCatalogDocument {
  readonly plugins: readonly ExistingCatalogEntry[];
  readonly [key: string]: unknown;
}

const requireNonEmptyString = (value: unknown, label: string): string => {
  if (typeof value !== "string" || value.trim().length === 0) {
    throw new Error(`${label} must be a non-empty string`);
  }
  return value;
};

const validateKeywords = (keywords: readonly string[], name: string): readonly string[] => {
  if (!Array.isArray(keywords) || keywords.length === 0) {
    throw new Error(`${name}: manifest.keywords must be a non-empty array`);
  }
  for (const keyword of keywords) {
    if (typeof keyword !== "string" || keyword.trim().length === 0) {
      throw new Error(`${name}: manifest.keywords must contain only non-empty strings`);
    }
  }
  return Object.freeze([...keywords]);
};

const buildGitSubdirSource = (name: string, options: ProjectEntryOptions): GitSubdirSource => {
  const repoUrl = options.repoUrl ?? CANONICAL_MARKETPLACE_REPO_URL;
  if (!HTTPS_GIT_URL_RE.test(repoUrl)) {
    throw new Error(
      `${name}: git-subdir url "${repoUrl}" must be a full HTTPS .git URL (never owner/repo shorthand or SSH)`,
    );
  }
  const ref = options.ref ?? CANONICAL_DIST_REF;
  if (ref.trim().length === 0) {
    throw new Error(`${name}: git-subdir ref must be a non-empty branch name`);
  }
  if (!SHA_40_HEX_RE.test(options.sha)) {
    throw new Error(`${name}: git-subdir sha "${options.sha}" must be 40 lowercase hex characters`);
  }
  return Object.freeze({
    source: "git-subdir",
    url: repoUrl,
    path: `plugins/${name}`,
    ref,
    sha: options.sha,
  });
};

const MANIFEST_PROJECTED_KEYS = new Set([
  "name",
  "source",
  "description",
  "displayName",
  "author",
  "homepage",
  "repository",
  "license",
  "keywords",
  "version",
  "category",
  "tags",
]);

const preservedCatalogOnlyFields = (
  existingEntry?: ExistingCatalogEntry,
): Record<string, unknown> => {
  if (!existingEntry) {
    return {};
  }
  const preserved: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(existingEntry)) {
    if (!MANIFEST_PROJECTED_KEYS.has(key) && value !== undefined) {
      preserved[key] = value;
    }
  }
  return preserved;
};

const optionalManifestFields = (
  manifest: PluginManifestForProjection,
): Partial<ProjectedMarketplaceEntry> => {
  const extras: Record<string, unknown> = {};
  if (typeof manifest.displayName === "string" && manifest.displayName.length > 0) {
    extras.displayName = manifest.displayName;
  }
  if (manifest.author !== undefined) {
    extras.author = manifest.author;
  }
  if (typeof manifest.homepage === "string" && manifest.homepage.length > 0) {
    extras.homepage = manifest.homepage;
  }
  if (manifest.repository !== undefined) {
    extras.repository = manifest.repository;
  }
  if (typeof manifest.license === "string" && manifest.license.length > 0) {
    extras.license = manifest.license;
  }
  return extras as Partial<ProjectedMarketplaceEntry>;
};

export const projectMarketplaceEntry = (
  manifest: PluginManifestForProjection,
  options: ProjectEntryOptions,
): ProjectedMarketplaceEntry => {
  const name = requireNonEmptyString(manifest.name, "manifest.name");
  const description = requireNonEmptyString(
    manifest.description,
    `${name}: manifest.description`,
  );
  const version = requireNonEmptyString(manifest.version, `${name}: manifest.version`);
  if (!SEMVER_RE.test(version)) {
    throw new Error(`${name}: manifest.version "${version}" must match MAJOR.MINOR.PATCH`);
  }
  const category = requireNonEmptyString(
    manifest.metadata?.category,
    `${name}: manifest.metadata.category`,
  );
  if (options.existingEntry && options.existingEntry.name !== name) {
    throw new Error(
      `Catalog entry "${options.existingEntry.name}" does not match manifest name "${name}"`,
    );
  }

  const keywords = validateKeywords(manifest.keywords, name);
  const source = buildGitSubdirSource(name, options);

  return Object.freeze({
    ...preservedCatalogOnlyFields(options.existingEntry),
    name,
    source,
    description,
    ...optionalManifestFields(manifest),
    keywords,
    version,
    category,
    tags: keywords,
  });
};

export const projectMarketplaceCatalog = (
  catalog: MarketplaceCatalogDocument,
  manifests: ReadonlyMap<string, PluginManifestForProjection>,
  pluginShas: ReadonlyMap<string, string>,
  options: { readonly repoUrl?: string; readonly ref?: string } = {},
): Record<string, unknown> & { readonly plugins: readonly unknown[] } => {
  const projectedPlugins = catalog.plugins.map((entry) => {
    const sha = pluginShas.get(entry.name);
    if (sha === undefined) {
      return entry;
    }
    const manifest = manifests.get(entry.name);
    if (!manifest) {
      throw new Error(`Missing plugin manifest for catalog entry "${entry.name}"`);
    }
    return projectMarketplaceEntry(manifest, {
      sha,
      ...(options.repoUrl === undefined ? {} : { repoUrl: options.repoUrl }),
      ...(options.ref === undefined ? {} : { ref: options.ref }),
      existingEntry: entry,
    });
  });

  return {
    ...catalog,
    plugins: projectedPlugins,
  };
};
