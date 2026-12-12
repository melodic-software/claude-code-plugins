#!/usr/bin/env node
import { readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { createGitHub, paginate } from "../lib/github-client.mjs";
import { loadTrustedList, REPOSITORY } from "../../actions/check-trusted-trigger/check-trusted-trigger.mjs";
import { readIssueStatus } from "../lib/lane-config.mjs";
import { ACTIONS_BOT_ID, AGENT_READY, NEEDS_HUMAN, OUTSIDE_ACTOR_LABEL } from "../lib/lane-vocabulary.mjs";

export { ACTIONS_BOT_ID, NEEDS_HUMAN };
export const LABEL = OUTSIDE_ACTOR_LABEL;
export const MARKER = "<!-- security-outside-actor";
const TRUSTED_ASSOCIATIONS = new Set(["OWNER", "MEMBER"]);
const LOGIN = /^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})(?:\[bot\])?$/;

const KINDS = {
  issues: "issue",
  issue_comment: "comment",
  pull_request_review: "pull request review",
  pull_request_review_comment: "pull request review comment",
  pull_request_target: "pull request",
};
const ACTION = /^[a-z_]{1,32}$/;
const SENDER_ACTIONS = new Set(["edited", "synchronize", "reopened"]);

const isPull = (payload) => Boolean(payload.pull_request ?? payload.issue?.pull_request);

const itemNumber = (payload) => {
  const number = payload.issue?.number ?? payload.pull_request?.number;
  return Number.isInteger(number) && number >= 1 ? number : null;
};
const idOf = (user) => (Number.isInteger(user.id) ? user.id : null);
const loginOf = (user) => (typeof user.login === "string" && LOGIN.test(user.login) ? user.login : null);
const who = (actor) => (actor.login ? `\`${actor.login}\`` : "an account whose login could not be read");

export function readEvent(eventName, payload) {
  const content = payload.comment ?? payload.review ?? payload.pull_request ?? payload.issue ?? {};
  const number = itemNumber(payload);
  if (number === null || !Object.hasOwn(KINDS, eventName)) {
    return null;
  }
  const sender = payload.sender ?? {};
  const bySender = SENDER_ACTIONS.has(payload.action) && Number.isInteger(sender.id) && sender.id !== content.user?.id;
  const user = (bySender ? sender : content.user) ?? {};
  return {
    number,
    pull: isPull(payload),
    kind: ACTION.test(payload.action ?? "") ? `${KINDS[eventName]} ${payload.action}` : KINDS[eventName],
    association: bySender ? undefined : content.author_association,
    id: idOf(user),
    login: loginOf(user),
  };
}

export function isTrusted(author, ids) {
  if (TRUSTED_ASSOCIATIONS.has(author.association)) {
    return true;
  }
  return ids !== null && author.id !== null && ids.has(author.id);
}

export const markerFor = (author) => `${MARKER} actor=${author.id ?? "unknown"} -->`;

export function commentBody(author) {
  return [
    markerFor(author),
    `**Outside actor.** ${who(author)} (id ${author.id ?? "unknown"}) wrote here (event: ${author.kind}) and is neither an organization member nor on the trusted-actor list.`,
    "",
    "A person reviews this before any lane acts on it. Their text is not quoted here.",
  ].join("\n");
}

export const isOwnMarker = (comment, marker) =>
  comment?.user?.id === ACTIONS_BOT_ID && comment?.user?.type === "Bot" && String(comment.body ?? "").startsWith(marker);

async function writeFlag({ github, base, item, setStatus, comment, what }) {
  const results = await Promise.allSettled([comment(), github("POST", `${base}/labels`, { labels: item.pull ? [LABEL, NEEDS_HUMAN] : [LABEL] })]);
  if (!item.pull) {
    results.push(...(await Promise.allSettled([setStatus(item.number, NEEDS_HUMAN)])));
  }
  const failed = results.filter((result) => result.status === "rejected");
  if (failed.length > 0) {
    throw new Error(`${what} failed: ${failed.map((result) => result.reason?.message ?? result.reason).join("; ")}`);
  }
  return results[0].value;
}

const commentOnce = (github, base, marker, body, seen, posted) => async () => {
  const comments = await paginate(github, `${base}/comments`);
  if (comments.some((comment) => isOwnMarker(comment, marker))) {
    return seen;
  }
  await github("POST", `${base}/comments`, { body });
  return posted;
};

export async function flag({ github, repository, author, setStatus }) {
  const base = `/repos/${repository}/issues/${author.number}`;
  const comment = commentOnce(github, base, markerFor(author), commentBody(author), "labeled", "commented");
  return writeFlag({ github, base, item: author, setStatus, comment, what: `flagging #${author.number}` });
}

export function readRemoval(payload) {
  const number = itemNumber(payload);
  if (number === null) {
    return null;
  }
  const sender = payload.sender ?? {};
  return {
    number,
    pull: isPull(payload),
    label: payload.label?.name,
    id: idOf(sender),
    login: loginOf(sender),
    bot: sender.type !== "User",
  };
}

export const mayRemove = (remover, humans) => !remover.bot && humans !== null && remover.id !== null && humans.has(remover.id);

export const removalMarkerFor = (remover) => `${MARKER} removed-by=${remover.id ?? "unknown"} -->`;

