#!/usr/bin/env node
import { appendFileSync, existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";
import { isDeepStrictEqual } from "node:util";

import { writeOutputs } from "../../actions/check-kill-switch/check-kill-switch.mjs";
import { createGitHub, GitHubError, paginate } from "../lib/github-client.mjs";
import { loadTrustedList } from "../../actions/check-trusted-trigger/check-trusted-trigger.mjs";
import { isDecisionComment, selectTrustedIssueComments } from "../../actions/select-trusted-text/select-trusted-text.mjs";
import { readMarker } from "../maintenance-monitor-signals/issues.mjs";
import { ACTIONS_BOT_ID, ADMIT_MARKER, admissionParked, AGENT_DECISION, ATTENDED, authorAdmitted, carriesSplit, CONFIRMED, confirmedOnly, decisionStays, EXTERNAL_STATE, hasTrustedCriteria, HOST_RUN, ELABORATION_FOOTERS, REFINE_MARKER, refusalText, SPLIT_PENDING, splitItemsLine, unrunnableReason, VERDICT_FLAGS } from "./admit.mjs";
import { bodyVersion, countedElaboration, loadRules, ownedLines, SCOPE_PREFIX, SPEC_COMMENTS, specOf, SPLIT_CHILD_MARKER, splitChildHeader, taskItems, taskText, unrunnableCriteria } from "./issue-spec.mjs";
import { partitionProblem, renderSplitRecord, SIZE_SPLIT_MARKER, splitDigest, splitRecord, splitTaskLines, subsetProblem } from "./size-split.mjs";
import { AGENT_READY, LANES_APP_LOGIN, NEEDS_DECISION, NEEDS_HUMAN, READY } from "../lib/lane-vocabulary.mjs";
import { reasonLine, STOP_REASONS } from "../lib/stop-reason.mjs";
import { carried, DECISION_LABELS, INFO_LABELS, statusReader } from "../../actions/resolve-config/read-status.mjs";
import { statusWriter } from "../../actions/resolve-config/write-status.mjs";

export { bodyVersion, REFINE_MARKER };
export const MARKER = "<!-- claude-lane intake-triage -->";
const UNTRUSTED_FLAG = "untrusted";
const knownFlags = (flags) => flags.every((flag) => VERDICT_FLAGS.has(flag) || flag === UNTRUSTED_FLAG) && new Set(flags).size === flags.length;
function typedFlags(text) {
  let flags;
  try {
    flags = JSON.parse(String(text ?? ""))?.flags;
  } catch {
    return null;
  }
  return Array.isArray(flags) && knownFlags(flags) ? flags : null;
}
const TASK = "- [ ] ";
const LANE_BOT = "github-actions[bot]";
const NEEDS_TRIAGE = "needs-triage";
const PERSON_HOLDABLE = [...INFO_LABELS, "needs-spec"];
const newestLabeler = (events, names) => events.filter((event) => event.event === "labeled" && names.includes(String(event.label?.name).toLowerCase())).at(-1)?.actor?.id;
const NUMBER = /^[1-9][0-9]{0,9}$/;
const RELATIONS = new Set(["duplicate", "fixed-by", "related"]);
const EXTERNAL_KINDS = new Set(["none", "iac", "manual"]);
const EXTERNAL_NONE = Object.freeze({ state: "none", repo: "", class: "", what: "" });
const REPO = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/;
const LIMITS = { criteria: 12, dependencies: 10, related: 10, questions: 5, sources: 15, split: 12 };
const TEXT_MAX = 500;
const CANDIDATES = 10;

const labelNames = (issue) => (issue.labels ?? []).map((label) => (typeof label === "string" ? label : label?.name));

const issueContext = (number, issue) => ({ number, title: String(issue.title ?? ""), body: String(issue.body ?? ""), labels: labelNames(issue) });

const byApp = (item, appId) => appId !== undefined && item?.user?.id === appId;

const laneComment = (comments, startedAt) => {
  const lane = comments.filter((c) => c.user?.login === LANE_BOT && c.user?.type === "Bot" && String(c.body ?? "").startsWith(MARKER));
  return lane.length === 1 && Date.parse(lane[0].updated_at) >= startedAt ? lane[0] : null;
};

export const isElaboration = (comment, appId) => byApp(comment, appId) && String(comment.body ?? "").startsWith(REFINE_MARKER);

export const overrideAt = (comments, appId, humans) => {
  const opener = comments.findLastIndex((comment) => byApp(comment, appId) && String(comment.body ?? "").split("\n")[0] === AGENT_DECISION);
  return opener < 0 ? -1 : comments.findLastIndex((comment, index) => index > opener && isDecisionComment({ comment, lastEditedAt: null, lastEditorId: null }, humans));
};

const elaboratedBody = (comments, appId, body, humans, splitRecorded = false) => {
  const after = overrideAt(comments, appId, humans);
  return comments.some((comment, index) => index > after && isElaboration(comment, appId) && String(comment.body).split("\n")[1] === bodyVersion(body) && (!splitRecorded || carriesSplit(comment.body)));
};
const flagsOf = (laneBody, verdict) => {
  const found = String(laneBody ?? "")
    .split("\n")
    .filter((line) => line.startsWith("Flags: "));
  const lines = found.length === 1 ? found[0].slice(7).split(",").map((flag) => flag.trim()) : null;
  const typed = typedFlags(verdict);
  if (typed === null) {
    return lines;
  }
  if (found.length > 1 || (lines !== null && lines.join() !== "none" && !knownFlags(lines))) {
    return null;
  }
  const flags = [...new Set([...typed, ...(lines ?? []).filter((flag) => flag !== "none")])];
  return flags.length > 0 ? flags : ["none"];
};

export function isThin({ body, laneBody, verdict }) {
  const reasons = [];
  if (flagsOf(laneBody, verdict)?.includes("intent")) {
    reasons.push("the triage flagged intent: no exact outcome");
  }
  if (!String(body ?? "").split("\n").some((line) => line.trimStart().startsWith(TASK))) {
    reasons.push("the body has no task list: no checkable criteria");
  }
  return { thin: reasons.length > 0, reasons };
}

export function splitOf({ body, laneBody, verdict, labels, admission, rules, webHosts }) {
  if (!confirmedOnly(labels) || flagsOf(laneBody, verdict)?.join() !== "none") {
    return null;
  }
  const items = taskItems(body, rules["task-list"]);
  const unrunnable = unrunnableCriteria(body, rules["task-list"], webHosts);
  const { found } = unrunnable;
  const moved = found.map(({ n }) => n);
  const owned = ownedLines(items, moved);
  const leftBehind = items.some(({ line }, index) => owned.has(line) && !moved.includes(index + 1));
  if (found.length === 0 || leftBehind || found.length === items.length || admission !== `${ADMIT_MARKER}\n${refusalText(unrunnableReason(unrunnable))}`) {
    return null;
  }
  return { count: items.length, items: found.map(({ n, kind }) => ({ n, kind, text: items[n - 1].text })) };
}

const splitStays = (labels, comments, appId) => (admissionParked(labels, comments, appId) ? null : `is not parked at ${CONFIRMED} by the lanes App's admission`);

export function searchTerms(title) {
  const words = String(title ?? "")
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter((word) => word.length >= 4 && !["repo", "user", "author", "label", "private", "public", "type", "state", "with", "from", "that", "this"].includes(word));
  return [...new Set(words)].slice(0, 4);
}

const normalTitle = (title) =>
  String(title ?? "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, " ")
    .trim();

const monitorKey = (key) => typeof key === "string" && readMarker(`<!-- factory-monitor key=${key} fp=${"0".repeat(16)} -->`)?.key === key;

function monitorDuplicate(issue, item) {
  if (item?.user?.id !== ACTIONS_BOT_ID || item.pull_request || item.state !== "open" || !Number.isInteger(item.number) || item.number === issue.number) {
    return null;
  }
  const key = readMarker(item.body)?.key;
  if (!monitorKey(key)) {
    return null;
  }
  const title = normalTitle(issue.title);
  const named = String(issue.title ?? "").includes(key) || String(issue.body ?? "").includes(key);
  return named || (title !== "" && normalTitle(item.title) === title) ? { number: item.number, key } : null;
}

async function candidates(github, repository, issue, trusted) {
  const terms = searchTerms(issue.title);
  if (terms.length === 0) {
    return { candidates: [], monitor_duplicates: [] };
  }
  const found = [];
  const monitor = [];
  for (const kind of ["is:issue", "is:pr is:merged"]) {
    const q = encodeURIComponent(`repo:${repository} ${kind} ${terms.join(" OR ")}`);
    const answer = await github("GET", `/search/issues?q=${q}&per_page=${CANDIDATES}`);
    for (const item of answer?.items ?? []) {
      const match = monitorDuplicate(issue, item);
      if (match !== null && !monitor.some((seen) => seen.number === match.number)) {
        monitor.push(match);
      }
      if (item?.number !== issue.number && Number.isInteger(item?.number) && trusted(item.user?.id) && !found.some((seen) => seen.number === item.number)) {
        found.push({
          number: item.number,
          kind: item.pull_request ? "pull request" : "issue",
          title: String(item.title ?? ""),
          state: item.state ?? null,
          state_reason: item.state_reason ?? null,
          closed_at: item.closed_at ?? null,
        });
      }
    }
  }
  return { candidates: found, monitor_duplicates: monitor };
}

export function sizeSplitSettings(rules) {
  const section = rules?.["size-split"] ?? {};
  const known = ["on-decline", "max-parts"];
  const onDecline = section["on-decline"] ?? "subset";
  const maxParts = section["max-parts"] ?? 10;
  if (typeof section !== "object" || Array.isArray(section) || !Object.keys(section).every((key) => known.includes(key)) || !["subset", "park"].includes(onDecline) || !Number.isInteger(maxParts) || maxParts < 2 || maxParts > 99) {
    throw new Error("admission-rules.json `size-split` holds only `on-decline` (subset or park) and `max-parts` (2 to 99)");
  }
  return { onDecline, maxParts };
}

export const SIZE_DECLINE_MARKER = "<!-- intake-triage size-split-decline -->";
const DECLINES = {
  "not-human": "a listed human did not file it, and a split copies only a listed human's text",
  "few-lines": "its trusted text holds fewer than 2 task-list lines, even with intake's elaboration",
  "no-split": "no split into whole changes was found, either by task-list line or by the targets the lines name",
  "bad-split": "the proposed split of its task-list lines did not cover each line exactly once in 2 or more parts",
  "bad-subset": "the proposed target groups were not text copied from its task-list lines, each target named once and inside no other target",
  "no-type": "its Issue Type is not one admission takes, so its sub-issues would take none",
  unbuilt: "a part's done-when checks a plugin that no part before it creates and the default branch does not hold, so no lane run could build that part",
};
const declineMarker = (code) => SIZE_DECLINE_MARKER.replace(" -->", ` reason=${code} -->`);

const ROUTING_LABELS = [HOST_RUN, ATTENDED];

const CREATES =
  /\b(?:add|adds|added|create|creates|created|new|scaffold|scaffolds|scaffolded|introduce|introduces|introduced|exist|exists|write|writes|generate|generates|generated|move|moves|moved|rename|renames|renamed|extract|extracts|extracted|port|ports|ported)\b/i;
const PLUGIN_NAME = "[a-z0-9][a-z0-9-]*";
const KEBAB = "[a-z0-9]+(?:-[a-z0-9]+)+";
const PLUGIN_PATTERNS = [
  new RegExp(`(?:^|[^\\w./-])plugins/(${PLUGIN_NAME})`, "g"),
  new RegExp(`\`(${PLUGIN_NAME})\`\\s+[Pp]lugin\\b`, "g"),
  new RegExp(`\\b[Pp]lugin\\s+\`(${PLUGIN_NAME})\``, "g"),
];
const BARE = new RegExp(`(?:^|\\s)(${KEBAB})\\s+[Pp]lugin\\b`, "g");
const LEADING = new RegExp(`^\`?(${KEBAB})\`?(?=\\s)`);

export const quotedNames = (texts) => new Set(texts.flatMap((text) => [...String(text).matchAll(new RegExp(`\`(${KEBAB})\``, "g"))].map(([, name]) => name)));

export function namedUnits(text, quoted = new Set()) {
  const units = new Set();
  for (const pattern of PLUGIN_PATTERNS) {
    for (const [, name] of text.matchAll(pattern)) {
      units.add(`plugins/${name}`);
    }
  }
  for (const [, name] of text.matchAll(BARE)) {
    if (quoted.has(name)) {
      units.add(`plugins/${name}`);
    }
  }
  const leading = LEADING.exec(text)?.[1];
  if (leading !== undefined && quoted.has(leading)) {
    units.add(`plugins/${leading}`);
  }
  return [...units].sort();
}

export function baseHolds(base) {
  let stems = null;
  const walk = (dir, into) => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      if (entry.name === ".git" || entry.name === "node_modules") {
        continue;
      }
      into.add(entry.name.replace(/\.[^.]*$/, ""));
      if (entry.isDirectory()) {
        walk(join(dir, entry.name), into);
      }
    }
    return into;
  };
  return (unit) => {
    if (existsSync(join(base, unit))) {
      return true;
    }
    const name = /^plugins\/([^/]+)$/.exec(unit)?.[1];
    if (name === undefined) {
      return false;
    }
    stems ??= walk(base, new Set());
    return stems.has(name);
  };
}

