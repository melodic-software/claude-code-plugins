#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, readFileSync, writeFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

import { rateLimitLatch } from "../../actions/log-api-budget/rate-guard.mjs";
import { createGitHubApi } from "../lib/github-git-api.mjs";
import { HOLD_PATH_CLASSES, LANES_APP_LOGIN, matchesHoldPath } from "../pr-merge/merge-holds.mjs";

export const RELEASE = /^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,5})$/;
const PLUGIN = /^[a-z0-9][a-z0-9-]{0,63}$/;
const SHA = /^[0-9a-f]{40}$/;
export const KEY = /^changelog:\d+(?:\.\d+)*\.\.\d+(?:\.\d+)*:[a-z-]+:[A-Za-z0-9_./-]{1,200}$/;
const DAY_MS = 24 * 60 * 60 * 1000;

export const branchFor = (plugin, release) => `changelog/${plugin}/v${release}`;
export const STARTED_ARTIFACT = "upstream-apply-changelog-started";
export const doneArtifact = (release) => `upstream-apply-changelog-done-${release}`;
export const failedArtifact = (release) => `upstream-apply-changelog-failed-${release}`;
export const maxTurnsArtifact = (release) => `upstream-apply-changelog-failed-${release}-max-turns`;
export const FAILURE_STRIKE_LIMIT = 2;
export const alreadyProcessed = (artifacts) => (artifacts?.total_count ?? 0) > 0;

function validMainArtifacts(listing) {
  return (listing?.artifacts ?? []).filter(
    (a) =>
      !a?.expired &&
      (!a.workflow_run || (a.workflow_run.head_branch === "main" && a.workflow_run.head_repository_id === a.workflow_run.repository_id)),
  );
}

