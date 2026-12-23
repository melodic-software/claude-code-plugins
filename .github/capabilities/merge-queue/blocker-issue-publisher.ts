import { paginate } from "../../scripts/lib/github-client.mjs";
import type { BlockerIssuePolicy } from "./config.ts";
import type { GitHubAdapterConfig, GitHubClient } from "./github-queue-reader.ts";
import { resolveGitHubClient, splitRepository } from "./github-queue-reader.ts";

const DEFAULT_WORK_STATUS_FIELD_ID = 48484079; // magic-id: allow GitHub org issue field ID for Work status (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const DEFAULT_PRIORITY_FIELD_ID = 49622037; // magic-id: allow GitHub org issue field ID for Priority (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

export const DEFAULT_CREATOR_LOGIN = "github-actions[bot]";
const DEFAULT_TRIAGE_WORKFLOW = "on-issue-triage.yml";
const DEFAULT_BRANCH = "main";
const ISSUE_FIELDS_API_VERSION = "2026-03-10";
const MUTED_STATE_REASONS = new Set(["not_planned", "duplicate"]);

export interface BlockerIssuePublisherConfig extends GitHubAdapterConfig {
  readonly creatorLogin?: string | undefined;
  readonly triageWorkflow?: string | undefined;
  readonly defaultBranch?: string | undefined;
  readonly workStatusFieldId?: number | undefined;
  readonly priorityFieldId?: number | undefined;
}

interface PublishBlockerRequest {
  readonly dedupeKey: string;
  readonly title: string;
  readonly body: string;
  readonly fingerprint?: string | undefined;
  readonly updateComment?: string | undefined;
  readonly extraLabels?: readonly string[] | undefined;
  readonly reopenClosed?: boolean | undefined;
  readonly reopenMuted?: boolean | undefined;
  readonly syncBody?: boolean | undefined;
}

export type PublishBlockerResult =
  | { readonly action: "disabled" }
  | {
      readonly action: "existing-open";
      readonly issueNumber: number;
      readonly commented: boolean;
      readonly warnings: readonly string[];
    }
  | {
      readonly action: "muted";
      readonly issueNumber: number;
      readonly stateReason: string;
    }
  | {
      readonly action: "created" | "reopened";
      readonly issueNumber: number;
      readonly locked: boolean;
      readonly triageDispatched: boolean;
      readonly warnings: readonly string[];
    };

interface CloseBlockerRequest {
  readonly dedupeKey: string;
  readonly resolutionComment: string;
}

export interface CloseBlockerResult {
  readonly action: "disabled" | "none-open" | "closed" | "failed";
  readonly closedIssues: readonly number[];
  readonly warnings: readonly string[];
}

export interface BlockerIssuePort {
  publishBlocker(
    request: PublishBlockerRequest,
    policy: BlockerIssuePolicy,
  ): Promise<PublishBlockerResult>;
  closeResolvedBlocker(
    request: CloseBlockerRequest,
    policy: BlockerIssuePolicy,
  ): Promise<CloseBlockerResult>;
}

export interface RawIssueRecord {
  readonly number?: number;
  readonly state?: string;
  readonly state_reason?: string | null;
  readonly body?: string | null;
  readonly pull_request?: unknown;
  readonly user?: { readonly login?: string } | null;
  readonly labels?: readonly ({ readonly name?: string } | string)[];
  readonly type?: { readonly name?: string } | null;
}

interface RawCommentRecord {
  readonly id?: number;
  readonly body?: string | null;
  readonly user?: { readonly login?: string } | null;
}

interface PublisherRuntime {
  readonly owner: string;
  readonly repo: string;
  readonly github: GitHubClient;
  readonly creatorLogin: string;
  readonly triageWorkflow: string;
  readonly defaultBranch: string;
  readonly workStatusFieldId: number;
  readonly priorityFieldId: number;
}

function sanitizeMarkerValue(raw: string): string {
  const sanitized = raw
    .trim()
    .replace(/[^A-Za-z0-9._:/-]+/gu, "-")
    .replace(/-{2,}/gu, "-")
    .replace(/^-+|-+$/gu, "");
  if (!sanitized || !/[A-Za-z0-9]/u.test(sanitized)) {
    throw new Error("Blocker marker value must contain at least one identifier character");
  }
  return sanitized;
}

export function blockerDedupeMarker(dedupeKey: string): string {
  return `<!-- merge-queue-blocker key=${sanitizeMarkerValue(dedupeKey)} -->`;
}

