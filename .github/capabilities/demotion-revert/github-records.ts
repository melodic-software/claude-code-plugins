import process from "node:process";

import { createIssue, type GhRunner, runGhCommand, setIssueFields } from "./issue-publisher.ts";
import {
  type ExistingRecord,
  matchFixIssue,
  parseIssueRecord,
  type RawCommentLike,
  type RawIssueLike,
} from "./record-matcher.ts";
import { renderFixIssue, renderUndeliveredNote } from "./record-renderer.ts";
import type { DemotionSignal } from "./run-gate.ts";

function parseJsonLines<T>(text: string): T[] {
  const items: T[] = [];
  for (const line of text.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    items.push(JSON.parse(trimmed) as T);
  }
  return items;
}

const FILER_RECORDS_JQ = [
  '.[] | select(.pull_request == null) | ((.body // "") | sub("^[\\t\\n\\f\\r ]+"; "") | split("\\n")[0] | sub("[\\t\\n\\f\\r ]+$"; "")) as $first |',
  'select(($first | startswith("<!-- babysit-merge-demotion ")) or ($first | startswith("<!-- post-merge-failure ")) or ($first | startswith("<!-- post-merge-fix "))) |',
  '{ number, state, state_reason, body: ([ $first, ((.body // "") | split("\\n")[] | select(startswith("- Failing run: ") or startswith("- Revert commit: ") or startswith("<!-- lift-content v1 "))) ] | join("\\n")) } | tojson',
].join(" ");

const ISSUE_COMMENTS_JQ =
  ".[] | { user: { login: (.user.login // null) }, body: (.body // null) } | tojson";

export function readFilerRecords(
  repo: string,
  filer: string,
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): { readonly ok: boolean; readonly records: readonly ExistingRecord[] } {
  const res = runGh(
    [
      "api",
      "--paginate",
      `repos/${repo}/issues?state=all&creator=${filer}&per_page=100`,
      "--jq",
      FILER_RECORDS_JQ,
    ],
    { env },
  );
  if (res.status !== 0) {
    return { ok: false, records: [] };
  }
  const rawIssues = parseJsonLines<RawIssueLike>(res.stdout);
  const records: ExistingRecord[] = [];
  for (const raw of rawIssues) {
    const parsed = parseIssueRecord(raw);
    if (parsed !== null) {
      records.push(parsed);
    }
  }
  return { ok: true, records };
}

export function readAgentIdentity(
  repo: string,
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): string {
  const res = runGh(
    [
      "api",
      "-H",
      "Accept: application/vnd.github.raw",
      `repos/${repo}/contents/.github/automation-lanes.json?ref=main`,
    ],
    { env },
  );
  if (res.status !== 0) return "";
  try {
    const doc = JSON.parse(res.stdout) as { agentIdentity?: unknown };
    return typeof doc.agentIdentity === "string" ? doc.agentIdentity : "";
  } catch {
    return "";
  }
}

export function readIssueComments(
  repo: string,
  issueNumber: number,
  env: NodeJS.ProcessEnv,
  runGh: GhRunner = runGhCommand,
): readonly RawCommentLike[] {
  const res = runGh(
    [
      "api",
      "--paginate",
      `repos/${repo}/issues/${issueNumber}/comments?per_page=100`,
      "--jq",
      ISSUE_COMMENTS_JQ,
    ],
    { env },
  );
  if (res.status !== 0) {
    throw new Error(`could not read comments of #${issueNumber} (exit ${res.status})`);
  }
  return parseJsonLines<RawCommentLike>(res.stdout);
}

export function sendToIntake(
  repo: string,
  issueNumber: string | number,
  env: NodeJS.ProcessEnv,
  write: (line: string) => void,
  runGh: GhRunner = runGhCommand,
): { readonly ok: boolean; readonly missed: string } {
  const lockRes = runGh(["api", "-X", "PUT", `repos/${repo}/issues/${issueNumber}/lock`], { env });
  if (lockRes.status !== 0) {
    write(`::error::could not lock #${issueNumber}: not sent to intake triage`);
    return {
      ok: false,
      missed: `#${issueNumber} could not be locked, so it was not sent to intake triage`,
    };
  }
  const dispatchRes = runGh(
    [
      "api",
      "-X",
      "POST",
      `repos/${repo}/actions/workflows/on-issue-triage.yml/dispatches`,
      "-f",
      "ref=main",
      "-f",
      `inputs[issue-number]=${issueNumber}`,
    ],
    { env },
  );
  if (dispatchRes.status !== 0) {
    write(`::error::could not dispatch intake triage for #${issueNumber}`);
    return { ok: false, missed: `#${issueNumber} was not sent to intake triage` };
  }
  return { ok: true, missed: "" };
}

export interface MarkUndeliveredOptions {
  readonly repo: string;
  readonly issueNumber: string | number;
  readonly payload: string;
  readonly env: NodeJS.ProcessEnv;
  readonly write: (line: string) => void;
  readonly runGh?: GhRunner | undefined;
}

export function markUndelivered(options: MarkUndeliveredOptions): boolean {
  const runner = options.runGh ?? runGhCommand;
  const res = runner(
    [
      "api",
      "-X",
      "POST",
      `repos/${options.repo}/issues/${options.issueNumber}/comments`,
      "-f",
      `body=<!-- post-merge-undelivered ${options.payload} -->`,
    ],
    { env: options.env },
  );
  if (res.status !== 0) {
    options.write(`::error::could not mark #${options.issueNumber} for the hand-off retry`);
    return false;
  }
  return true;
}

