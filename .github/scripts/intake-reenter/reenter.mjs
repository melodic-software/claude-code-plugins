#!/usr/bin/env node
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { readRouting, ROUTED_BY, routingLabel } from "../../actions/check-born-triaged/check-born-triaged.mjs";
import { createGitHub, GitHubError } from "../lib/github-client.mjs";
import { loadTrustedList } from "../../actions/check-trusted-trigger/check-trusted-trigger.mjs";
import { AGENT_DECIDED, authorAdmitted, confirmedOnly } from "../intake-triage/admit.mjs";
import { isDecisionComment, selectTrustedIssueComments } from "../../actions/select-trusted-text/select-trusted-text.mjs";
import { carried, DECISION_LABELS, HOLD_STATES, INFO_LABELS, isStatusLabel, statusReader } from "../../actions/resolve-config/read-status.mjs";
import { statusWriter } from "../../actions/resolve-config/write-status.mjs";
import { ACTIONS_BOT_ID, AGENT_READY, NEEDS_DECISION, NEEDS_HUMAN } from "../lib/lane-vocabulary.mjs";
import { ownComment } from "../lib/upsert-comment.mjs";

export { NEEDS_DECISION, NEEDS_HUMAN };
export const NEEDS_INFO = "needs-reporter-info";
export const CONFIRMED = "status: confirmed";
export const NEEDS_TRIAGE = "needs-triage";
const DEFERRED = "admission-deferred";
const WORKFLOW = "intake-triage.yml";
const NUMBER = /^[1-9][0-9]{0,9}$/;
const REPOSITORY = /^[A-Za-z0-9-]+\/(?!\.\.?$)[A-Za-z0-9_.-]+$/;

export const HOLD_MARKER = "<!-- intake-reenter:needs-human-decision -->";
export const FORM_MARKER = "<!-- intake-reenter:decision-form -->";
const HOLD_REPLY = `${HOLD_MARKER}\nWork status \`${NEEDS_HUMAN}\` holds this issue, so a recorded decision does not send it back to intake triage. The hold stays until a listed human changes the issue's Work status field from needs-human to needs-triage, or clears it. The issue then goes back to intake triage, which reads the decision.`;
const FORM_REPLY = `${FORM_MARKER}\nThis comment did not send the issue back to intake triage: only a comment by a listed human whose first line is exactly \`**Decision recorded.**\` does. Post the decision again with that first line.`;
const firstLine = (body) => (body ?? "").trimStart().split("\n", 1)[0].trimEnd();
const LOOSE_DECISION = /^[^\p{L}\p{N}]*decision recorded/iu;

const labelNames = (issue) => (issue.labels ?? []).map((label) => (typeof label === "string" ? label : label?.name));
const openIssue = (issue) => !issue.pull_request && issue.state === "open";
const positiveId = (value) => (/^[1-9][0-9]*$/.test(value ?? "") ? Number(value) : null);
const notFound = (error) => error instanceof GitHubError && error.status === 404;

export async function answerLabels(issue, statusOf) {
  const own = labelNames(issue);
  return statusOf ? statusOf(Number(issue.number), own) : own;
}

export async function classify({ github, repository, issue, comment, humans, ids, lanesAppId, labels = labelNames(issue) }) {
  if (!openIssue(issue)) {
    return null;
  }
  const user = comment.user ?? {};
  if (user.type !== "User" || user.id === lanesAppId || comment.performed_via_github_app != null) {
    return null;
  }
  const kept = async () => {
    const { kept: list } = await selectTrustedIssueComments({ github, repository, issueNumber: issue.number, ids });
    return list.find((item) => item.comment.id === comment.id) ?? null;
  };
  if (labels.includes(AGENT_DECIDED) && humans.has(user.id) && !carried(labels, DECISION_LABELS) && !confirmedOnly(labels)) {
    const item = await kept();
    if (item && isDecisionComment(item, humans)) {
      return "agent";
    }
  }
  if (!labels.some((name) => isStatusLabel(name))) {
    if (!humans.has(user.id) || [NEEDS_HUMAN, NEEDS_TRIAGE, AGENT_READY, DEFERRED].some((name) => labels.includes(name))) {
      return null;
    }
    const item = await kept();
    return item && isDecisionComment(item, humans) ? "statusless" : null;
  }
  if (carried(labels, DECISION_LABELS) && humans.has(user.id)) {
    const item = await kept();
    if (item && isDecisionComment(item, humans)) {
      return "decision";
    }
  }
  if (humans.has(user.id) && confirmedOnly(labels)) {
    const item = await kept();
    if (item && isDecisionComment(item, humans)) {
      return "parked";
    }
  }
  if (carried(labels, INFO_LABELS)) {
    if (user.id === issue.user?.id) {
      return "info";
    }
    if (humans.has(user.id) && (await kept())) {
      return "info";
    }
  }
  return null;
}

