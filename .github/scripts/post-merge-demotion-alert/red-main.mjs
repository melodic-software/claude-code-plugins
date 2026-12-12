import { AGGREGATE_JOBS, GATE_ALIAS, GATE_CHECK } from "../maintenance-reconcile-lost-runs/infra-failure.mjs";

export const RED_MAIN_DEFAULTS = Object.freeze({
  "dry-run": true,
  "daily-cap": 3,
  "max-culprit-age-hours": 24,
  "confirm-wait-minutes": 55,
  remedy: "rollback",
});

const VALID = {
  "dry-run": (value) => typeof value === "boolean",
  "daily-cap": (value) => Number.isInteger(value) && value >= 0 && value <= 10,
  "max-culprit-age-hours": (value) => Number.isInteger(value) && value >= 1 && value <= 168,
  "confirm-wait-minutes": (value) => Number.isInteger(value) && value >= 0 && value <= 60,
  remedy: (value) => value === "rollback" || value === "fail-forward",
};

export const resolveRedMain = (leaf) =>
  Object.fromEntries(
    Object.entries(RED_MAIN_DEFAULTS).map(([key, value]) => [key, VALID[key](leaf?.[key]) ? leaf[key] : value]),
  );

const AGGREGATOR_STEP = "Aggregate hygiene results";
const BRANCH_WIDE_GATES = new Set(["gitleaks failed"]);

export const RENAMED_JOBS = Object.freeze({
  "mark-lanes": "Mark Lanes",
  "select-tests": "Select Tests",
  "lint-repo": "Lint Repo",
  "lint-repo-tree": "Lint Repo Tree",
  "lint-shell": "Lint Shell",
  "check-plugins": "Check Plugins",
  "check-catalog": "Check Catalog",
  "check-skills": "Check Skills",
  "test-bash": "Test Bash",
  "test-python": "Test Python",
  "test-node": "Test Node",
  "check-tests": "Check Tests",
  "check-hook-budget-windows": "Check Hook Budget Windows",
});
const JOB_NAME = /^([a-z-]+)( \(.*\))?$/;
export const checkName = (name) => {
  const match = JOB_NAME.exec(String(name));
  return match !== null && Object.hasOwn(RENAMED_JOBS, match[1]) ? `${RENAMED_JOBS[match[1]]}${match[2] ?? ""}` : name;
};

export const ALERT_FAILED = Object.freeze(["failure", "timed_out", "cancelled", "startup_failure", "action_required"]);

export function failingChecks(jobs, annotations = {}, { failed: conclusions = ["failure"], baseline = false, noFailedJobs = false } = {}) {
  const listed = jobs.filter((job) => conclusions.includes(job.conclusion));
  const failed = listed.some((job) => job.name === GATE_CHECK) ? listed.filter((job) => job.name !== GATE_ALIAS) : listed;
  const checks = noFailedJobs && failed.length === 0 ? ["pr-require-checks.yml: no failed jobs"] : [];
  for (const job of failed) {
    if (AGGREGATE_JOBS.has(job.name) && failed.length > 1) continue;
    const gates = (annotations[job.id] ?? [])
      .filter((a) => a.annotation_level === "failure" && (a.title ?? "").length > 0)
      .map((a) => a.title);
    const failedSteps = (Array.isArray(job.steps) ? job.steps : []).filter((step) =>
      ["failure", "timed_out", "cancelled"].includes(step.conclusion),
    );
    const unknownSteps = gates.length > 0 && failedSteps.length === 0;
    const name = checkName(job.name);
    if (gates.length === 0 || failedSteps.some((step) => step.name !== AGGREGATOR_STEP) || (unknownSteps && !baseline)) {
      checks.push(name);
    }
    for (const gate of gates) {
      if (!BRANCH_WIDE_GATES.has(gate)) checks.push(`${name}: ${gate}`);
    }
  }
  return [...new Set(checks)];
}

const intersect = (a, b) => a.filter((item) => b.includes(item));

