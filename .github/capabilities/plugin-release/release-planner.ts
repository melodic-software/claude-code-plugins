export type BumpLevel = "none" | "patch" | "minor" | "major";
export type ReleaseBump = Exclude<BumpLevel, "none">;

export interface ChangelogFragment {
  readonly plugin: string;
  readonly path: string;
  readonly bump: BumpLevel;
  readonly body: string;
}

export interface PluginDigestDiffInput {
  readonly plugin: string;
  readonly status: "added" | "changed" | "removed";
  readonly changedFiles: readonly string[];
  readonly changedCanonicals: readonly string[];
}

export interface PluginManifestSnapshot {
  readonly name: string;
  readonly version: string;
}

export interface ReleasePlanInput {
  readonly fragments: readonly ChangelogFragment[];
  readonly digestDiffs: readonly PluginDigestDiffInput[];
  readonly currentManifests: ReadonlyMap<string, PluginManifestSnapshot>;
}

export interface PlannedPluginRelease {
  readonly plugin: string;
  readonly oldVersion: string;
  readonly newVersion: string;
  readonly bump: ReleaseBump;
  readonly reason: "fragment" | "auto-patch" | "fragment-and-digest";
  readonly fragments: readonly ChangelogFragment[];
  readonly changedCanonicals: readonly string[];
  readonly autoChangelogEntry: string | null;
}

export interface ConsumedNoneOnly {
  readonly plugin: string;
  readonly fragments: readonly ChangelogFragment[];
}

export interface ReleasePlan {
  readonly releases: readonly PlannedPluginRelease[];
  readonly noneOnly: readonly ConsumedNoneOnly[];
  readonly unchanged: readonly string[];
}

const SEMVER_RE = /^(\d+)\.(\d+)\.(\d+)$/u;

const BUMP_RANK: Readonly<Record<BumpLevel, number>> = Object.freeze({
  none: 0,
  patch: 1,
  minor: 2,
  major: 3,
});

const compareCodePoints = (a: string, b: string): number => {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
};

export const bumpSemver = (version: string, bump: ReleaseBump): string => {
  const match = SEMVER_RE.exec(version);
  if (!match) {
    throw new Error(`Invalid semantic version "${version}": expected MAJOR.MINOR.PATCH`);
  }
  const major = Number(match[1]);
  const minor = Number(match[2]);
  const patch = Number(match[3]);
  switch (bump) {
    case "major":
      return `${major + 1}.0.0`;
    case "minor":
      return `${major}.${minor + 1}.0`;
    case "patch":
      return `${major}.${minor}.${patch + 1}`;
  }
};

export const highestBump = (levels: readonly BumpLevel[]): BumpLevel => {
  let highest: BumpLevel = "none";
  for (const level of levels) {
    if (BUMP_RANK[level] > BUMP_RANK[highest]) {
      highest = level;
    }
  }
  return highest;
};

const formatAutoChangelogEntry = (
  changedCanonicals: readonly string[],
  changedFiles: readonly string[],
): string => {
  if (changedCanonicals.length > 0) {
    const listed = changedCanonicals.map((p) => `\`${p}\``).join(", ");
    return `### Changed\n\n- Rebuilt plugin bundle for updated shared source(s): ${listed}.`;
  }
  if (changedFiles.length > 0) {
    const listed = changedFiles.map((p) => `\`${p}\``).join(", ");
    return `### Changed\n\n- Rebuilt plugin bundle for changed assembled file(s): ${listed}.`;
  }
  return "### Changed\n\n- Rebuilt plugin bundle for changed assembled output.";
};

const indexFragmentsByPlugin = (
  fragments: readonly ChangelogFragment[],
  currentManifests: ReadonlyMap<string, PluginManifestSnapshot>,
): ReadonlyMap<string, readonly ChangelogFragment[]> => {
  const byPlugin = new Map<string, ChangelogFragment[]>();
  for (const fragment of fragments) {
    if (!currentManifests.has(fragment.plugin)) {
      throw new Error(
        `Fragment "${fragment.path}" references unknown plugin "${fragment.plugin}"`,
      );
    }
    const existing = byPlugin.get(fragment.plugin);
    if (existing) {
      existing.push(fragment);
    } else {
      byPlugin.set(fragment.plugin, [fragment]);
    }
  }
  return byPlugin;
};

