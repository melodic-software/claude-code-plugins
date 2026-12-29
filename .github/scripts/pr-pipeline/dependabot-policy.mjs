import { existsSync, readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { pipelineFile } from "../lib/pipeline-libraries.mjs";

const {
  breaksBelowOne,
  classifyUpdateKind,
  DEPENDABOT_ID,
  DEPENDABOT_LOGIN,
  findMetadataMismatch: findCoreMetadataMismatch,
  globToRegExp,
  isVerifiedDependabotCommit,
  MANIFEST_PATTERNS,
  matchesReviewOnlyEntry,
  normalizePolicyEcosystem,
  normalizeRepoPath,
  PACKAGE_ECOSYSTEMS,
  parseDependabotCommitMetadata,
  resolveDependencyTier,
  validateTrustTiers,
  WEB_FLOW_ID,
} = await import(pipelineFile(".github/scripts/dependabot-policy/dependabot-policy-core.mjs"));

export { DEPENDABOT_ID, DEPENDABOT_LOGIN, parseDependabotCommitMetadata, WEB_FLOW_ID };

const ACTIONS_ECOSYSTEM = "github-actions";
const AUTO_UPDATE_TYPES = new Set(["version-update:semver-patch", "version-update:semver-minor"]);

export const PROTECTED_PATH_PATTERNS = Object.freeze([
  /^\.github\//iu,
  /^\.git\//iu,
  /^\.claude\//iu,
  /^\.githooks\//iu,
  /^(?:\.github\/)?automation\.json$/iu,
  /^shared-files\.(?:json|mjs)$/iu,
  /^(?:.*\/)?CODEOWNERS$/iu,
  /^(?:.*\/)?\.gitmodules$/iu,
  /^\.?lefthook\.yml$/iu,
  /^(?:config|docs\/conventions)\/pr-pipeline\.yaml$/iu,
]);

const DEPENDABOT_ACTIONS_EXEMPT_PATTERN =
  /^\.github\/(?:workflows\/(?:[^/]+\.ya?ml|actions\.lock)|actions\/[^/]+\/action\.ya?ml)$/iu;

const DEPENDABOT_ACTIONS_DENY_PATTERNS = Object.freeze([
  /^\.github\/actions\/(?:check-trusted-trigger|check-kill-switch|request-lane-token|setup-maintenance-write|setup-runner-isolation|run-upstream-write)\//iu,
  /^\.github\/workflows\/(?:_measure-skill-edit-pass|_resolve-(?:merge|unblock)|_upstream-apply-changelog-(?:leg|scrub)|file-demotion-issues|maintenance-(?:audit-test-selection|file-dead-links|monitor-signals)|on-[^/]+|pr-require-checks|pr-run-plugin-evals(?:-leg)?|release-[^/]+|upstream-apply-changelog)\.ya?ml$/iu,
]);

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);
const isTrue = (value) => typeof value === "boolean" && value;
const isFalse = (value) => typeof value === "boolean" && !value;
const isStringList = (value) =>
  Array.isArray(value) && value.every((entry) => typeof entry === "string" && entry.length > 0);

function formatMetadataMismatch(mismatch) {
  if (!mismatch) return "";
  if (mismatch.kind === "missing-versions") return `${mismatch.dependencyName}:missing-versions`;
  return `${mismatch.kind}:${mismatch.entry}`;
}

function collectFilePaths(files) {
  return files.flatMap((f) =>
    [f?.filename, f?.path, f?.previousFilename, f?.previous_filename]
      .filter((v) => typeof v === "string" && v.trim() !== "")
      .map(normalizeRepoPath),
  );
}