export function confirm(first, latest) {
  if (!latest || latest.attempt < 2) {
    return { confirmed: false, reason: "no re-run of the failed jobs finished", checks: [] };
  }
  if (first.conclusion !== "failure") {
    return { confirmed: false, reason: `attempt 1 concluded ${first.conclusion}, not failure`, checks: [] };
  }
  if (latest.conclusion !== "failure") {
    return {
      confirmed: false,
      reason: `the re-run (attempt ${latest.attempt}) concluded ${latest.conclusion}, not failure`,
      checks: [],
    };
  }
  const checks = intersect(first.checks, latest.checks);
  if (checks.length === 0) {
    return { confirmed: false, reason: "the re-run failed, but in no check attempt 1 failed", checks: [] };
  }
  return { confirmed: true, reason: `attempts 1 and ${latest.attempt} both failed`, checks };
}

export function firstParentRange(base, head, commits, limit = 50) {
  const parentOf = new Map(commits.map((c) => [c.sha, c.parent]));
  const range = [];
  for (let at = head; at !== base; at = parentOf.get(at)) {
    if (!parentOf.has(at) || range.length >= limit) return null;
    range.unshift(at);
  }
  return range;
}

export function commitStatus(run, headChecks) {
  if (!run) return "untested";
  if (run.conclusion === "success") return "green";
  if (run.conclusion !== "failure") return "untested";
  const verdict = confirm(run.first, run.latest);
  return verdict.confirmed && intersect(verdict.checks, headChecks).length > 0 ? "red" : "red-unconfirmed";
}

export function attribute(base, range, statuses) {
  const status = (sha) => (sha === base ? "green" : (statuses[sha] ?? "untested"));
  const transitions = range.filter((sha, i) => status(sha) === "red" && status(i === 0 ? base : range[i - 1]) === "green");
  const untested = range.filter((sha) => status(sha) === "untested");
  if (transitions.length === 1) return { culprit: transitions[0], transitions, untested, reason: "" };
  return {
    culprit: null,
    transitions,
    untested,
    reason:
      transitions.length > 1
        ? `${transitions.length} merges each fail where their parent passes`
        : "no merge in the range fails where its parent passes on the evidence runs",
  };
}

export const isRevert = (message, labels = []) =>
  /^revert\b/i.test(message) || /This reverts commit [0-9a-f]{7,40}/.test(message) || labels.includes("auto-revert");

export function decide({ culprit, agentIdentity, config, now, revertsToday, culpritDecided, platformFault, revertApplies }) {
  if (config.remedy === "fail-forward") {
    return { decision: "fix-forward", reasons: ["the remedy is fail-forward: the fix issues repair main"] };
  }
  const reasons = [];
  if (!agentIdentity || (culprit.enqueuer ?? "").toLowerCase() !== agentIdentity.toLowerCase()) {
    reasons.push(`put in the merge queue by ${culprit.enqueuer || "an unknown actor"}, not the lanes App`);
  }
  const ageHours = (Date.parse(now) - Date.parse(culprit.mergedAt)) / 3_600_000;
  if (!Number.isFinite(ageHours)) {
    reasons.push("its merge time could not be read");
  } else if (ageHours >= config["max-culprit-age-hours"]) {
    reasons.push(`merged ${Math.floor(ageHours)} h ago, at or past max-culprit-age-hours (${config["max-culprit-age-hours"]})`);
  }
  if (isRevert(culprit.message, culprit.labels)) reasons.push("it is itself a revert");
  if (culpritDecided) reasons.push("an auto-revert of this merge was already decided");
  if (revertsToday >= config["daily-cap"]) {
    reasons.push(`${revertsToday} auto-reverts in the last 24 h reach daily-cap (${config["daily-cap"]})`);
  }
  if (platformFault) reasons.push(`a platform fault is suspected: ${platformFault}`);
  if (revertApplies === false) reasons.push("the revert does not apply cleanly to main's tip");
  if (revertApplies === null) reasons.push("whether the revert applies to main's tip could not be read");
  return { decision: reasons.length === 0 ? "auto-revert" : "fix-forward", reasons };
}