export function circuitBreakerReason({ failedArtifacts, maxTurnsArtifacts, limit = FAILURE_STRIKE_LIMIT }) {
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
const STOP_REASONS = new Set(["cap-exceeded", "range-not-computed", "hold-path"]);
export const marksDone = (stop) => stop !== "range-not-computed";

const STOP_WHY = {
  "hold-path": "a planned branch changed a hold path, so no branch was opened",
};
const stopLine = (release, stop) =>
  `The plan for Claude Code v${release} stopped (stop_reason \`${stop}\`): ${STOP_WHY[stop] ?? "no changelog row was derived and no branch was opened"}. ` +
  "Any handoff rows it has are filed in one batched release issue. This notice holds no row and no `source:` label, so intake leaves it for a person. " +
  "The release is marked done once this notice and any release batch issue are filed, so later runs do not take it again.";
const ISSUE_TYPE = "Task";
export const WORK_STATUS_FIELD_NAME = "Work status";
export const DEFAULT_WORK_STATUS = "needs-triage";
export const OWNER_DECISION_WORK_STATUS = "needs-owner-decision";
const stopWorkStatus = (stop) => (stop === "hold-path" ? OWNER_DECISION_WORK_STATUS : DEFAULT_WORK_STATUS);
const batchWorkStatus = (rows) => (rows.some((h) => routeOf(h) === "nomination") ? OWNER_DECISION_WORK_STATUS : DEFAULT_WORK_STATUS);
const FIELD_API_VERSION = "2026-03-10";
const keysIn = (body) => [...body.matchAll(/<!-- upstream-apply-changelog key=(\S+) -->/g)].map((m) => m[1]);
const DRIFT_LINE = "Drift key: ";
const DRIFT_KEY = /^[A-Za-z0-9_.:@/-]{1,200}$/;
const driftLines = (body) => body.split("\n").map((l) => l.trim()).filter((l) => l.startsWith(DRIFT_LINE)).map((l) => l.slice(DRIFT_LINE.length));
export const driftKeyOf = (body) => driftLines(body).find((k) => DRIFT_KEY.test(k)) ?? null;

async function openDriftIssue(api, repo, driftKey) {
  const app = LANES_APP_LOGIN.replace(/\[bot\]$/, "");
  const q = encodeURIComponent(`repo:${repo} is:issue is:open author:app/${app} in:body "${DRIFT_LINE}${driftKey}"`);
  const found = await api(`/search/issues?q=${q}&per_page=100`);
  return (found?.items ?? []).find(
    (i) => i?.user?.login === LANES_APP_LOGIN && i.state === "open" && typeof i.body === "string" && driftLines(i.body).includes(driftKey),
  );
}

async function withoutOpenDrift(api, repo, handoffs) {
  const open = new Map();
  const kept = [];
  let skipped = 0;
  for (const h of handoffs) {
    const driftKey = driftKeyOf(h.body);
    if (driftKey && !open.has(driftKey)) open.set(driftKey, await openDriftIssue(api, repo, driftKey));
    const issue = driftKey && open.get(driftKey);
    if (issue) {
      skipped++;
      console.log(`${h.key}: drift key ${driftKey} is already open in #${issue.number}; not filed again`);
    } else kept.push(h);
  }
  return { kept, skipped };
}

export const NOMINATION_HOLD =
  "Hold: a replace nomination from the upstream-apply-changelog lane. A native-overlap verdict is written by a person, " +
  "or a session acting on the owner's recorded direction (/harness-ops:audit-native-overlap, \"Never auto-verdict\"), " +
  "so this issue has no agent-ready path. Run /harness-ops:audit-native-overlap on the owner surface to record a keep or replace verdict; removing this line lifts the hold.";
const ROUTE = {
  issue: "Route: an ordinary issue; intake and review decide any hold.",
  nomination: "Route: a nomination for /harness-ops:audit-native-overlap, never lane work.",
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
/** GitHub hides a placeholder like `<name>` as a tag unless it is in backticks. */
const quotePlaceholders = (text) => {
  let out = "";
  for (let i = 0; i < text.length; ) {
    const [piece, next] = nextPlaceholderToken(text, i);
    out += piece;
    i = next;
  }
  return out;
};
/** A comment can't start with `<\!`, in code or outside it. GitHub shows the backslash only in code. */
const quoteLine = (line) => quotePlaceholders(line).replace(/<(?=[!?])/g, "<\\");
const reasonOf = (h) =>
  typeof h.reason === "string" && oneLine(h.reason) ? quoteLine(oneLine(h.reason).slice(0, REASON_MAX)) : "none given";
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
  return [...lines.slice(0, BROKEN_MAX), `and ${lines.length - BROKEN_MAX} more distinct broken reports`];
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
      ? `- [ ] Record a keep or replace verdict via \`/harness-ops:audit-native-overlap\` for \`${surface}\`.`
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
    ...(broken.length ? ["### Broken task or environment", "", ...broken.map((b) => `- ${b}`), ""] : []),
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
      ? `- [ ] Record keep or replace verdicts for nomination items and resolve every handoff item from Claude Code \`v${release}\`.`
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

const docsLagLine = (h) => `docs-lag, not filed (an upstream docs gap): \`${h.key}\` ${quoteLine(h.title)}`;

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
  const parts = plan.branches.flatMap((b) => [b.pr.title, b.pr.body]);
  const broken = plan.broken ?? [];
  parts.push(...broken.map(brokenLine));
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
const ownOpen = (i) => i?.user?.login === LANES_APP_LOGIN && i.state === "open" && typeof i.body === "string";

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
    if (!Array.isArray(batch)) throw new Error(`the comments on #${number} did not come back as a list`);
    recordCommentKeys(batch, number, open);
    if (batch.length < 100) return;
  }
  throw new Error(`#${number} has more comments than ${COMMENT_PAGES} pages hold`);
}

async function legacyCommentKeys(api, repo, release, open) {
  const q = encodeURIComponent(`repo:${repo} is:issue is:open ${APP_AUTHOR} in:body "upstream-apply-changelog release=${release}"`);
  const items = (await api(`/search/issues?q=${q}&per_page=100`))?.items;
  if (!Array.isArray(items)) throw new Error("the legacy release-issue search did not come back as a list");
  for (const i of items.filter(ownOpen)) if (i.body.includes(releaseMarker(release))) await commentKeys(api, repo, i.number, open);
}

// Search returns at most 1,000 results (10 pages of 100): https://docs.github.com/en/rest/search/search#about-search
async function openKeys(api, repo, release) {
  const q = encodeURIComponent(`repo:${repo} is:issue is:open ${APP_AUTHOR} in:body "upstream-apply-changelog key=changelog:${release}..${release}"`);
  const open = new Map();
  for (let page = 1; page <= SEARCH_PAGES; page++) {
    const items = (await api(`/search/issues?q=${q}&per_page=100&page=${page}`))?.items;
    if (!Array.isArray(items)) throw new Error("the open-key search did not come back as a list");
    for (const i of items.filter(ownOpen)) for (const k of keysIn(i.body)) if (!open.has(k)) open.set(k, i.number);
    if (items.length < 100) {
      await legacyCommentKeys(api, repo, release, open);
      return open;
    }
  }
  throw new Error(`more open issues hold this release's keys than ${SEARCH_PAGES} search pages return`);
}

