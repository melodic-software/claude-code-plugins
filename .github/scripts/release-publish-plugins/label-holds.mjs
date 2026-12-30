import { readFileSync } from "node:fs";
import process from "node:process";

import { repoPath } from "../lib/github-repo-root.mjs";
import { print } from "../lib/step-runtime.mjs";
import {
  heldLabels,
  labelHolds,
  PR_VERIFY_FAILED_LABEL,
  TRACKER_BINDING_PATH,
  trackerBindingText,
} from "../pr-merge/merge-holds.mjs";

const tracker = JSON.parse(trackerBindingText(repoPath(TRACKER_BINDING_PATH)));
const { labels, number } = JSON.parse(readFileSync(0, "utf8"));
const queue = process.argv.includes("--queue");
const held =
  queue || !Array.isArray(labels)
    ? labels
    : labels.filter((label) => heldLabels([label], [PR_VERIFY_FAILED_LABEL]).length === 0);
for (const reason of labelHolds(held, tracker, number)) {
  print(reason);
}