export function findProtectedPaths(
  files,
  extraPrefixes = [],
  exemptPatterns = [],
  denyExemptPatterns = [],
) {
  const prefixes = extraPrefixes.map((p) => normalizeRepoPath(p).toLowerCase()).filter(Boolean);
  const matched = new Set();
  for (const p of collectFilePaths(files)) {
    const lower = p.toLowerCase();
    const matchedPrefix = prefixes.some((prefix) => lower === prefix || lower.startsWith(prefix));
    const isExempt =
      exemptPatterns.some((re) => re.test(p)) && !denyExemptPatterns.some((re) => re.test(p));
    const matchedBuiltin = PROTECTED_PATH_PATTERNS.some((re) => re.test(p)) && !isExempt;
    if (matchedPrefix || matchedBuiltin) matched.add(p);
  }
  return [...matched];
}

function parsePolicy(policy) {
  if (!isObject(policy) || !isObject(policy.autoMerge)) {
    return { error: "policy-missing-autoMerge" };
  }
  const { publishers, ecosystems, reviewOnly = [], excludeSemverMajor } = policy.autoMerge;
  const fastTrack = policy.fastTrack ?? {};
  const actionFast = fastTrack["github-actions"] ?? [];
  const ownFast = fastTrack.own ?? [];
  const hasTrustTiers = policy.trustTiers !== undefined;
  const trustTiersValid = hasTrustTiers && validateTrustTiers(policy.trustTiers);
  const validPublishers = hasTrustTiers
    ? publishers === undefined || isObject(publishers)
    : isObject(publishers);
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
    (hasTrustTiers && !trustTiersValid)
  ) {
    return { error: "policy-schema-invalid" };
  }
  const autoPublishers = isObject(publishers)
    ? Object.keys(publishers).filter(
        (key) => isObject(publishers[key]) && publishers[key].tier === "auto",
      )
    : [];
  return {
    ecosystems: new Set(ecosystems.map(normalizePolicyEcosystem)),
    publisherAllowlist: [...new Set([...autoPublishers, ...actionFast, ...ownFast])].map((g) =>
      globToRegExp(g, "u"),
    ),
    ownPatterns: ownFast.map((g) => globToRegExp(g, "u")),
    trustTiers: hasTrustTiers ? policy.trustTiers : null,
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
    if (!isVerifiedDependabotCommit(commit)) {
      return `unverified-or-non-dependabot-commit:${String(commit?.sha ?? "").slice(0, 7)}`;
    }
  }
  return "";
}

function evaluateUpdateKindReason(kind, update, tier, excludeSemverMajor) {
  const { dependencyName: name, updateType } = update;
  const allowed = new Set(tier.autoMergeUpdates);
  if (!kind) return `update-type:${updateType || "unknown"}:${name}`;
  if (kind === "major") {
    return excludeSemverMajor || !allowed.has("major")
      ? `update-type:${updateType || "version-update:semver-major"}:${name}`
      : "";
  }
  if (kind === "zero-minor") {
    return allowed.has("zero-minor") ? "" : `minor-below-one:${name}`;
  }
  return tier.skipAiReview && !allowed.has(kind) ? `update-type:${updateType || kind}:${name}` : "";
}

