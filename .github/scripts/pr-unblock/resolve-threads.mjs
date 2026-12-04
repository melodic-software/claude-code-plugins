#!/usr/bin/env node
import { writeFileSync } from "node:fs";

import { runAsScript } from "../lib/run-main.mjs";
import {
  createGitHubApi,
  isLaneComment,
  isReviewerComment,
  isVerifierRoot,
  laneOf,
  laneReader,
  MARKER_AUTHOR_ID,
  need,
  ownerPull,
  positive,
  reviewerIdFrom,
  reviewerIdsFrom,
  securitySignals,
  securityState,
  trustedHumansFrom,
  withLaneBinding,
} from "./address-feedback.mjs";
import { adjudicable, isCritical } from "./adjudicate-feedback.mjs";
import { isResolvingAnswer } from "./publish-feedback.mjs";

const THREAD_COMMENT_CAP = 100;
export const RESOLVES = Object.freeze(["answered", "outdated", "cleared"]);

export const LANE_CLEARED_DEFAULT = Object.freeze({
  resolve: true,
  "never-clear": Object.freeze(["token", "secret", "credential", "password", "private key", "signing key", "api key", "ssh key", "account", "billing", "cost", "spend"]),
});

export function laneClearedFrom(json) {
  const value = (json ? JSON.parse(json) : null) ?? {};
  const never = value["never-clear"] ?? LANE_CLEARED_DEFAULT["never-clear"];
  if (typeof (value.resolve ?? true) !== "boolean" || !Array.isArray(never) || !never.every((term) => typeof term === "string" && /^[a-z][a-z -]{0,40}$/.test(term))) {
    throw new Error("review-threads.lane-cleared is malformed");
  }
  return { resolve: value.resolve ?? true, neverClear: never };
}

const REVIEWED_HEAD = /^<!-- claude-lane-reviewed-head lane=(claude-review|claude-security-review) sha=([0-9a-f]{40}) -->$/;
const nonBlank = (body) => String(body ?? "").split("\n").map((line) => line.replace(/\r$/, "")).filter((line) => line.trim() !== "");

export function clearedRoots({ comments, head, repository, pr }) {
  const newest = new Map();
  for (const comment of comments ?? []) {
    const lines = nonBlank(comment.body);
    const marker = comment.user?.id === MARKER_AUTHOR_ID ? REVIEWED_HEAD.exec(lines[0] ?? "") : null;
    if (marker) {
      newest.set(marker[1], { sha: marker[2], lines });
    }
  }
  const link = new RegExp(`^(?:[-*] )?cleared: https://github\\.com/${repository.replace(/[.]/g, "\\.")}/pull/${pr}#discussion_r([1-9][0-9]{0,19})$`);
  const roots = new Map();
  for (const [lane, { sha, lines }] of newest) {
    const status = lines[1]?.startsWith("<!-- claude-lane-reviewed-base ") ? lines[2] : lines[1];
    const read = new RegExp(`^\\*\\*${lane}\\*\\* reviewed \`${sha}\`: read (\\d+) of (\\d+) changed file\\(s\\); 0 finding\\(s\\)`).exec(status ?? "");
    if (sha !== head || read === null || read[1] !== read[2]) {
      continue;
    }
    for (const line of lines) {
      const hit = link.exec(line);
      if (hit) {
        roots.set(Number(hit[1]), lane);
      }
    }
  }
  return roots;
}