export function unbuiltPart({ parts, order }, texts, absent, quoted) {
  const missing = new Set(absent);
  const before = (part, seen = new Set()) => {
    for (const [a, b] of order) {
      if (b === part && !seen.has(a)) {
        seen.add(a);
        before(a, seen);
      }
    }
    return seen;
  };
  const made = (part) => parts[part - 1].flatMap((n) => (CREATES.test(texts[n - 1]) ? namedUnits(texts[n - 1], quoted) : []));
  for (const [index, items] of parts.entries()) {
    const built = new Set([index + 1, ...before(index + 1)].flatMap(made));
    const checked = items.filter((n) => !CREATES.test(texts[n - 1])).flatMap((n) => namedUnits(texts[n - 1], quoted));
    const units = [...new Set(checked)].filter((unit) => missing.has(unit) && !built.has(unit));
    if (units.length > 0) {
      return { part: index + 1, units };
    }
  }
  return null;
}

async function postDecline({ github, base, appId, body, code, log }) {
  const head = `${declineMarker(code)}\n${bodyVersion(body)}\n`;
  if ((await paginate(github, `${base}/comments`)).some((item) => byApp(item, appId) && String(item.body ?? "").startsWith(head))) {
    log(`elaborate: ${base} already says why it is not split (${code})`);
    return;
  }
  await github("POST", `${base}/comments`, {
    body: `${head}**Not split at intake (owner Q93).** This issue stays parked at \`status: ready\`: ${DECLINES[code]}. No person is asked to act and no hold label is added. The split settings are \`size-split\` in \`.github/actions/resolve-config/admission-rules.json\`.\n\n<sub>Automated by the lanes App, once per reason and body version.</sub>`,
  });
  log(`elaborate: ${base} says why it is not split (${code})`);
}

