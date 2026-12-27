import { extractPrNumberFromSubject, type RangeCommitEntry } from "./range-attribution.ts";
import { fixMarkerForCheck } from "./record-matcher.ts";
import type { DemotionSignal, RecordKind, RecordSignal } from "./run-gate.ts";

const MAX_LISTED_RANGE_COMMITS = 100;
const CANARY_LIFT_WORDING =
  "The record clears once the content whose deletion filed it is on main again, or once a pull request that references this record merges into main with that content in its tree (when nothing was deleted, with a canary run passing at its merge commit); a lane then closes it (babysit_merge_policy.py `_lift`).";
const HELD_WORDING =
  "This record does not stop merging: the merge queue still tests and merges pull requests.";
const OVERFLOW_LINE =
  "- More checks failed than were filed as fix issues: a run files at most 5, and none for a name outside A-Z a-z 0-9 space . _ : , / ( ) -";

export interface CanaryRemoverEntry {
  readonly sha: string;
  readonly prNumber: number | "unread" | null;
}

export interface RenderRevertRecordInput {
  readonly runSha: string;
  readonly repoUrl: string;
  readonly sighting: string;
  readonly revertedPrs: readonly number[];
  readonly freshCommits: readonly string[];
  readonly unreadByCommit?: Readonly<Record<string, readonly string[]>> | undefined;
  readonly revertBlock?: string | undefined;
}

export interface RenderedRevertRecord {
  readonly marker: string;
  readonly title: string;
  readonly body: string;
}

export interface RenderDemotionRecordInput {
  readonly signal: DemotionSignal;
  readonly lane: boolean;
  readonly runSha: string;
  readonly repoUrl: string;
  readonly sighting: string;
  readonly commitMessage: string;
  readonly base?: string | undefined;
  readonly range?: readonly RangeCommitEntry[] | undefined;
  readonly noRange?: string | undefined;
  readonly removers?: readonly CanaryRemoverEntry[] | undefined;
  readonly pushedCount?: number | undefined;
  readonly wholePush?: boolean | undefined;
  readonly canaryBlock?: string | undefined;
  readonly newlyNamed?: readonly string[] | undefined;
  readonly fixOver?: boolean | undefined;
}

export interface RenderedDemotionRecord {
  readonly kind: RecordKind;
  readonly kindLabel: "demotion issue" | "post-merge-failure issue";
  readonly recordKind: "demotion" | "failure";
  readonly marker: string;
  readonly title: string;
  readonly body: string;
}

export interface RenderFixIssueInput {
  readonly check: string;
  readonly sha: string;
  readonly signal: DemotionSignal;
  readonly onRecord: string;
  readonly merges: string;
  readonly runLink: string;
}

export interface RenderedFixIssue {
  readonly marker: string;
  readonly title: string;
  readonly body: string;
}

export function recordMarker(kind: RecordKind, sha: string, signal: RecordSignal): string {
  return `<!-- ${kind} sha=${sha} signal=${signal} -->`;
}

export function renderRevertRecord(input: RenderRevertRecordInput): RenderedRevertRecord {
  const marker = recordMarker("babysit-merge-demotion", input.runSha, "revert");
  const names = input.revertedPrs.map((prNumber) => `#${prNumber}`).join(", ");
  const title = `Re-land or confirm the revert${names ? ` of ${names}` : ""} at ${input.runSha.slice(0, 12)}`;

  let lines = "";
  for (const prNumber of input.revertedPrs) {
    lines += `- Reverted pull request: ${input.repoUrl}/pull/${prNumber}\n`;
  }
  const unreadByCommit = input.unreadByCommit ?? {};
  for (const commit of input.freshCommits) {
    for (const target of unreadByCommit[commit] ?? []) {
      lines += `- Reverted pull request could not be read: commit \`${target}\`\n`;
    }
  }
  for (const commit of input.freshCommits) {
    lines += `- Revert commit: \`${commit}\`\n`;
  }

  const blockSuffix = input.revertBlock ? `\n\n${input.revertBlock}` : "";
  const body = `${marker}

A push to main reverted a pull request the lanes App put in the merge queue, or one whose enqueuer or pull request could not be read. This record does not stop merging: the merge queue still tests and merges pull requests. The record clears once the reverted lines are back on main, or once a pull request that references this record merges into main, re-landing the reverted change or confirming the revert (babysit_merge_policy.py \`_lift\`); a lane then closes it. A person's direct close also clears it.

${lines}- Main at the push: \`${input.runSha}\`
- Canary run: ${input.sighting}

Find out why the pull request was reverted, then reference this record from the pull request that re-lands it or confirms the revert.${blockSuffix}`;

  return { marker, title, body };
}

