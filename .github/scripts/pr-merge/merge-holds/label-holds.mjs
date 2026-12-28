import { readFileSync } from "node:fs";

import { runYqJson } from "./policy-files.mjs";

export const TRACKER_BINDING_PATH = "config/work-items.yaml";

export function trackerBindingText(path) {
  const text = readFileSync(path, "utf8");
  if (!String(path).endsWith(".yaml")) {
    return text;
  }
  try {
    return runYqJson(text, ".tracker");
  } catch (error) {
    throw new Error(`yq could not read ${path}: ${error.code ?? error.message}`);
  }
}

function checkMappings(entries) {
  for (const [key, value] of entries) {
    if (typeof (value ?? {}) !== "object" || Array.isArray(value)) {
      throw new Error(`${TRACKER_BINDING_PATH}: ${key} is not a mapping`);
    }
  }
}

export function humanGatedLabel(tracker) {
  const roles = tracker?.config?.role_labels;
  checkMappings([
    ["tracker", tracker],
    ["tracker.config", tracker?.config],
    ["tracker.config.role_labels", roles],
  ]);
  const value = roles?.["human-gated"] ?? "needs-human";
  const label = typeof value === "string" ? value.trim() : "";
  if (["", ".", ".."].includes(label) || /[\p{Cc},"]/u.test(value)) {
    throw new Error(
      `${TRACKER_BINDING_PATH}: tracker.config.role_labels.human-gated is not a label`,
    );
  }
  return label;
}

export const DO_NOT_MERGE = "do-not-merge";

export const OUTSIDE_ACTOR_LABEL = "security: outside-actor";

export const UNTRUSTED_LABEL = "provenance: untrusted";
export const UNTRUSTED_LABELS = Object.freeze([UNTRUSTED_LABEL]);

export const PR_VERIFY_FAILED_LABEL = "pr-verify-failed";

// BEGIN merge-hold-labels MERGE_HOLD_LABELS: https://github.com/melodic-software/claude-code-plugins/blob/main/lib/merge-hold-labels.json
export const MERGE_HOLD_LABELS = Object.freeze([
  "do-not-merge",
  "pr-verify-failed",
  "security: outside-actor",
]);
// END merge-hold-labels MERGE_HOLD_LABELS: https://github.com/melodic-software/claude-code-plugins/blob/main/scripts/sync-hold-floor.py

export function heldLabels(labels, holds) {
  const names = new Set(
    labels.map((label) =>
      String((typeof label === "string" ? label : label?.name) ?? "").toLowerCase(),
    ),
  );
  return holds.filter((hold) => names.has(hold.toLowerCase()));
}

const isListLabel = (label) =>
  typeof label === "string" &&
  !["", "null", "Null", "NULL", "~"].includes(label.trim()) &&
  !/\p{Cc}/u.test(label);

export function mergeHoldLabels(tracker) {
  checkMappings([
    ["tracker", tracker],
    ["tracker.config", tracker?.config],
  ]);
  const listed = tracker?.config?.merge_hold_labels ?? [];
  if (!Array.isArray(listed) || !listed.every(isListLabel)) {
    throw new Error(
      `${TRACKER_BINDING_PATH}: tracker.config.merge_hold_labels is not a list of labels`,
    );
  }
  const extra = listed.map((label) => label.trim());
  const known = new Set(MERGE_HOLD_LABELS.map((label) => label.toLowerCase()));
  return [...MERGE_HOLD_LABELS, ...extra.filter((label) => !known.has(label.toLowerCase()))];
}

const NAMED_HOLDS = new Set([DO_NOT_MERGE, PR_VERIFY_FAILED_LABEL, OUTSIDE_ACTOR_LABEL]);

export function labelHolds(labels, tracker, number) {
  if (!Array.isArray(labels)) {
    throw new Error("the labels are not a list");
  }
  const unread = new Set();
  const setting = (read, fallback) => {
    try {
      return read(tracker);
    } catch (error) {
      unread.add(
        `#${number} is held: ${error.message}. Correct it on the base branch with a merge outside the queue, then re-queue to merge.`,
      );
      return fallback;
    }
  };
  const gated = setting(humanGatedLabel);
  const listed = setting(mergeHoldLabels, MERGE_HOLD_LABELS);
  const held = new Set(heldLabels(labels, [...listed, gated].filter(Boolean)));
  return [
    ...unread,
    held.has(DO_NOT_MERGE) &&
      `#${number} carries the '${DO_NOT_MERGE}' label; the merge queue removes it. Remove the label and re-queue to merge.`,
    held.has(gated) &&
      `#${number} carries '${gated}'; the merge queue removes it. Removing the label approves this pull request; re-queue it to merge.`,
    held.has(PR_VERIFY_FAILED_LABEL) &&
      `#${number} carries '${PR_VERIFY_FAILED_LABEL}': pr-verify failed its head, and a pr-verify pass removes the label, at a new commit or at the same head: once a trusted person edits the body, and only trusted people have edited it since the fail, that head is judged again, so a fail on the body or the issues it links needs only the body fixed, no new commit. The merge queue removes it; re-queue it once the label is off.`,
    held.has(OUTSIDE_ACTOR_LABEL) &&
      `#${number} carries '${OUTSIDE_ACTOR_LABEL}': someone outside the organization wrote on it, and only a person removes the label. Re-queue it once the label is off.`,
    ...listed
      .filter(
        (label) =>
          held.has(label) &&
          !NAMED_HOLDS.has(label.toLowerCase()) &&
          label.toLowerCase() !== gated?.toLowerCase(),
      )
      .map(
        (label) =>
          `#${number} carries '${label}', a hold label${MERGE_HOLD_LABELS.includes(label) ? "" : " of the tracker binding (config.merge_hold_labels)"}; the merge queue removes it. Remove the label and re-queue to merge.`,
      ),
  ].filter(Boolean);
}