function evaluateTrustTierUpdate(update, parsedPolicy) {
  const reasons = [];
  const { dependencyName: name, packageEcosystem: eco } = update;
  if (eco !== ACTIONS_ECOSYSTEM && !PACKAGE_ECOSYSTEMS.has(eco)) {
    reasons.push(`unsupported-ecosystem:${eco}`);
  }
  const tierName = resolveDependencyTier(parsedPolicy.trustTiers, eco, name);
  const tier = parsedPolicy.trustTiers[tierName];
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
  const hitReviewOnly = parsedPolicy.reviewOnly.some((entry) =>
    matchesReviewOnlyEntry(entry, {
      repository: ctx.repository,
      ecosystem: eco,
      dependency: name,
      filePaths: ctx.filePaths,
    }),
  );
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

function checkDependabotUpdates(input, parsedPolicy, filePaths, repoConfig, updates) {
  const reasons = [];
  if (updates.length === 0) return ["unreadable-dependabot-metadata"];
  const mismatch = formatMetadataMismatch(findCoreMetadataMismatch(input.pr ?? {}, updates));
  if (mismatch) reasons.push(`metadata-mismatch:${mismatch}`);
  if ("error" in parsedPolicy) return reasons;

  const activeEcosystems = new Set(updates.map((u) => u.packageEcosystem));
  for (const filePath of filePaths) {
    if (![...activeEcosystems].some((eco) => MANIFEST_PATTERNS[eco]?.test(filePath))) {
      reasons.push(`non-manifest-file:${filePath}`);
    }
  }
  const ctx = {
    repository: String(input.repository ?? ""),
    filePaths,
    configReviewOnly: new Set(repoConfig.reviewOnlyDependencies ?? []),
  };
  for (const update of updates) {
    reasons.push(...evaluateUpdate(update, parsedPolicy, ctx));
  }
  return reasons;
}

function collectPolicyReasons(input) {
  const parsedPolicy = input.policyError
    ? { error: `policy-unreadable:${input.policyError}` }
    : parsePolicy(input.policy);
  return { parsedPolicy, reasons: "error" in parsedPolicy ? [parsedPolicy.error] : [] };
}

function collectFileAndConfigReasons(input, repoConfig, exemptPatterns, denyExemptPatterns = []) {
  const reasons = [];
  if (input.automationConfigError) {
    reasons.push(`automation-config-unreadable:${input.automationConfigError}`);
  }
  if (isFalse(repoConfig.autoTierEnabled)) reasons.push("auto-tier-disabled-by-config");
  const files = Array.isArray(input.files) ? input.files : [];
  const protectedFiles = findProtectedPaths(
    files,
    repoConfig.protectedPathPrefixes ?? [],
    exemptPatterns,
    denyExemptPatterns,
  );
  if (isTrue(input.filesTruncated) || files.length === 0) {
    reasons.push("files-unavailable-or-truncated");
  }
  for (const p of protectedFiles) reasons.push(`protected-path:${p}`);
  return { filePaths: collectFilePaths(files), protectedFiles, reasons };
}

export function classifyDependabotPolicy(input) {
  const login = String(input.pr?.authorLogin ?? "").toLowerCase();
  const idOk = input.pr?.authorId === undefined || input.pr?.authorId === DEPENDABOT_ID;
  if (login !== DEPENDABOT_LOGIN || !idOk) {
    return {
      isDependabot: false,
      tier: "not-dependabot",
      reasons: [],
      protectedFiles: [],
      updates: [],
    };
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
  const fileCheck = collectFileAndConfigReasons(
    input,
    repoConfig,
    exemptPatterns,
    denyExemptPatterns,
  );
  const updateReasons = checkDependabotUpdates(
    input,
    parsedPolicy,
    fileCheck.filePaths,
    repoConfig,
    updates,
  );

  const deduped = [
    ...new Set([
      ...fileCheck.reasons,
      ...policyReasons,
      ...(commitErr ? [commitErr] : []),
      ...updateReasons,
    ]),
  ];
  return {
    isDependabot: true,
    tier: deduped.length === 0 ? "auto" : "review",
    reasons: deduped,
    protectedFiles: fileCheck.protectedFiles,
    updates,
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
  if (loadedCfg.status === "missing") {
    return { repoConfig: undefined, automationConfigError: "automation-config-missing" };
  }
  if (loadedCfg.status === "error") {
    return { repoConfig: undefined, automationConfigError: loadedCfg.error };
  }
  if (!isObject(loadedCfg.value)) {
    return { repoConfig: undefined, automationConfigError: "automation-config-not-object" };
  }
  const dep = loadedCfg.value.dependabot;
  if (dep !== undefined && !isObject(dep)) {
    return { repoConfig: undefined, automationConfigError: "automation-config-dependabot-invalid" };
  }
  return { repoConfig: dep, automationConfigError: "" };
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