export function judgeThread({ thread, rows, review, security, reviewerId, reviewerIds = [], appId, trustedHumans = new Set(), cleared = new Map(), laneCleared = { resolve: false, neverClear: [] } }) {
  if (thread.isResolved !== false) {
    return "resolved";
  }
  const nodes = thread.comments?.nodes ?? [];
  if (thread.comments?.totalCount > THREAD_COMMENT_CAP || rows.length === 0 || rows.length !== nodes.length || rows.some((row) => row === undefined)) {
    return "unread";
  }
  const comments = rows.map((row) => ({ authorId: row.user?.id, body: row.body ?? "" }));
  if (isVerifierRoot(comments[0])) {
    return "verifier-note";
  }
  const foreignEdit = (comment, i) => nodes[i].lastEditedAt != null && nodes[i].editor?.databaseId !== comment.authorId;
  const reviewer = (comment) => isReviewerComment(comment, { reviewerId, reviewerIds });
  const bot = (comment, i) => !foreignEdit(comment, i) && (comment.authorId === appId || reviewer(comment));
  const clearedBy = cleared.get(rows[0].id);
  if (laneCleared.resolve && clearedBy !== undefined && isLaneComment(comments[0]) && laneOf(comments[0].body) === clearedBy) {
    const ours = (comment, i) => bot(comment, i) || (trustedHumans.has(comment.authorId) && (nodes[i].lastEditedAt == null || trustedHumans.has(nodes[i].editor?.databaseId)));
    const terms = laneCleared.neverClear.map((term) => term.replace(/[ -]/g, "[ _-]"));
    const never = terms.length === 0 ? null : new RegExp(`(?<![a-z0-9])(?:${terms.join("|")})`, "i");
    if (comments.every(ours) && !comments.some((comment) => reviewer(comment) && never?.test(comment.body))) {
      return "cleared";
    }
  }
  if (!comments.every(bot) || comments[0].authorId === appId) {
    return "not-bot-only";
  }
  const tagged = comments.map((comment, i) => {
    const author = comment.authorId === appId ? "lane" : "reviewer";
    const lane = isLaneComment(comment) ? laneOf(comment.body) : null;
    const listed = author === "reviewer" && reviewerIds.includes(comment.authorId);
    const state = listed && i === 0 ? { security: review ? securityState(security, review) : "pending" } : {};
    return { author, ...(lane ? { lane } : {}), ...(listed ? { listed } : {}), ...state, body: comment.body };
  });
  if (tagged.some((comment) => comment.author === "reviewer" && isCritical(comment.body)) || !adjudicable(tagged)) {
    return "person-decides";
  }
  if (comments.at(-1).authorId === appId && isResolvingAnswer(comments.at(-1).body)) {
    return "answered";
  }
  if (comments.some((comment) => comment.authorId === appId && !isResolvingAnswer(comment.body))) {
    return "left-open";
  }
  return thread.isOutdated === true ? "outdated" : "current";
}

export function clearable({ thread, ...options }) {
  const nodes = thread.comments?.nodes ?? [];
  const rows = nodes.map((node) => ({ id: node.databaseId, user: { id: node.author?.databaseId }, body: node.body ?? "" }));
  const shaped = { isResolved: thread.isResolved, comments: { totalCount: nodes.length, nodes: nodes.map((node) => ({ lastEditedAt: node.lastEditedAt, editor: node.editor })) } };
  return judgeThread({ thread: shaped, rows, ...options }) === "cleared";
}

const sameIds = (a, b) => a.length === b.length && a.every((id, i) => id === b[i]);

