import { ACTIONS_BOT_LOGIN, BOT_LOGIN_PATTERN, type DemotionSignal } from "./run-gate.ts";

const AGAIN_PREFIX = "The post-merge check found this failure again: ";
const MAX_FIX_ISSUES = 5;

const REVERT_COMMIT_LINE_PATTERN = /^- Revert commit: `([0-9a-f]{40})`[\t\r ]*$/u;
const FIX_CHECK_CHARSET_PATTERN = /^[A-Za-z0-9][- A-Za-z0-9._:,/()]{0,99}$/u;
const MUTED_FIX_REASONS = new Set(["not_planned", "duplicate"]);

export interface RawIssueLike {
  readonly number?: number | null;
  readonly state?: string | null;
  readonly state_reason?: string | null;
  readonly body?: string | null;
  readonly pull_request?: unknown;
}

export interface RawCommentLike {
  readonly body?: string | null;
  readonly user?: { readonly login?: string | null } | null;
}

export interface ExistingRecord {
  readonly number: number;
  readonly state: string;
  readonly stateReason: string;
  readonly firstLine: string;
  readonly failingRun: string;
  readonly revertCommits: readonly string[];
  readonly hasLiftBlock: boolean;
}

export interface ExistingRecordAction {
  readonly postLiftComment: boolean;
  readonly action:
    | "no-op-unrelated-pass"
    | "no-op-already-recorded"
    | "comment"
    | "reopen-and-comment";
  readonly note?: string | undefined;
  readonly logMessage: string;
}

export interface FixCheckSelection {
  readonly newlyNamed: readonly string[];
  readonly fixChecks: readonly string[];
  readonly fixOver: boolean;
}

export type FixIssueMatchDecision =
  | { readonly action: "already-open"; readonly issueNumber: number; readonly message: string }
  | {
      readonly action: "muted";
      readonly issueNumber: number;
      readonly stateReason: string;
      readonly message: string;
    }
  | { readonly action: "reopen"; readonly issueNumber: number; readonly marker: string }
  | { readonly action: "file-new"; readonly marker: string };

export function buildFilerLogins(agentIdentity: string): {
  readonly filers: readonly string[];
  readonly laneFiler: string;
} {
  const filers = ["github-actions%5Bbot%5D"];
  if (BOT_LOGIN_PATTERN.test(agentIdentity)) {
    filers.push(`${agentIdentity.replace(/\[bot\]$/u, "")}%5Bbot%5D`);
    return { filers, laneFiler: agentIdentity };
  }
  return { filers, laneFiler: "" };
}

export function parseIssueRecord(issue: RawIssueLike): ExistingRecord | null {
  if (issue.pull_request != null) {
    return null;
  }
  const number = Number(issue.number);
  if (!Number.isSafeInteger(number) || number < 1) {
    return null;
  }
  const rawBody = issue.body ?? "";
  const trimmedStart = rawBody.replace(/^[\t\n\f\r ]+/u, "");
  const firstLine = (trimmedStart.split("\n")[0] ?? "").replace(/[\t\n\f\r ]+$/u, "");

  const lines = rawBody.split("\n");
  let failingRun = "";
  const revertCommits: string[] = [];
  let hasLiftBlock = false;

  for (const line of lines) {
    if (!failingRun && line.startsWith("- Failing run: ")) {
      failingRun = line.slice("- Failing run: ".length).replace(/[\t\n\f\r ]+$/u, "");
    }
    const revertMatch = REVERT_COMMIT_LINE_PATTERN.exec(line);
    if (revertMatch?.[1]) {
      revertCommits.push(revertMatch[1]);
    }
    if (line.startsWith("<!-- lift-content v1 ")) {
      hasLiftBlock = true;
    }
  }

  return {
    number,
    state: issue.state ?? "",
    stateReason: issue.state_reason ?? "none",
    firstLine,
    failingRun,
    revertCommits,
    hasLiftBlock,
  };
}

export function collectListedRevertCommits(records: readonly ExistingRecord[]): Set<string> {
  const listed = new Set<string>();
  for (const record of records) {
    if (
      record.firstLine.startsWith("<!-- babysit-merge-demotion ") &&
      record.firstLine.includes(" signal=revert ")
    ) {
      for (const commit of record.revertCommits) {
        listed.add(commit);
      }
    }
  }
  return listed;
}

export function findMatchingRecord(
  records: readonly ExistingRecord[],
  options: {
    readonly sha: string;
    readonly signal: DemotionSignal;
    readonly runUrl: string;
  },
): ExistingRecord | null {
  const marker = `<!-- babysit-merge-demotion sha=${options.sha} signal=${options.signal} -->`;
  const failureMarker = `<!-- post-merge-failure sha=${options.sha} signal=${options.signal} -->`;
  const attemptPrefix = `${options.runUrl}/attempts/`;

  for (const record of records) {
    if (
      record.firstLine === marker ||
      record.firstLine === failureMarker ||
      (record.firstLine.startsWith("<!-- babysit-merge-demotion ") &&
        record.failingRun.startsWith(attemptPrefix))
    ) {
      return record;
    }
  }
  return null;
}

export function recordHasLiftBlock(
  records: readonly ExistingRecord[],
  issueNumber: number,
): boolean {
  return records.some((record) => record.number === issueNumber && record.hasLiftBlock);
}