interface FixReconcileContext {
  readonly repo: string;
  readonly recordNumber: string;
  readonly runSha: string;
  readonly signal: DemotionSignal;
  readonly onRecord: string;
  readonly merges: string;
  readonly runLink: string;
  readonly ownRecords: ExistingRecord[];
  readonly env: NodeJS.ProcessEnv;
  readonly write: (line: string) => void;
}

interface FixOutcome {
  readonly missed: string;
  readonly missedIssue: string;
}

function reopenExistingFixIssue(
  ctx: FixReconcileContext,
  check: string,
  issueNumber: number,
  marker: string,
): FixOutcome {
  const note = `This check failed on main again at \`${ctx.runSha}\`. Merge range: ${ctx.merges}. Run: ${ctx.runLink}`;
  const cRes = runGhCommand(
    ["api", "-X", "POST", `repos/${ctx.repo}/issues/${issueNumber}/comments`, "-f", `body=${note}`],
    { env: ctx.env },
  );
  const pRes =
    cRes.status === 0
      ? runGhCommand(
          [
            "api",
            "-X",
            "PATCH",
            `repos/${ctx.repo}/issues/${issueNumber}`,
            "-f",
            "state=open",
            "-f",
            "state_reason=reopened",
          ],
          { env: ctx.env },
        )
      : { status: 1 };
  if (cRes.status === 0 && pRes.status === 0) {
    ctx.write(`reopened fix issue #${issueNumber} for ${check}`);
    ctx.ownRecords.push({
      number: issueNumber,
      state: "open",
      stateReason: "none",
      firstLine: marker,
      failingRun: "",
      revertCommits: [],
      hasLiftBlock: false,
    });
    return { missed: "", missedIssue: "" };
  }
  ctx.write(`::error::could not reopen fix issue #${issueNumber} for ${check}`);
  return { missed: `#${issueNumber} (\`${check}\`) could not be reopened`, missedIssue: "" };
}

function fileNewFixIssue(ctx: FixReconcileContext, check: string): FixOutcome {
  const rendered = renderFixIssue({
    check,
    sha: ctx.runSha,
    signal: ctx.signal,
    onRecord: ctx.onRecord,
    merges: ctx.merges,
    runLink: ctx.runLink,
  });
  const created = createIssue({
    repo: ctx.repo,
    type: "Bug",
    title: rendered.title,
    body: rendered.body,
    env: ctx.env,
  });
  if (!created.ok) {
    ctx.write(`::error::could not file the fix issue for ${check}`);
    return { missed: `no fix issue could be filed for \`${check}\``, missedIssue: "" };
  }
  if (created.returnedType !== "Bug") {
    process.stderr.write(`::warning::#${created.number} came back without Issue Type Bug\n`);
  }
  ctx.write(`filed fix issue #${created.number} for ${check}`);
  const fieldsOk = setIssueFields({
    repo: ctx.repo,
    issueNumber: created.number,
    fields: { workStatus: "needs-triage", priority: "critical" },
    env: ctx.env,
  });
  if (!fieldsOk) {
    ctx.write(`::warning::could not set the field values of #${created.number}`);
  }
  ctx.ownRecords.push({
    number: Number(created.number),
    state: "open",
    stateReason: "none",
    firstLine: rendered.marker,
    failingRun: "",
    revertCommits: [],
    hasLiftBlock: false,
  });
  const intake = sendToIntake(ctx.repo, created.number, ctx.env, ctx.write);
  return intake.ok
    ? { missed: "", missedIssue: "" }
    : { missed: intake.missed, missedIssue: created.number };
}

function recordMissedFix(ctx: FixReconcileContext, check: string, outcome: FixOutcome): string {
  let marked = false;
  if (outcome.missedIssue) {
    const first = markUndelivered({
      repo: ctx.repo,
      issueNumber: outcome.missedIssue,
      payload: `issue=${outcome.missedIssue}`,
      env: ctx.env,
      write: ctx.write,
    });
    const second = markUndelivered({
      repo: ctx.repo,
      issueNumber: ctx.recordNumber,
      payload: `issue=${outcome.missedIssue}`,
      env: ctx.env,
      write: ctx.write,
    });
    marked = first || second;
  } else {
    marked = markUndelivered({
      repo: ctx.repo,
      issueNumber: ctx.recordNumber,
      payload: `check=${check}`,
      env: ctx.env,
      write: ctx.write,
    });
  }
  return marked
    ? outcome.missed
    : `${outcome.missed}: no marker could be written, so no run retries it`;
}

export function reconcileFixIssues(
  options: FixReconcileContext & { readonly fixChecks: readonly string[] },
): boolean {
  const undelivered: string[] = [];

  for (const check of options.fixChecks) {
    const decision = matchFixIssue(options.ownRecords, check);
    let outcome: FixOutcome = { missed: "", missedIssue: "" };
    if (decision.action === "already-open" || decision.action === "muted") {
      options.write(decision.message);
    } else if (decision.action === "reopen") {
      outcome = reopenExistingFixIssue(options, check, decision.issueNumber, decision.marker);
    } else {
      outcome = fileNewFixIssue(options, check);
    }
    if (outcome.missed) {
      undelivered.push(recordMissedFix(options, check, outcome));
    }
  }

  if (undelivered.length === 0) {
    return true;
  }
  const note = renderUndeliveredNote(undelivered);
  const res = runGhCommand(
    [
      "api",
      "-X",
      "POST",
      `repos/${options.repo}/issues/${options.recordNumber}/comments`,
      "-f",
      `body=${note}`,
    ],
    { env: options.env },
  );
  if (res.status !== 0) {
    options.write(`::error::could not comment on record #${options.recordNumber}`);
  }
  return false;
}