export async function applySizeDecline({ github, repository, number, appId, context, log = console.log }) {
  const base = `/repos/${repository}/issues/${number}`;
  const issue = await github("GET", base);
  if (!Object.hasOwn(DECLINES, context?.size_decline) || issue.pull_request || issue.state !== "open" || String(issue.body ?? "") !== context?.issue?.body) {
    log(`elaborate: #${number} changed or closed since the decline was chosen; nothing written`);
    return { outcome: "skipped" };
  }
  await postDecline({ github, base, appId, body: issue.body, code: context.size_decline, log });
  return { outcome: "declined" };
}

const admissionComment = (comments, appId) => comments.find((comment) => byApp(comment, appId) && String(comment.body ?? "").startsWith(ADMIT_MARKER))?.body;

export function sizeSplitPending(comments, appId) {
  const prefix = `${ADMIT_MARKER}\nNot admitted to the issue lane yet: `;
  const body = String(admissionComment(comments, appId) ?? "");
  return body.startsWith(prefix) && body.slice(prefix.length).replace(/\.$/, "").split("; ").some((reason) => SPLIT_PENDING.has(reason));
}

const ownSplit = (comments, appId) => {
  const comment = comments.find((item) => byApp(item, appId) && splitRecord(item.body) !== null);
  return comment ? { comment, record: splitRecord(comment.body) } : null;
};

async function selectSizeSplit({ github, repository, number, issue, comments, humans, appId, startedAt, splitConfig, note }) {
  if (!sizeSplitPending(comments, appId)) {
    return null;
  }
  const decline = (why) => {
    note(`#${number} stays parked for its size split: ${why}`);
    return { elaborate: false, reason: `parked for its size split, not split: ${why}` };
  };
  const visible = (code, why) => ({ ...decline(why), elaborate: true, context: { version: 1, size_decline: code, issue: issueContext(number, issue) } });
  const lane = laneComment(comments, startedAt);
  if (lane === null) {
    return decline("no single intake lane comment from this run");
  }
  if (String(issue.body ?? "").startsWith(SPLIT_CHILD_MARKER)) {
    return decline("it is a sub-issue a split filed, which never splits again");
  }
  if (!humans.has(issue.user?.id)) {
    return visible("not-human", "a listed human did not file it");
  }
  const own = ownSplit(comments, appId);
  if ((own?.record.filed.length ?? 0) > 0) {
    return decline("the lanes App already split it");
  }
  if (own === null && (issue.sub_issues_summary?.total ?? 0) > 0) {
    return decline("it already has sub-issues");
  }
  const split = splitTaskLines(await specOf(github, repository, number), humans, splitConfig().rules["task-list"], appId, () => splitConfig().webHosts);
  const { lines } = split;
  if (lines.length < 2) {
    const why = `its trusted text holds ${lines.length} task-list line(s), and a split needs at least 2`;
    return elaboratedBody(comments, appId, issue.body, humans) ? visible("few-lines", why) : { thin: `fewer than 2 trusted task-list lines for its size split: ${why}` };
  }
  const { rules, held } = splitConfig();
  const texts = lines.map((line) => taskText(line, rules["task-list"]));
  const quoted = quotedNames([issue.body, ...texts]);
  const named = new Set(texts.flatMap((text) => namedUnits(text, quoted)));
  const absent = held ? [...named].filter((unit) => !held(unit)).sort() : [];
  return {
    elaborate: true,
    reason: `Size large, waiting on its split into sub-issues; ${lines.length} trusted task-list lines`,
    context: {
      version: 1,
      size_split: { items: lines.map((text, index) => ({ n: index + 1, text })), digest: splitDigest(split), max_parts: sizeSplitSettings(rules).maxParts, absent },
      issue: issueContext(number, issue),
      triage: String(lane.body),
    },
  };
}