function blockerFingerprintMarker(fingerprint: string): string {
  return `<!-- merge-queue-blocker-fingerprint ${sanitizeMarkerValue(fingerprint)} -->`;
}

function firstTrimmedLine(text: string | null | undefined): string {
  return String(text ?? "").trimStart().split(/\r?\n/u)[0]?.trim() ?? "";
}

function buildMarkedBody(
  marker: string,
  body: string,
  fingerprint?: string | undefined,
): string {
  const cleanBody = body.trim();
  const fpLine = fingerprint ? `\n${blockerFingerprintMarker(fingerprint)}` : "";
  return `${marker}${fpLine}\n\n${cleanBody}\n`;
}

export function selectMarkedIssues(
  issues: readonly RawIssueRecord[],
  creatorLogin: string,
  marker: string,
): readonly RawIssueRecord[] {
  const expectedCreator = creatorLogin.toLowerCase();
  return issues
    .filter(
      (issue) =>
        issue.pull_request == null &&
        typeof issue.number === "number" &&
        Number.isSafeInteger(issue.number) &&
        issue.number >= 1 &&
        String(issue.user?.login ?? "").toLowerCase() === expectedCreator &&
        firstTrimmedLine(issue.body) === marker,
    )
    .sort((left, right) => Number(right.number ?? 0) - Number(left.number ?? 0));
}

async function listMatchingIssues(
  rt: PublisherRuntime,
  marker: string,
  state: "open" | "all",
): Promise<readonly RawIssueRecord[]> {
  const encodedCreator = encodeURIComponent(rt.creatorLogin);
  const issues = (await paginate(
    rt.github,
    `/repos/${rt.owner}/${rt.repo}/issues?state=${state}&creator=${encodedCreator}`,
    20,
  )) as readonly RawIssueRecord[];
  return selectMarkedIssues(issues, rt.creatorLogin, marker);
}

async function applyIssueFields(
  rt: PublisherRuntime,
  issueNumber: number,
  policy: BlockerIssuePolicy,
  warnings: string[],
): Promise<void> {
  try {
    await rt.github(
      "POST",
      `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}/issue-field-values`,
      {
        issue_field_values: [
          { field_id: rt.workStatusFieldId, value: policy.workStatus },
          { field_id: rt.priorityFieldId, value: policy.priority },
        ],
      },
      { "X-GitHub-Api-Version": ISSUE_FIELDS_API_VERSION },
    );
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    warnings.push(`could not set org issue fields on #${issueNumber}: ${message}`);
  }
}

async function lockAndDispatchTriage(
  rt: PublisherRuntime,
  issueNumber: number,
  policy: BlockerIssuePolicy,
  warnings: string[],
): Promise<{ readonly locked: boolean; readonly triageDispatched: boolean }> {
  let locked = false;
  if (policy.lock) {
    try {
      await rt.github("PUT", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}/lock`);
      locked = true;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      warnings.push(
        `could not lock #${issueNumber}; intake triage dispatch skipped (${message})`,
      );
      return { locked: false, triageDispatched: false };
    }
  }

  let triageDispatched = false;
  if (policy.dispatchTriage) {
    try {
      await rt.github(
        "POST",
        `/repos/${rt.owner}/${rt.repo}/actions/workflows/${encodeURIComponent(rt.triageWorkflow)}/dispatches`,
        {
          ref: rt.defaultBranch,
          inputs: { "issue-number": String(issueNumber) },
        },
      );
      triageDispatched = true;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      warnings.push(`could not dispatch ${rt.triageWorkflow} for #${issueNumber}: ${message}`);
    }
  }
  return { locked, triageDispatched };
}

async function hasRecordedFingerprint(
  rt: PublisherRuntime,
  issue: RawIssueRecord,
  fpMarker: string,
): Promise<boolean> {
  if (String(issue.body ?? "").includes(fpMarker)) {
    return true;
  }
  const comments = (await paginate(
    rt.github,
    `/repos/${rt.owner}/${rt.repo}/issues/${issue.number}/comments`,
    10,
  )) as readonly RawCommentRecord[];
  const expectedCreator = rt.creatorLogin.toLowerCase();
  return comments.some(
    (comment) =>
      String(comment.user?.login ?? "").toLowerCase() === expectedCreator &&
      String(comment.body ?? "").includes(fpMarker),
  );
}