export function removalBody(remover) {
  return [
    removalMarkerFor(remover),
    `**Outside-actor label restored.** ${who(remover)} (id ${remover.id ?? "unknown"}) removed \`${LABEL}\` and is not a person on the trusted-actor list, so it and \`${NEEDS_HUMAN}\` are back.`,
    "",
    "Only a person on the trusted-actor list removes it.",
  ].join("\n");
}

export async function restore({ github, repository, remover, setStatus }) {
  const base = `/repos/${repository}/issues/${remover.number}`;
  const comment = commentOnce(github, base, removalMarkerFor(remover), removalBody(remover), "restored", "restored and commented");
  return writeFlag({ github, base, item: remover, setStatus, comment, what: `restoring ${LABEL} on #${remover.number}` });
}

const FIELD_API = { "X-GitHub-Api-Version": "2026-03-10" };
const notFound = (error) => error?.status === 404 || /\bstatus 404\b/.test(String(error?.message ?? error));

const fieldSetter = (env, github, log) => async (number, state) => {
  let config;
  try {
    config = readIssueStatus(env.BASE_PATH || ".base");
  } catch (error) {
    throw new Error(`models.issue-status could not be read: ${error?.message ?? error}`, { cause: error });
  }
  const fail = (why, cause) => {
    throw new Error(`#${number}'s Work status field was not set to \`${state}\`: ${why}`, cause === undefined ? undefined : { cause });
  };
  const optionEntry = Object.entries(config.options ?? {}).find(([, name]) => name === state);
  if (!optionEntry) {
    fail(`unknown status \`${state}\``);
  }
  const option = Number(optionEntry[0]);
  const fieldId = config["field-id"];
  let written;
  try {
    written = await github(
      "POST",
      `/repos/${env.GITHUB_REPOSITORY}/issues/${number}/issue-field-values`,
      { issue_field_values: [{ field_id: fieldId, value: state }] },
      FIELD_API,
      { resendOnce: true },
    );
  } catch (error) {
    fail(error?.message ?? error, error);
  }
  const row = (Array.isArray(written) ? written : []).find((value) => value?.issue_field_id === fieldId);
  if (row?.single_select_option?.id !== option) {
    fail(`GitHub kept option ${row?.single_select_option?.id ?? "none"}, not ${option}; models.issue-status has drifted from the field`);
  }
  for (const name of config.labels?.[AGENT_READY] ?? []) {
    try {
      await github("DELETE", `/repos/${env.GITHUB_REPOSITORY}/issues/${number}/labels/${encodeURIComponent(name)}`);
    } catch (error) {
      if (!notFound(error)) {
        log(`::warning title=write-status::#${number}'s \`${name}\` label was not removed after its Work status left agent-ready: ${String(error?.message ?? error).replaceAll(/[\r\n%]/g, " ")}`);
      }
    }
  }
  return { outcome: "written", state, option };
};

const clientFor = (env, github) => github ?? createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL || undefined });

function readTrusted(env, log, then) {
  try {
    return loadTrustedList(env.TRUSTED_ACTORS_PATH);
  } catch (error) {
    log(`::warning::security-outside-actor: the trusted-actor list is unreadable (${error.message}); ${then}`);
    return { ids: null, humans: null };
  }
}

async function handleRemoval({ env, github, log, payload }) {
  const remover = readRemoval(payload);
  if (!remover) {
    throw new Error("the event names no issue or pull request this workflow handles");
  }
  if (remover.label?.toLowerCase() !== LABEL.toLowerCase()) {
    log(`security-outside-actor: #${remover.number} a label other than ${LABEL} was removed; nothing changed`);
    return 0;
  }
  const { humans } = readTrusted(env, log, "restoring the label");
  if (mayRemove(remover, humans)) {
    log(`security-outside-actor: #${remover.number} listed person id ${remover.id} removed ${LABEL}; nothing changed`);
    return 0;
  }
  const client = clientFor(env, github);
  const outcome = await restore({ github: client, repository: env.GITHUB_REPOSITORY, remover, setStatus: fieldSetter(env, client, log) });
  log(`::warning::security-outside-actor: #${remover.number} id ${remover.id ?? "unknown"} is not a listed person; ${LABEL} ${outcome}`);
  return 0;
}

export async function main({ env = process.env, github, log = console.log } = {}) {
  try {
    if (!REPOSITORY.test(env.GITHUB_REPOSITORY ?? "")) {
      throw new Error("GITHUB_REPOSITORY is malformed");
    }
    const payload = JSON.parse(readFileSync(env.GITHUB_EVENT_PATH, "utf8"));
    if (payload.action === "unlabeled") {
      return await handleRemoval({ env, github, log, payload });
    }
    const author = readEvent(env.GITHUB_EVENT_NAME, payload);
    if (!author) {
      throw new Error("the event names no issue or pull request this workflow handles");
    }
    const { ids } = readTrusted(env, log, "flagging the author");
    if (isTrusted(author, ids)) {
      log(`security-outside-actor: #${author.number} author id ${author.id} is trusted; nothing changed`);
      return 0;
    }
    const client = clientFor(env, github);
    const outcome = await flag({ github: client, repository: env.GITHUB_REPOSITORY, author, setStatus: fieldSetter(env, client, log) });
    log(`::warning::security-outside-actor: #${author.number} outside actor id ${author.id ?? "unknown"} ${outcome}`);
    return 0;
  } catch (error) {
    log(`::error::security-outside-actor: ${error.message}`);
    return 1;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = await main();
}