// GitHub drops a type the token may not set without an error
// (https://docs.github.com/en/rest/issues/issues#create-an-issue).
function checkFiled(filed) {
  if (filed?.type?.name !== ISSUE_TYPE) console.log(`::warning::#${filed?.number} came back without Issue Type ${ISSUE_TYPE}`);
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
      const fields = await api(`/orgs/${owner}/issue-fields`, { allow404: true, apiVersion: FIELD_API_VERSION });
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
  const rows = await api(`/repos/${repo}/issues/${number}/issue-field-values`, { allow404: true, apiVersion: FIELD_API_VERSION });
  if (Array.isArray(rows) && rows.some((r) => r?.issue_field_id === fieldId)) return true;
  return setWorkStatus(api, repo, number, value, fieldId);
}

async function fileStopNotice(api, repo, release, stop, getFieldId) {
  const marker = releaseMarker(release);
  const q = encodeURIComponent(`repo:${repo} is:issue ${APP_AUTHOR} in:body "upstream-apply-changelog release=${release}"`);
  const found = await api(`/search/issues?q=${q}&per_page=20`);
  const issue = (found?.items ?? []).find((i) => i?.user?.login === LANES_APP_LOGIN && typeof i.body === "string" && i.body.includes(marker));
  const status = stopWorkStatus(stop);
  if (issue) {
    if (issue.state === "open" && Number.isInteger(issue.number)) {
      await ensureWorkStatus(api, repo, issue.number, status, await getFieldId());
    }
    return `the stop notice #${issue.number} is already filed`;
  }
  const filed = await api(`/repos/${repo}/issues`, { method: "POST", body: stopIssue(release, stop) });
  checkFiled(filed);
  const set = Number.isInteger(filed?.number) ? await setWorkStatus(api, repo, filed.number, status, await getFieldId()) : false;
  return set ? `filed the stop notice (${stop})` : `filed the stop notice (${stop}; work status not set)`;
}

const count = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

function partitionOpenHandoffs(kept, open) {
  const toFile = [];
  const openIssueStatuses = new Map();
  for (const h of kept) {
    if (!open.has(h.key)) {
      toFile.push(h);
      continue;
    }
    const existingNumber = open.get(h.key);
    if (Number.isInteger(existingNumber)) {
      const nextStatus = routeOf(h) === "nomination" ? OWNER_DECISION_WORK_STATUS : DEFAULT_WORK_STATUS;
      if (openIssueStatuses.get(existingNumber) !== OWNER_DECISION_WORK_STATUS) {
        openIssueStatuses.set(existingNumber, nextStatus);
      }
    }
    console.log(`${h.key}: already open in #${existingNumber}; not filed again`);
  }
  return { toFile, openIssueStatuses };
}

async function fileBatchIssueIfNeeded({ api, repo, release, toFile, broken, getFieldId }) {
  if (!toFile.length) return "filed 0 handoff issues";
  const created = await api(`/repos/${repo}/issues`, { method: "POST", body: batchIssue(release, toFile, broken) });
  checkFiled(created);
  const statusSet = Number.isInteger(created?.number)
    ? await setWorkStatus(api, repo, created.number, batchWorkStatus(toFile), await getFieldId())
    : false;
  return `filed 1 batched handoff issue (${count(toFile.length, "row")}${statusSet ? "" : "; work status not set"})`;
}

export async function fileHandoffs({ repo, release, handoffs: planned, stop = null, api, summary = () => {}, broken = [] }) {
  if (!planned.length && !stop) return "no handoffs; nothing filed";
  let fieldIdPromise = null;
  const getFieldId = () => (fieldIdPromise ??= resolveWorkStatusFieldId(api, repo));
  const said = stop ? [await fileStopNotice(api, repo, release, stop, getFieldId)] : [];
  const logged = planned.filter((h) => routeOf(h) === "log");
  for (const h of logged) {
    console.log(docsLagLine(h));
    summary(docsLagLine(h));
  }
  const { kept, skipped } = await withoutOpenDrift(api, repo, planned.filter((h) => routeOf(h) !== "log"));
  const open = kept.length ? await openKeys(api, repo, release) : new Map();
  const { toFile, openIssueStatuses } = partitionOpenHandoffs(kept, open);
  for (const [existingNumber, status] of openIssueStatuses) {
    await ensureWorkStatus(api, repo, existingNumber, status, await getFieldId());
  }
  said.push(await fileBatchIssueIfNeeded({ api, repo, release, toFile, broken, getFieldId }));
  if (kept.length > toFile.length) said.push(`${kept.length - toFile.length} already open`);
  if (skipped) said.push(`${count(skipped, "drift key")} already open`);
  if (logged.length) said.push(`${count(logged.length, "docs-lag row")} logged`);
  return said.join("; ");
}

