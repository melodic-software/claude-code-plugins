import { baseMergeCarry } from "./approval-carry.mjs";
import { baseParents, baseTip, makeLiftReaders } from "./approval-lifters.mjs";
import { COMMENT_EDITED_QUERY, unedited } from "./comment-edits.mjs";
import { capDiffs } from "./compare.mjs";
import { BRANCH } from "./github-syntax.mjs";
import { HTML_COMMENT, refsIssue } from "./issue-links.mjs";
import { unpackOptions } from "./named-options.mjs";
import { noticedHead } from "./review-lanes.mjs";

const DECISION_LINK =
  /https:\/\/github\.com\/([A-Za-z0-9-]+)\/([A-Za-z0-9._-]+)\/(?:issues|pull)\/([0-9]+)#issuecomment-([0-9]+)/g;
const DECISION_LINE = /^\*\*Decision recorded\.\*\*[ \t]+Cost:/;
const DECISION_QUOTE = /(?<![A-Za-z0-9_])verbatim:[ \t]*"[^"\n]*[^" \t\r\n][^"\n]*"/;
const DECISION_QUOTE_GAP = 'the owner\'s words quoted verbatim (`verbatim: "<his words>"`)';

export function decisionGaps(body) {
  const text = String(body ?? "").replaceAll(HTML_COMMENT, "");
  return DECISION_QUOTE.test(text) ? [] : [DECISION_QUOTE_GAP];
}
export const PULL_OPENED_QUERY = `query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) { createdAt baseRefName headRefName closingIssuesReferences(first: 2) { totalCount nodes { number repository { nameWithOwner } } } }
  }
}`;

export function namesPull(text, number) {
  return (
    Number.isSafeInteger(number) &&
    new RegExp(`(?:^|[^A-Za-z0-9_#&/.-])#${number}(?:[^0-9]|$)`).test(String(text ?? ""))
  );
}

async function carries({ github, actions, repo, comment, head, base, branch, number }) {
  try {
    if (typeof base !== "string" || !BRANCH.test(base)) {
      return false;
    }
    const tip = await baseTip(github, repo, base);
    const decided = await noticedHead(actions, repo, branch, tip, comment.created_at);
    if (decided === null) {
      return false;
    }
    if (decided === head) {
      return true;
    }
    const { compare, whole } = makeLiftReaders(github, repo);
    const then = await whole(`${tip}...${decided}`);
    const now = await whole(`${tip}...${head}`);
    const diffs = await capDiffs(
      github,
      repo,
      [`${tip}...${decided}`, `${tip}...${head}`],
      [then, now],
    );
    const changed = diffs
      ? (await github("GET", `/repos/${repo}/pulls/${number}`))?.changed_files
      : undefined;
    return baseMergeCarry(then, now, decided, {
      inBase: await baseParents(compare, tip, then, now),
      diffs,
      changed,
    });
  } catch {
    return false;
  }
}

function linkedIssueOf(pull, body, repo) {
  const closing = pull?.closingIssuesReferences;
  const refs = closing?.totalCount === 0 ? refsIssue(body) : null;
  if (refs !== null) return { issue: refs, refs, checked: false };
  const sole =
    closing?.totalCount === 1 &&
    closing.nodes?.length === 1 &&
    String(closing.nodes[0]?.repository?.nameWithOwner).toLowerCase() === repo.toLowerCase()
      ? closing.nodes[0].number
      : null;
  return { issue: sole, refs: null, checked: true };
}

export function extractDecisionLinks(body, repo) {
  return [
    ...String(body ?? "")
      .replaceAll(HTML_COMMENT, "")
      .matchAll(DECISION_LINK),
  ]
    .filter((link) => `${link[1]}/${link[2]}`.toLowerCase() === String(repo).toLowerCase())
    .map((link) => ({ link: link[0], target: Number(link[3]), commentId: link[4] }));
}

export function isDecisionCommentShape(comment, { target, number, opened }) {
  if (
    !String(comment?.issue_url ?? "").endsWith(`/issues/${target}`) ||
    comment.user?.type !== "User" ||
    comment.performed_via_github_app != null ||
    !DECISION_LINE.test(String(comment.body ?? "").trimStart())
  ) {
    return false;
  }
  return (
    target === number ||
    (Date.parse(comment.created_at) > opened && namesPull(comment.body, number))
  );
}

function isValidDecisionComment(comment, { target, number, opened, humans }) {
  return isDecisionCommentShape(comment, { target, number, opened }) && humans.has(comment.user.id);
}

async function readValidDecisionComment({
  github,
  repo,
  target,
  commentId,
  number,
  opened,
  humans,
}) {
  try {
    const comment = await github("GET", `/repos/${repo}/issues/comments/${commentId}`);
    if (!isValidDecisionComment(comment, { target, number, opened, humans })) return null;
    const node = (
      await github("POST", "/graphql", {
        query: COMMENT_EDITED_QUERY,
        variables: { id: String(comment.node_id) },
      })
    )?.data?.node;
    return unedited(node) ? comment : null;
  } catch {
    return null;
  }
}

export function pickNewestDecision(decisions) {
  const at = (d) => {
    const made = Date.parse(d.comment.created_at);
    return Number.isNaN(made) ? Number.NEGATIVE_INFINITY : made;
  };
  const newest = (own) =>
    decisions
      .filter((d) => d.own === own)
      .reduce((best, d) => (best === undefined || at(d) > at(best) ? d : best), undefined);
  return newest(true) ?? newest(false);
}

async function verifyRefsIssue(github, repo, refs) {
  try {
    const read = await github("GET", `/repos/${repo}/issues/${refs}`);
    return { ok: true, issue: read?.number === refs && read.pull_request == null ? refs : null };
  } catch {
    return { ok: false, issue: null };
  }
}

async function collectDecisions({ github, repo, links, number, pull, body, humans }) {
  const opened = Date.parse(pull?.createdAt);
  let { issue, refs, checked } = linkedIssueOf(pull, body, repo);
  const decisions = [];
  for (const { link, target, commentId } of links) {
    if (target !== number && target !== issue) continue;
    if (target !== number && !checked) {
      const verified = await verifyRefsIssue(github, repo, refs);
      if (!verified.ok) return null;
      issue = verified.issue;
      checked = true;
      if (issue === null) continue;
    }
    const comment = await readValidDecisionComment({
      github,
      repo,
      target,
      commentId,
      number,
      opened,
      humans,
    });
    if (comment) decisions.push({ link, comment, own: target === number });
  }
  return decisions;
}

export async function costDecision(github, repo, number, body, ...rest) {
  const {
    humans,
    head,
    actions = github,
    missing = null,
  } = unpackOptions(rest, ["humans", "head", "actions", "missing"]);
  const links = extractDecisionLinks(body, repo);
  if (!links.length) return null;
  const [owner, name] = repo.split("/");
  let pull;
  try {
    pull = (
      await github("POST", "/graphql", {
        query: PULL_OPENED_QUERY,
        variables: { owner, name, number },
      })
    )?.data?.repository?.pullRequest;
  } catch {
    return null;
  }
  const decisions = await collectDecisions({ github, repo, links, number, pull, body, humans });
  if (decisions === null) return null;
  const decision = pickNewestDecision(decisions);
  const gaps = decision ? decisionGaps(decision.comment.body) : [];
  missing?.push(...gaps);
  return decision &&
    !gaps.length &&
    (await carries({
      github,
      actions,
      repo,
      comment: decision.comment,
      head,
      base: pull?.baseRefName,
      branch: pull?.headRefName,
      number,
    }))
    ? decision.link
    : null;
}