const indexActiveDigestDiffs = (
  digestDiffs: readonly PluginDigestDiffInput[],
): ReadonlyMap<string, PluginDigestDiffInput> => {
  const byPlugin = new Map<string, PluginDigestDiffInput>();
  for (const diff of digestDiffs) {
    if (diff.status === "removed") {
      continue;
    }
    if (byPlugin.has(diff.plugin)) {
      throw new Error(`Duplicate digest diff entry for plugin "${diff.plugin}"`);
    }
    byPlugin.set(diff.plugin, diff);
  }
  return byPlugin;
};

const sortedUnique = (values: readonly string[] | undefined): readonly string[] =>
  Object.freeze([...new Set(values ?? [])].sort(compareCodePoints));

type SinglePluginDecision =
  | { readonly kind: "release"; readonly release: PlannedPluginRelease }
  | { readonly kind: "none-only"; readonly item: ConsumedNoneOnly }
  | { readonly kind: "unchanged" };

const planSinglePlugin = (
  plugin: string,
  manifest: PluginManifestSnapshot,
  fragments: readonly ChangelogFragment[],
  diff: PluginDigestDiffInput | undefined,
): SinglePluginDecision => {
  const hasDigestChange = diff !== undefined;
  const changedCanonicals = sortedUnique(diff?.changedCanonicals);
  const changedFiles = sortedUnique(diff?.changedFiles);
  const explicitBump = highestBump(fragments.map((f) => f.bump));

  if (explicitBump !== "none") {
    return {
      kind: "release",
      release: Object.freeze({
        plugin,
        oldVersion: manifest.version,
        newVersion: bumpSemver(manifest.version, explicitBump),
        bump: explicitBump,
        reason: hasDigestChange ? "fragment-and-digest" : "fragment",
        fragments: Object.freeze([...fragments]),
        changedCanonicals,
        autoChangelogEntry: null,
      }),
    };
  }

  if (hasDigestChange) {
    return {
      kind: "release",
      release: Object.freeze({
        plugin,
        oldVersion: manifest.version,
        newVersion: bumpSemver(manifest.version, "patch"),
        bump: "patch",
        reason: "auto-patch",
        fragments: Object.freeze([...fragments]),
        changedCanonicals,
        autoChangelogEntry: formatAutoChangelogEntry(changedCanonicals, changedFiles),
      }),
    };
  }

  if (fragments.length > 0) {
    return {
      kind: "none-only",
      item: Object.freeze({ plugin, fragments: Object.freeze([...fragments]) }),
    };
  }

  return { kind: "unchanged" };
};

export const planRelease = (input: ReleasePlanInput): ReleasePlan => {
  const fragmentsByPlugin = indexFragmentsByPlugin(input.fragments, input.currentManifests);
  const diffsByPlugin = indexActiveDigestDiffs(input.digestDiffs);

  const pluginNames = [...input.currentManifests.keys()].sort(compareCodePoints);
  const releases: PlannedPluginRelease[] = [];
  const noneOnly: ConsumedNoneOnly[] = [];
  const unchanged: string[] = [];

  for (const plugin of pluginNames) {
    const manifest = input.currentManifests.get(plugin);
    if (!manifest) {
      continue;
    }
    const decision = planSinglePlugin(
      plugin,
      manifest,
      fragmentsByPlugin.get(plugin) ?? [],
      diffsByPlugin.get(plugin),
    );
    switch (decision.kind) {
      case "release":
        releases.push(decision.release);
        break;
      case "none-only":
        noneOnly.push(decision.item);
        break;
      case "unchanged":
        unchanged.push(plugin);
        break;
    }
  }

  return Object.freeze({
    releases: Object.freeze(releases),
    noneOnly: Object.freeze(noneOnly),
    unchanged: Object.freeze(unchanged),
  });
};
