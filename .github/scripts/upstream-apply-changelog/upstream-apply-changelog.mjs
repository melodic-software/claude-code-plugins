#!/usr/bin/env node
import { readFileSync, writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

import { rateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { appendSummary, print, setOutputs } from "../lib/step-runtime.mjs";
import { LANES_APP_LOGIN } from "../pr-merge/merge-holds.mjs";

export const RELEASE = /^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,5})$/;
export const KEY = /^changelog:\d+(?:\.\d+)*\.\.\d+(?:\.\d+)*:[a-z-]+:[A-Za-z0-9_./-]{1,200}$/;
const DAY_MS = 24 * 60 * 60 * 1000;

export const STARTED_ARTIFACT = "upstream-apply-changelog-started";
export const doneArtifact = (release) => `upstream-apply-changelog-done-${release}`;
export const failedArtifact = (release) => `upstream-apply-changelog-failed-${release}`;
export const maxTurnsArtifact = (release) => `upstream-apply-changelog-failed-${release}-max-turns`;
export const FAILURE_STRIKE_LIMIT = 2;
export const alreadyProcessed = (artifacts) => (artifacts?.total_count ?? 0) > 0;

export function validMainArtifacts(listing) {
  return (listing?.artifacts ?? []).filter(
    (a) =>
      !a?.expired &&
      (!a.workflow_run ||
        (a.workflow_run.head_branch === "main" &&
          a.workflow_run.head_repository_id === a.workflow_run.repository_id)),
  );
}

export function circuitBreakerReason({
  failedArtifacts,
  maxTurnsArtifacts,
  limit = FAILURE_STRIKE_LIMIT,
}) {
  const maxTurns = validMainArtifacts(maxTurnsArtifacts).length;
  if (maxTurns >= 1) return { tripped: true, reason: "max-turns", strikes: maxTurns };
  const failures = validMainArtifacts(failedArtifacts).length;
  if (failures >= limit) return { tripped: true, reason: "repeated-failure", strikes: failures };
  return { tripped: false, reason: null, strikes: failures };
}
export const handoffMarker = (key) => `<!-- upstream-apply-changelog key=${key} -->`;
export const releaseMarker = (release) => `<!-- upstream-apply-changelog release=${release} -->`;
export const batchMarker = (release) => `<!-- upstream-apply-changelog batch=${release} -->`;
const KIND = /^[a-z][a-z-]{0,39}$/;
const REASON_MAX = 500;
const STOP_REASONS = new Set(["cap-exceeded", "range-not-computed"]);
export const marksDone = (stop) => stop !== "range-not-computed";

const stopLine = (release, stop) =>
  `The plan for Claude Code v${release} stopped (stop_reason \`${stop}\`): no changelog row was derived. ` +
  "Any handoff rows it has are filed in one batched release issue. This notice holds no row and no `source:` label, so intake leaves it for a person. " +
  "The release is marked done once this notice and any release batch issue are filed, so later runs do not take it again.";
const ISSUE_TYPE = "Task";
export const WORK_STATUS_FIELD_NAME = "Work status";
export const DEFAULT_WORK_STATUS = "needs-triage";
export const OWNER_DECISION_WORK_STATUS = "needs-owner-decision";
const batchWorkStatus = (rows) =>
  rows.some((h) => routeOf(h) === "nomination") ? OWNER_DECISION_WORK_STATUS : DEFAULT_WORK_STATUS;
const FIELD_API_VERSION = "2026-03-10";
const keysIn = (body) =>
  [...body.matchAll(/<!-- upstream-apply-changelog key=(\S+) -->/g)].map((m) => m[1]);
export const NOMINATION_HOLD =
  "Hold: a replace nomination from the upstream-apply-changelog lane. Keeping or replacing a component is decided by a person, " +
  "or a session acting on the owner's recorded direction, so this issue has no agent-ready path. " +
  'lib/references/seam-phrasing.md, "Keep or retire an overlapping component", lists the tests; removing this line lifts the hold.';