async function fieldReleases({ github, repository, issue, humans, lanesAppId, senderId, config, fieldEvents }) {
  const states = new Set(Object.values(config.options));
  const unknown = HOLD_STATES.find((state) => !states.has(state));
  if (unknown !== undefined) {
    throw new Error(`models.issue-status maps no option to the hold \`${unknown}\``);
  }
  if (!openIssue(issue) || !humans.has(senderId) || !authorAdmitted(issue, humans, lanesAppId)) {
    return null;
  }
  const field = String(config["field-id"]);
  const events = (await fieldEvents(github, repository, Number(issue.number))).filter((event) => event.field === field);
  for (const event of events) {
    for (const name of [event.from, event.to]) {
      if (name !== null && !states.has(name)) {
        throw new Error(`the Work status field names option \`${name}\`, which models.issue-status does not map`);
      }
    }
  }
  const now = events.at(-1)?.to ?? null;
  if (now !== null && now !== NEEDS_TRIAGE) {
    return null;
  }
  const ownWrite = (event) => event.to === NEEDS_TRIAGE && event.actorType === "Bot" && (event.actorId === ACTIONS_BOT_ID || event.actorId === lanesAppId);
  let i = events.length - 1;
  while (i >= 0 && ownWrite(events[i])) {
    i -= 1;
  }
  const sender = (event) => event.actorType === "User" && event.actorId === senderId;
  if (i < 0 || !sender(events[i])) {
    return null;
  }
  while (i > 0 && events[i].from === null && sender(events[i - 1])) {
    i -= 1;
  }
  return HOLD_STATES.includes(events[i].from) ? { from: events[i].from, to: now, event: events[i] } : null;
}

const releaseMarker = (event) => {
  if (!event.actorId || !event.at) {
    throw new Error("the release's Work status event names no actor or time");
  }
  return `<!-- intake-reenter:release ${event.actorId} ${event.at} -->`;
};

async function dropRecord(client, repository, id) {
  try {
    await client("DELETE", `/repos/${repository}/issues/comments/${id}`);
  } catch (error) {
    if (!notFound(error)) {
      throw error;
    }
  }
}

async function releaseField({ client, repository, base, issue, humans, lanesAppId, env, log }) {
  const senderId = positiveId(env.SENDER_ID);
  const { fieldEvents, issueStatusFromBase } = await import("../../actions/resolve-config/resolve-config.mjs");
  const config = issueStatusFromBase(env);
  if (!config) {
    throw new Error("models.issue-status is not set, so a Work status field change cannot be read");
  }
  const release = await fieldReleases({ github: client, repository, issue, humans, lanesAppId, senderId, config, fieldEvents });
  if (release === null) {
    log("intake-reenter: not a listed human's release of a Work status hold that sends an issue to intake; nothing changed");
    return 0;
  }
  const marker = releaseMarker(release.event);
  if (await ownComment({ github: client, repository, pull: issue.number, marker })) {
    log("intake-reenter: this release's record is already on the issue; nothing dispatched");
    return 0;
  }
  const record = await client("POST", `${base}/comments`, {
    body: `${marker}\nA listed human released the issue's Work status hold, so it goes back to intake triage.`,
  });
  try {
    if (release.to === null) {
      const moved = await (await statusWriter({ env, github: client, repository })).set(Number(issue.number), NEEDS_TRIAGE, { keepHold: true });
      if (moved?.outcome === "held") {
        await dropRecord(client, repository, record.id);
        log(`intake-reenter: a person's Work status ${moved.state} holds the issue, so the release changes nothing; nothing dispatched`);
        return 0;
      }
    }
    await dispatch(client, repository, issue);
  } catch (error) {
    await dropRecord(client, repository, record.id).catch(() => log("::error title=intake-reenter::could not take back this release's record; delete it by hand so a re-run can claim again"));
    throw error;
  }
  log(`intake-reenter: Work status ${release.from} released, posted its record${release.to === null ? `, set Work status to ${NEEDS_TRIAGE}` : ""}, dispatched ${WORKFLOW}`);
  return 0;
}