export const LOG_MARKER = "<!-- red-main-revert-log -->";
export const reportMarker = ({ runId, attempt, culprit, decision }) =>
  `<!-- red-main-report run=${runId} attempt=${attempt} culprit=${culprit ?? "none"} decision=${decision} -->`;
export const MARKER_PATTERN =
  /^<!-- red-main-report run=(\d+) attempt=(\d+) culprit=([0-9a-f]{40}|none) decision=(auto-revert|fix-forward|human|none) -->$/;

export const revertMarker = (sha) => `<!-- red-main-revert culprit=${sha} -->`;
const CULPRIT_MARKER_PATTERN = /<!-- red-main-revert culprit=([0-9a-f]{40}) -->/;
export const extractRevertCulprit = (body) => CULPRIT_MARKER_PATTERN.exec(String(body ?? ""))?.[1] ?? null;

export function countRevertsToday({ ownReverts = [], decided = [], since }) {
  const keys = new Set();
  for (const item of ownReverts) {
    if (!(Date.parse(item.created_at) > since)) continue;
    const sha = extractRevertCulprit(item.body);
    // Legacy revert PRs without a culprit marker fall back to PR number (conservative over-count during migration).
    keys.add(sha ? `sha:${sha}` : `pr:${item.number ?? item.id ?? item.created_at}`);
  }
  for (const marker of decided) {
    if (!(Date.parse(marker.at) > since)) continue;
    const sha = marker.match?.[3];
    keys.add(sha && sha !== "none" ? `sha:${sha}` : `run:${marker.match?.[1] ?? marker.at}`);
  }
  return keys.size;
}

export const noteMarker = ({ runId, attempt }) => `<!-- red-main-unreported-note run=${runId} attempt=${attempt} -->`;
const unreportedList = (unreported) => unreported.map((r) => `${r.url} at \`${r.sha.slice(0, 12)}\``).join(", ");
export const renderUnreportedNote = ({ run, unreported }) =>
  [
    noteMarker({ runId: run.id, attempt: run.attempt }),
    "",
    `${run.url}/attempts/${run.attempt} posts no report, so this note names the red full runs since the last green one with no report on this log (dropped, unconfirmed or skipped): ${unreportedList(unreported)}. The next confirmed report names them again and decides over their merges.`,
  ].join("\n");

const inert = (text) => String(text ?? "").replaceAll("`", "'").split("\n")[0];
const oneLine = (text, limit = 300) =>
  String(text ?? "")
    .replace(/[\r\n]+/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, limit);