function formatSingleRemover(
  remover: CanaryRemoverEntry,
  pulls: string,
): { readonly name: string; readonly link: string } {
  if (typeof remover.prNumber === "number" && remover.prNumber >= 1) {
    return {
      name: `#${remover.prNumber}`,
      link: `${pulls}/${remover.prNumber} (commit \`${remover.sha}\`)`,
    };
  }
  if (remover.prNumber === "unread") {
    return {
      name: remover.sha.slice(0, 12),
      link: `commit \`${remover.sha}\`, whose message could not be read`,
    };
  }
  return { name: remover.sha.slice(0, 12), link: `direct push \`${remover.sha}\`` };
}

function formatCanaryAttribution(
  input: RenderDemotionRecordInput,
  pulls: string,
  defaultPr: string,
  defaultTitle: string,
): { readonly pr: string; readonly title: string } {
  if (input.signal !== "canary") {
    return { pr: defaultPr, title: defaultTitle };
  }
  const removers = input.removers ?? [];
  if (removers.length > 0) {
    const formatted = removers.map((r) => formatSingleRemover(r, pulls));
    return {
      pr: formatted.map((f) => f.link).join(", "),
      title: `Post-merge ${input.signal} failure after ${formatted.map((f) => f.name).join(", ")}`,
    };
  }
  const pushedCount = input.pushedCount ?? 0;
  if (pushedCount > 1) {
    const pr = input.wholePush
      ? `unknown: no scan named which of the ${pushedCount} pushed commits removed the lines (the push's head: ${defaultPr})`
      : `unknown: the push's commits were not all read, so no scan named the one that removed the lines (the push's head: ${defaultPr})`;
    return { pr, title: `Post-merge ${input.signal} failure at ${input.runSha.slice(0, 12)}` };
  }
  return { pr: defaultPr, title: defaultTitle };
}

function formatRangeSection(
  input: RenderDemotionRecordInput,
  pulls: string,
  range: readonly RangeCommitEntry[],
): { readonly leadSuffix: string; readonly prLine: string; readonly title: string } {
  const base = input.base ?? "";
  let prLine = "- Commits in the range, oldest first:\n";
  let first = "";
  let last = "";
  let listed = 0;
  for (const commit of range) {
    const prNum = extractPrNumberFromSubject(commit.subject);
    const name = prNum === null ? commit.sha.slice(0, 12) : `#${prNum}`;
    const subjectShown = commit.subject.replaceAll("`", "").slice(0, 100);
    const link =
      prNum === null
        ? `direct push \`${subjectShown}\`, commit`
        : `${pulls}/${prNum}, merge commit`;
    if (!first) first = name;
    last = name;
    listed += 1;
    if (listed <= MAX_LISTED_RANGE_COMMITS) {
      prLine += `  - ${link} \`${commit.sha}\`, by ${commit.author}\n`;
    }
  }
  if (listed > MAX_LISTED_RANGE_COMMITS) {
    prLine += `  - and ${listed - MAX_LISTED_RANGE_COMMITS} more: ${input.repoUrl}/compare/${base}...${input.runSha}\n`;
  }
  return {
    leadSuffix: ` It is attributed to the range of ${range.length} commits since main's last green full run at \`${base}\`, not to one pull request.`,
    prLine,
    title: `Post-merge ${input.signal} failure after ${first}..${last}`,
  };
}

function formatRungWording(signal: DemotionSignal, lane: boolean, canaryBlock: string): string {
  if (!lane) {
    const notLane = "No merge in it was put in the merge queue by the lanes App";
    if (signal !== "canary") return `${notLane}; the fix issues fix main.`;
    const canaryHold = `${notLane}. A canary failure files no fix issue, so this record keeps Work status needs-triage`;
    return canaryBlock
      ? `${canaryHold} until it lifts. ${CANARY_LIFT_WORDING}`
      : `${canaryHold} for a person to fix main and close it.`;
  }
  if (signal !== "canary") {
    return `${HELD_WORDING} The record clears once a full run passes on main at a later commit, and a lane then closes it; the fix issues fix main. A new sighting of the same failure reopens it.`;
  }
  if (canaryBlock) {
    return `${HELD_WORDING} ${CANARY_LIFT_WORDING} A person's direct close also clears it; a new sighting of the same failure reopens it.`;
  }
  return `${HELD_WORDING} Only a person's direct close (not through a pull request's closing keyword) clears it, since the deleted content could not be recorded for a lane to check; a new sighting of the same failure reopens it.`;
}