function output(name, value) {
  if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, `${name}=${value}\n`);
}

const guardedFetch = rateLimitLatch.guard(globalThis.fetch);

export async function api(path, { method = "GET", body, allow404 = false, apiVersion = "2022-11-28" } = {}) {
  const res = await guardedFetch(`${process.env.GITHUB_API_URL || "https://api.github.com"}${path}`, {
    method,
    headers: {
      authorization: `Bearer ${process.env.GH_TOKEN}`,
      accept: "application/vnd.github+json",
      "x-github-api-version": apiVersion,
      ...(body ? { "content-type": "application/json" } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (allow404 && res.status === 404) return null;
  if (!res.ok) throw new Error(`${method} ${path.split("?")[0]} answered ${res.status}`);
  return res.status === 204 ? null : res.json();
}

const pullsFor = (repo, branch) => api(`/repos/${repo}/pulls?state=all&head=${repo.split("/")[0]}:${encodeURIComponent(branch)}`);

export function releasesFromStatus(text) {
  const value = (key) => text.match(new RegExp(`^${key}: (.*)$`, "m"))?.[1]?.trim() ?? "";
  if (value("range") === "up to date") return [];
  if (!value("cap").startsWith("within budget")) throw new Error(`changelog-status.sh reports cap: ${value("cap") || "missing"}`);
  const versions = value("releases").split(/ +/).filter(Boolean);
  if (!versions.length || !versions.every((v) => RELEASE.test(v))) throw new Error("the status file's releases line is malformed");
  return versions;
}

export const SCHEDULE_WINDOW = 10;

export const scheduledCandidates = (text) => releasesFromStatus(text).reverse().slice(0, SCHEDULE_WINDOW);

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
  if (!/^[a-z-]+$/.test(lens)) return `has a lens that is empty or has characters outside [a-z-] ${size}`;
  const surface = colon < 0 ? "" : rest.slice(colon + 1);
  if (!surface) return `has an empty surface ${size}`;
  if (surface.length > 200) return `has a surface over 200 characters ${size}`;
  if (!/^[A-Za-z0-9_./-]+$/.test(surface)) return `has a surface with characters outside [A-Za-z0-9_./-] ${size}`;
  return KEY.test(key) ? null : `does not match the key grammar ${size}`;
}

export function pluginProblem(plugin) {
  if (typeof plugin !== "string") return "is not a string";
  const size = `(${plugin.length} characters)`;
  if (!plugin) return "is empty";
  if (plugin.length > 64) return `is over 64 characters ${size}`;
  if (!/^[a-z0-9]/.test(plugin)) return `does not start with [a-z0-9] ${size}`;
  if (!PLUGIN.test(plugin)) return `has characters outside [a-z0-9-] ${size}`;
  return null;
}

const ITEM_IDS = /^(?:Items: )?\d+\.\d+\.\d+-\d{3}(?:, \d+\.\d+\.\d+-\d{3})*$/;
const FILED_BY = /^Filed by \/harness-ops:changelog apply \(native drift, \d+(?:\.\d+)*\.\.\d+(?:\.\d+)*\)$/;
const SENTENCE_MAX = 500;

export function boundBody(h) {
  const sentence = typeof h.required_sentence === "string" ? h.required_sentence.trim() : "";
  const drift = lensOf(h.key) === "native-drift";
  const keep = (line) => {
    const t = line.trim();
    if (!t || ITEM_IDS.test(t) || (sentence && t === sentence)) return true;
    if (!drift) return false;
    return t.startsWith("> ") || FILED_BY.test(t) || (t.startsWith(DRIFT_LINE) && DRIFT_KEY.test(t.slice(DRIFT_LINE.length)));
  };
  return h.body.split(/\r?\n/).filter(keep).join("\n").trim();
}

function validatePlannedBranch(b, i, { release, baseSha, seen, fail }) {
  const at = `branches[${i}]`;
  const badPlugin = pluginProblem(b?.plugin);
  if (badPlugin) fail(`${at}.plugin ${badPlugin}`);
  if (seen.has(b.plugin)) fail(`${at}.plugin repeats an earlier branch's plugin`);
  seen.add(b.plugin);
  if (b.branch !== branchFor(b.plugin, release)) fail(`${at}.branch is not changelog/<plugin>/v<release>`);
  if (b.base_sha !== baseSha) fail(`${at}.base_sha is not the run's base`);
  if (!SHA.test(b.head_sha ?? "") || b.head_sha === baseSha) fail(`${at}.head_sha is not a commit after the base`);
  const title = b.pr?.title;
  if (typeof title !== "string" || !title.startsWith(`chore(${b.plugin}): `) || title.length > 200 || /[\r\n]/.test(title)) {
    fail(`${at}.pr.title is not chore(<plugin>): ... on one line of at most 200 characters`);
  }
  if (typeof b.pr?.body !== "string" || b.pr.body.length > 60000) fail(`${at}.pr.body is missing or too long`);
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
  const stop_reason = !stopped ? null : STOP_REASONS.has(plan.stop_reason) ? plan.stop_reason : fail("stop_reason is not cap-exceeded, range-not-computed or hold-path");
  const branches = stopped ? [] : Array.isArray(plan.branches) ? plan.branches : fail("branches is not a list");
  const handoffs = Array.isArray(plan.handoffs) ? plan.handoffs : fail("handoffs is not a list");
  const seen = new Set();
  branches.forEach((b, i) => validatePlannedBranch(b, i, { release, baseSha, seen, fail }));
  const keys = new Set();
  handoffs.forEach((h, i) => {
    const at = `handoffs[${i}]`;
    const badKey = keyProblem(h?.key, release);
    if (badKey) fail(`${at}.key ${badKey}`);
    if (keys.has(h.key)) fail(`${at}.key repeats an earlier handoff's key`);
    keys.add(h.key);
    if (typeof h.title !== "string" || !h.title || h.title.length > 256 || /[\r\n]/.test(h.title)) fail(`${at}.title is bad`);
    if (typeof h.body !== "string" || h.body.length > 60000) fail(`${at}.body is bad`);
    const sentence = h.required_sentence;
    if (sentence != null && (typeof sentence !== "string" || sentence.length > SENTENCE_MAX || /[\r\n]/.test(sentence))) {
      fail(`${at}.required_sentence is not one line of at most ${SENTENCE_MAX} characters`);
    }
  });
  return { status, stop_reason, branches, handoffs: handoffs.map((h) => ({ ...h, body: boundBody(h) })), broken: brokenReports(plan.warnings) };
}

const rawLines = (raw) => raw.split("\n").filter((l) => l.startsWith(":"));

export function checkRawLog(raw, plugin, index = 0) {
  const allowed = [`plugins/${plugin}/`, `.changes/${plugin}/`];
  rawLines(raw).forEach((line, n) => {
    const at = `branches[${index}] raw line ${n + 1}`;
    const [meta, ...paths] = line.split("\t");
    const [srcMode, dstMode] = meta.slice(1).split(" ");
    for (const mode of [srcMode, dstMode]) {
      if (mode !== "000000" && mode !== "100644" && mode !== "100755") {
        throw new Error(`${at} writes a mode other than a regular file; only regular files may change`);
      }
    }
    for (const p of paths) {
      if (!allowed.some((prefix) => p.startsWith(prefix)) || p.split("/").includes("..")) {
        throw new Error(`${at} changes a path outside plugins/${plugin}/ and .changes/${plugin}/`);
      }
    }
  });
}

const SCRUTINY_HOLD_PATHS = Object.freeze([
  "plugins/review/skills/security-review/**",
  "plugins/review/evals/security-review-*/**",
]);
let holdPaths;
export const loadHoldPaths = () => (holdPaths ??= [...HOLD_PATH_CLASSES.map(([glob]) => glob), ...SCRUTINY_HOLD_PATHS]);

export const changesHoldPath = (raw, globs = loadHoldPaths()) =>
  rawLines(raw).some((line) => line.split("\t").slice(1).some((p) => globs.some((g) => matchesHoldPath(p, g))));

export function holdPathBranch(repoDir, baseSha, branches, globs = loadHoldPaths()) {
  return branches.findIndex((b, i) => {
    const raw = netRawDiff(repoDir, baseSha, b.head_sha);
    checkRawLog(raw, b.plugin, i);
    return changesHoldPath(raw, globs);
  });
}

export const stoppedPlanText = (text) => JSON.stringify({ ...JSON.parse(text), status: "stopped", stop_reason: "hold-path", branches: [] });

const git = (repo, args, extra = {}) => execFileSync("git", ["-C", repo, ...args], { encoding: "utf8", ...extra }).trim();
const MAX_BLOB = 64 * 1024 * 1024;

export const netRawDiff = (repoDir, baseSha, headSha) =>
  git(repoDir, ["diff-tree", "-r", "--no-renames", "--raw", "--no-abbrev", baseSha, headSha]);

export function readNetChanges(repoDir, baseSha, headSha) {
  return rawLines(netRawDiff(repoDir, baseSha, headSha)).map((line) => {
    const [meta, path] = line.split("\t");
    const [srcMode, dstMode, , dstSha] = meta.slice(1).split(" ");
    if (dstMode === "000000") return { path, mode: srcMode, content: null };
    return { path, mode: dstMode, content: execFileSync("git", ["-C", repoDir, "cat-file", "blob", dstSha], { maxBuffer: MAX_BLOB }) };
  });
}

export function refuseBinary(numstat, index = 0) {
  if (numstat.split("\n").some((line) => line.startsWith("-\t-\t"))) {
    throw new Error(`branches[${index}] changes a binary file; only text is published`);
  }
}

export async function commitNetTree(changes, { message, baseSha, baseTree, headTree, api }) {
  if (!changes.length) throw new Error("a planned branch changes nothing against the base");
  const entries = [];
  for (const { path, mode, content } of changes) {
    entries.push({ path, mode, type: "blob", sha: content === null ? null : await api.createBlob(Buffer.from(content).toString("base64")) });
  }
  const tree = await api.createTree(baseTree, entries);
  if (tree !== headTree) throw new Error(`the built tree ${tree} is not the planned head's ${headTree}`);
  return api.createCommit(message, tree, [baseSha]);
}

const SYNTHETIC_ENV = {
  GIT_AUTHOR_NAME: "upstream-apply-changelog",
  GIT_AUTHOR_EMAIL: "upstream-apply-changelog@users.noreply.github.com",
  GIT_AUTHOR_DATE: "1970-01-01T00:00:00Z",
  GIT_COMMITTER_NAME: "upstream-apply-changelog",
  GIT_COMMITTER_EMAIL: "upstream-apply-changelog@users.noreply.github.com",
  GIT_COMMITTER_DATE: "1970-01-01T00:00:00Z",
};
export const SYNTHETIC_MESSAGE = "upstream-apply-changelog scanned tree";

export function syntheticBundle(repoDir, baseSha, heads, bundlePath) {
  const env = { ...process.env, ...SYNTHETIC_ENV };
  const quiet = { stdio: ["ignore", "pipe", "pipe"] };
  const made = heads.map((head, i) => {
    const tree = git(repoDir, ["rev-parse", "--verify", `${head}^{tree}`], quiet);
    const commit = git(repoDir, ["commit-tree", "--no-gpg-sign", tree, "-p", baseSha, "-m", SYNTHETIC_MESSAGE], { env, ...quiet });
    if (git(repoDir, ["rev-parse", `${commit}^{tree}`], quiet) !== tree) throw new Error(`branches[${i}]'s synthetic commit does not hold its head's tree`);
    git(repoDir, ["update-ref", `refs/synthetic/${i}`, commit], quiet);
    return { commit, tree };
  });
  git(repoDir, ["bundle", "create", "--quiet", bundlePath, `^${baseSha}`, ...heads.map((_, i) => `refs/synthetic/${i}`)], quiet);
  return made;
}

export function readSynthetic(text, count) {
  let list;
  try {
    list = JSON.parse(text || "[]");
  } catch {
    throw new Error("the scan job's synthetic commits are not JSON");
  }
  if (!Array.isArray(list) || list.length !== count || !list.every((s) => SHA.test(s?.commit ?? "") && SHA.test(s?.tree ?? ""))) {
    throw new Error("the scan job's synthetic commits do not match the plan's branches");
  }
  return list;
}

export function fetchSynthetic(repoDir, bundleFile, baseSha, { commit, tree }, ...rest) {
  let local;
  let i;
  if (rest.length === 1 && rest[0] && typeof rest[0] === "object") {
    ({ local, index: i } = rest[0]);
  } else {
    [local, i] = rest;
  }
  git(repoDir, ["fetch", "--quiet", "--no-tags", bundleFile, `${commit}:${local}`]);
  if (git(repoDir, ["rev-parse", local]) !== commit) throw new Error(`branches[${i}] is not at its synthetic commit`);
  if (git(repoDir, ["rev-list", "--parents", "-n", "1", commit]) !== `${commit} ${baseSha}`) throw new Error(`branches[${i}] is not one commit on the base`);
  if (git(repoDir, ["rev-parse", `${commit}^{tree}`]) !== tree) throw new Error(`branches[${i}] does not hold the scanned tree`);
  return commit;
}

async function isTrippedByCircuitBreaker(repo, candidate, stepSummary) {
  const [maxTurnsArtifacts, failedArtifacts] = await Promise.all([
    api(`/repos/${repo}/actions/artifacts?per_page=100&name=${maxTurnsArtifact(candidate)}`),
    api(`/repos/${repo}/actions/artifacts?per_page=100&name=${failedArtifact(candidate)}`),
  ]);
  const breaker = circuitBreakerReason({ failedArtifacts, maxTurnsArtifacts });
  if (!breaker.tripped) return false;
  const detail = breaker.reason === "max-turns" ? "hit max-turns (1-strike stop)" : `failed ${breaker.strikes} times (limit ${FAILURE_STRIKE_LIMIT})`;
  const line = `Claude Code ${candidate} skipped by circuit breaker: ${detail}; run manual workflow_dispatch to override`;
  console.log(`::notice::${line}`);
  if (stepSummary) appendFileSync(stepSummary, `- ${line}\n`);
  return true;
}

async function selectGateCandidate(repo, candidates, { isManual, stepSummary }) {
  for (const candidate of candidates) {
    const done = await api(`/repos/${repo}/actions/artifacts?per_page=1&name=${doneArtifact(candidate)}`);
    if (alreadyProcessed(done)) {
      console.log(`Claude Code ${candidate} was already processed`);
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
  if (isManual && !RELEASE.test(env.RELEASE_INPUT ?? "")) throw new Error("the release input is not one MAJOR.MINOR.PATCH");
  const candidates = isManual ? [env.RELEASE_INPUT] : scheduledCandidates(readFileSync(env.STATUS_FILE, "utf8"));
  const release = await selectGateCandidate(repo, candidates, { isManual, stepSummary: env.GITHUB_STEP_SUMMARY });
  if (!release) {
    console.log("no unprocessed Claude Code release; nothing to do");
    output("proceed", "false");
    return;
  }
  output("release", release);
  const cap = Number(env.DAILY_CAP);
  if (!Number.isInteger(cap) || cap < 1) throw new Error("the per-day cap is not a positive whole number");
  const recent = await api(`/repos/${repo}/actions/artifacts?per_page=100&name=${STARTED_ARTIFACT}`);
  const started = startedInWindow(recent?.artifacts ?? [], Date.now());
  if (started >= cap) {
    console.log(`::notice::upstream-apply-changelog started ${started} runs in the last 24 hours, at its cap of ${cap}; Claude Code ${release} waits`);
    output("proceed", "false");
    return;
  }
  output("proceed", "true");
}

async function reuseExistingBranch(repo, b, i, headTree, existing) {
  const tip = existing.object?.sha;
  const tipCommit = SHA.test(tip ?? "") ? await api(`/repos/${repo}/git/commits/${tip}`) : null;
  if (tipCommit?.tree?.sha === headTree) {
    console.log(`${b.branch} already exists at the planned tree; not pushed`);
    return tip;
  }
  const prs = await pullsFor(repo, b.branch);
  if (!prs?.length) throw new Error(`branches[${i}] already exists with another tree and no pull request; open one for it or delete it, then dispatch again`);
  console.log(`${b.branch} already has pull request #${prs[0].number} with another tree; not pushed`);
  return null;
}

async function push(env) {
  const { RELEASE: release, BASE_SHA: baseSha, PLAN_FILE, BUNDLE_FILE, REPO_DIR: repoDir, GITHUB_REPOSITORY: repo } = env;
  const plan = readPlan(readFileSync(PLAN_FILE, "utf8"), { release, baseSha });
  const writer = createGitHubApi({ token: env.GH_TOKEN, repository: repo, apiUrl: env.GITHUB_API_URL || "https://api.github.com", fetch: guardedFetch });
  const heads = {};
  if (plan.branches.length && !existsSync(BUNDLE_FILE)) throw new Error("the plan names branches and the run left no bundle");
  const synthetic = readSynthetic(env.SYNTHETIC, plan.branches.length);
  for (const [i, b] of plan.branches.entries()) {
    const local = `refs/upstream-apply-changelog/${b.plugin}`;
    const commit = fetchSynthetic(repoDir, BUNDLE_FILE, baseSha, synthetic[i], { local, index: i });
    const raw = netRawDiff(repoDir, baseSha, commit);
    checkRawLog(raw, b.plugin, i);
    if (changesHoldPath(raw)) throw new Error(`branches[${i}] changes a hold path; the scan job should have stopped the release`);
    refuseBinary(git(repoDir, ["diff", "--numstat", "--no-renames", baseSha, commit]), i);
    const headTree = synthetic[i].tree;
    const existing = await api(`/repos/${repo}/git/ref/heads/${b.branch}`, { allow404: true });
    if (existing) {
      const tip = await reuseExistingBranch(repo, b, i, headTree, existing);
      if (tip !== null) heads[b.branch] = tip;
      continue;
    }
    const head = await commitNetTree(readNetChanges(repoDir, baseSha, commit), {
      message: b.pr.title,
      baseSha,
      baseTree: git(repoDir, ["rev-parse", `${baseSha}^{tree}`]),
      headTree,
      api: writer,
    });
    await writer.createRef(`refs/heads/${b.branch}`, head);
    heads[b.branch] = head;
  }
  output("heads", JSON.stringify(heads));
  console.log(`${Object.keys(heads).length} of ${plan.branches.length} branches are at their planned tree`);
}

async function scan(env) {
  const { IN, RELEASE: release, BASE_SHA: baseSha, REPO_DIR: repoDir } = env;
  const text = readFileSync(`${IN}/plan.json`, "utf8");
  const plan = readPlan(text, { release, baseSha });
  if (plan.stop_reason === "hold-path") throw new Error("ci-plan.json: stop_reason hold-path is set by the scan job, not the plan");
  const held = holdPathBranch(repoDir, baseSha, plan.branches);
  if (held < 0) {
    console.log(`${plan.branches.length} branches stay in their plugins and change no hold path`);
    return;
  }
  const stopped = stoppedPlanText(text);
  writeFileSync(`${IN}/plan.json`, stopped);
  writeFileSync(`${IN}/heads.txt`, "");
  writeFileSync(`${IN}/publish.txt`, publishText(readPlan(stopped, { release, baseSha }), release));
  console.log(`::warning::branches[${held}] changes a hold path; Claude Code v${release} stops with stop_reason hold-path and no branch is opened`);
}

async function planFiles(env) {
  const { IN, RELEASE: release, BASE_SHA: baseSha } = env;
  const plan = readPlan(readFileSync(`${IN}/plan.json`, "utf8"), { release, baseSha });
  writeFileSync(`${IN}/heads.txt`, plan.branches.map((b) => `${b.head_sha}\n`).join(""));
  writeFileSync(`${IN}/publish.txt`, publishText(plan, release));
  console.log(`${plan.branches.length} branches, ${plan.handoffs.length} handoffs`);
}

async function synthetic(env) {
  const heads = readFileSync(`${env.IN}/heads.txt`, "utf8").split("\n").filter(Boolean);
  console.log(JSON.stringify(syntheticBundle(env.REPO_DIR, env.BASE_SHA, heads, `${env.OUT}/branches.bundle`)));
}

async function publish(env) {
  const { RELEASE: release, BASE_SHA: baseSha, PLAN_FILE, GITHUB_REPOSITORY: repo } = env;
  const plan = readPlan(readFileSync(PLAN_FILE, "utf8"), { release, baseSha });
  const heads = JSON.parse(env.HEADS || "{}");
  let opened = 0;
  for (const b of plan.branches) {
    const ref = await api(`/repos/${repo}/git/ref/heads/${b.branch}`, { allow404: true });
    if (!SHA.test(heads[b.branch] ?? "") || ref?.object?.sha !== heads[b.branch]) {
      console.log(`${b.branch} is missing or not at the head push left; no pull request`);
      continue;
    }
    const prs = await pullsFor(repo, b.branch);
    if (prs.length) {
      console.log(`${b.branch} already has pull request #${prs[0].number}`);
      continue;
    }
    await api(`/repos/${repo}/pulls`, { method: "POST", body: { title: b.pr.title, body: b.pr.body, head: b.branch, base: "main" } });
    opened++;
  }
  console.log(`opened ${opened} pull requests`);
  const summary = (line) => env.GITHUB_STEP_SUMMARY && appendFileSync(env.GITHUB_STEP_SUMMARY, `- ${line}\n`);
  for (const text of plan.broken) {
    console.log(`::warning::${brokenLine(text)}`);
    summary(brokenLine(text));
  }
  if (!marksDone(plan.stop_reason)) {
    console.log(`::notice::the plan for Claude Code v${release} stopped (${plan.stop_reason}); nothing filed, and the next run takes it again`);
    output("done", "false");
    return;
  }
  console.log(await fileHandoffs({ repo, release, handoffs: plan.handoffs, stop: plan.stop_reason, api, summary, broken: plan.broken }));
  output("done", "true");
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const commands = { gate, "plan-files": planFiles, scan, synthetic, push, publish };
  const run = commands[process.argv[2]];
  if (!run) {
    console.error("usage: upstream-apply-changelog.mjs gate|plan-files|scan|synthetic|push|publish");
    process.exit(2);
  }
  run(process.env).catch((error) => {
    console.log(`::error::${String(error.message).replace(/[\r\n]+/g, " ")}`);
    process.exit(1);
  });
}