const SUBJECT_PR = /\s*\(#(\d+)\)$/;

export function plannedRevert(culprit, decision, runUrl) {
  if (decision !== "auto-revert") return null;
  const subject = inert(culprit.message).replace(SUBJECT_PR, "");
  const pr = culprit.number ? `#${culprit.number}` : culprit.sha.slice(0, 12);
  return {
    branch: `red-main-revert/${culprit.sha.slice(0, 12)}`,
    command: `git revert --no-edit ${culprit.sha}`,
    title: `revert: ${subject}`,
    labels: ["auto-revert"],
    bodyMarker: revertMarker(culprit.sha),
    reinstate: `Reinstate ${pr} after its red-main revert`,
    notify: culprit.number ? `a comment on #${culprit.number} linking ${runUrl}` : "none: the merge names no pull request",
    merge: "Factory PR Pipeline Merge arms auto-merge into the merge queue once CI Status and Factory PR Pipeline pass",
  };
}

export function renderRevertCommitMessage({ culprit, runUrl, checks = [] }) {
  const subject = inert(culprit.message).replace(SUBJECT_PR, "");
  const checkList = checks.length > 0 ? checks.map((c) => inert(c)).join(", ") : "confirmed failure";
  return [
    `revert: ${subject}`,
    "",
    `This reverts commit ${culprit.sha}.`,
    "",
    `Failing run: ${runUrl}`,
    `Failing checks: ${checkList}`,
    revertMarker(culprit.sha),
  ].join("\n");
}

export function renderRevertPrBody({ culprit, run, verdict, record, log }) {
  const refIssue = record || log;
  const culpritRef = culprit.number ? `#${culprit.number} (\`${culprit.sha.slice(0, 12)}\`)` : `\`${culprit.sha}\``;
  const checks = (verdict?.checks ?? []).map((c) => `\`${inert(c)}\``).join(", ") || "confirmed failure";
  const lines = [
    revertMarker(culprit.sha),
    "",
    "## Summary",
    "",
    `Reverts ${culpritRef} after confirmed red-main run ${run.url}/attempts/${run.attempt}.`,
    "",
    "## Fix",
    "",
    `- Reverts commit \`${culprit.sha}\` cleanly against \`main\` using the Git Data API.`,
    `- Failing in both attempts: ${checks}.`,
    "",
    "## Verification",
    "",
    `- Confirmed failure on attempts 1 and ${run.attempt} (${verdict?.reason ?? "confirmed red"}).`,
    "- Clean revert tree verified with `git merge-tree --write-tree` before branch creation; required CI checks and the native merge queue gate landing.",
    "",
    "## Related",
    "",
    `- Failing run: ${run.url}/attempts/${run.attempt}`,
  ];
  if (culprit.number) lines.push(`- Reverted pull request: #${culprit.number}`);
  if (refIssue) lines.push("", `Refs: #${refIssue}`);
  return lines.join("\n");
}

export function renderCulpritNotification({ culprit, revertPrUrl, runUrl }) {
  return [
    `<!-- red-main-revert-notice culprit=${culprit.sha} -->`,
    "",
    `An automated red-main rollback opened ${revertPrUrl} for commit \`${culprit.sha.slice(0, 12)}\` after confirmed failing run ${runUrl}.`,
  ].join("\n");
}

export function renderReinstateIssue({ culprit, revertPrUrl, runUrl }) {
  const pr = culprit.number ? `#${culprit.number}` : culprit.sha.slice(0, 12);
  return {
    title: `Reinstate ${pr} after its red-main revert`,
    body: [
      `<!-- red-main-reinstate culprit=${culprit.sha} -->`,
      "",
      `Automated red-main rollback ${revertPrUrl} reverted ${pr} (\`${culprit.sha}\`) after confirmed failing run ${runUrl}.`,
      "",
      "Fix the underlying failure and re-land the change in a follow-up pull request.",
    ].join("\n"),
  };
}

export function renderRevertFailureEscalation({ culprit, revert, run, stage, error }) {
  const safeStage = oneLine(stage || "unknown", 60);
  const safeError = oneLine(error || "unknown error", 300);
  return [
    `<!-- red-main-revert-failed culprit=${culprit.sha} stage=${safeStage} -->`,
    "",
    `Automated rollback failed at stage \`${safeStage}\` for culprit \`${culprit.sha.slice(0, 12)}\`${culprit.number ? ` (#${culprit.number})` : ""} (branch \`${inert(revert?.branch ?? "")}\`, run ${run.url}/attempts/${run.attempt}).`,
    "",
    `- Error: ${safeError}`,
    "- Fallback: fix-forward / human follow-up is required; no merge-queue bypass was used.",
  ].join("\n");
}

function reportHeading(decision, config, execution) {
  if (!decision) return "no culprit";
  if (decision.decision !== "auto-revert") return "fixed forward, no revert";
  if (config["dry-run"]) return "the bot would auto-revert";
  if (execution?.status === "opened") return `auto-revert opened (#${execution.prNumber})`;
  if (execution?.status === "existing") return `auto-revert already open (#${execution.prNumber})`;
  if (execution?.status === "failed") return "auto-revert failed, escalated";
  return "auto-revert prepared";
}

function reportModeLine(decision, config, execution) {
  if (config["dry-run"]) return "Mode: dry-run; nothing was pushed, opened or merged.";
  if (execution?.status === "opened") return `Mode: live auto-revert; opened ${execution.prUrl} (#${execution.prNumber}).`;
  if (execution?.status === "existing") return `Mode: live auto-revert; reused existing revert ${execution.prUrl} (#${execution.prNumber}).`;
  if (execution?.status === "failed") {
    return `Mode: live auto-revert; rollback failed at \`${oneLine(execution.stage || "unknown", 60)}\` (${oneLine(execution.error || "unknown error", 300)}) and escalated to this log.`;
  }
  if (decision?.decision === "auto-revert") return "Mode: live auto-revert; queued for split push and publish jobs.";
  return "Mode: live auto-revert; no revert opened.";
}

export function renderReport({ run, verdict, base, range, attribution, culprit, decision, revert, config, record, unreported = [], execution = null }) {
  const lines = [
    reportMarker({
      runId: run.id,
      attempt: run.attempt,
      culprit: culprit?.sha,
      decision: decision?.decision ?? "none",
    }),
    "",
    `### Red main at \`${run.sha.slice(0, 12)}\`: ${reportHeading(decision, config, execution)}`,
    "",
    reportModeLine(decision, config, execution),
    "",
    `- Failing run: ${run.url}/attempts/${run.attempt} (${verdict.reason})`,
    `- Failing in both attempts: ${verdict.checks.map((c) => `\`${inert(c)}\``).join(", ")}`,
    `- Last green full run: ${base ? `\`${base.sha}\` (${base.url})` : "not found"}`,
  ];
  if (record) lines.push(`- Post-merge record: #${record}`);
  if (unreported.length > 0) {
    lines.push(
      `- Red full runs since the last green one with no report on this log (dropped, unconfirmed or skipped): ${unreportedList(unreported)}. ${range ? "Their merges are in this report's range, so this decision covers them." : "The range could not be read, so the fix issues cover their merges."}`,
    );
  }
  if (range) {
    lines.push("", "| Merge | Pull request | Queued by | Evidence | Status |", "|---|---|---|---|---|");
    for (const row of range) {
      lines.push(
        `| \`${row.sha.slice(0, 12)}\` | ${row.number ? `#${row.number}` : "none"} | ${inert(row.enqueuer) || "unknown"} | ${row.evidence ?? "none"} | ${row.status} |`,
      );
    }
  } else {
    lines.push("", "No culprit: the merges since the last green full run could not be read, or number more than 25.");
  }
  if (attribution && !attribution.culprit) {
    lines.push("", `No culprit: ${attribution.reason}.`);
    if (attribution.untested.length > 0) {
      lines.push(
        `To pin one, the bot would run the full suite at each untested merge (${attribution.untested.map((s) => `\`${s.slice(0, 12)}\``).join(", ")}) by dispatching pr-require-checks on a branch at that commit.`,
      );
    }
    lines.push("No revert pull request: the fix issues fix main forward.");
  }
  if (culprit && decision) {
    lines.push(
      "",
      `Culprit: \`${culprit.sha}\`${culprit.number ? ` (#${culprit.number})` : ""}, merged ${culprit.mergedAt}, fails where its parent passes.`,
    );
    if (decision.reasons.length > 0) {
      lines.push("", "No revert, because:", ...decision.reasons.map((r) => `- ${r}`), "", "The fix issues fix main forward.");
    }
  }
  if (revert) {
    lines.push(
      "",
      config["dry-run"] ? "The revert it would open:" : "Planned revert:",
      "",
      "```text",
      `branch:    ${revert.branch}`,
      `command:   ${revert.command}`,
      `title:     ${revert.title}`,
      `labels:    ${revert.labels.join(", ")}`,
      `body:      ${revert.bodyMarker}, Refs the culprit, the failing run and the evidence above`,
      `reinstate: an issue titled "${revert.reinstate}"`,
      `notify:    ${revert.notify}`,
      `merge:     ${revert.merge}`,
      "```",
    );
  }
  return lines.join("\n");
}