const ROUTE = {
  issue: "Route: an ordinary issue; intake and review decide any hold.",
  nomination: "Route: an owner decision to keep or replace the component, never lane work.",
};
const lensOf = (key) => key.split(":")[2];
const kindOf = (h) => (KIND.test(h.kind ?? "") ? h.kind : "handoff");
const oneLine = (text) => text.replace(/\s+/g, " ").trim();
const PLACEHOLDER = /<[a-z][a-z0-9 _-]*>/giy;
const findClosingTicks = (text, from, count) => {
  for (let i = from; i < text.length; ) {
    const start = text.indexOf("`", i);
    if (start === -1) return -1;
    let end = start;
    while (text[end] === "`") end += 1;
    if (end - start === count) return end;
    i = end;
  }
  return -1;
};
const skipBacktickSpan = (text, start) => {
  let end = start;
  while (text[end] === "`") end += 1;
  const closing = findClosingTicks(text, end, end - start);
  return closing === -1 ? end : closing;
};
const nextPlaceholderToken = (text, i) => {
  if (text[i] === "\\" && i + 1 < text.length) return [text.slice(i, i + 2), i + 2];
  if (text[i] === "`") {
    const next = skipBacktickSpan(text, i);
    return [text.slice(i, next), next];
  }
  if (text[i] === "<") {
    PLACEHOLDER.lastIndex = i;
    const match = PLACEHOLDER.exec(text);
    if (match) return [`\`${match[0]}\``, i + match[0].length];
  }
  return [text[i], i + 1];
};
const quotePlaceholders = (text) => {
  let out = "";
  for (let i = 0; i < text.length; ) {
    const [piece, next] = nextPlaceholderToken(text, i);
    out += piece;
    i = next;
  }
  return out;
};
const quoteLine = (line) => quotePlaceholders(line).replace(/<(?=[!?])/g, "<\\");
const reasonOf = (h) =>
  typeof h.reason === "string" && oneLine(h.reason)
    ? quoteLine(oneLine(h.reason).slice(0, REASON_MAX))
    : "none given";
const BROKEN = "broken:";
const brokenLine = (text) => `broken task or environment, reported by the run: ${text}`;