function formatLeadAndPrLine(
  input: RenderDemotionRecordInput,
  pulls: string,
  pr: string,
  title: string,
): { readonly lead: string; readonly prLine: string; readonly title: string } {
  const baseLead = `The post-merge check found a \`${input.signal}\` failure on main.`;
  const range = input.range ?? [];
  if (range.length > 1) {
    const ranged = formatRangeSection(input, pulls, range);
    return { lead: `${baseLead}${ranged.leadSuffix}`, prLine: ranged.prLine, title: ranged.title };
  }
  if (input.signal !== "canary" && range.length === 0) {
    return { lead: `${baseLead} ${input.noRange ?? ""}`, prLine: `- Pull request: ${pr}\n`, title };
  }
  const singleAuthor = !input.lane && range.length === 1 ? range[0]?.author : undefined;
  const prLine = singleAuthor
    ? `- Pull request: ${pr}, by ${singleAuthor}\n`
    : `- Pull request: ${pr}\n`;
  return { lead: baseLead, prLine, title };
}

export function renderDemotionRecord(input: RenderDemotionRecordInput): RenderedDemotionRecord {
  const kind: RecordKind = input.lane ? "babysit-merge-demotion" : "post-merge-failure";
  const kindLabel = input.lane ? "demotion issue" : "post-merge-failure issue";
  const recordKind = input.lane ? "demotion" : "failure";
  const marker = recordMarker(kind, input.runSha, input.signal);

  const pulls = `${input.repoUrl}/pull`;
  const headPr = extractPrNumberFromSubject(input.commitMessage.split("\n")[0] ?? "");
  const defaultPr = headPr === null ? "unknown (the head commit names none)" : `${pulls}/${headPr}`;
  const defaultTitle =
    headPr === null
      ? `Post-merge ${input.signal} failure at ${input.runSha.slice(0, 12)}`
      : `Post-merge ${input.signal} failure after #${headPr}`;

  const canary = formatCanaryAttribution(input, pulls, defaultPr, defaultTitle);
  const { lead, prLine, title } = formatLeadAndPrLine(input, pulls, canary.pr, canary.title);
  const shaLabel = input.signal === "canary" ? "Merge commit" : "Main at the failing run";
  const canaryBlock = input.canaryBlock ?? "";
  const rung = formatRungWording(input.signal, input.lane, canaryBlock);

  const newlyNamed = (input.newlyNamed ?? []).join(", ");
  const newlySection = newlyNamed ? `\n- Newly failing: ${newlyNamed}` : "";
  const overflowSection = input.fixOver ? `\n${OVERFLOW_LINE}` : "";
  const canarySection = canaryBlock ? `\n\n${canaryBlock}` : "";

  const body = `${marker}

${lead} ${rung}

${prLine}- ${shaLabel}: \`${input.runSha}\`
- Failing run: ${input.sighting}${newlySection}${overflowSection}${canarySection}`;

  return { kind, kindLabel, recordKind, marker, title, body };
}

export function renderFixIssue(input: RenderFixIssueInput): RenderedFixIssue {
  const marker = fixMarkerForCheck(input.check);
  const title = `Fix ${input.check} on main, failing since ${input.sha.slice(0, 12)}`;
  const body = `${marker}

## Context

The check \`${input.check}\` started failing on main in a \`${input.signal}\` run of pr-require-checks.

- Main at the failing run: \`${input.sha}\`
- Run: ${input.runLink}
- Merge range: ${input.merges}

## Proposed work

Fix the check on main. Closing this issue changes nothing on ${input.onRecord}.

## Acceptance criteria

- [ ] The \`${input.check}\` check passes on main in pr-require-checks.

## References

- Run: ${input.runLink}
- Record: ${input.onRecord}`;

  return { marker, title, body };
}

export function renderCanaryLiftComment(canaryBlock: string): string {
  return `${canaryBlock}\nThe content the canary found deleted, which this record's lift checks on main (babysit_merge_policy.py \`_lift\`).`;
}

export function renderUndeliveredNote(lines: readonly string[]): string {
  return [
    "Fix work not handed to intake on this run. The hand-off failed; the next alert run retries it unless its line says otherwise:",
    ...lines.map((line) => `- ${line}`),
  ].join("\n");
}
