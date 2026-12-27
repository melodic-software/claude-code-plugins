export const DEPENDABOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
export const WEB_FLOW_ID = 19864447; // magic-id: allow GitHub platform web-flow committer user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
export const DEPENDABOT_LOGIN = "dependabot[bot]";

export const TRUST_TIER_ORDER = Object.freeze(["own", "platform", "ecosystem"]);

export const POLICY_ECOSYSTEM_BY_METADATA = Object.freeze({
  github_actions: "github-actions",
  "github-actions": "github-actions",
  npm_and_yarn: "npm",
  npm: "npm",
  pip: "pip",
  uv: "uv",
  nuget: "nuget",
  dotnet_sdk: "dotnet-sdk",
  "dotnet-sdk": "dotnet-sdk",
  gomod: "gomod",
  go_modules: "gomod",
  docker: "docker",
});

export const PACKAGE_ECOSYSTEMS = new Set([
  "npm",
  "pip",
  "uv",
  "nuget",
  "dotnet-sdk",
  "gomod",
  "docker",
]);

export const MANIFEST_PATTERNS = Object.freeze({
  "github-actions":
    /(?:^|\/)action\.ya?ml$|^\.github\/workflows\/(?:[^/]+\.ya?ml|actions\.lock)$/iu,
  npm: /(?:^|\/)(?:package\.json|package-lock\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml)$/iu,
  pip: /(?:^|\/)(?:requirements[^/]*\.(?:txt|in)|pyproject\.toml|uv\.lock|setup\.cfg|setup\.py|Pipfile(?:\.lock)?|poetry\.lock|pdm\.lock)$/iu,
  uv: /(?:^|\/)(?:pyproject\.toml|uv\.lock|requirements[^/]*\.(?:txt|in))$/iu,
  nuget:
    /(?:^|\/)(?:[^/]+\.(?:cs|fs|vb)proj|Directory\.(?:Packages|Build)\.props|packages\.config|packages\.lock\.json|dotnet-tools\.json|global\.json)$/iu,
  "dotnet-sdk": /(?:^|\/)global\.json$/iu,
  gomod: /(?:^|\/)go\.(?:mod|sum)$/iu,
  docker: /(?:^|\/)(?:Dockerfile[^/]*|[^/]+\.Dockerfile)$/iu,
});

const METADATA_KEYS = new Set([
  "dependency-name",
  "dependency-version",
  "dependency-type",
  "update-type",
  "dependency-group",
]);

const SEMVER_PATTERN = /^v?\d+(?:\.\d+)*(?:-[0-9A-Za-z.-]+)?$/u;
const MAJOR_MINOR_PATTERN = /^v?(\d+)\.(\d+)/u;

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);
const isNonEmptyStringList = (value) =>
  Array.isArray(value) && value.every((entry) => typeof entry === "string" && entry.length > 0);
const isStringList = (value) =>
  Array.isArray(value) && value.every((entry) => typeof entry === "string");

export function normalizePolicyEcosystem(ecosystem) {
  const raw = String(ecosystem ?? "");
  return Object.hasOwn(POLICY_ECOSYSTEM_BY_METADATA, raw) ? POLICY_ECOSYSTEM_BY_METADATA[raw] : raw;
}

export function globToRegExp(glob, flags = "iu") {
  const escaped = glob.replace(/[*?]|[.+^${}()|[\]\\]/gu, (token) => {
    if (token === "*") return ".*";
    if (token === "?") return ".";
    return `\\${token}`;
  });
  return new RegExp(`^${escaped}$`, flags);
}