const BROKEN_MAX = 10;
const neutral = (text) => oneLine(text.replace(/[^A-Za-z0-9 .,()'_/-]+/g, " "));

export function brokenReports(warnings) {
  const counts = new Map();
  for (const w of Array.isArray(warnings) ? warnings : []) {
    const text = typeof w === "string" ? oneLine(w) : "";
    if (!text.startsWith(BROKEN)) continue;
    const line = `${BROKEN} ${neutral(text.slice(BROKEN.length)).slice(0, REASON_MAX)}`;
    counts.set(line, (counts.get(line) ?? 0) + 1);
  }
  const lines = [...counts].map(([text, n]) => (n > 1 ? `${text} (reported ${n} times)` : text));
  if (lines.length <= BROKEN_MAX) return lines;
  return [
    ...lines.slice(0, BROKEN_MAX),
    `and ${lines.length - BROKEN_MAX} more distinct broken reports`,
  ];
}

export function routeOf(h) {
  const lens = lensOf(h.key);
  if (lens === "docs-lag" || h.kind === "docs-lag") return "log";
  if (lens === "replace" || h.kind === "nomination") return "nomination";
  return "issue";
}

export function plainIssueTitle(raw) {
  const clean = oneLine(String(raw ?? "")).replace(/^\[[^\]]+\]\s*/, "");
  const colonIdx = clean.indexOf(":");
  if (colonIdx <= 0 || colonIdx > 80) return clean;
  const prefix = clean.slice(0, colonIdx);
  const afterColon = clean.slice(colonIdx + 1);
  if (!afterColon || (afterColon[0] !== " " && afterColon[0] !== "\t")) return clean;
  const rest = afterColon.trimStart();
  if (!rest) return clean;
  const verbFirst = rest.charAt(0).toUpperCase() + rest.slice(1);
  return `${verbFirst} (${prefix})`;
}

export function rowIssue(h) {
  const route = routeOf(h);
  const surface = h.key.split(":").slice(3).join(":") || h.key;
  const detail = quotePlaceholders(h.body).trim();
  const lines = [
    handoffMarker(h.key),
    "",
    ...(route === "nomination" ? [NOMINATION_HOLD, ""] : []),
    "## Context",
    "",
    `Lens: \`${lensOf(h.key)}\``,
    `Handoff reason (\`${kindOf(h)}\`): ${reasonOf(h)}`,
    ROUTE[route],
    "",
    "## Proposed work",
    "",
    detail || `Review the \`${lensOf(h.key)}\` handoff item for \`${surface}\`.`,
    "",
    "## Acceptance criteria",
    "",
    route === "nomination"
      ? `- [ ] Record the decision to keep or replace \`${surface}\`.`
      : `- [ ] Resolve the \`${lensOf(h.key)}\` handoff for \`${surface}\` and close this issue.`,
    "",
    "## References",
    "",
    `- Handoff key: \`${h.key}\``,
    "",
  ];
  return { title: plainIssueTitle(h.title), type: ISSUE_TYPE, body: lines.join("\n") };
}

export function batchIssue(release, rows, broken = []) {
  const hasNomination = rows.some((h) => routeOf(h) === "nomination");
  const head = [
    batchMarker(release),
    "",
    ...(hasNomination ? [NOMINATION_HOLD, ""] : []),
    "## Context",
    "",
    `Batched tracking issue for ${count(rows.length, "handoff item")} from Claude Code \`v${release}\`.`,
    "",
    ...(broken.length
      ? ["### Broken task or environment", "", ...broken.map((b) => `- ${b}`), ""]
      : []),
    "## Proposed work",
    "",
  ];
  const sections = rows.map((h) => {
    const route = routeOf(h);
    const lines = [
      `- [ ] \`${lensOf(h.key)}\` — ${quoteLine(h.title)}`,
      `  ${handoffMarker(h.key)}`,
      `  Lens: \`${lensOf(h.key)}\``,
      `  Handoff reason (\`${kindOf(h)}\`): ${reasonOf(h)}`,
      `  ${ROUTE[route]}`,
    ];
    if (h.body) lines.push("", quotePlaceholders(h.body));
    return lines.join("\n");
  });
  const tail = [
    "",
    "## Acceptance criteria",
    "",
    hasNomination
      ? `- [ ] Record the keep or replace decision for each nomination and resolve every handoff item from Claude Code \`v${release}\`.`
      : `- [ ] Resolve every handoff item listed under Proposed work for Claude Code \`v${release}\`.`,
    "",
    "## References",
    "",
    `- Claude Code release: \`v${release}\``,
    "",
  ];
  return {
    title: `Review ${count(rows.length, "handoff item")} from Claude Code v${release} changelog`,
    type: ISSUE_TYPE,
    body: `${head.join("\n")}\n${sections.join("\n\n")}\n${tail.join("\n")}`,
  };
}

const docsLagLine = (h) =>
  `docs-lag, not filed (an upstream docs gap): \`${h.key}\` ${quoteLine(h.title)}`;

export const stopIssue = (release, stop) => ({
  title: `Resolve stopped Claude Code v${release} changelog plan (${stop})`,
  type: ISSUE_TYPE,
  body: [
    releaseMarker(release),
    "",
    "## Context",
    "",
    stopLine(release, stop),
    "",
    "## Proposed work",
    "",
    `Inspect the stopped changelog plan for Claude Code \`v${release}\` (\`${stop}\`) and handle any manual follow-up.`,
    "",
    "## Acceptance criteria",
    "",
    `- [ ] Resolve stop reason \`${stop}\` for Claude Code \`v${release}\` and close this notice.`,
    "",
    "## References",
    "",
    `- Claude Code release: \`v${release}\``,
    "",
  ].join("\n"),
});

export function publishText(plan, release) {
  const broken = plan.broken ?? [];
  const parts = broken.map(brokenLine);
  if (marksDone(plan.stop_reason)) {
    if (plan.stop_reason) {
      const notice = stopIssue(release, plan.stop_reason);
      parts.push(notice.title, notice.body);
    }
    const toBatch = [];
    for (const h of plan.handoffs) {
      if (routeOf(h) === "log") parts.push(docsLagLine(h));
      else toBatch.push(h);
    }
    if (toBatch.length) {
      const issue = batchIssue(release, toBatch, broken);
      parts.push(issue.title, issue.body);
    }
  }
  return `${parts.join("\n\n")}\n`;
}

const APP_AUTHOR = `author:app/${LANES_APP_LOGIN.replace(/\[bot\]$/, "")}`;
const SEARCH_PAGES = 10;
const ownOpen = (i) =>
  i?.user?.login === LANES_APP_LOGIN && i.state === "open" && typeof i.body === "string";

const COMMENT_PAGES = 10;

function recordCommentKeys(batch, number, open) {
  for (const c of batch) {
    if (c?.user?.login !== LANES_APP_LOGIN || typeof c.body !== "string") continue;
    for (const k of keysIn(c.body)) {
      if (!open.has(k)) open.set(k, number);
    }
  }
}

async function commentKeys(api, repo, number, open) {
  for (let page = 1; page <= COMMENT_PAGES; page++) {
    const batch = await api(`/repos/${repo}/issues/${number}/comments?per_page=100&page=${page}`);
    if (!Array.isArray(batch))
      throw new Error(`the comments on #${number} did not come back as a list`);
    recordCommentKeys(batch, number, open);
    if (batch.length < 100) return;
  }
  throw new Error(`#${number} has more comments than ${COMMENT_PAGES} pages hold`);
}

async function legacyCommentKeys(api, repo, release, open) {
  const q = encodeURIComponent(
    `repo:${repo} is:issue is:open ${APP_AUTHOR} in:body "upstream-apply-changelog release=${release}"`,
  );
  const items = (await api(`/search/issues?q=${q}&per_page=100`))?.items;
  if (!Array.isArray(items))
    throw new Error("the legacy release-issue search did not come back as a list");
  for (const i of items.filter(ownOpen))
    if (i.body.includes(releaseMarker(release))) await commentKeys(api, repo, i.number, open);
}

// Search returns at most 1,000 results (10 pages of 100): https://docs.github.com/en/rest/search/search#about-search
async function openKeys(api, repo, release) {
  const q = encodeURIComponent(
    `repo:${repo} is:issue is:open ${APP_AUTHOR} in:body "upstream-apply-changelog key=changelog:${release}..${release}"`,
  );
  const open = new Map();
  for (let page = 1; page <= SEARCH_PAGES; page++) {
    const items = (await api(`/search/issues?q=${q}&per_page=100&page=${page}`))?.items;
    if (!Array.isArray(items)) throw new Error("the open-key search did not come back as a list");
    for (const i of items.filter(ownOpen))
      for (const k of keysIn(i.body)) if (!open.has(k)) open.set(k, i.number);
    if (items.length < 100) {
      await legacyCommentKeys(api, repo, release, open);
      return open;
    }
  }
  throw new Error(
    `more open issues hold this release's keys than ${SEARCH_PAGES} search pages return`,
  );
}

// GitHub drops a type the token may not set without an error
// (https://docs.github.com/en/rest/issues/issues#create-an-issue).
function checkFiled(filed, log) {
  if (filed?.type?.name !== ISSUE_TYPE)
    log(`::warning::#${filed?.number} came back without Issue Type ${ISSUE_TYPE}`);
}

function fieldIdFromLaneConfig() {
  try {
    const configPath = new URL("../../automation-lanes.json", import.meta.url);
    const doc = JSON.parse(readFileSync(configPath, "utf8"));
    const id = doc?.issueStatus?.["field-id"];
    return Number.isInteger(id) && id > 0 ? id : null;
  } catch {
    return null;
  }
}

async function resolveWorkStatusFieldId(api, repo) {
  const owner = String(repo ?? "").split("/")[0];
  if (owner) {
    try {
      const fields = await api(`/orgs/${owner}/issue-fields`, {
        allow404: true,
        apiVersion: FIELD_API_VERSION,
      });
      if (Array.isArray(fields)) {
        const field = fields.find((f) => f?.name === WORK_STATUS_FIELD_NAME);
        if (Number.isInteger(field?.id)) return field.id;
      }
    } catch {
      return fieldIdFromLaneConfig();
    }
  }
  return fieldIdFromLaneConfig();
}

async function setWorkStatus(api, repo, number, value, fieldId) {
  if (!Number.isInteger(number) || !Number.isInteger(fieldId)) return false;
  await api(`/repos/${repo}/issues/${number}/issue-field-values`, {
    method: "POST",
    apiVersion: FIELD_API_VERSION,
    body: { issue_field_values: [{ field_id: fieldId, value }] },
  });
  return true;
}

async function ensureWorkStatus(api, repo, number, value, fieldId) {
  if (!Number.isInteger(number) || !Number.isInteger(fieldId)) return false;
  const rows = await api(`/repos/${repo}/issues/${number}/issue-field-values`, {
    allow404: true,
    apiVersion: FIELD_API_VERSION,
  });
  if (Array.isArray(rows) && rows.some((r) => r?.issue_field_id === fieldId)) return true;
  return setWorkStatus(api, repo, number, value, fieldId);
}

async function fileIssue({ api, repo, issue, status, getFieldId, log }) {
  const filed = await api(`/repos/${repo}/issues`, { method: "POST", body: issue });
  checkFiled(filed, log);
  return Number.isInteger(filed?.number)
    ? setWorkStatus(api, repo, filed.number, status, await getFieldId())
    : false;
}

async function fileStopNotice({ api, repo, release, stop, getFieldId, log }) {
  const marker = releaseMarker(release);
  const q = encodeURIComponent(
    `repo:${repo} is:issue ${APP_AUTHOR} in:body "upstream-apply-changelog release=${release}"`,
  );
  const found = await api(`/search/issues?q=${q}&per_page=20`);
  const issue = (found?.items ?? []).find(
    (i) =>
      i?.user?.login === LANES_APP_LOGIN && typeof i.body === "string" && i.body.includes(marker),
  );
  const status = DEFAULT_WORK_STATUS;
  if (issue) {
    if (issue.state === "open" && Number.isInteger(issue.number)) {
      await ensureWorkStatus(api, repo, issue.number, status, await getFieldId());
    }
    return `the stop notice #${issue.number} is already filed`;
  }
  const set = await fileIssue({
    api,
    repo,
    issue: stopIssue(release, stop),
    status,
    getFieldId,
    log,
  });
  return set
    ? `filed the stop notice (${stop})`
    : `filed the stop notice (${stop}; work status not set)`;
}

const count = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

function partitionOpenHandoffs(kept, open, log) {
  const toFile = [];
  const openIssueStatuses = new Map();
  for (const h of kept) {
    if (!open.has(h.key)) {
      toFile.push(h);
      continue;
    }
    const existingNumber = open.get(h.key);
    if (Number.isInteger(existingNumber)) {
      if (openIssueStatuses.get(existingNumber) !== OWNER_DECISION_WORK_STATUS) {
        openIssueStatuses.set(existingNumber, batchWorkStatus([h]));
      }
    }
    log(`${h.key}: already open in #${existingNumber}; not filed again`);
  }
  return { toFile, openIssueStatuses };
}

async function fileBatchIssueIfNeeded({ api, repo, release, toFile, broken, getFieldId, log }) {
  if (!toFile.length) return "filed 0 handoff issues";
  const statusSet = await fileIssue({
    api,
    repo,
    issue: batchIssue(release, toFile, broken),
    status: batchWorkStatus(toFile),
    getFieldId,
    log,
  });
  return `filed 1 batched handoff issue (${count(toFile.length, "row")}${statusSet ? "" : "; work status not set"})`;
}

export async function fileHandoffs({
  repo,
  release,
  handoffs: planned,
  stop = null,
  api,
  summary = () => {},
  broken = [],
  log = print,
}) {
  if (!planned.length && !stop) return "no handoffs; nothing filed";
  let fieldIdPromise = null;
  const getFieldId = () => (fieldIdPromise ??= resolveWorkStatusFieldId(api, repo));
  const said = stop ? [await fileStopNotice({ api, repo, release, stop, getFieldId, log })] : [];
  const logged = planned.filter((h) => routeOf(h) === "log");
  for (const h of logged) {
    log(docsLagLine(h));
    summary(docsLagLine(h));
  }
  const kept = planned.filter((h) => routeOf(h) !== "log");
  const open = kept.length ? await openKeys(api, repo, release) : new Map();
  const { toFile, openIssueStatuses } = partitionOpenHandoffs(kept, open, log);
  for (const [existingNumber, status] of openIssueStatuses) {
    await ensureWorkStatus(api, repo, existingNumber, status, await getFieldId());
  }
  said.push(await fileBatchIssueIfNeeded({ api, repo, release, toFile, broken, getFieldId, log }));
  if (kept.length > toFile.length) said.push(`${kept.length - toFile.length} already open`);
  if (logged.length) said.push(`${count(logged.length, "docs-lag row")} logged`);
  return said.join("; ");
}

function output(name, value) {
  setOutputs({ [name]: value });
}

const guardedFetch = rateLimitLatch.guard(globalThis.fetch);

export async function api(
  path,
  { method = "GET", body, allow404 = false, apiVersion = "2022-11-28" } = {},
) {
  const res = await guardedFetch(
    `${process.env.GITHUB_API_URL || "https://api.github.com"}${path}`,
    {
      method,
      headers: {
        authorization: `Bearer ${process.env.GH_TOKEN}`,
        accept: "application/vnd.github+json",
        "x-github-api-version": apiVersion,
        ...(body ? { "content-type": "application/json" } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    },
  );
  if (allow404 && res.status === 404) return null;
  if (!res.ok) throw new Error(`${method} ${path.split("?")[0]} answered ${res.status}`);
  return res.status === 204 ? null : res.json();
}

export function releasesFromStatus(text) {
  const value = (key) => text.match(new RegExp(`^${key}: (.*)$`, "m"))?.[1]?.trim() ?? "";
  if (value("range") === "up to date") return [];
  if (!value("cap").startsWith("within budget"))
    throw new Error(`changelog-status.sh reports cap: ${value("cap") || "missing"}`);
  const versions = value("releases").split(/ +/).filter(Boolean);
  if (!versions.length || !versions.every((v) => RELEASE.test(v)))
    throw new Error("the status file's releases line is malformed");
  return versions;
}

export const SCHEDULE_WINDOW = 10;

export const scheduledCandidates = (text) =>
  releasesFromStatus(text).reverse().slice(0, SCHEDULE_WINDOW);

export function newestRelease(releases) {
  const versions = releases
    .filter((r) => r && !r.draft && !r.prerelease && typeof r.tag_name === "string")
    .map((r) => r.tag_name.replace(/^v/, ""))
    .filter((v) => RELEASE.test(v));
  versions.sort((a, b) => {
    const [x, y] = [a, b].map((v) => v.split(".").map(Number));
    return x[0] - y[0] || x[1] - y[1] || x[2] - y[2];
  });
  return versions.at(-1) ?? "";
}

export function startedInWindow(artifacts, now) {
  return artifacts.filter(
    (a) => a?.name === STARTED_ARTIFACT && now - Date.parse(a.created_at) < DAY_MS,
  ).length;
}

export function readPlan(text, ctx) {
  let plan;
  try {
    plan = JSON.parse(text);
  } catch {
    throw new Error("ci-plan.json: not valid JSON");
  }
  return validatePlan(plan, ctx);
}

export function keyProblem(key, release) {
  if (typeof key !== "string") return "is not a string";
  const prefix = `changelog:${release}..${release}:`;
  const size = `(${key.length} characters)`;
  if (!key.startsWith(prefix)) return `does not start with ${prefix} ${size}`;
  const rest = key.slice(prefix.length);
  const colon = rest.indexOf(":");
  const lens = colon < 0 ? rest : rest.slice(0, colon);
  if (!/^[a-z-]+$/.test(lens))
    return `has a lens that is empty or has characters outside [a-z-] ${size}`;
  const surface = colon < 0 ? "" : rest.slice(colon + 1);
  if (!surface) return `has an empty surface ${size}`;
  if (surface.length > 200) return `has a surface over 200 characters ${size}`;
  if (!/^[A-Za-z0-9_./-]+$/.test(surface))
    return `has a surface with characters outside [A-Za-z0-9_./-] ${size}`;
  return KEY.test(key) ? null : `does not match the key grammar ${size}`;
}

const ITEM_IDS = /^(?:Items: )?\d+\.\d+\.\d+-\d{3}(?:, \d+\.\d+\.\d+-\d{3})*$/;
const SENTENCE_MAX = 500;

export function boundBody(h) {
  const sentence = typeof h.required_sentence === "string" ? h.required_sentence.trim() : "";
  const keep = (line) => {
    const t = line.trim();
    return !t || ITEM_IDS.test(t) || (sentence !== "" && t === sentence);
  };
  return h.body.split(/\r?\n/).filter(keep).join("\n").trim();
}

export function validatePlan(plan, { release, baseSha }) {
  const fail = (why) => {
    throw new Error(`ci-plan.json: ${why}`);
  };
  if (plan?.schema !== "changelog-ci-plan/1") fail("schema is not changelog-ci-plan/1");
  const { status } = plan;
  if (status !== "planned" && status !== "stopped") fail("status is neither planned nor stopped");
  if (plan.range !== `${release}..${release}`) fail("range is not this run's release");
  if (plan.base_sha !== baseSha) fail("base_sha is not the commit the run checked out");
  const stopped = status === "stopped";
  const stop_reason = stopped
    ? STOP_REASONS.has(plan.stop_reason)
      ? plan.stop_reason
      : fail("stop_reason is not cap-exceeded or range-not-computed")
    : null;
  if (plan.branches !== undefined && !(Array.isArray(plan.branches) && plan.branches.length === 0))
    fail("branches is not empty; this lane opens no pull request");
  const handoffs = Array.isArray(plan.handoffs) ? plan.handoffs : fail("handoffs is not a list");
  const keys = new Set();
  handoffs.forEach((h, i) => {
    const at = `handoffs[${i}]`;
    const badKey = keyProblem(h?.key, release);
    if (badKey) fail(`${at}.key ${badKey}`);
    if (keys.has(h.key)) fail(`${at}.key repeats an earlier handoff's key`);
    keys.add(h.key);
    if (typeof h.title !== "string" || !h.title || h.title.length > 256 || /[\r\n]/.test(h.title))
      fail(`${at}.title is bad`);
    if (typeof h.body !== "string" || h.body.length > 60000) fail(`${at}.body is bad`);
    const sentence = h.required_sentence;
    if (
      sentence != null &&
      (typeof sentence !== "string" || sentence.length > SENTENCE_MAX || /[\r\n]/.test(sentence))
    ) {
      fail(`${at}.required_sentence is not one line of at most ${SENTENCE_MAX} characters`);
    }
  });
  return {
    status,
    stop_reason,
    handoffs: handoffs.map((h) => ({ ...h, body: boundBody(h) })),
    broken: brokenReports(plan.warnings),
  };
}

async function isTrippedByCircuitBreaker(repo, candidate, stepSummary) {
  const [maxTurnsArtifacts, failedArtifacts] = await Promise.all([
    api(`/repos/${repo}/actions/artifacts?per_page=100&name=${maxTurnsArtifact(candidate)}`),
    api(`/repos/${repo}/actions/artifacts?per_page=100&name=${failedArtifact(candidate)}`),
  ]);
  const breaker = circuitBreakerReason({ failedArtifacts, maxTurnsArtifacts });
  if (!breaker.tripped) return false;
  const detail =
    breaker.reason === "max-turns"
      ? "hit max-turns (1-strike stop)"
      : `failed ${breaker.strikes} times (limit ${FAILURE_STRIKE_LIMIT})`;
  const line = `Claude Code ${candidate} skipped by circuit breaker: ${detail}; run manual workflow_dispatch to override`;
  print(`::notice::${line}`);
  appendSummary(`- ${line}`, stepSummary);
  return true;
}

async function selectGateCandidate(repo, candidates, { isManual, stepSummary }) {
  for (const candidate of candidates) {
    const done = await api(
      `/repos/${repo}/actions/artifacts?per_page=1&name=${doneArtifact(candidate)}`,
    );
    if (alreadyProcessed(done)) {
      print(`Claude Code ${candidate} was already processed`);
      continue;
    }
    if (!isManual && (await isTrippedByCircuitBreaker(repo, candidate, stepSummary))) continue;
    return candidate;
  }
  return "";
}

async function gate(env) {
  const repo = env.GITHUB_REPOSITORY;
  const isManual = env.EVENT_NAME === "workflow_dispatch";
  if (isManual && !RELEASE.test(env.RELEASE_INPUT ?? ""))
    throw new Error("the release input is not one MAJOR.MINOR.PATCH");
  const candidates = isManual
    ? [env.RELEASE_INPUT]
    : scheduledCandidates(readFileSync(env.STATUS_FILE, "utf8"));
  const release = await selectGateCandidate(repo, candidates, {
    isManual,
    stepSummary: env.GITHUB_STEP_SUMMARY,
  });
  if (!release) {
    print("no unprocessed Claude Code release; nothing to do");
    output("proceed", "false");
    return;
  }
  output("release", release);
  const cap = Number(env.DAILY_CAP);
  if (!Number.isInteger(cap) || cap < 1)
    throw new Error("the per-day cap is not a positive whole number");
  const recent = await api(
    `/repos/${repo}/actions/artifacts?per_page=100&name=${STARTED_ARTIFACT}`,
  );
  const started = startedInWindow(recent?.artifacts ?? [], Date.now());
  if (started >= cap) {
    print(
      `::notice::upstream-apply-changelog started ${started} runs in the last 24 hours, at its cap of ${cap}; Claude Code ${release} waits`,
    );
    output("proceed", "false");
    return;
  }
  output("proceed", "true");
}

async function planFiles(env) {
  const { IN, RELEASE: release, BASE_SHA: baseSha } = env;
  const plan = readPlan(readFileSync(`${IN}/plan.json`, "utf8"), { release, baseSha });
  writeFileSync(`${IN}/publish.txt`, publishText(plan, release));
  print(`${plan.handoffs.length} handoffs`);
}

async function publish(env) {
  const { RELEASE: release, BASE_SHA: baseSha, PLAN_FILE, GITHUB_REPOSITORY: repo } = env;
  const plan = readPlan(readFileSync(PLAN_FILE, "utf8"), { release, baseSha });
  const summary = (line) => appendSummary(`- ${line}`, env.GITHUB_STEP_SUMMARY);
  for (const text of plan.broken) {
    print(`::warning::${brokenLine(text)}`);
    summary(brokenLine(text));
  }
  if (!marksDone(plan.stop_reason)) {
    print(
      `::notice::the plan for Claude Code v${release} stopped (${plan.stop_reason}); nothing filed, and the next run takes it again`,
    );
    output("done", "false");
    return;
  }
  print(
    await fileHandoffs({
      repo,
      release,
      handoffs: plan.handoffs,
      stop: plan.stop_reason,
      api,
      summary,
      broken: plan.broken,
    }),
  );
  output("done", "true");
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const commands = { gate, "plan-files": planFiles, publish };
  const run = commands[process.argv[2]];
  if (!run) {
    console.error("usage: upstream-apply-changelog.mjs gate|plan-files|publish");
    process.exit(2);
  }
  run(process.env).catch((error) => {
    print(`::error::${String(error.message).replace(/[\r\n]+/g, " ")}`);
    process.exit(1);
  });
}