async function replyOnce({ client, repository, base, issue, marker, body, log, what }) {
  if (await ownComment({ github: client, repository, pull: issue.number, marker })) {
    log(`intake-reenter: ${what}; the reply is already on the issue, so nothing changed`);
    return 0;
  }
  await client("POST", `${base}/comments`, { body });
  log(`intake-reenter: ${what}; posted the reply, changed nothing else`);
  return 0;
}

const movesElsewhere = (labels) =>
  labels.some((name) => [AGENT_READY, NEEDS_TRIAGE, DEFERRED].includes(name) || (isStatusLabel(name) && name !== CONFIRMED && !DECISION_LABELS.includes(name)));

const replyHeld = (rest) => replyOnce({ ...rest, marker: HOLD_MARKER, body: HOLD_REPLY, what: `${NEEDS_HUMAN} holds the issue, so a decision re-enters nothing` });

async function replyUnanswered({ client, repository, base, issue, comment, humans, ids, labels, log }) {
  const user = comment.user ?? {};
  if (openIssue(issue) && user.type === "User" && humans.has(user.id) && comment.performed_via_github_app == null) {
    const exact = isDecisionComment({ comment, lastEditedAt: null, lastEditorId: null }, humans);
    if (!exact && LOOSE_DECISION.test(firstLine(comment.body))) {
      return replyOnce({ client, repository, base, issue, log, marker: FORM_MARKER, body: FORM_REPLY, what: "a decision whose first line is not exactly **Decision recorded.** re-enters nothing" });
    }
    if (exact && labels.includes(NEEDS_HUMAN) && !movesElsewhere(labels)) {
      const { kept } = await selectTrustedIssueComments({ github: client, repository, issueNumber: issue.number, ids });
      const item = kept.find((one) => one.comment.id === comment.id);
      if (item && isDecisionComment(item, humans)) {
        return replyHeld({ client, repository, base, issue, log });
      }
    }
  }
  log("intake-reenter: not an answer to a parked issue; nothing changed");
  return 0;
}

async function removeLabel(github, base, name) {
  try {
    await github("DELETE", `${base}/labels/${encodeURIComponent(name)}`);
    return true;
  } catch (error) {
    if (notFound(error)) {
      return false;
    }
    throw error;
  }
}

const dispatch = (client, repository, issue) =>
  client("POST", `/repos/${repository}/actions/workflows/${WORKFLOW}/dispatches`, {
    ref: "main",
    inputs: { "issue-number": String(issue.number) },
  });

async function restore({ set, number, state, log }) {
  try {
    const result = await set(number, state, { keepHold: true, releases: state });
    log(result?.outcome === "held" ? `intake-reenter: left Work status ${state} unrestored, since a person's Work status ${result.state} holds the issue` : `intake-reenter: restored Work status ${state}; re-run the job to send the issue back to triage`);
  } catch {
    log(`::error title=intake-reenter::could not restore Work status ${state}; restore it by hand`);
  }
}

const ANSWERED = {
  decision: "needs-owner-decision",
  agent: null,
  parked: "confirmed",
  info: "needs-reporter-info",
  statusless: null,
};

