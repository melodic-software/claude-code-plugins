import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

function findRepoRoot(startUrl: string): string {
  let dir = dirname(fileURLToPath(startUrl));
  while (true) {
    if (existsSync(join(dir, "lib", "yaml-subset.mjs")) || existsSync(join(dir, ".git"))) {
      return dir;
    }
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const { parse: parseYamlSubset } = (await import(
  pathToFileURL(join(findRepoRoot(import.meta.url), "lib", "yaml-subset.mjs")).href
)) as { readonly parse: (text: string) => unknown };

export type StaleBaseSyncMode = "merge" | "none";
export type ConflictActionMode = "escalate" | "resolve";
type ProtectedFileActionMode = "escalate" | "ignore";
type BlockerPriority = "critical" | "high" | "medium" | "low";

interface UnblockPolicy {
  readonly enabled: boolean;
  readonly staleBaseSync: StaleBaseSyncMode;
  readonly conflictAction: ConflictActionMode;
  readonly protectedFileAction: ProtectedFileActionMode;
  readonly escalationLabel: string;
  readonly nonActionableHoldJobs: readonly string[];
}

export interface BlockerIssuePolicy {
  readonly enabled: boolean;
  readonly type: string;
  readonly priority: BlockerPriority;
  readonly workStatus: string;
  readonly bypassLabel: string;
  readonly dispatchTriage: boolean;
  readonly lock: boolean;
  readonly autoCloseOnMerge: boolean;
}

interface ReleaseCircuitBreakerPolicy {
  readonly enabled: boolean;
  readonly maxRebuildsPerBase: number;
  readonly tripAfterEjections: number;
  readonly tripAfterSameCheckFailures: number;
  readonly tripOnPrCiFailureAtTip: boolean;
  readonly autoResumeOnMainAdvance: boolean;
  readonly blockerIssue: BlockerIssuePolicy;
}

interface WatchdogPolicy {
  readonly enabled: boolean;
  readonly releasePrMaxAgeHours: number;
  readonly unconsumedFragmentMaxAgeHours: number;
  readonly strandedPrGraceMinutes: number;
}

export interface MergeQueuePolicy {
  readonly actionableRemovalReasons: readonly string[];
  readonly ownedBranchPrefixes: readonly string[];
  readonly unblock: UnblockPolicy;
  readonly releaseCircuitBreaker: ReleaseCircuitBreakerPolicy;
  readonly watchdog: WatchdogPolicy;
}

interface PipelineIssueFieldIds {
  readonly workStatusFieldId?: number | undefined;
  readonly priorityFieldId?: number | undefined;
}

export interface PipelineMergeQueueConfig {
  readonly policy: MergeQueuePolicy;
  readonly issueFieldIds: PipelineIssueFieldIds;
  readonly selfMergingAppIds: readonly number[];
}

type PolicyParseResult =
  | { readonly ok: true; readonly policy: MergeQueuePolicy }
  | { readonly ok: false; readonly errors: readonly string[] };

class MergeQueueConfigError extends Error {
  readonly errors: readonly string[];

  constructor(errors: readonly string[]) {
    super(`Invalid merge-queue configuration: ${errors.join("; ")}`);
    this.name = "MergeQueueConfigError";
    this.errors = Object.freeze([...errors]);
  }
}

const STALE_BASE_SYNC_MODES: readonly StaleBaseSyncMode[] = Object.freeze(["merge", "none"]);
const CONFLICT_ACTION_MODES: readonly ConflictActionMode[] = Object.freeze(["escalate", "resolve"]);
const PROTECTED_FILE_ACTION_MODES: readonly ProtectedFileActionMode[] = Object.freeze([
  "escalate",
  "ignore",
]);
const BLOCKER_PRIORITIES: readonly BlockerPriority[] = Object.freeze([
  "critical",
  "high",
  "medium",
  "low",
]);
const KEBAB_NAME_RE = /^[a-z][a-z0-9]*(-[a-z0-9]+)*$/u;

const TOP_LEVEL_KEYS = new Set([
  "actionable-removal-reasons",
  "owned-branch-prefixes",
  "unblock",
  "release-circuit-breaker",
  "watchdog",
]);
const UNBLOCK_KEYS = new Set([
  "enabled",
  "stale-base-sync",
  "conflict-action",
  "protected-file-action",
  "escalation-label",
  "non-actionable-hold-jobs",
]);
const CIRCUIT_BREAKER_KEYS = new Set([
  "enabled",
  "max-rebuilds-per-base",
  "trip-after-ejections",
  "trip-after-same-check-failures",
  "trip-on-pr-ci-failure-at-tip",
  "auto-resume-on-main-advance",
  "blocker-issue",
]);
const BLOCKER_ISSUE_KEYS = new Set([
  "enabled",
  "type",
  "priority",
  "work-status",
  "bypass-label",
  "dispatch-triage",
  "lock",
  "auto-close-on-merge",
]);
const WATCHDOG_KEYS = new Set([
  "enabled",
  "release-pr-max-age-hours",
  "unconsumed-fragment-max-age-hours",
  "stranded-pr-grace-minutes",
]);

export const DEFAULT_MERGE_QUEUE_POLICY: MergeQueuePolicy = Object.freeze({
  actionableRemovalReasons: Object.freeze([
    "failed_checks",
    "merge_conflict",
    "branch_protection_failure",
  ]),
  ownedBranchPrefixes: Object.freeze(["release/", "chore/standards-sync"]),
  unblock: Object.freeze({
    enabled: true,
    staleBaseSync: "merge",
    conflictAction: "escalate",
    protectedFileAction: "escalate",
    escalationLabel: "needs-session",
    nonActionableHoldJobs: Object.freeze(["Select Tests"]),
  }),
  releaseCircuitBreaker: Object.freeze({
    enabled: true,
    maxRebuildsPerBase: 1,
    tripAfterEjections: 2,
    tripAfterSameCheckFailures: 2,
    tripOnPrCiFailureAtTip: true,
    autoResumeOnMainAdvance: true,
    blockerIssue: Object.freeze({
      enabled: true,
      type: "Bug",
      priority: "critical",
      workStatus: "needs-triage",
      bypassLabel: "",
      dispatchTriage: true,
      lock: true,
      autoCloseOnMerge: true,
    }),
  }),
  watchdog: Object.freeze({
    enabled: true,
    releasePrMaxAgeHours: 16,
    unconsumedFragmentMaxAgeHours: 28,
    strandedPrGraceMinutes: 45,
  }),
});

function isPlainRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function rejectUnknownKeys(
  record: Record<string, unknown>,
  allowed: ReadonlySet<string>,
  prefix: string,
  errors: string[],
): void {
  for (const key of Object.keys(record)) {
    if (!allowed.has(key)) {
      errors.push(`${prefix}.${key}: unknown configuration key`);
    }
  }
}

function readBoolean(
  record: Record<string, unknown>,
  key: string,
  fallback: boolean,
  path: string,
  errors: string[],
): boolean {
  const value = record[key];
  if (value === undefined) {
    return fallback;
  }
  if (typeof value !== "boolean") {
    errors.push(`${path}: expected boolean`);
    return fallback;
  }
  return value;
}

function readBoundedInt(
  record: Record<string, unknown>,
  key: string,
  spec: {
    readonly fallback: number;
    readonly min: number;
    readonly max: number;
    readonly path: string;
  },
  errors: string[],
): number {
  const value = record[key];
  if (value === undefined) {
    return spec.fallback;
  }
  if (
    typeof value !== "number" ||
    !Number.isInteger(value) ||
    value < spec.min ||
    value > spec.max
  ) {
    errors.push(`${spec.path}: expected integer in [${spec.min}, ${spec.max}]`);
    return spec.fallback;
  }
  return value;
}

function readEnum<T extends string>(
  record: Record<string, unknown>,
  key: string,
  spec: { readonly allowed: readonly T[]; readonly fallback: T; readonly path: string },
  errors: string[],
): T {
  const value = record[key];
  if (value === undefined) {
    return spec.fallback;
  }
  if (typeof value !== "string" || !spec.allowed.includes(value as T)) {
    errors.push(`${spec.path}: expected one of [${spec.allowed.join(", ")}]`);
    return spec.fallback;
  }
  return value as T;
}

function readStringArray(
  record: Record<string, unknown>,
  key: string,
  spec: {
    readonly fallback: readonly string[];
    readonly path: string;
    readonly lowercase?: boolean;
  },
  errors: string[],
): readonly string[] {
  const value = record[key];
  if (value === undefined) {
    return spec.fallback;
  }
  if (!Array.isArray(value)) {
    errors.push(`${spec.path}: expected array of non-empty strings`);
    return spec.fallback;
  }
  const seen = new Set<string>();
  const items: string[] = [];
  for (let index = 0; index < value.length; index += 1) {
    const entry = value[index];
    if (typeof entry !== "string" || entry.trim().length === 0) {
      errors.push(`${spec.path}[${index}]: expected non-empty string`);
      continue;
    }
    const normalized = spec.lowercase ? entry.trim().toLowerCase() : entry.trim();
    if (seen.has(normalized)) {
      errors.push(`${spec.path}[${index}]: duplicate item "${normalized}"`);
      continue;
    }
    seen.add(normalized);
    items.push(normalized);
  }
  return Object.freeze(items);
}

function readNonEmptyString(
  record: Record<string, unknown>,
  key: string,
  spec: { readonly fallback: string; readonly path: string; readonly pattern?: RegExp },
  errors: string[],
): string {
  const value = record[key];
  if (value === undefined) {
    return spec.fallback;
  }
  if (typeof value !== "string" || value.trim().length === 0) {
    errors.push(`${spec.path}: expected non-empty string`);
    return spec.fallback;
  }
  const trimmed = value.trim();
  if (spec.pattern && !spec.pattern.test(trimmed)) {
    errors.push(`${spec.path}: value "${trimmed}" does not match required pattern`);
    return spec.fallback;
  }
  return trimmed;
}

function readOptionalString(
  record: Record<string, unknown>,
  key: string,
  fallback: string,
  path: string,
  errors: string[],
): string {
  const value = record[key];
  if (value === undefined) {
    return fallback;
  }
  if (typeof value !== "string") {
    errors.push(`${path}: expected string`);
    return fallback;
  }
  return value.trim();
}

function parseUnblockSection(raw: unknown, errors: string[]): UnblockPolicy {
  const defaults = DEFAULT_MERGE_QUEUE_POLICY.unblock;
  if (raw === undefined) {
    return defaults;
  }
  if (!isPlainRecord(raw)) {
    errors.push("merge-queue.unblock: expected object");
    return defaults;
  }
  rejectUnknownKeys(raw, UNBLOCK_KEYS, "merge-queue.unblock", errors);
  return Object.freeze({
    enabled: readBoolean(raw, "enabled", defaults.enabled, "merge-queue.unblock.enabled", errors),
    staleBaseSync: readEnum(
      raw,
      "stale-base-sync",
      {
        allowed: STALE_BASE_SYNC_MODES,
        fallback: defaults.staleBaseSync,
        path: "merge-queue.unblock.stale-base-sync",
      },
      errors,
    ),
    conflictAction: readEnum(
      raw,
      "conflict-action",
      {
        allowed: CONFLICT_ACTION_MODES,
        fallback: defaults.conflictAction,
        path: "merge-queue.unblock.conflict-action",
      },
      errors,
    ),
    protectedFileAction: readEnum(
      raw,
      "protected-file-action",
      {
        allowed: PROTECTED_FILE_ACTION_MODES,
        fallback: defaults.protectedFileAction,
        path: "merge-queue.unblock.protected-file-action",
      },
      errors,
    ),
    escalationLabel: readOptionalString(
      raw,
      "escalation-label",
      defaults.escalationLabel,
      "merge-queue.unblock.escalation-label",
      errors,
    ),
    nonActionableHoldJobs: readStringArray(
      raw,
      "non-actionable-hold-jobs",
      {
        fallback: defaults.nonActionableHoldJobs,
        path: "merge-queue.unblock.non-actionable-hold-jobs",
      },
      errors,
    ),
  });
}

function parseBlockerIssueSection(raw: unknown, errors: string[]): BlockerIssuePolicy {
  const defaults = DEFAULT_MERGE_QUEUE_POLICY.releaseCircuitBreaker.blockerIssue;
  if (raw === undefined) {
    return defaults;
  }
  if (!isPlainRecord(raw)) {
    errors.push("merge-queue.release-circuit-breaker.blocker-issue: expected object");
    return defaults;
  }
  const prefix = "merge-queue.release-circuit-breaker.blocker-issue";
  rejectUnknownKeys(raw, BLOCKER_ISSUE_KEYS, prefix, errors);
  return Object.freeze({
    enabled: readBoolean(raw, "enabled", defaults.enabled, `${prefix}.enabled`, errors),
    type: readNonEmptyString(
      raw,
      "type",
      { fallback: defaults.type, path: `${prefix}.type` },
      errors,
    ),
    priority: readEnum(
      raw,
      "priority",
      { allowed: BLOCKER_PRIORITIES, fallback: defaults.priority, path: `${prefix}.priority` },
      errors,
    ),
    workStatus: readNonEmptyString(
      raw,
      "work-status",
      { fallback: defaults.workStatus, path: `${prefix}.work-status`, pattern: KEBAB_NAME_RE },
      errors,
    ),
    bypassLabel: readOptionalString(
      raw,
      "bypass-label",
      defaults.bypassLabel,
      `${prefix}.bypass-label`,
      errors,
    ),
    dispatchTriage: readBoolean(
      raw,
      "dispatch-triage",
      defaults.dispatchTriage,
      `${prefix}.dispatch-triage`,
      errors,
    ),
    lock: readBoolean(raw, "lock", defaults.lock, `${prefix}.lock`, errors),
    autoCloseOnMerge: readBoolean(
      raw,
      "auto-close-on-merge",
      defaults.autoCloseOnMerge,
      `${prefix}.auto-close-on-merge`,
      errors,
    ),
  });
}

function parseReleaseCircuitBreakerSection(
  raw: unknown,
  errors: string[],
): ReleaseCircuitBreakerPolicy {
  const defaults = DEFAULT_MERGE_QUEUE_POLICY.releaseCircuitBreaker;
  if (raw === undefined) {
    return defaults;
  }
  if (!isPlainRecord(raw)) {
    errors.push("merge-queue.release-circuit-breaker: expected object");
    return defaults;
  }
  const prefix = "merge-queue.release-circuit-breaker";
  rejectUnknownKeys(raw, CIRCUIT_BREAKER_KEYS, prefix, errors);
  return Object.freeze({
    enabled: readBoolean(raw, "enabled", defaults.enabled, `${prefix}.enabled`, errors),
    maxRebuildsPerBase: readBoundedInt(
      raw,
      "max-rebuilds-per-base",
      {
        fallback: defaults.maxRebuildsPerBase,
        min: 0,
        max: 20,
        path: `${prefix}.max-rebuilds-per-base`,
      },
      errors,
    ),
    tripAfterEjections: readBoundedInt(
      raw,
      "trip-after-ejections",
      {
        fallback: defaults.tripAfterEjections,
        min: 1,
        max: 20,
        path: `${prefix}.trip-after-ejections`,
      },
      errors,
    ),
    tripAfterSameCheckFailures: readBoundedInt(
      raw,
      "trip-after-same-check-failures",
      {
        fallback: defaults.tripAfterSameCheckFailures,
        min: 1,
        max: 20,
        path: `${prefix}.trip-after-same-check-failures`,
      },
      errors,
    ),
    tripOnPrCiFailureAtTip: readBoolean(
      raw,
      "trip-on-pr-ci-failure-at-tip",
      defaults.tripOnPrCiFailureAtTip,
      `${prefix}.trip-on-pr-ci-failure-at-tip`,
      errors,
    ),
    autoResumeOnMainAdvance: readBoolean(
      raw,
      "auto-resume-on-main-advance",
      defaults.autoResumeOnMainAdvance,
      `${prefix}.auto-resume-on-main-advance`,
      errors,
    ),
    blockerIssue: parseBlockerIssueSection(raw["blocker-issue"], errors),
  });
}

function parseWatchdogSection(raw: unknown, errors: string[]): WatchdogPolicy {
  const defaults = DEFAULT_MERGE_QUEUE_POLICY.watchdog;
  if (raw === undefined) {
    return defaults;
  }
  if (!isPlainRecord(raw)) {
    errors.push("merge-queue.watchdog: expected object");
    return defaults;
  }
  const prefix = "merge-queue.watchdog";
  rejectUnknownKeys(raw, WATCHDOG_KEYS, prefix, errors);
  return Object.freeze({
    enabled: readBoolean(raw, "enabled", defaults.enabled, `${prefix}.enabled`, errors),
    releasePrMaxAgeHours: readBoundedInt(
      raw,
      "release-pr-max-age-hours",
      {
        fallback: defaults.releasePrMaxAgeHours,
        min: 1,
        max: 168,
        path: `${prefix}.release-pr-max-age-hours`,
      },
      errors,
    ),
    unconsumedFragmentMaxAgeHours: readBoundedInt(
      raw,
      "unconsumed-fragment-max-age-hours",
      {
        fallback: defaults.unconsumedFragmentMaxAgeHours,
        min: 1,
        max: 168,
        path: `${prefix}.unconsumed-fragment-max-age-hours`,
      },
      errors,
    ),
    strandedPrGraceMinutes: readBoundedInt(
      raw,
      "stranded-pr-grace-minutes",
      {
        fallback: defaults.strandedPrGraceMinutes,
        min: 1,
        max: 1440,
        path: `${prefix}.stranded-pr-grace-minutes`,
      },
      errors,
    ),
  });
}

function parseMergeQueuePolicyResult(rawSection: unknown): PolicyParseResult {
  if (rawSection === undefined || rawSection === null) {
    return Object.freeze({ ok: true, policy: DEFAULT_MERGE_QUEUE_POLICY });
  }
  if (!isPlainRecord(rawSection)) {
    return Object.freeze({
      ok: false,
      errors: Object.freeze(["merge-queue: expected object"]),
    });
  }

  const errors: string[] = [];
  rejectUnknownKeys(rawSection, TOP_LEVEL_KEYS, "merge-queue", errors);

  const policy: MergeQueuePolicy = Object.freeze({
    actionableRemovalReasons: readStringArray(
      rawSection,
      "actionable-removal-reasons",
      {
        fallback: DEFAULT_MERGE_QUEUE_POLICY.actionableRemovalReasons,
        path: "merge-queue.actionable-removal-reasons",
        lowercase: true,
      },
      errors,
    ),
    ownedBranchPrefixes: readStringArray(
      rawSection,
      "owned-branch-prefixes",
      {
        fallback: DEFAULT_MERGE_QUEUE_POLICY.ownedBranchPrefixes,
        path: "merge-queue.owned-branch-prefixes",
      },
      errors,
    ),
    unblock: parseUnblockSection(rawSection.unblock, errors),
    releaseCircuitBreaker: parseReleaseCircuitBreakerSection(
      rawSection["release-circuit-breaker"],
      errors,
    ),
    watchdog: parseWatchdogSection(rawSection.watchdog, errors),
  });

  if (errors.length > 0) {
    return Object.freeze({ ok: false, errors: Object.freeze(errors) });
  }
  return Object.freeze({ ok: true, policy });
}

function parseMergeQueuePolicy(rawSection: unknown): MergeQueuePolicy {
  const result = parseMergeQueuePolicyResult(rawSection);
  if (!result.ok) {
    throw new MergeQueueConfigError(result.errors);
  }
  return result.policy;
}

function parsePipelineMergeQueuePolicy(rawPipelineDocument: unknown): MergeQueuePolicy {
  if (rawPipelineDocument === undefined || rawPipelineDocument === null) {
    return DEFAULT_MERGE_QUEUE_POLICY;
  }
  if (!isPlainRecord(rawPipelineDocument)) {
    throw new MergeQueueConfigError(["pr-pipeline document: expected object"]);
  }
  const section = rawPipelineDocument["merge-queue"];
  const policy = parseMergeQueuePolicy(section);

  const syncedBranch =
    isPlainRecord(rawPipelineDocument.merge) &&
    isPlainRecord(rawPipelineDocument.merge["synced-copy"]) &&
    typeof rawPipelineDocument.merge["synced-copy"].branch === "string"
      ? rawPipelineDocument.merge["synced-copy"].branch.trim()
      : "";

  const sectionHasOwned = isPlainRecord(section) && section["owned-branch-prefixes"] !== undefined;
  if (!sectionHasOwned && syncedBranch && !policy.ownedBranchPrefixes.includes(syncedBranch)) {
    return Object.freeze({
      ...policy,
      ownedBranchPrefixes: Object.freeze([...policy.ownedBranchPrefixes, syncedBranch]),
    });
  }
  return policy;
}

function parsePipelineIssueFieldIds(rawPipelineDocument: unknown): PipelineIssueFieldIds {
  if (!isPlainRecord(rawPipelineDocument) || !isPlainRecord(rawPipelineDocument.models)) {
    return Object.freeze({});
  }
  const models = rawPipelineDocument.models;
  const issueStatus = isPlainRecord(models["issue-status"]) ? models["issue-status"] : null;
  const issuePriority = isPlainRecord(models["issue-priority"]) ? models["issue-priority"] : null;
  const rawWorkStatus = issueStatus?.["field-id"];
  const rawPriority = issuePriority?.["field-id"];
  const workStatusFieldId =
    typeof rawWorkStatus === "number" && Number.isSafeInteger(rawWorkStatus) && rawWorkStatus >= 1
      ? rawWorkStatus
      : undefined;
  const priorityFieldId =
    typeof rawPriority === "number" && Number.isSafeInteger(rawPriority) && rawPriority >= 1
      ? rawPriority
      : undefined;
  return Object.freeze({ workStatusFieldId, priorityFieldId });
}

function parsePipelineSelfMergingAppIds(rawPipelineDocument: unknown): readonly number[] {
  if (!isPlainRecord(rawPipelineDocument) || !isPlainRecord(rawPipelineDocument.adoption)) {
    return Object.freeze([]);
  }
  const rawList = rawPipelineDocument.adoption["self-merging-apps"];
  if (!Array.isArray(rawList)) {
    return Object.freeze([]);
  }
  const ids = new Set<number>();
  for (const item of rawList) {
    if (typeof item === "number" && Number.isSafeInteger(item) && item >= 1) {
      ids.add(item);
    }
  }
  return Object.freeze([...ids]);
}

function loadPipelineMergeQueueConfigFromYaml(yamlText: string): PipelineMergeQueueConfig {
  let parsed: unknown;
  try {
    parsed = parseYamlSubset(yamlText);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    throw new MergeQueueConfigError([`YAML parse error: ${message}`]);
  }
  return Object.freeze({
    policy: parsePipelineMergeQueuePolicy(parsed),
    issueFieldIds: parsePipelineIssueFieldIds(parsed),
    selfMergingAppIds: parsePipelineSelfMergingAppIds(parsed),
  });
}

export function loadPipelineMergeQueueConfig(filePath: string): PipelineMergeQueueConfig {
  const text = readFileSync(filePath, "utf8");
  return loadPipelineMergeQueueConfigFromYaml(text);
}

const DEFAULT_PIPELINE_CONFIG: PipelineMergeQueueConfig = Object.freeze({
  policy: DEFAULT_MERGE_QUEUE_POLICY,
  issueFieldIds: Object.freeze({}),
  selfMergingAppIds: Object.freeze([]),
});

export function resolvePipelineMergeQueueConfig(
  configFile: string | undefined,
): PipelineMergeQueueConfig {
  const filePath = configFile?.trim();
  return filePath ? loadPipelineMergeQueueConfig(filePath) : DEFAULT_PIPELINE_CONFIG;
}

export function loadMergeQueuePolicyFile(filePath: string): MergeQueuePolicy {
  return loadPipelineMergeQueueConfig(filePath).policy;
}

export const FAILURE_CONCLUSIONS: ReadonlySet<string> = new Set([
  "failure",
  "timed_out",
  "action_required",
  "startup_failure",
]);

export function actionableReasonSet(policy: MergeQueuePolicy): ReadonlySet<string> {
  return new Set(policy.actionableRemovalReasons.map((reason) => reason.trim().toLowerCase()));
}

export function matchesOwnedBranchPrefix(
  branchName: string,
  ownedPrefixes: readonly string[],
): boolean {
  const trimmed = branchName.trim();
  if (!trimmed) {
    return false;
  }
  return ownedPrefixes.some((prefix) => {
    const normalized = prefix.trim();
    if (!normalized) {
      return false;
    }
    if (normalized.endsWith("/")) {
      return trimmed.startsWith(normalized);
    }
    return trimmed === normalized || trimmed.startsWith(`${normalized}/`);
  });
}