function collectLabels(policy: BlockerIssuePolicy, extraLabels?: readonly string[]): string[] {
  const labels = new Set<string>();
  if (policy.bypassLabel.trim()) {
    labels.add(policy.bypassLabel.trim());
  }
  for (const label of extraLabels ?? []) {
    const trimmed = label.trim();
    if (trimmed) {
      labels.add(trimmed);
    }
  }
  return [...labels];
}

async function handleExistingOpenIssue(
  rt: PublisherRuntime,
  marker: string,
  openIssue: RawIssueRecord,
  request: PublishBlockerRequest,
): Promise<PublishBlockerResult> {
  const issueNumber = Number(openIssue.number);
  const warnings: string[] = [];
  let commented = false;
  const note = request.updateComment?.trim();
  const shouldInspectFingerprint = Boolean(request.syncBody) || Boolean(note);
  const fpMarker = request.fingerprint ? blockerFingerprintMarker(request.fingerprint) : "";
  const alreadySeen =
    shouldInspectFingerprint && fpMarker ? await hasRecordedFingerprint(rt, openIssue, fpMarker) : false;

  if (request.syncBody && !alreadySeen) {
    const nextBody = buildMarkedBody(marker, request.body, request.fingerprint);
    if (String(openIssue.body ?? "").trim() !== nextBody.trim()) {
      await rt.github("PATCH", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}`, {
        title: request.title,
        body: nextBody,
      });
    }
  }

  if (note && !alreadySeen) {
    const commentBody = fpMarker ? `${fpMarker}\n\n${note}` : note;
    await rt.github("POST", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}/comments`, {
      body: commentBody,
    });
    commented = true;
  }
  return Object.freeze({
    action: "existing-open",
    issueNumber,
    commented,
    warnings: Object.freeze(warnings),
  });
}

async function handleReopenClosedIssue(
  rt: PublisherRuntime,
  marker: string,
  closedIssue: RawIssueRecord,
  request: PublishBlockerRequest,
  policy: BlockerIssuePolicy,
): Promise<PublishBlockerResult> {
  const issueNumber = Number(closedIssue.number);
  const warnings: string[] = [];
  const fpMarker = request.fingerprint ? blockerFingerprintMarker(request.fingerprint) : "";
  const note = (request.updateComment ?? request.body).trim();
  const commentBody = fpMarker ? `${fpMarker}\n\n${note}` : note;

  await rt.github("POST", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}/comments`, {
    body: commentBody,
  });
  const reopenPatch: Record<string, unknown> = {
    state: "open",
    state_reason: "reopened",
  };
  if (request.syncBody) {
    reopenPatch.title = request.title;
    reopenPatch.body = buildMarkedBody(marker, request.body, request.fingerprint);
  }
  await rt.github("PATCH", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}`, reopenPatch);

  const labels = collectLabels(policy, request.extraLabels);
  if (labels.length > 0) {
    try {
      await rt.github("POST", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}/labels`, {
        labels,
      });
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      warnings.push(`could not add labels to reopened #${issueNumber}: ${message}`);
    }
  }

  await applyIssueFields(rt, issueNumber, policy, warnings);
  const { locked, triageDispatched } = await lockAndDispatchTriage(
    rt,
    issueNumber,
    policy,
    warnings,
  );
  return Object.freeze({
    action: "reopened",
    issueNumber,
    locked,
    triageDispatched,
    warnings: Object.freeze(warnings),
  });
}

async function createNewBlockerIssue(
  rt: PublisherRuntime,
  marker: string,
  request: PublishBlockerRequest,
  policy: BlockerIssuePolicy,
): Promise<PublishBlockerResult> {
  const warnings: string[] = [];
  const labels = collectLabels(policy, request.extraLabels);
  const payload: Record<string, unknown> = {
    title: request.title,
    body: buildMarkedBody(marker, request.body, request.fingerprint),
    type: policy.type,
    ...(labels.length > 0 ? { labels } : {}),
  };
  const created = (await rt.github(
    "POST",
    `/repos/${rt.owner}/${rt.repo}/issues`,
    payload,
  )) as RawIssueRecord | null | undefined;
  const issueNumber = Number(created?.number ?? 0);
  if (!created || !Number.isSafeInteger(issueNumber) || issueNumber < 1) {
    throw new Error("GitHub did not return a valid issue number when filing blocker issue");
  }
  const returnedType = created.type?.name ?? "";
  if (returnedType !== policy.type) {
    warnings.push(
      returnedType
        ? `#${issueNumber} came back with Issue Type "${returnedType}" instead of "${policy.type}"`
        : `#${issueNumber} came back without Issue Type "${policy.type}"`,
    );
  }
  await applyIssueFields(rt, issueNumber, policy, warnings);
  const { locked, triageDispatched } = await lockAndDispatchTriage(
    rt,
    issueNumber,
    policy,
    warnings,
  );
  return Object.freeze({
    action: "created",
    issueNumber,
    locked,
    triageDispatched,
    warnings: Object.freeze(warnings),
  });
}