export async function resolveThreads({ api, pr, repository, appId, reviewerId, reviewerIds = [], trustedHumans, laneCleared = laneClearedFrom(""), log = () => {} }) {
  const pull = await api.getPull(pr);
  if (!ownerPull(pull, trustedHumans)) {
    log(`#${pr} was not opened by a person on the trusted-actors list; nothing is resolved`);
    return { skipReason: "not-applicable", resolved: [] };
  }
  const [threads, reviewComments, reviews, issueComments] = [await api.listThreads(pr), await api.listReviewComments(pr), await api.listReviews(pr), await api.listIssueComments(pr)];
  const byId = new Map(reviewComments.map((row) => [row.id, row]));
  const reviewsById = new Map(reviews.map((row) => [row.id, row]));
  const security = securitySignals(issueComments);
  const head = pull.head?.sha;
  const clearedAt = (comments, sha) => (laneCleared.resolve && typeof sha === "string" && typeof repository === "string" ? clearedRoots({ comments, head: sha, repository, pr }) : new Map());
  const cleared = clearedAt(issueComments, head);
  const resolved = [];
  const failed = [];
  for (const thread of threads) {
    const rows = (thread.comments?.nodes ?? []).map((node) => byId.get(node.databaseId));
    const judge = (t, r, c = cleared) => judgeThread({ thread: t, rows: r, review: reviewsById.get(rows[0]?.pull_request_review_id), security, reviewerId, reviewerIds, appId, trustedHumans, cleared: c, laneCleared });
    const verdict = judge(thread, rows);
    if (!RESOLVES.includes(verdict)) {
      if (verdict !== "resolved") {
        log(`${thread.id}: left open (${verdict})`);
      }
      continue;
    }
    try {
      const now = await api.readThread(thread.id);
      const nodes = now.nodes ?? [];
      const clearedNow = verdict === "cleared" ? clearedAt(await api.listIssueComments(pr), (await api.getPull(pr)).head?.sha) : cleared;
      const fresh =
        now.pr === pr && sameIds(now.commentIds, rows.map((row) => row.id)) && nodes.every((node) => typeof node.body === "string")
          ? judge({ ...thread, isResolved: now.isResolved, isOutdated: now.isOutdated, comments: { totalCount: now.commentCount, nodes } }, rows.map((row, i) => ({ ...row, body: nodes[i].body })), clearedNow)
          : "changed";
      if (!RESOLVES.includes(fresh)) {
        log(`${thread.id}: left open; it changed since it was read (${fresh})`);
        continue;
      }
      if ((await api.resolveThread(thread.id)) !== true) {
        throw new Error("it does not read resolved");
      }
      resolved.push(thread.id);
      log(fresh === "cleared" ? `${thread.id}: resolved (cleared: ${clearedNow.get(rows[0].id)} lists it cleared at ${head})` : `${thread.id}: resolved (${verdict})`);
    } catch (error) {
      failed.push(thread.id);
      log(`could not resolve ${thread.id}: ${String(error?.message ?? error).slice(0, 300)}`);
    }
  }
  log(`resolved ${resolved.length} review thread(s) on #${pr}`);
  if (failed.length > 0) {
    throw new Error(`could not resolve ${failed.join(", ")}`);
  }
  return { skipReason: "", resolved };
}

export async function main(env, { api, actions, log = (line) => console.log(line) } = {}) {
  need(env, ["GH_TOKEN", "GITHUB_REPOSITORY", "PR_NUMBER", "APP_SENDER_ID", "TRUSTED_ACTORS", "SKIP_REASON_FILE"]);
  const pr = positive(env.PR_NUMBER, "PR_NUMBER");
  const { skipReason } = await resolveThreads({
    api: withLaneBinding(
      api ??
        createGitHubApi({
          token: env.GH_TOKEN,
          repository: env.GITHUB_REPOSITORY,
          apiUrl: env.GITHUB_API_URL ?? "https://api.github.com",
          graphqlUrl: env.GITHUB_GRAPHQL_URL ?? "https://api.github.com/graphql",
        }),
      actions ?? laneReader(env),
    ),
    pr,
    repository: env.GITHUB_REPOSITORY,
    appId: positive(env.APP_SENDER_ID, "APP_SENDER_ID"),
    reviewerId: reviewerIdFrom(env.TRUSTED_ACTORS),
    reviewerIds: reviewerIdsFrom(env.REVIEWER_IDS),
    trustedHumans: trustedHumansFrom(env.TRUSTED_ACTORS),
    laneCleared: laneClearedFrom(env.LANE_CLEARED),
    log,
  });
  if (skipReason) {
    writeFileSync(env.SKIP_REASON_FILE, `${skipReason}\n`);
  }
  return 0;
}

runAsScript(import.meta.url, "resolve-threads", () => main(process.env));