export function normalizeRepoPath(raw) {
  return String(raw ?? "")
    .trim()
    .replaceAll("\\", "/")
    .replace(/^\.\//u, "");
}

export function fileInDirectory(filePath, directory) {
  const normalized = normalizeRepoPath(filePath);
  const want = String(directory ?? "").replace(/^\/+|\/+$/gu, "");
  const idx = normalized.lastIndexOf("/");
  const dir = idx >= 0 ? normalized.slice(0, idx) : "";
  return /[*?]/u.test(want) ? globToRegExp(want, "u").test(dir) : dir === want;
}

export function calculateUpdateType(previous, next) {
  if (!previous || !next || previous === next) return "";
  if (!SEMVER_PATTERN.test(previous) || !SEMVER_PATTERN.test(next)) return "";
  const from = previous.replace(/^v/u, "").split(".");
  const to = next.replace(/^v/u, "").split(".");
  if (from[0] !== to[0]) return "version-update:semver-major";
  if (from.length < 2 || to.length < 2 || from[1] !== to[1]) {
    return "version-update:semver-minor";
  }
  return "version-update:semver-patch";
}

export function breaksBelowOne(update, own) {
  const prevRaw = String(update?.prevVersion ?? "").trim();
  const nextRaw = String(update?.newVersion ?? "").trim();
  const prev = MAJOR_MINOR_PATTERN.exec(prevRaw);
  const next = MAJOR_MINOR_PATTERN.exec(nextRaw);
  if (prev === null) {
    return next?.[1] === "0" && !own;
  }
  if (prev[1] !== "0") return false;
  return next === null || next[1] !== "0" || (!own && next[2] !== prev[2]);
}

function classifyBelowOneUpdate(prev, next, type) {
  if (prev !== null) {
    if (next === null || next[1] !== "0") return "major";
    if (type !== "version-update:semver-patch" && type !== "version-update:semver-minor") {
      return "";
    }
    if (next[2] !== prev[2]) return "zero-minor";
    return type === "version-update:semver-minor" ? "zero-minor" : "patch";
  }
  if (type === "version-update:semver-patch") return "patch";
  if (type === "version-update:semver-minor") return "zero-minor";
  return "";
}

export function classifyUpdateKind(update) {
  const type = String(update?.updateType ?? "");
  if (type === "version-update:semver-major") return "major";
  const prevRaw = String(update?.prevVersion ?? "").trim();
  const nextRaw = String(update?.newVersion ?? "").trim();
  if (!prevRaw || !nextRaw) return "";
  const prev = MAJOR_MINOR_PATTERN.exec(prevRaw);
  const next = MAJOR_MINOR_PATTERN.exec(nextRaw);
  if (prev?.[1] === "0" || (prev === null && next?.[1] === "0")) {
    return classifyBelowOneUpdate(prev, next, type);
  }
  if (type === "version-update:semver-patch") return "patch";
  if (type === "version-update:semver-minor") return "minor";
  return "";
}

function readMetadataEntries(blockText) {
  const lines = blockText.split("\n");
  if (lines.shift() !== "updated-dependencies:") return null;
  const entries = [];
  for (const line of lines) {
    const field = /^(- | {2})([a-z-]+): (.+)$/u.exec(line);
    if (!field || !METADATA_KEYS.has(field[2])) return null;
    if (field[1] === "- ") entries.push({});
    const entry = entries.at(-1);
    if (!entry || field[2] in entry) return null;
    entry[field[2]] = field[3].trim().replace(/^(['"])(.*)\1$/u, "$2");
  }
  const complete = entries.length > 0 && entries.every((entry) => entry["dependency-name"]);
  return complete ? entries : null;
}

function readUpdatesLines(text) {
  const linked = new Map();
  for (const line of text.matchAll(/^Updates `(\S+)` (?:from (\S+) )?to (\S+?)\.?$/gmu)) {
    linked.set(line[1], [
      ...(linked.get(line[1]) ?? []),
      { prevVersion: line[2] ?? "", newVersion: line[3] },
    ]);
  }
  return linked;
}

function readNugetSentences(text) {
  const bumps = new Map();
  for (const [, name, from, to] of text.matchAll(
    /^(?:\S+: )?Bumps? (\S+) from (\S+) to (\S+?)\.?$/gmu,
  )) {
    if (name.startsWith("[")) continue;
    const known = bumps.get(name);
    const same = !known || (known.from === from && known.to === to);
    bumps.set(name, same ? { from, to } : {});
  }
  return bumps;
}

export function parseDependabotCommitMetadata(message, branch) {
  const text = String(message ?? "").replaceAll("\r\n", "\n");
  const ref = String(branch ?? "");
  if (!ref.startsWith("dependabot") || ref.length < 11) return null;
  const rawEco = ref.split(ref[10])[1] ?? "";
  const block = /^-{3}\n([\s\S]*?)\n^\.{3}$/mu.exec(text);
  const entries = block && rawEco ? readMetadataEntries(block[1]) : null;
  if (!entries) return null;

  const linked = readUpdatesLines(text);
  const sentences = readNugetSentences(text.slice(0, block.index));
  const bump = /^Bumps .* from (v?\d[^ ]*|[0-9a-f]{7,40}) to (v?\d[^ ]*|[0-9a-f]{7,40})\.$/mu.exec(
    text,
  );
  const packageEcosystem = normalizePolicyEcosystem(rawEco);
  const seen = new Map();
  return entries.map((entry) => {
    const name = entry["dependency-name"];
    const nth = seen.get(name) ?? 0;
    seen.set(name, nth + 1);
    const link = linked.get(name)?.[nth];
    const sentence = sentences.get(name);
    const allowBumpFallback = entries.length === 1 && !sentences.has(name) && sentences.size === 0;
    const fallbackPrev = allowBumpFallback ? (bump?.[1] ?? "") : "";
    const fallbackNext = allowBumpFallback ? (bump?.[2] ?? "") : "";
    const prevVersion = link?.prevVersion || sentence?.from || fallbackPrev;
    const newVersion =
      entry["dependency-version"] || link?.newVersion || sentence?.to || fallbackNext;
    return {
      dependencyName: name,
      updateType: entry["update-type"] || calculateUpdateType(prevVersion, newVersion),
      packageEcosystem,
      prevVersion,
      newVersion,
    };
  });
}

export function findMetadataMismatch(pr, updates) {
  const body = String(pr?.body ?? "").replaceAll("\r\n", "\n");
  const claims = [
    /\bbump (\S+) from (\S+) to (\S+?)(?=\.?$|\s)/iu.exec(String(pr?.title ?? "")),
    ...body.matchAll(/^Updates `([^`]+)` from (\S+) to (\S+?)\.?[ \t]*$/gmu),
    ...body.matchAll(/^Updated \[([^\]]+)\]\([^)]*\) from (\S+) to (\S+?)\.?[ \t]*$/gmu),
    ...body.matchAll(/^\| \[([^\]]+)\]\([^)]*\) \| `([^`]+)` \| `([^`]+)` \|[ \t]*$/gmu),
  ].filter(Boolean);
  const claimed = new Set(claims.map((m) => `${m[1]} from ${m[2]} to ${m[3]}`));
  const actual = new Set();
  for (const update of updates) {
    if (!update?.prevVersion || !update?.newVersion) {
      return { kind: "missing-versions", dependencyName: String(update?.dependencyName ?? "") };
    }
    actual.add(`${update.dependencyName} from ${update.prevVersion} to ${update.newVersion}`);
  }
  for (const entry of actual) {
    if (!claimed.has(entry)) {
      return { kind: "unclaimed", entry };
    }
  }
  for (const entry of claimed) {
    if (!actual.has(entry)) {
      return { kind: "extra-claim", entry };
    }
  }
  return null;
}

export function validateTrustTiers(trustTiers) {
  if (!isObject(trustTiers)) return false;
  for (const tierName of TRUST_TIER_ORDER) {
    const tier = trustTiers[tierName];
    if (
      !isObject(tier) ||
      !isStringList(tier.autoMergeUpdates) ||
      typeof tier.majorGate !== "string" ||
      (tier.nonMajorGate !== undefined && typeof tier.nonMajorGate !== "string") ||
      typeof tier.skipAiReview !== "boolean" ||
      !isObject(tier.ecosystems) ||
      !Object.values(tier.ecosystems).every(isNonEmptyStringList)
    ) {
      return false;
    }
  }
  const community = trustTiers.community;
  return (
    isObject(community) &&
    isStringList(community.autoMergeUpdates) &&
    typeof community.majorGate === "string" &&
    typeof community.nonMajorGate === "string" &&
    typeof community.skipAiReview === "boolean"
  );
}

export function resolveDependencyTier(trustTiers, policyEcosystem, name) {
  const canonicalEco = normalizePolicyEcosystem(policyEcosystem);
  for (const tierName of TRUST_TIER_ORDER) {
    const ecosystems = trustTiers?.[tierName]?.ecosystems;
    if (!isObject(ecosystems)) continue;
    for (const [rawEco, patterns] of Object.entries(ecosystems)) {
      if (normalizePolicyEcosystem(rawEco) !== canonicalEco) continue;
      if (patterns.some((glob) => globToRegExp(glob, "iu").test(name))) {
        return tierName;
      }
    }
  }
  return "community";
}

function fileMatchesReviewOnlyDirectory(filePath, directory, canonicalEco) {
  const want = String(directory ?? "").replace(/^\/+|\/+$/gu, "");
  if (canonicalEco === "github-actions" && want === "") {
    const normalized = normalizeRepoPath(filePath);
    return (
      fileInDirectory(normalized, "") || /^\.github\/(?:workflows|actions)\//iu.test(normalized)
    );
  }
  return fileInDirectory(filePath, directory);
}

export function matchesReviewOnlyEntry(
  entry,
  { repository, ecosystem, dependency, filePaths = [] },
) {
  if (!isObject(entry) || typeof entry.repository !== "string") return false;
  if (entry.repository.toLowerCase() !== String(repository ?? "").toLowerCase()) return false;
  if (
    typeof entry.dependency !== "string" ||
    entry.dependency.toLowerCase() !== String(dependency ?? "").toLowerCase()
  ) {
    return false;
  }
  const canonicalEco = normalizePolicyEcosystem(ecosystem);
  if (entry.ecosystem && normalizePolicyEcosystem(entry.ecosystem) !== canonicalEco) {
    return false;
  }
  if (!entry.directory || filePaths.length === 0) return true;
  return filePaths.some((filePath) =>
    fileMatchesReviewOnlyDirectory(filePath, entry.directory, canonicalEco),
  );
}

export function isVerifiedDependabotCommit(commit) {
  const verified = commit?.verified ?? commit?.commit?.verification?.verified;
  const reason = commit?.verificationReason ?? commit?.commit?.verification?.reason;
  const authorId = commit?.authorId ?? commit?.author?.id;
  const committerId = commit?.committerId ?? commit?.committer?.id;
  return (
    authorId === DEPENDABOT_ID &&
    committerId === WEB_FLOW_ID &&
    typeof verified === "boolean" &&
    verified &&
    reason === "valid"
  );
}