export async function selectElaboration({ github, repository, number, humans, appId, startedAt, splitConfig, statusOf, verdict, note = () => {} }) {
  const base = `/repos/${repository}/issues/${number}`;
  const issue = await github("GET", base);
  const no = (reason) => ({ elaborate: false, reason });
  if (issue.pull_request || issue.state !== "open") {
    return no("not an open issue");
  }
  if (!authorAdmitted(issue, humans, appId)) {
    return no("the author is neither a listed human nor the lanes App");
  }
  const labels = statusOf ? await statusOf(number, labelNames(issue)) : labelNames(issue);
  if (labels.includes(NEEDS_HUMAN)) {
    return no(`a person holds it (${NEEDS_HUMAN})`);
  }
  const comments = await paginate(github, `${base}/comments`);
  const sized = await selectSizeSplit({ github, repository, number, issue, comments, humans, appId, startedAt, splitConfig, note });
  if (sized !== null && sized.thin === undefined) {
    return sized;
  }
  const lane = laneComment(comments, startedAt);
  if (lane === null) {
    return no("no single intake lane comment from this run");
  }
  const { thin, reasons } = sized?.thin ? { thin: true, reasons: [sized.thin] } : isThin({ body: issue.body, laneBody: lane.body, verdict });
  const split = thin ? null : splitOf({ body: issue.body, laneBody: lane.body, verdict, labels, admission: admissionComment(comments, appId), ...splitConfig() });
  if (elaboratedBody(comments, appId, issue.body, humans, split !== null)) {
    return no("the lanes App already elaborated this body");
  }
  if (!thin && split === null) {
    return no("not thin, and no done-when items to split off");
  }
  const stays = split === null ? null : splitStays(labels, comments, appId);
  if (stays !== null) {
    return no(stays);
  }
  const { kept } = await selectTrustedIssueComments({ github, repository, issueNumber: number, ids: humans });
  return {
    elaborate: true,
    reason: split === null ? reasons.join("; ") : `held for done-when items ${split.items.map(({ n }) => n).join(", ")}, which a lane run cannot perform`,
    context: {
      version: 1,
      issue: issueContext(number, issue),
      thin: reasons,
      split,
      attended: { ...(splitConfig().attended ?? {}) },
      triage: String(lane.body),
      comments: kept.map(({ comment }) => ({ author: comment.user?.login ?? "", created_at: comment.created_at ?? null, body: String(comment.body ?? "") })),
      ...(await candidates(github, repository, issue, (id) => humans.has(id) || (appId !== undefined && id === appId))),
    },
  };
}

const isText = (value) => typeof value === "string";
const list = (value, key, check) => {
  if (!Array.isArray(value) || value.length > LIMITS[key] || !value.every(check)) {
    throw new Error(`\`${key}\` must be a list of at most ${LIMITS[key]}`);
  }
  return value;
};

function externalOf(value, classes) {
  const keys = ["state", "repo", "class", "what"];
  if (value === null || typeof value !== "object" || Array.isArray(value) || Object.keys(value).sort().join() !== [...keys].sort().join() || !keys.every((key) => isText(value[key]))) {
    throw new Error(`\`external\` must hold exactly ${keys.join(", ")}, each a string`);
  }
  if (!EXTERNAL_KINDS.has(value.state)) {
    throw new Error(`\`external.state\` must be one of ${[...EXTERNAL_KINDS].join(", ")}`);
  }
  if (value.state === "iac" && !REPO.test(value.repo)) {
    throw new Error("an `iac` external state names its repository as owner/name");
  }
  if (value.state === "manual" && (!Object.hasOwn(classes, value.class) || value.what.trim() === "")) {
    throw new Error(`a \`manual\` external state names one of the attended classes (${Object.keys(classes).join(", ") || "none configured"}) and what the step is`);
  }
  return value;
}

export function validateOutput(output, known, split = null, classes = {}, monitor = []) {
  const keys = ["exact", "outcome", "criteria", "dependencies", "related", "questions", "sources", "split", "external"];
  if (output === null || typeof output !== "object" || Array.isArray(output) || Object.keys(output).sort().join() !== [...keys].sort().join()) {
    throw new Error(`the elaboration must hold exactly ${keys.join(", ")}`);
  }
  if (typeof output.exact !== "boolean" || !isText(output.outcome)) {
    throw new Error("`exact` must be a boolean and `outcome` a string");
  }
  let criteria = list(output.criteria, "criteria", (item) => isText(item) && item.trim() !== "");
  const dependencies = list(output.dependencies, "dependencies", isText);
  const sources = list(output.sources, "sources", isText);
  const related = list(
    output.related,
    "related",
    (item) => item && Number.isInteger(item.number) && RELATIONS.has(item.relation) && isText(item.note) && Object.keys(item).length === 3,
  ).filter((item) => known.has(item.number));
  for (const { number, key } of (Array.isArray(monitor) ? monitor : []).filter((entry) => entry !== null && typeof entry === "object")) {
    if (Number.isInteger(number) && monitorKey(key) && !related.some((item) => item.number === number)) {
      related.push({ number, relation: "duplicate", note: `factory-monitor incident key=${key}` });
    }
  }
  let questions = list(
    output.questions,
    "questions",
    (item) => item && [item.question, item.recommended, item.basis].every((text) => isText(text) && text.trim() !== "") && STOP_REASONS.includes(item.stop_reason) && Object.keys(item).length === 4,
  );
  let moved = list(output.split, "split", Number.isInteger);
  let exact = output.exact;
  const closing = exact ? related.filter((item) => item.relation !== "related") : [];
  if (exact && closing.length === 0) {
    if ((split === null && criteria.length === 0) || questions.length > 0 || output.outcome.trim() === "") {
      throw new Error("an exact elaboration states the outcome and its criteria, and asks nothing");
    }
  } else if (exact) {
    exact = false;
    criteria = [];
    moved = [];
    const close = {
      question: `Should this issue close? The elaboration found ${closing.map((item) => `#${item.number} (${item.relation})`).join(", ")}.`,
      recommended: "Close it if that change covers this issue; otherwise record what is still left to do.",
      basis: closing.map((item) => (item.note.trim() === "" ? `#${item.number}` : `#${item.number}: ${item.note}`)).join("; "),
      stop_reason: "intent",
    };
    questions = [close, ...questions].slice(0, LIMITS.questions);
  } else if (questions.length === 0) {
    throw new Error("an elaboration that is not exact asks at least one question");
  }
  if (!exact && !questions.every((item) => item.stop_reason === "none")) {
    criteria = [];
  }
  if (exact && split !== null) {
    const sorted = (numbers) => [...numbers].sort((a, b) => a - b).join();
    if (criteria.length > 0 || sorted(moved) !== sorted(split.items.map(({ n }) => n)) || moved.length >= split.count) {
      throw new Error("a split moves exactly the held done-when items, leaves the rest, and drafts no criteria");
    }
  } else if (moved.length > 0) {
    throw new Error("only an exact elaboration of a held issue moves done-when items");
  }
  const external = exact || criteria.length > 0 ? externalOf(output.external, classes) : EXTERNAL_NONE;
  return { exact, outcome: output.outcome, criteria, dependencies, related, questions, sources, split: moved, external };
}