export async function main({ env = process.env, github, log = console.log, statusOf, routing } = {}) {
  try {
    if (env.KILL_SWITCH !== "proceed") {
      log("intake-reenter: the kill switch stops this run; nothing read or labeled");
      return 0;
    }
    const field = env.EVENT_NAME === "issues";
    if (!NUMBER.test(env.ISSUE_NUMBER ?? "") || !(field || /^[1-9][0-9]{0,15}$/.test(env.COMMENT_ID ?? "")) || !REPOSITORY.test(env.GITHUB_REPOSITORY ?? "")) {
      throw new Error("ISSUE_NUMBER, COMMENT_ID or GITHUB_REPOSITORY is malformed");
    }
    const lanesAppId = positiveId(env.LANES_APP_ID);
    const { ids, humans } = loadTrustedList(env.TRUSTED_ACTORS_PATH);
    const client = github ?? createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL || undefined });
    const repository = env.GITHUB_REPOSITORY;
    const base = `/repos/${repository}/issues/${env.ISSUE_NUMBER}`;
    const issue = await client("GET", base);
    const routed = routingLabel(labelNames(issue).filter(Boolean), routing ?? readRouting(join(env.BASE_PATH || ".base", "docs/conventions/work-items.yaml"), { who: "intake-reenter", log }));
    if (routed) {
      log(`intake-reenter: the issue carries '${routed}', ${ROUTED_BY}; nothing changed`);
      return 0;
    }
    if (field) {
      return await releaseField({ client, repository, base, issue, humans, lanesAppId, env, log });
    }
    const number = Number(issue.number);
    const reader = statusOf ?? statusReader({ env, github: client, repository, log });
    const labels = await answerLabels(issue, reader);
    const comment = await client("GET", `/repos/${repository}/issues/comments/${env.COMMENT_ID}`);
    if (comment.issue_url !== undefined && !String(comment.issue_url).endsWith(base)) {
      throw new Error("the comment is not on the issue");
    }
    const kind = await classify({ github: client, repository, issue, comment, humans, ids, lanesAppId, labels });
    if (!kind) {
      return await replyUnanswered({ client, repository, base, issue, comment, humans, ids, labels, log });
    }
    if (kind !== "info" && labels.includes(NEEDS_HUMAN)) {
      if (movesElsewhere(labels)) {
        log(`intake-reenter: ${NEEDS_HUMAN} holds the issue and it is not parked for a decision; nothing changed`);
        return 0;
      }
      return await replyHeld({ client, repository, base, issue, log });
    }
    const prior = ANSWERED[kind];
    const overridden = kind === "agent" && labelNames(issue).includes(AGENT_DECIDED);
    if (overridden && !(await removeLabel(client, base, AGENT_DECIDED))) {
      log(`intake-reenter: ${AGENT_DECIDED} is already gone; nothing dispatched`);
      return 0;
    }
    const putBack = async () => {
      if (overridden) {
        await client("POST", `${base}/labels`, { labels: [AGENT_DECIDED] }).catch(() => log(`::error title=intake-reenter::could not restore ${AGENT_DECIDED}; restore it by hand`));
      }
    };
    const { set } = await statusWriter({ env, github: client, repository });
    try {
      const moved = await set(number, NEEDS_TRIAGE, { keepHold: true, releases: prior });
      if (moved?.outcome === "held" || (prior && moved?.outcome === "unchanged")) {
        await putBack();
        log(`intake-reenter: Work status is ${moved.state} now, so the answer changes nothing; nothing dispatched`);
        return 0;
      }
      if (!authorAdmitted(issue, humans, lanesAppId)) {
        log(`intake-reenter: set Work status to ${NEEDS_TRIAGE}; the author is not one intake admits, so nothing dispatched`);
        return 0;
      }
      await dispatch(client, repository, issue);
    } catch (error) {
      await putBack();
      if (prior) {
        await restore({ set, number, state: prior, log });
      }
      throw error;
    }
    log(`intake-reenter: set Work status to ${NEEDS_TRIAGE}, dispatched ${WORKFLOW}`);
    return 0;
  } catch (error) {
    const detail = error?.name === "GitHubError" ? error.message : (error?.message ?? "error");
    log(`::error title=intake-reenter::${String(detail).replaceAll(/[\r\n%]/g, " ")}`);
    return 1;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = await main();
}