export function filterFilerComments(
  comments: readonly RawCommentLike[],
  laneFiler: string,
): readonly string[] {
  const allowed = new Set<string>([ACTIONS_BOT_LOGIN]);
  if (laneFiler) {
    allowed.add(laneFiler);
  }
  const bodies: string[] = [];
  for (const comment of comments) {
    const login = comment.user?.login ?? "";
    if (allowed.has(login)) {
      bodies.push(comment.body ?? "");
    }
  }
  return bodies;
}

export function decideExistingRecordAction(options: {
  readonly record: ExistingRecord;
  readonly passed: boolean;
  readonly runUrl: string;
  readonly attempt: number;
  readonly filerCommentBodies: readonly string[];
  readonly canaryBlock: string;
}): ExistingRecordAction {
  const sighting = `${options.runUrl}/attempts/${options.attempt}`;
  const combinedComments = options.filerCommentBodies.join("\n");
  const commentLines = combinedComments.split("\n");
  const hasLiftComment = commentLines.some((line) => line.startsWith("<!-- lift-content v1 "));
  const postLiftComment = Boolean(options.canaryBlock) && !hasLiftComment;

  let note: string;
  if (options.passed) {
    note = `re-run passed: ${sighting}`;
    const attemptPrefix = `${options.runUrl}/attempts/`;
    const failureInBody = options.record.failingRun.startsWith(attemptPrefix);
    const failureInComments = combinedComments.includes(`${AGAIN_PREFIX}${attemptPrefix}`);
    if (!failureInBody && !failureInComments) {
      return {
        postLiftComment,
        action: "no-op-unrelated-pass",
        logMessage: `#${options.record.number} records no failure of ${options.runUrl}: nothing to note`,
      };
    }
  } else {
    note = `${AGAIN_PREFIX}${sighting}`;
  }

  const alreadyCommented = commentLines.includes(note);
  if (alreadyCommented || (!options.passed && options.record.failingRun === sighting)) {
    return {
      postLiftComment,
      action: "no-op-already-recorded",
      logMessage: `#${options.record.number} already records ${sighting}`,
    };
  }

  if (!options.passed && options.record.state !== "open") {
    return {
      postLiftComment,
      action: "reopen-and-comment",
      note,
      logMessage: `commented on #${options.record.number}`,
    };
  }

  return {
    postLiftComment,
    action: "comment",
    note,
    logMessage: `commented on #${options.record.number}`,
  };
}

function isFixCheckNameValid(name: string): boolean {
  return (
    FIX_CHECK_CHARSET_PATTERN.test(name) &&
    !name.includes("babysit-merge-demotion") &&
    !name.includes("post-merge-failure")
  );
}

export function selectFixChecks(
  rawChecks: readonly string[],
  maxChecks = MAX_FIX_ISSUES,
): FixCheckSelection {
  const seen = new Set<string>();
  const newlyNamed: string[] = [];
  const fixChecks: string[] = [];
  let fixOver = false;

  for (const raw of rawChecks) {
    const colonIdx = raw.indexOf(": ");
    const check = colonIdx === -1 ? raw : raw.slice(0, colonIdx);
    if (seen.has(check)) {
      continue;
    }
    seen.add(check);
    if (isFixCheckNameValid(check)) {
      newlyNamed.push(check);
      if (fixChecks.length < maxChecks) {
        fixChecks.push(check);
        continue;
      }
    }
    fixOver = true;
  }

  return { newlyNamed, fixChecks, fixOver };
}

export function fixMarkerForCheck(check: string): string {
  return `<!-- post-merge-fix check=${check} -->`;
}

function legacyFixMarkerForCheck(check: string): string {
  const parenIdx = check.indexOf(" (");
  const job = parenIdx === -1 ? check : check.slice(0, parenIdx);
  const rest = parenIdx === -1 ? "" : check.slice(parenIdx);
  const slug = job.replaceAll(" ", "-").toLowerCase();
  return `<!-- post-merge-fix check=${slug}${rest} -->`;
}

function findFirstByMarker(
  records: readonly ExistingRecord[],
  marker: string,
): { readonly open: ExistingRecord | null; readonly any: ExistingRecord | null } {
  let open: ExistingRecord | null = null;
  let any: ExistingRecord | null = null;
  for (const record of records) {
    if (record.firstLine !== marker) continue;
    any ??= record;
    if (record.state === "open") {
      open ??= record;
    }
  }
  return { open, any };
}

export function matchFixIssue(
  ownRecords: readonly ExistingRecord[],
  check: string,
): FixIssueMatchDecision {
  const marker = fixMarkerForCheck(check);
  const current = findFirstByMarker(ownRecords, marker);
  const legacy = findFirstByMarker(ownRecords, legacyFixMarkerForCheck(check));
  const found = current.open ?? current.any ?? legacy.open ?? legacy.any;

  if (found === null) {
    return { action: "file-new", marker };
  }
  if (found.state === "open") {
    return {
      action: "already-open",
      issueNumber: found.number,
      message: `#${found.number} already tracks ${check}`,
    };
  }
  if (MUTED_FIX_REASONS.has(found.stateReason)) {
    return {
      action: "muted",
      issueNumber: found.number,
      stateReason: found.stateReason,
      message: `#${found.number}, closed as ${found.stateReason}, mutes ${check}`,
    };
  }
  return { action: "reopen", issueNumber: found.number, marker };
}
