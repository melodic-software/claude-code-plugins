export interface ParsedMergeQueueRef {
  readonly rawRef: string;
  readonly baseBranch: string;
  readonly prNumber: number;
  readonly baseSha: string;
}

const QUEUE_REF_RE = /^(?:refs\/heads\/)?gh-readonly-queue\/(.+)\/pr-([1-9][0-9]*)-([0-9a-f]{40})$/u;
const INVALID_BASE_RE = /(?:^\/|\/$|\/\/|\.\.|\s)/u;

function hasControlChar(value: string): boolean {
  for (let index = 0; index < value.length; index += 1) {
    const code = value.charCodeAt(index);
    if (code <= 0x1f || code === 0x7f) {
      return true;
    }
  }
  return false;
}

export function parseMergeQueueBranch(ref: string): ParsedMergeQueueRef | null {
  if (typeof ref !== "string") {
    return null;
  }
  const trimmed = ref.trim();
  const match = QUEUE_REF_RE.exec(trimmed);
  if (!match) {
    return null;
  }
  const [, baseBranch, prNumberText, baseSha] = match;
  if (
    !baseBranch ||
    !prNumberText ||
    !baseSha ||
    INVALID_BASE_RE.test(baseBranch) ||
    hasControlChar(baseBranch)
  ) {
    return null;
  }
  const prNumber = Number(prNumberText);
  if (!Number.isSafeInteger(prNumber) || prNumber < 1) {
    return null;
  }
  return Object.freeze({
    rawRef: trimmed,
    baseBranch,
    prNumber,
    baseSha,
  });
}

export function isMergeQueueBranch(ref: string): boolean {
  return parseMergeQueueBranch(ref) !== null;
}
