const REVERT_SUBJECT_PATTERN = /^Revert ".*\(#([1-9][0-9]*)\)"(?: \(#[0-9]+\))?$/u;
const REVERTS_LINE_PATTERN = /^(?:[-*] )?Reverts (.*)$/u;
const REVERTS_TOKEN_PATTERN = /^([A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+)?#([1-9][0-9]*)(.*)$/u;
const REVERTS_TRAILING_WORD_PATTERN = /^[0-9A-Za-z_]/u;
const REVERTS_SEP_PATTERN = /^(?:, and |, | and )(.*)$/u;
const THIS_REVERTS_COMMIT_PATTERN = /^This reverts commit ([0-9a-f]{7,40})(?:[^0-9A-Za-z_]|$)/u;
const CULPRIT_MARKER_PATTERN = /^<!-- red-main-revert culprit=([0-9a-f]{40}) -->$/u;

export interface RevertCommitInput {
  readonly sha: string;
  readonly message: string;
  readonly resolvedTargetPrs?: Readonly<Record<string, number | "unread" | null>> | undefined;
}

export interface ParsedRevertReferences {
  readonly prNumbers: readonly number[];
  readonly targetShas: readonly string[];
}

export interface RevertCommitScan {
  readonly sha: string;
  readonly prNumbers: readonly number[];
  readonly unreadTargets: readonly string[];
}

export interface RevertDetectionResult {
  readonly freshCommits: readonly string[];
  readonly revertedPrs: readonly number[];
  readonly unreadByCommit: Readonly<Record<string, readonly string[]>>;
  readonly alreadyListedCommits: readonly string[];
  readonly unproven: boolean;
}

function parseRevertSubjectPr(subject: string): number | null {
  const clean = subject.replace(/\r$/u, "");
  const match = REVERT_SUBJECT_PATTERN.exec(clean);
  if (!match?.[1]) return null;
  return Number(match[1]);
}

function parseRevertsPrList(initialRest: string, targetLower: string): number[] {
  const found: number[] = [];
  let rest = initialRest;
  while (rest) {
    const tokenMatch = REVERTS_TOKEN_PATTERN.exec(rest);
    if (!tokenMatch) break;
    const repo = tokenMatch[1] ?? "";
    const prNumber = Number(tokenMatch[2]);
    rest = tokenMatch[3] ?? "";
    if (REVERTS_TRAILING_WORD_PATTERN.test(rest)) break;
    if (!repo || repo.toLowerCase() === targetLower) {
      found.push(prNumber);
    }
    const sepMatch = REVERTS_SEP_PATTERN.exec(rest);
    if (!sepMatch) break;
    rest = sepMatch[1] ?? "";
  }
  return found;
}

export function parseRevertReferences(message: string, targetRepo: string): ParsedRevertReferences {
  const prNumbers: number[] = [];
  const targetShas: string[] = [];
  const lines = message.split("\n");
  const subjectPr = parseRevertSubjectPr(lines[0] ?? "");
  if (subjectPr !== null) {
    prNumbers.push(subjectPr);
  }

  const targetLower = targetRepo.toLowerCase();
  for (const rawLine of lines) {
    const line = rawLine.replace(/\r$/u, "");
    const revertsMatch = REVERTS_LINE_PATTERN.exec(line);
    if (revertsMatch) {
      prNumbers.push(...parseRevertsPrList(revertsMatch[1] ?? "", targetLower));
      continue;
    }
    const commitMatch = THIS_REVERTS_COMMIT_PATTERN.exec(line) ?? CULPRIT_MARKER_PATTERN.exec(line);
    if (commitMatch?.[1]) {
      targetShas.push(commitMatch[1]);
    }
  }

  return { prNumbers, targetShas };
}

export function scanCommitForReverts(
  commit: RevertCommitInput,
  targetRepo: string,
): RevertCommitScan {
  const parsed = parseRevertReferences(commit.message, targetRepo);
  const prNumbers = [...parsed.prNumbers];
  const unreadTargets: string[] = [];
  const resolved = commit.resolvedTargetPrs ?? {};

  for (const targetSha of parsed.targetShas) {
    const lookup = resolved[targetSha];
    if (lookup === "unread") {
      unreadTargets.push(targetSha);
    } else if (typeof lookup === "number" && Number.isSafeInteger(lookup) && lookup >= 1) {
      prNumbers.push(lookup);
    }
  }

  return {
    sha: commit.sha,
    prNumbers,
    unreadTargets,
  };
}

export function selectFreshReverts(
  scans: readonly RevertCommitScan[],
  alreadyListed: ReadonlySet<string>,
): RevertDetectionResult {
  const freshCommits: string[] = [];
  const alreadyListedCommits: string[] = [];
  const revertedSet = new Set<number>();
  const unreadByCommit: Record<string, readonly string[]> = {};
  let unproven = false;

  for (const scan of scans) {
    if (scan.prNumbers.length === 0 && scan.unreadTargets.length === 0) {
      continue;
    }
    if (alreadyListed.has(scan.sha)) {
      alreadyListedCommits.push(scan.sha);
      continue;
    }
    freshCommits.push(scan.sha);
    for (const prNumber of scan.prNumbers) {
      revertedSet.add(prNumber);
    }
    if (scan.unreadTargets.length > 0) {
      unreadByCommit[scan.sha] = [...scan.unreadTargets];
      unproven = true;
    }
  }

  return {
    freshCommits,
    revertedPrs: [...revertedSet],
    unreadByCommit,
    alreadyListedCommits,
    unproven,
  };
}