async function closeSingleBlockerIssue(
  rt: PublisherRuntime,
  issueNumber: number,
  commentText: string,
): Promise<string | null> {
  try {
    if (commentText) {
      await rt.github("POST", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}/comments`, {
        body: commentText,
      });
    }
    await rt.github("PATCH", `/repos/${rt.owner}/${rt.repo}/issues/${issueNumber}`, {
      state: "closed",
      state_reason: "completed",
    });
    return null;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    return `could not close resolved blocker #${issueNumber}: ${message}`;
  }
}

export function createBlockerIssuePublisher(
  config: BlockerIssuePublisherConfig,
): BlockerIssuePort {
  const [owner, repo] = splitRepository(config.repository);
  const rt: PublisherRuntime = {
    owner,
    repo,
    github: resolveGitHubClient(config),
    creatorLogin: config.creatorLogin ?? DEFAULT_CREATOR_LOGIN,
    triageWorkflow: config.triageWorkflow ?? DEFAULT_TRIAGE_WORKFLOW,
    defaultBranch: config.defaultBranch ?? DEFAULT_BRANCH,
    workStatusFieldId: config.workStatusFieldId ?? DEFAULT_WORK_STATUS_FIELD_ID,
    priorityFieldId: config.priorityFieldId ?? DEFAULT_PRIORITY_FIELD_ID,
  };

  return Object.freeze({
    async publishBlocker(
      request: PublishBlockerRequest,
      policy: BlockerIssuePolicy,
    ): Promise<PublishBlockerResult> {
      if (!policy.enabled) {
        return Object.freeze({ action: "disabled" });
      }
      const marker = blockerDedupeMarker(request.dedupeKey);
      const matches = await listMatchingIssues(rt, marker, "all");
      const openMatch = matches.find((issue) => issue.state === "open");
      if (openMatch) {
        return handleExistingOpenIssue(rt, marker, openMatch, request);
      }

      const closedMatch = matches[0];
      if (closedMatch) {
        const stateReason = String(closedMatch.state_reason ?? "completed");
        if (MUTED_STATE_REASONS.has(stateReason) && !request.reopenMuted) {
          return Object.freeze({
            action: "muted",
            issueNumber: Number(closedMatch.number),
            stateReason,
          });
        }
        if (request.reopenClosed ?? true) {
          return handleReopenClosedIssue(rt, marker, closedMatch, request, policy);
        }
      }

      return createNewBlockerIssue(rt, marker, request, policy);
    },

    async closeResolvedBlocker(
      request: CloseBlockerRequest,
      policy: BlockerIssuePolicy,
    ): Promise<CloseBlockerResult> {
      if (!policy.autoCloseOnMerge) {
        return Object.freeze({
          action: "disabled",
          closedIssues: Object.freeze([]),
          warnings: Object.freeze([]),
        });
      }
      const marker = blockerDedupeMarker(request.dedupeKey);
      const openMatches = await listMatchingIssues(rt, marker, "open");
      if (openMatches.length === 0) {
        return Object.freeze({
          action: "none-open",
          closedIssues: Object.freeze([]),
          warnings: Object.freeze([]),
        });
      }
      const closedIssues: number[] = [];
      const warnings: string[] = [];
      const commentText = request.resolutionComment.trim();
      for (const issue of openMatches) {
        const issueNumber = Number(issue.number);
        const warning = await closeSingleBlockerIssue(rt, issueNumber, commentText);
        if (warning === null) {
          closedIssues.push(issueNumber);
        } else {
          warnings.push(warning);
        }
      }
      return Object.freeze({
        action: closedIssues.length > 0 ? "closed" : "failed",
        closedIssues: Object.freeze(closedIssues),
        warnings: Object.freeze(warnings),
      });
    },
  });
}