export const agentSettled = (output) => !output.exact && output.criteria.length > 0 && output.questions.length > 0 && output.questions.every((item) => item.stop_reason === "none");

export function agentDecisionBody(output, body) {
  return [
    AGENT_DECISION,
    bodyVersion(body),
    ...output.questions.map((item, index) => `${index + 1}. ${line(item.question)}\n   ANSWER: ${line(item.recommended)} Basis: ${line(item.basis)}\n   ${reasonLine(item.stop_reason)}`),
    "",
    "<sub>Agent decision by the lanes App. Each question's stop reason is `none`: the cited evidence settles it and no intent, design, security or cost question is open. `**Decision recorded.**` from a listed human overrides it.</sub>",
  ].join("\n");
}

export function externalLine({ state, repo, class: kind, what }) {
  if (state === "iac") {
    return `${EXTERNAL_STATE}iac (${line(repo)})`;
  }
  return state === "manual" ? `${EXTERNAL_STATE}manual (${kind}: ${line(what)})` : `${EXTERNAL_STATE}none`;
}

const breakLinks = (text) =>
  text
    .replaceAll("@", "@​")
    .replaceAll(/(#|GH-)(?=\d)/gi, "$1​")
    .replaceAll("://", ":/​/")
    .replaceAll(/www\./gi, "www​.");

export function line(text) {
  const out = String(text).replaceAll(/\s+/g, " ").trim().slice(0, TEXT_MAX);
  return breakLinks(out.replaceAll("<", "&lt;").replaceAll(/[[\]()]/g, "\\$&"));
}

export function titleLine(text) {
  return breakLinks(String(text).replaceAll(/\s+/g, " ").trim());
}

export const DECISION_REPLY = "**Decision recorded.** <answer>";

export function render(output, { body, checks = [], retriage = false, agent: opened = false } = {}) {
  const parts = [REFINE_MARKER, ...(body === undefined ? [] : [bodyVersion(body)]), ...(output.split.length > 0 ? [splitItemsLine(output.split)] : []), "**Elaboration.** A read-only run explored this repository, searched its issues and pull requests, and read the allowed docs to draft what follows. On an issue a listed human filed, it counts as the issue's spec once posted, while unedited; it is still model text, so check it.", ""];
  const section = (title, items) => {
    if (items.length > 0) {
      parts.push(`**${title}**`, "", ...items, "");
    }
  };
  if (output.outcome.trim() !== "") {
    parts.push(`**Intended outcome:** ${line(output.outcome)}`, "");
  }
  if (output.split.length > 0) {
    parts.push(`**Split.** ${movedLine(output.split)} This issue keeps the rest of its done-when.`, "");
    section("Not done by the lane: checks a person runs", checks.map(quoted));
  }
  const agent = opened && agentSettled(output);
  if (output.exact || agent) {
    section("Acceptance criteria", output.criteria.map((item) => `${TASK}${line(item)}`));
    if (output.external) {
      parts.push(externalLine(output.external), "");
    }
  }
  section("Dependencies", output.dependencies.map((item) => `- ${line(item)}`));
  section("Related work", output.related.map((item) => `- #${item.number} (${item.relation}): ${line(item.note)}`));
  section(
    "Open questions",
    output.questions.map((item, index) => `${index + 1}. ${line(item.question)}\n   RECOMMENDED: ${line(item.recommended)} Basis: ${line(item.basis)}\n   ${reasonLine(item.stop_reason)}`),
  );
  section("Sources read", output.sources.map((item) => `- ${line(item)}`));
  if (!output.exact && !agent) {
    parts.push("To answer, post a comment that starts with this line:", "", "```", DECISION_REPLY, "```", "");
  }
  parts.push(
    agent ? ELABORATION_FOOTERS.agent : !output.exact ? ELABORATION_FOOTERS.questions : retriage ? ELABORATION_FOOTERS.retriage : ELABORATION_FOOTERS.confirm,
  );
  return parts.join("\n");
}

const quoted = (text) =>
  text
    .trimEnd()
    .split("\n")
    .map((row) => `> ${row.replaceAll("<", "&lt;").replaceAll("@", "@​")}`)
    .join("\n");

const movedLine = (moved) =>
  moved.length === 1
    ? `Done-when item ${moved[0]} of the issue body needs a person: it is a check a person runs, listed below, and the lane does not do it.`
    : `Done-when items ${[...moved].sort((a, b) => a - b).join(", ")} of the issue body need a person: they are checks a person runs, listed below, and the lane does not do them.`;

export function movedTexts(body, taskList, moved) {
  const lines = String(body).split("\n");
  const items = taskItems(body, taskList);
  return moved
    .filter((n) => !moved.some((m) => m !== n && items[m - 1].more.includes(items[n - 1].line)))
    .map((n) => [lines[items[n - 1].line].trimStart(), ...items[n - 1].more.map((index) => lines[index])].join("\n"));
}

export async function applyElaboration({ github, repository, number, appId, humans, rules, output, context, setStatus, statusOf, log = console.log }) {
  const base = `/repos/${repository}/issues/${number}`;
  const issue = await github("GET", base);
  const own = labelNames(issue);
  const labels = statusOf ? await statusOf(number, own) : own;
  const events = statusOf ? () => statusOf.events(number) : undefined;
  const skip = (why, redispatch = false) => {
    log(`elaborate: #${number} ${why}; nothing written${redispatch ? ", triage asked again" : ""}`);
    return { outcome: "skipped", redispatch };
  };
  const retriage = async () => {
    const moved = await setStatus(number, NEEDS_TRIAGE, { keepHold: true });
    return moved?.outcome === "held" ? skip(`is held by a person's Work status ${moved.state}`) : null;
  };
  if (issue.pull_request || issue.state !== "open") {
    return skip("is not an open issue");
  }
  if (labels.includes(NEEDS_HUMAN)) {
    return skip(`is held by ${NEEDS_HUMAN}`);
  }
  if (String(issue.title ?? "") !== context?.issue?.title || String(issue.body ?? "") !== context?.issue?.body) {
    return skip("changed while the model ran", true);
  }
  const comments = await paginate(github, `${base}/comments`);
  if (elaboratedBody(comments, appId, issue.body, humans, output.split.length > 0)) {
    return skip("is already elaborated");
  }
  if (output.split.length > 0) {
    if (splitStays(labels, comments, appId) !== null) {
      return skip(`is no longer parked by the lanes App's admission alone`);
    }
    const held = await retriage();
    if (held) {
      return held;
    }
    await github("POST", `${base}/comments`, { body: render(output, { body: issue.body, checks: movedTexts(issue.body, rules["task-list"], output.split), retriage: true }) });
    log(`elaborate: #${number} split; items ${output.split.join(", ")} listed as checks a person runs, ${CONFIRMED} lifted and triage asked again`);
    return { outcome: "split", redispatch: true };
  }
  let agent = false;
  const kind = () => (agent ? "settled by an agent decision" : "exact");
  const post = async (retriage = false) => {
    if (agent) {
      await github("POST", `${base}/comments`, { body: agentDecisionBody(output, issue.body) });
    }
    return github("POST", `${base}/comments`, { body: render(output, { body: issue.body, retriage, agent }) });
  };
  const agentMay = async () => {
    if (carried(labels, DECISION_LABELS) && (await decisionStays(github, base, comments, appId, events)) !== null) {
      return false;
    }
    const spec = await specOf(github, repository, number);
    const elaboration = { body: render(output, { body: issue.body, agent: true }), lastEditedAt: null, author: { __typename: "Bot", databaseId: appId } };
    return spec.commentCount + 2 <= SPEC_COMMENTS && countedElaboration({ ...spec, comments: [...spec.comments, elaboration] }, humans, appId) === elaboration;
  };
  const untrusted = async () => {
    const spec = await specOf(github, repository, number);
    const elaboration = { body: render(output, { body: issue.body, retriage: true, agent }), lastEditedAt: null, author: { __typename: "Bot", databaseId: appId } };
    if (spec.commentCount < SPEC_COMMENTS && hasTrustedCriteria({ ...spec, comments: [...spec.comments, elaboration] }, humans, rules["task-list"], appId)) {
      return false;
    }
    await post();
    log(`elaborate: #${number} is ${kind()}; no text admission counts holds a task list yet, so the labels stay and no triage is asked`);
    return true;
  };
  const settled = (redispatch) => ({ outcome: agent ? "agent-decided" : "exact", redispatch });
  const exactStays = async (why) => {
    await post();
    log(`elaborate: #${number} is ${kind()}; ${why}`);
    return settled(false);
  };
  const exactRetriage = async (why) => {
    if (await untrusted()) {
      return settled(false);
    }
    const held = await retriage();
    if (held) {
      return held;
    }
    await post(true);
    log(`elaborate: #${number} is ${kind()}; ${why}`);
    return settled(true);
  };
  if (!output.exact) {
    const hold = PERSON_HOLDABLE.find((name) => labels.includes(name));
    const personHold = hold && newestLabeler(await (events ? events() : paginate(github, `${base}/events`)), [hold]) !== appId;
    agent = agentSettled(output) && !personHold && overrideAt(comments, appId, humans) < 0 && (await agentMay());
    if (!agent) {
      const fieldHeld = personHold && statusOf && (await statusOf.state(number)) !== null;
      if (!carried(labels, DECISION_LABELS) && !fieldHeld) {
        await setStatus(number, "needs-owner-decision");
      }
      await post();
      log(`elaborate: #${number} is not exact; it waits at ${NEEDS_DECISION} with recommended answers`);
      return { outcome: "needs-decision", redispatch: false };
    }
  }
  if (admissionParked(labels, comments, appId)) {
    return exactRetriage(`${CONFIRMED} lifted and triage asked again`);
  }
  const decisionHold = carried(labels, DECISION_LABELS);
  if (!decisionHold) {
    if (!labels.includes(READY) || labels.includes(AGENT_READY)) {
      return exactStays("no needs-decision to lift and nothing awaits admission");
    }
    return exactRetriage("triage asked again so admission reads the criteria");
  }
  const stays = await decisionStays(github, base, comments, appId, events);
  if (stays !== null) {
    return exactStays(`${stays}, so it stays`);
  }
  return exactRetriage(`${NEEDS_DECISION} lifted and triage asked again`);
}

export function renderSplit(record) {
  const rows = record.parts.map((items, index) => {
    const after = record.order.filter(([, b]) => b === index + 1).map(([a]) => a);
    const child = record.filed[index];
    const what = record.groups ? `every task-list line, scoped to ${record.groups[index].map((name) => `\`${name}\``).join(", ")}` : `task-list ${items.length === 1 ? "line" : "lines"} ${items.join(", ")}`;
    return `- Part ${index + 1}: ${what}${after.length > 0 ? `, after part ${after.join(", ")}` : ""}${child === undefined ? "" : `: #${child}`}`;
  });
  return [
    SIZE_SPLIT_MARKER,
    renderSplitRecord(record),
    `**Split at intake (owner Q93).** This issue is Size Large, so its done-when is split into ${record.parts.length} sub-issues, each holding its task-list lines as written.${record.filed.length === 0 ? " Filing them now." : ""}`,
    "",
    ...rows,
    "",
    "<sub>Automated split by the lanes App. Admission waits on this issue while a sub-issue is open; work-unblock closes it as completed once every sub-issue is closed as completed by a merge or a listed human and its done-when is covered.</sub>",
  ].join("\n");
}

const here = (url, repository) => String(url ?? "").toLowerCase().endsWith(`/repos/${repository}`.toLowerCase());

async function filedChildren(github, repository, base, appId) {
  const timeline = (await paginate(github, `${base}/timeline`)).map((event) => (event?.event === "cross-referenced" ? event.source?.issue : null));
  return [...(await paginate(github, `${base}/sub_issues`)), ...timeline].filter(
    (item) =>
      item &&
      !item.pull_request &&
      item.user?.id === appId &&
      here(item.repository_url, repository) &&
      Number.isInteger(item.number) &&
      Number.isInteger(item.id) &&
      String(item.body ?? "").startsWith(SPLIT_CHILD_MARKER),
  );
}

async function blockOn({ github, repository, issue, blocker, log }) {
  const path = `/repos/${repository}/issues/${issue.number}/dependencies/blocked_by`;
  if ((await paginate(github, path)).some((item) => item?.id === blocker.id)) {
    return true;
  }
  try {
    await github("POST", path, { issue_id: blocker.id });
    return true;
  } catch (error) {
    if (!(error instanceof GitHubError && error.status === 422)) {
      throw error;
    }
    log(`::warning title=elaborate::GitHub refused the edge #${issue.number} blocked by #${blocker.number}`);
    return false;
  }
}

export async function applySizeSplit({ github, repository, number, appId, humans, rules, webHosts, output, context, statusOf, log = console.log, note = () => {} }) {
  const base = `/repos/${repository}/issues/${number}`;
  const issue = await github("GET", base);
  const settings = sizeSplitSettings(rules);
  const skip = async (why, code = null) => {
    log(`elaborate: #${number} ${why}; nothing filed`);
    note(`#${number} stays parked for its size split: ${why}`);
    if (code !== null) {
      await postDecline({ github, base, appId, body: issue.body, code, log });
    }
    return { outcome: "skipped", children: [] };
  };
  if (issue.pull_request || issue.state !== "open" || !Number.isInteger(issue.id)) {
    return skip("is not an open issue");
  }
  if ((statusOf ? await statusOf(number, labelNames(issue)) : labelNames(issue)).includes(NEEDS_HUMAN)) {
    return skip(`is held by ${NEEDS_HUMAN}`);
  }
  const type = issue.type?.name;
  if (![...rules.types, ...rules["types-under-parent"], ...rules["types-parent-if-present"]].includes(type)) {
    return skip(`its Issue Type ${type ?? "none"} is not one admission takes, so its parts would take none`, "no-type");
  }
  if (String(issue.title ?? "") !== context?.issue?.title || String(issue.body ?? "") !== context?.issue?.body || String(issue.body ?? "").startsWith(SPLIT_CHILD_MARKER)) {
    return skip("changed while the model ran");
  }
  const split = splitTaskLines(await specOf(github, repository, number), humans, rules["task-list"], appId, webHosts);
  const { lines } = split;
  const digest = splitDigest(split);
  if (digest !== context.size_split?.digest) {
    return skip("its trusted task-list lines changed while the model ran");
  }
  const own = ownSplit(await paginate(github, `${base}/comments`), appId);
  let record;
  let commentId;
  if (own !== null) {
    record = own.record;
    commentId = own.comment.id;
    if (record.filed.length > 0) {
      return skip("is already split");
    }
    const every = lines.map((_, index) => index + 1);
    const problem =
      record.groups === undefined
        ? partitionProblem({ parts: record.parts, order: record.order }, lines.length, settings.maxParts)
        : (subsetProblem({ groups: record.groups, order: record.order }, lines, settings.maxParts, rules["task-list"]) ?? (isDeepStrictEqual(record.parts, record.groups.map(() => every)) ? null : "parts"));
    if (record.items !== digest || problem !== null) {
      return skip("its split record no longer matches its trusted task-list lines");
    }
    log(`elaborate: #${number} resumes the split its record holds`);
  } else {
    const shaped = output !== null && typeof output === "object" && !Array.isArray(output);
    const { groups = [], ...byLine } = shaped ? output : {};
    const noParts = shaped && Array.isArray(output.parts) && output.parts.length === 0;
    if (noParts && Array.isArray(groups) && groups.length > 0) {
      if (settings.onDecline !== "subset") {
        return skip("the lines split only by target, and size-split on-decline is park", "no-split");
      }
      const problem = subsetProblem({ groups, order: output.order }, lines, settings.maxParts, rules["task-list"]);
      if (problem !== null) {
        return skip(`the model's target split is not one: ${problem}`, "bad-subset");
      }
      const every = lines.map((_, index) => index + 1);
      record = { items: digest, parts: groups.map(() => every), order: output.order, filed: [], groups };
    } else {
      const problem = partitionProblem(shaped ? byLine : output, lines.length, settings.maxParts);
      if (problem !== null) {
        return skip(`the model's split is not one: ${problem}`, noParts ? "no-split" : "bad-split");
      }
      const absent = context.size_split?.absent;
      const texts = lines.map((line) => taskText(line, rules["task-list"]));
      const unbuilt = unbuiltPart(output, texts, Array.isArray(absent) ? absent : [], quotedNames([issue.body, ...texts]));
      if (unbuilt !== null) {
        log(`elaborate: #${number} part ${unbuilt.part} checks ${JSON.stringify(unbuilt.units)}`);
        return skip(`part ${unbuilt.part} checks a file, plugin or unit that no part before it creates and the default branch does not hold`, "unbuilt");
      }
      record = { items: digest, parts: output.parts, order: output.order, filed: [] };
    }
    commentId = (await github("POST", `${base}/comments`, { body: renderSplit(record) }))?.id;
    if (!Number.isInteger(commentId)) {
      throw new Error("the split comment came back with no id");
    }
  }
  const filed = await filedChildren(github, repository, base, appId);
  const linked = new Set((await paginate(github, `${base}/sub_issues`)).map((item) => item?.id));
  const children = [];
  const routing = ROUTING_LABELS.filter((name) => labelNames(issue).includes(name));
  for (const [index, items] of record.parts.entries()) {
    const source = items.some((n) => n > split.human) ? split.source : null;
    const scope = record.groups ? `\n${SCOPE_PREFIX}${record.groups[index].join(", ")}` : "";
    const body = `${splitChildHeader(number, index + 1, record.parts.length, source, scope !== "")}\n${items.map((n) => lines[n - 1]).join("\n")}${scope}`;
    let child = filed.find((item) => item.body === body);
    if (child === undefined) {
      const title = `${titleLine(issue.title).slice(0, 230)} - part ${index + 1} of ${record.parts.length}`;
      child = await github("POST", `/repos/${repository}/issues`, { title, body, type, ...(routing.length > 0 ? { labels: routing } : {}) });
      if (!Number.isInteger(child?.number) || !Number.isInteger(child?.id)) {
        throw new Error("a sub-issue came back with no number or id");
      }
      if (child.type?.name !== type) {
        log(`::warning title=elaborate::#${child.number} came back without Issue Type ${type}; admission refuses it until one is set`);
      }
      log(`elaborate: #${number} filed #${child.number} for part ${index + 1}`);
    }
    const lacking = routing.filter((name) => !labelNames(child).includes(name));
    if (lacking.length > 0) {
      await github("POST", `/repos/${repository}/issues/${child.number}/labels`, { labels: lacking });
    }
    if (!linked.has(child.id)) {
      await github("POST", `${base}/sub_issues`, { sub_issue_id: child.id });
    }
    children.push(child);
  }
  let lost = 0;
  const edge = async (args) => {
    const stands = await blockOn({ github, repository, log, ...args });
    lost += stands ? 0 : 1;
    return stands;
  };
  for (const [a, b] of record.order) {
    await edge({ issue: children[b - 1], blocker: children[a - 1] });
  }
  const first = children.filter((_, index) => !record.order.some(([, b]) => b === index + 1));
  const last = children.filter((_, index) => !record.order.some(([a]) => a === index + 1));
  for (const blocker of (await paginate(github, `${base}/dependencies/blocked_by`)).filter((item) => item?.state === "open" && Number.isInteger(item.id))) {
    for (const child of first) {
      await edge({ issue: child, blocker });
    }
  }
  for (const dependent of await paginate(github, `${base}/dependencies/blocking`)) {
    if (!here(dependent?.repository_url, repository) || dependent.pull_request || !Number.isInteger(dependent.number)) {
      log(`elaborate: #${number} leaves a blocked item outside this repository's issues as is`);
      continue;
    }
    let moved = true;
    for (const child of last) {
      moved = (await edge({ issue: dependent, blocker: child })) && moved;
    }
    if (!moved) {
      continue;
    }
    try {
      await github("DELETE", `/repos/${repository}/issues/${dependent.number}/dependencies/blocked_by/${issue.id}`);
    } catch (error) {
      if (!(error instanceof GitHubError && error.status === 404)) {
        throw error;
      }
    }
  }
  if (lost > 0) {
    const why = `GitHub refused ${lost} blocked-by edge(s), so the split is left unfinished for the next triage to retry`;
    log(`elaborate: #${number} ${why}`);
    note(`#${number} stays parked for its size split: ${why}`);
    return { outcome: "incomplete", children: [] };
  }
  record.filed = children.map((child) => child.number);
  await github("PATCH", `/repos/${repository}/issues/comments/${commentId}`, { body: renderSplit(record) });
  log(`elaborate: #${number} split into ${record.filed.map((child) => `#${child}`).join(", ")}`);
  return { outcome: "split", children: record.filed };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const env = process.env;
  const summary = (text) => (env.GITHUB_STEP_SUMMARY ? appendFileSync(env.GITHUB_STEP_SUMMARY, `${text}\n`) : console.log(text));
  try {
    if (env.KILL_SWITCH !== "proceed") {
      console.log("elaborate: the kill switch did not answer proceed; nothing read or written");
      writeOutputs({ elaborate: "false", redispatch: "false" });
    } else {
      if (!NUMBER.test(env.ISSUE_NUMBER ?? "")) {
        throw new Error(`ISSUE_NUMBER must be a positive number, not '${env.ISSUE_NUMBER}'`);
      }
      const number = Number(env.ISSUE_NUMBER);
      const repository = env.GITHUB_REPOSITORY;
      const { humans, logins } = loadTrustedList(env.TRUSTED_ACTORS_PATH);
      const appId = logins.get(LANES_APP_LOGIN);
      const rules = () => loadRules(`${env.BASE_PATH}/.github/actions/resolve-config/admission-rules.json`);
      if (process.argv[2] === "--select") {
        const startedAt = Date.parse(env.STARTED_AT ?? "");
        if (!Number.isFinite(startedAt)) {
          throw new Error("STARTED_AT is not a time");
        }
        const { attendedClassesFromBase, issueLaneWebHostsFromBase } = await import(new URL("../../actions/resolve-config/resolve-config.mjs", import.meta.url).href);
        const github = createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL });
        const held = baseHolds(env.BASE_PATH);
        const splitConfig = () => ({ rules: rules(), webHosts: issueLaneWebHostsFromBase(env), attended: attendedClassesFromBase(env), held });
        const result = await selectElaboration({ github, repository, number, humans, appId, startedAt, splitConfig, statusOf: statusReader({ env, github, repository }), verdict: env.VERDICT, note: summary });
        if (result.elaborate) {
          writeFileSync(env.CONTEXT_PATH, `${JSON.stringify(result.context, null, 2)}\n`);
        }
        console.log(`elaborate: #${number} ${result.elaborate ? "is elaborated" : "is not elaborated"} (${result.reason})`);
        writeOutputs({ elaborate: String(result.elaborate), mode: result.context?.size_split ? "size-split" : result.context?.size_decline ? "size-decline" : "elaborate" });
      } else if (process.argv[2] === "--apply") {
        const context = JSON.parse(readFileSync(env.CONTEXT_PATH, "utf8"));
        if (context?.issue?.number !== number) {
          throw new Error("the context is for another issue");
        }
        const github = createGitHub({ token: env.GH_TOKEN, apiUrl: env.GITHUB_API_URL });
        const raw = () => JSON.parse(readFileSync(env.ELABORATION_PATH, "utf8")).output;
        if (context.size_decline) {
          await applySizeDecline({ github, repository, number, appId, context });
          writeOutputs({ redispatch: "false", children: "" });
        } else if (context.size_split) {
          const { issueLaneWebHostsFromBase } = await import(new URL("../../actions/resolve-config/resolve-config.mjs", import.meta.url).href);
          const webHosts = () => issueLaneWebHostsFromBase(env);
          const result = await applySizeSplit({ github, repository, number, appId, humans, rules: rules(), webHosts, output: raw(), context, statusOf: statusReader({ env, github, repository }), note: summary });
          writeOutputs({ redispatch: "false", children: result.children.join(" ") });
        } else {
          const known = new Set((context.candidates ?? []).map((item) => item.number));
          const output = validateOutput(raw(), known, context.split ?? null, context.attended ?? {}, context.monitor_duplicates ?? []);
          const { set: setStatus } = await statusWriter({ env, github, repository });
          const statusOf = statusReader({ env, github, repository });
          const result = await applyElaboration({ github, repository, number, appId, humans, rules: rules(), output, context, setStatus, statusOf });
          writeOutputs({ redispatch: String(result.redispatch), children: "" });
        }
      } else {
        throw new Error("pass --select or --apply");
      }
    }
  } catch (error) {
    console.log(`::error title=elaborate::${String(error?.message ?? error).replaceAll(/[\r\n%]/g, " ")}`);
    process.exitCode = 1;
  }
}
