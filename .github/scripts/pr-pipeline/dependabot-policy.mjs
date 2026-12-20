import { existsSync, readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

export const DEPENDABOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
export const WEB_FLOW_ID = 19864447; // magic-id: allow GitHub platform web-flow committer user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
export const DEPENDABOT_LOGIN = "dependabot[bot]";

const ACTIONS_ECOSYSTEM = "github-actions";
const PACKAGE_ECOSYSTEMS = new Set([
  "npm",
  "pip",
  "uv",
  "nuget",
  "dotnet-sdk",
  "gomod",
  "docker",
]);
const TRUST_TIER_ORDER = Object.freeze(["own", "platform", "ecosystem"]);
const AUTO_UPDATE_TYPES = new Set([
  "version-update:semver-patch",
  "version-update:semver-minor",
]);
const METADATA_KEYS = new Set([
  "dependency-name",
  "dependency-version",
  "dependency-type",
  "update-type",
  "dependency-group",
]);
const ECOSYSTEM_MAP = Object.freeze({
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

export const PROTECTED_PATH_PATTERNS = Object.freeze([
  /^\.github\//iu,
  /^\.git\//iu,
  /^\.claude\//iu,
  /^\.githooks\//iu,
  /^(?:\.github\/)?automation\.json$/iu,
  /^(?:.*\/)?CODEOWNERS$/iu,
  /^(?:.*\/)?\.gitmodules$/iu,
  /^\.?lefthook\.yml$/iu,
  /^docs\/conventions\/pr-pipeline\.yaml$/iu,
]);

const DEPENDABOT_ACTIONS_EXEMPT_PATTERN =
  /^\.github\/(?:workflows\/(?:[^/]+\.ya?ml|actions\.lock)|actions\/[^/]+\/action\.ya?ml)$/iu;

const DEPENDABOT_ACTIONS_DENY_PATTERNS = Object.freeze([
  /^\.github\/actions\/(?:check-trusted-trigger|check-kill-switch|request-lane-token|setup-maintenance-write|setup-runner-isolation|run-upstream-write)\//iu,
  /^\.github\/workflows\/(?:_measure-skill-edit-(?:pass|propose)|_upstream-apply-changelog-(?:leg|scrub)|file-demotion-issues|maintenance-(?:audit-test-selection|file-dead-links|monitor-signals)|measure-skill-edit|on-[^/]+|pr-require-checks|pr-run-plugin-evals(?:-leg)?|release-[^/]+|upstream-apply-changelog)\.ya?ml$/iu,
]);

const MANIFEST_PATTERNS = Object.freeze({
  npm: /(?:^|\/)(?:package\.json|package-lock\.json|npm-shrinkwrap\.json|yarn\.lock|pnpm-lock\.yaml)$/iu,
  pip: /(?:^|\/)(?:requirements[^/]*\.(?:txt|in)|pyproject\.toml|uv\.lock|setup\.cfg|setup\.py|Pipfile(?:\.lock)?|poetry\.lock|pdm\.lock)$/iu,
  uv: /(?:^|\/)(?:pyproject\.toml|uv\.lock|requirements[^/]*\.(?:txt|in))$/iu,
  nuget:
    /(?:^|\/)(?:[^/]+\.(?:cs|fs|vb)proj|Directory\.(?:Packages|Build)\.props|packages\.config|packages\.lock\.json|global\.json)$/iu,
  "dotnet-sdk": /(?:^|\/)global\.json$/iu,
  gomod: /(?:^|\/)go\.(?:mod|sum)$/iu,
  docker: /(?:^|\/)(?:Dockerfile(?:\.[^/]+)?|[^/]+\.Dockerfile)$/iu,
  "github-actions":
    /(?:^|\/)action\.ya?ml$|^\.github\/workflows\/(?:[^/]+\.ya?ml|actions\.lock)$/iu,
});

const isObject = (value) =>
  value !== null && typeof value === "object" && !Array.isArray(value);

const isTrue = (value) => typeof value === "boolean" && value;
const isFalse = (value) => typeof value === "boolean" && !value;

const isStringList = (value) =>
  Array.isArray(value) &&
  value.every((entry) => typeof entry === "string" && entry.length > 0);

const globToRegExp = (glob, flags = "u") =>
  new RegExp(
    `^${glob
      .split("*")
      .map((part) => part.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&"))
      .join(".*")}$`,
    flags,
  );

function normalizeRepoPath(raw) {
  return String(raw ?? "")
    .trim()
    .replaceAll("\\", "/")
    .replace(/^\.\//u, "");
}

function fileInDirectory(filePath, directory) {
  const want = String(directory ?? "").replace(/^\/+|\/+$/gu, "");
  const idx = filePath.lastIndexOf("/");
  const dir = idx >= 0 ? filePath.slice(0, idx) : "";
  return /[*?]/u.test(want) ? globToRegExp(want).test(dir) : dir === want;
}

function calculateUpdateType(previous, next) {
  if (!previous || !next || previous === next) return "";
  const semverPattern = /^v?\d+(?:\.\d+)*(?:-[0-9A-Za-z.-]+)?$/u;
  if (!semverPattern.test(previous) || !semverPattern.test(next)) return "";
  const from = previous.replace(/^v/u, "").split(".");
  const to = next.replace(/^v/u, "").split(".");
  if (from[0] !== to[0]) return "version-update:semver-major";
  if (from.length < 2 || to.length < 2 || from[1] !== to[1]) {
    return "version-update:semver-minor";
  }
  return "version-update:semver-patch";
}

function breaksBelowOne(update, own) {
  const prev = /^v?(\d+)\.(\d+)/u.exec(String(update?.prevVersion ?? ""));
  if (prev?.[1] !== "0") return false;
  const next = /^v?(\d+)\.(\d+)/u.exec(String(update?.newVersion ?? ""));
  return next === null || next[1] !== "0" || (!own && next[2] !== prev[2]);
}

function classifyUpdateKind(update) {
  const type = String(update?.updateType ?? "");
  if (type === "version-update:semver-major") return "major";
  const prev = /^v?(\d+)\.(\d+)/u.exec(String(update?.prevVersion ?? ""));
  if (prev?.[1] === "0") {
    const next = /^v?(\d+)\.(\d+)/u.exec(String(update?.newVersion ?? ""));
    if (next === null || next[1] !== "0") return "major";
    if (next[2] !== prev[2]) return "zero-minor";
    return type === "version-update:semver-minor" ? "zero-minor" : "patch";
  }
  if (type === "version-update:semver-patch") return "patch";
  if (type === "version-update:semver-minor") return "minor";
  return "";
}

function parseYamlEntries(blockText) {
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
  return entries.length > 0 ? entries : null;
}

function collectLinkedUpdates(text) {
  const linked = new Map();
  for (const line of text.matchAll(/^Updates `(\S+)` (?:from (\S+) )?to (\S+)\.?$/gmu)) {
    linked.set(line[1], [
      ...(linked.get(line[1]) ?? []),
      { prevVersion: line[2] ?? "", newVersion: line[3] },
    ]);
  }
  return linked;
}

function buildUpdateEntry({ entry, index, linked, seen, bump, rawEco }) {
  const name = entry["dependency-name"];
  if (!name) return null;
  const nth = seen.get(name) ?? 0;
  seen.set(name, nth + 1);
  const link = linked.get(name)?.[nth];
  const fallbackPrev = index === 0 ? (bump?.[1] ?? "") : "";
  const fallbackNext = index === 0 ? (bump?.[2] ?? "") : "";
  const prevVersion = link?.prevVersion || fallbackPrev;
  const newVersion = entry["dependency-version"] || link?.newVersion || fallbackNext;
  return {
    dependencyName: name,
    updateType: entry["update-type"] || calculateUpdateType(prevVersion, newVersion),
    packageEcosystem: ECOSYSTEM_MAP[rawEco] ?? rawEco,
    prevVersion,
    newVersion,
  };
}

export function parseDependabotCommitMetadata(message, branch) {
  const text = String(message ?? "").replaceAll("\r\n", "\n");
  const ref = String(branch ?? "");
  if (!ref.startsWith("dependabot") || ref.length < 11) return null;
  const rawEco = ref.split(ref[10])[1] ?? "";
  const block = /^-{3}\n([\s\S]*?)\n^\.{3}$/mu.exec(text);
  const entries = block && rawEco ? parseYamlEntries(block[1]) : null;
  if (!entries) return null;

  const linked = collectLinkedUpdates(text);
  const bump = /^Bumps .* from (v?\d[^ ]*|[0-9a-f]{7,40}) to (v?\d[^ ]*|[0-9a-f]{7,40})\.$/mu.exec(text);
  const seen = new Map();
  const updates = [];
  for (const [index, entry] of entries.entries()) {
    const update = buildUpdateEntry({ entry, index, linked, seen, bump, rawEco });
    if (!update) return null;
    updates.push(update);
  }
  return updates;
}

function findMetadataMismatch(pr, updates) {
  const body = String(pr.body ?? "");
  const claims = [
    /\bbump (\S+) from (\S+) to (\S+)/iu.exec(String(pr.title ?? "")),
    ...body.matchAll(/^Updates `([^`]+)` from (\S+) to (\S+)\.?[ \t]*$/gmu),
    ...body.matchAll(/^\| \[([^\]]+)\]\([^)]*\) \| `([^`]+)` \| `([^`]+)` \|[ \t]*$/gmu),
  ].filter(Boolean);
  const claimed = new Set(claims.map((m) => `${m[1]} from ${m[2]} to ${m[3]}`));
  const actual = new Set();
  for (const update of updates) {
    if (!update.prevVersion || !update.newVersion) return `${update.dependencyName}:missing-versions`;
    actual.add(`${update.dependencyName} from ${update.prevVersion} to ${update.newVersion}`);
  }
  for (const entry of actual) {
    if (!claimed.has(entry)) return `unclaimed:${entry}`;
  }
  for (const entry of claimed) {
    if (!actual.has(entry)) return `extra-claim:${entry}`;
  }
  return "";
}

export function findProtectedPaths(
  files,
  extraPrefixes = [],
  exemptPatterns = [],
  denyExemptPatterns = [],
) {
  const prefixes = extraPrefixes.map((p) => normalizeRepoPath(p).toLowerCase()).filter(Boolean);
  const matched = [];
  const seen = new Set();
  for (const file of files) {
    const candidates = [file?.filename, file?.path, file?.previousFilename, file?.previous_filename]
      .filter((v) => typeof v === "string" && v.trim() !== "")
      .map(normalizeRepoPath);
    for (const p of candidates) {
      if (seen.has(p)) continue;
      const lower = p.toLowerCase();
      const matchedPrefix = prefixes.some((prefix) => lower === prefix || lower.startsWith(prefix));
      const isExempt =
        exemptPatterns.some((re) => re.test(p)) &&
        !denyExemptPatterns.some((re) => re.test(p));
      const matchedBuiltin = PROTECTED_PATH_PATTERNS.some((re) => re.test(p)) && !isExempt;
      if (matchedPrefix || matchedBuiltin) {
        seen.add(p);
        matched.push(p);
      }
    }
  }
  return matched;
}

function parseTierEcosystems(rawEcosystems) {
  if (!isObject(rawEcosystems)) return null;
  const compiled = new Map();
  for (const [rawEco, patterns] of Object.entries(rawEcosystems)) {
    if (!isStringList(patterns)) return null;
    const eco = ECOSYSTEM_MAP[rawEco] ?? rawEco;
    compiled.set(
      eco,
      patterns.map((pattern) => globToRegExp(pattern, "iu")),
    );
  }
  return compiled;
}

function parseTrustTiers(rawTiers) {
  if (!isObject(rawTiers)) return null;
  const parsed = {};
  for (const tierName of [...TRUST_TIER_ORDER, "community"]) {
    const tier = rawTiers[tierName];
    if (
      !isObject(tier) ||
      !isStringList(tier.autoMergeUpdates) ||
      typeof tier.skipAiReview !== "boolean"
    ) {
      return null;
    }
    const ecosystems = tierName === "community" ? new Map() : parseTierEcosystems(tier.ecosystems);
    if (ecosystems === null) return null;
    parsed[tierName] = {
      autoMergeUpdates: new Set(tier.autoMergeUpdates),
      skipAiReview: tier.skipAiReview,
      ecosystems,
    };
  }
  return parsed;
}

function parsePolicy(policy) {
  if (!isObject(policy) || !isObject(policy.autoMerge)) return { error: "policy-missing-autoMerge" };
  const { publishers, ecosystems, reviewOnly = [], excludeSemverMajor } = policy.autoMerge;
  const fastTrack = policy.fastTrack ?? {};
  const actionFast = fastTrack["github-actions"] ?? [];
  const ownFast = fastTrack.own ?? [];
  const hasTrustTiers = policy.trustTiers !== undefined;
  const trustTiers = hasTrustTiers ? parseTrustTiers(policy.trustTiers) : null;
  const validPublishers = hasTrustTiers ? publishers === undefined || isObject(publishers) : isObject(publishers);
  const validReviewOnly =
    Array.isArray(reviewOnly) &&
    reviewOnly.every(
      (e) => isObject(e) && typeof e.repository === "string" && typeof e.dependency === "string",
    );
  if (
    !validPublishers ||
    !isStringList(ecosystems) ||
    !validReviewOnly ||
    !isObject(fastTrack) ||
    !isStringList(actionFast) ||
    !isStringList(ownFast) ||
    (hasTrustTiers && trustTiers === null)
  ) {
    return { error: "policy-schema-invalid" };
  }
  const autoPublishers = isObject(publishers)
    ? Object.keys(publishers).filter(
        (key) => isObject(publishers[key]) && publishers[key].tier === "auto",
      )
    : [];
  return {
    ecosystems: new Set(ecosystems.map((eco) => ECOSYSTEM_MAP[eco] ?? eco)),
    publisherAllowlist: [...new Set([...autoPublishers, ...actionFast, ...ownFast])].map((g) => globToRegExp(g)),
    ownPatterns: ownFast.map((g) => globToRegExp(g)),
    trustTiers,
    reviewOnly,
    excludeSemverMajor: !isFalse(excludeSemverMajor),
  };
}

function verifyCommits(commits, commitsTruncated, headSha) {
  if (isTrue(commitsTruncated) || !Array.isArray(commits) || commits.length === 0) {
    return "commits-unavailable-or-truncated";
  }
  const tip = commits.at(-1);
  if (!headSha || String(tip?.sha ?? "").toLowerCase() !== headSha.toLowerCase()) {
    return "head-sha-mismatch";
  }
  for (const commit of commits) {
    const verified = commit?.verified ?? commit?.commit?.verification?.verified ?? false;
    const reason = String(commit?.verificationReason ?? commit?.commit?.verification?.reason ?? "");
    const authorId = commit?.authorId ?? commit?.author?.id;
    const committerId = commit?.committerId ?? commit?.committer?.id;
    if (
      !isTrue(verified) ||
      reason !== "valid" ||
      authorId !== DEPENDABOT_ID ||
      committerId !== WEB_FLOW_ID
    ) {
      return `unverified-or-non-dependabot-commit:${String(commit?.sha ?? "").slice(0, 7)}`;
    }
  }
  return "";
}

function resolveTrustTier(trustTiers, eco, name) {
  for (const tierName of TRUST_TIER_ORDER) {
    const tier = trustTiers[tierName];
    const patterns = tier.ecosystems.get(eco);
    if (patterns?.some((re) => re.test(name))) {
      return { tierName, tier };
    }
  }
  return { tierName: "community", tier: trustTiers.community };
}

function evaluateUpdateKindReason(kind, update, tier, excludeSemverMajor) {
  const { dependencyName: name, updateType } = update;
  if (!kind) return `update-type:${updateType || "unknown"}:${name}`;
  if (kind === "major") {
    return excludeSemverMajor || !tier.autoMergeUpdates.has("major")
      ? `update-type:${updateType || "version-update:semver-major"}:${name}`
      : "";
  }
  if (kind === "zero-minor") {
    return tier.autoMergeUpdates.has("zero-minor") ? "" : `minor-below-one:${name}`;
  }
  return tier.skipAiReview && !tier.autoMergeUpdates.has(kind)
    ? `update-type:${updateType || kind}:${name}`
    : "";
}

function evaluateTrustTierUpdate(update, parsedPolicy) {
  const reasons = [];
  const { dependencyName: name, packageEcosystem: eco } = update;
  if (eco !== ACTIONS_ECOSYSTEM && !PACKAGE_ECOSYSTEMS.has(eco)) {
    reasons.push(`unsupported-ecosystem:${eco}`);
  }
  const { tierName, tier } = resolveTrustTier(parsedPolicy.trustTiers, eco, name);
  if (!tier.skipAiReview) reasons.push(`trust-tier-review:${tierName}:${name}`);
  const kindReason = evaluateUpdateKindReason(
    classifyUpdateKind(update),
    update,
    tier,
    parsedPolicy.excludeSemverMajor,
  );
  if (kindReason) reasons.push(kindReason);
  return reasons;
}

function evaluateUpdate(update, parsedPolicy, ctx) {
  const reasons = [];
  const { dependencyName: name, packageEcosystem: eco, updateType } = update;
  if (!parsedPolicy.ecosystems.has(eco)) reasons.push(`ecosystem-not-allowed:${eco}`);
  if (ctx.configReviewOnly.has(name)) reasons.push(`review-only-config:${name}`);
  const hitReviewOnly = parsedPolicy.reviewOnly.some((entry) => {
    if (entry.repository.toLowerCase() !== ctx.repoLower || entry.dependency !== name) return false;
    if (entry.ecosystem && entry.ecosystem !== eco) return false;
    if (!entry.directory || ctx.filePaths.length === 0) return true;
    return ctx.filePaths.some((p) => fileInDirectory(p, entry.directory));
  });
  if (hitReviewOnly) reasons.push(`review-only:${name}`);
  if (parsedPolicy.trustTiers) {
    reasons.push(...evaluateTrustTierUpdate(update, parsedPolicy));
    return reasons;
  }
  if (eco === ACTIONS_ECOSYSTEM) {
    if (!parsedPolicy.publisherAllowlist.some((re) => re.test(name))) {
      reasons.push(`publisher-not-allowlisted:${name}`);
    }
  } else if (!PACKAGE_ECOSYSTEMS.has(eco)) {
    reasons.push(`unsupported-ecosystem:${eco}`);
  }
  if (
    !AUTO_UPDATE_TYPES.has(updateType) &&
    (parsedPolicy.excludeSemverMajor || updateType !== "version-update:semver-major")
  ) {
    reasons.push(`update-type:${updateType || "unknown"}:${name}`);
  }
  const isOwn = parsedPolicy.ownPatterns.some((re) => re.test(name));
  if (breaksBelowOne(update, isOwn)) reasons.push(`minor-below-one:${name}`);
  return reasons;
}

function collectFilePaths(files) {
  return files.flatMap((f) =>
    [f?.filename, f?.path, f?.previousFilename, f?.previous_filename]
      .filter((v) => typeof v === "string" && v.trim() !== "")
      .map(normalizeRepoPath),
  );
}

function checkDependabotUpdates(input, parsedPolicy, filePaths, repoConfig, updates) {
  const reasons = [];
  if (updates.length === 0) {
    return { reasons: ["unreadable-dependabot-metadata"], updates };
  }
  const mismatch = findMetadataMismatch(input.pr ?? {}, updates);
  if (mismatch) reasons.push(`metadata-mismatch:${mismatch}`);
  if ("error" in parsedPolicy) return { reasons, updates };

  const activeEcosystems = new Set(updates.map((u) => u.packageEcosystem));
  for (const filePath of filePaths) {
    if (![...activeEcosystems].some((eco) => MANIFEST_PATTERNS[eco]?.test(filePath))) {
      reasons.push(`non-manifest-file:${filePath}`);
    }
  }
  const ctx = {
    repoLower: String(input.repository ?? "").toLowerCase(),
    filePaths,
    configReviewOnly: new Set(repoConfig.reviewOnlyDependencies ?? []),
  };
  for (const update of updates) {
    reasons.push(...evaluateUpdate(update, parsedPolicy, ctx));
  }
  return { reasons, updates };
}

function collectPolicyReasons(input) {
  const reasons = [];
  if (input.policyError) reasons.push(`policy-unreadable:${input.policyError}`);
  const parsedPolicy = input.policyError ? { error: input.policyError } : parsePolicy(input.policy);
  if ("error" in parsedPolicy && !input.policyError) reasons.push(parsedPolicy.error);
  return { parsedPolicy, reasons };
}

function collectFileAndConfigReasons(input, repoConfig, exemptPatterns, denyExemptPatterns = []) {
  const reasons = [];
  if (input.automationConfigError) reasons.push(`automation-config-unreadable:${input.automationConfigError}`);
  if (isFalse(repoConfig.autoTierEnabled)) reasons.push("auto-tier-disabled-by-config");
  const files = Array.isArray(input.files) ? input.files : [];
  const protectedFiles = findProtectedPaths(
    files,
    repoConfig.protectedPathPrefixes ?? [],
    exemptPatterns,
    denyExemptPatterns,
  );
  if (isTrue(input.filesTruncated) || files.length === 0) reasons.push("files-unavailable-or-truncated");
  for (const p of protectedFiles) reasons.push(`protected-path:${p}`);
  return { filePaths: collectFilePaths(files), protectedFiles, reasons };
}

export function classifyDependabotPolicy(input) {
  const login = String(input.pr?.authorLogin ?? "").toLowerCase();
  const idOk = input.pr?.authorId === undefined || input.pr?.authorId === DEPENDABOT_ID;
  if (login !== DEPENDABOT_LOGIN || !idOk) {
    return { isDependabot: false, tier: "not-dependabot", reasons: [], protectedFiles: [], updates: [] };
  }

  const rawConfig = input.repoConfig ?? input.overrides;
  const repoConfig = isObject(rawConfig) ? rawConfig : {};
  const { parsedPolicy, reasons: policyReasons } = collectPolicyReasons(input);
  const commits = Array.isArray(input.commits) ? input.commits : [];
  const commitErr = verifyCommits(commits, input.commitsTruncated, String(input.pr?.headSha ?? ""));
  const headMsg = commits.at(-1)?.message ?? commits.at(-1)?.commit?.message ?? "";
  const updates = parseDependabotCommitMetadata(headMsg, input.pr?.headRef) ?? [];
  const verifiedActionsBump =
    !commitErr &&
    updates.length > 0 &&
    updates.every((u) => u.packageEcosystem === ACTIONS_ECOSYSTEM);
  const exemptPatterns = verifiedActionsBump ? [DEPENDABOT_ACTIONS_EXEMPT_PATTERN] : [];
  const denyExemptPatterns = verifiedActionsBump ? DEPENDABOT_ACTIONS_DENY_PATTERNS : [];
  const fileCheck = collectFileAndConfigReasons(input, repoConfig, exemptPatterns, denyExemptPatterns);
  const updateCheck = checkDependabotUpdates(input, parsedPolicy, fileCheck.filePaths, repoConfig, updates);

  const deduped = [
    ...new Set([
      ...fileCheck.reasons,
      ...policyReasons,
      ...(commitErr ? [commitErr] : []),
      ...updateCheck.reasons,
    ]),
  ];
  return {
    isDependabot: true,
    tier: deduped.length === 0 ? "auto" : "review",
    reasons: deduped,
    protectedFiles: fileCheck.protectedFiles,
    updates: updateCheck.updates,
  };
}

function loadJsonIfPresent(filePath) {
  if (!filePath || !existsSync(filePath)) return { status: "missing" };
  try {
    return { status: "ok", value: JSON.parse(readFileSync(filePath, "utf8")) };
  } catch (error) {
    return { status: "error", error: error instanceof Error ? error.message : String(error) };
  }
}

async function readInput(filePath) {
  if (filePath) return readFileSync(filePath, "utf8");
  const chunks = [];
  for await (const chunk of process.stdin) {
    chunks.push(typeof chunk === "string" ? Buffer.from(chunk) : chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}

function loadCliPolicy(payload) {
  const policyError = payload.policyError ?? "";
  if (policyError || payload.policy !== undefined) {
    return { policy: payload.policy, policyError };
  }
  const loaded = loadJsonIfPresent(payload.policyFile);
  if (loaded.status === "missing") return { policy: undefined, policyError: "policy-file-missing" };
  if (loaded.status === "error") return { policy: undefined, policyError: loaded.error };
  return { policy: loaded.value, policyError: "" };
}

function loadCliRepoConfig(payload) {
  const initialConfig = payload.repoConfig ?? payload.overrides;
  const automationConfigError = payload.automationConfigError ?? "";
  const cfgPath = payload.automationConfigFile;
  if (automationConfigError || initialConfig !== undefined || !cfgPath) {
    return { repoConfig: initialConfig, automationConfigError };
  }
  const loadedCfg = loadJsonIfPresent(cfgPath);
  if (loadedCfg.status === "missing") return { repoConfig: initialConfig, automationConfigError: "automation-config-missing" };
  if (loadedCfg.status === "error") return { repoConfig: initialConfig, automationConfigError: loadedCfg.error };
  if (!isObject(loadedCfg.value)) return { repoConfig: initialConfig, automationConfigError: "automation-config-not-object" };
  const dep = loadedCfg.value.dependabot;
  if (dep !== undefined && !isObject(dep)) {
    return { repoConfig: initialConfig, automationConfigError: "automation-config-dependabot-invalid" };
  }
  return { repoConfig: isObject(dep) ? dep : initialConfig, automationConfigError: "" };
}

async function main() {
  if (process.argv[2] === "--check-protected") {
    const raw = await readInput(process.argv[3]);
    const parsed = JSON.parse(raw);
    const items = Array.isArray(parsed)
      ? parsed.map((entry) => (typeof entry === "string" ? { path: entry } : entry))
      : [];
    const protectedFiles = findProtectedPaths(items);
    process.stdout.write(`${JSON.stringify({ count: protectedFiles.length, protectedFiles })}\n`);
    return;
  }
  const raw = await readInput(process.argv[2]);
  const payload = JSON.parse(raw);
  const { policy, policyError } = loadCliPolicy(payload);
  const { repoConfig, automationConfigError } = loadCliRepoConfig(payload);
  const decision = classifyDependabotPolicy({
    ...payload,
    policy,
    policyError,
    repoConfig,
    automationConfigError,
  });
  process.stdout.write(`${JSON.stringify(decision)}\n`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  await main();
}
