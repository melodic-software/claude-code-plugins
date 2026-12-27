import { cpSync, readFileSync } from "node:fs";
import { join } from "node:path";

import { repoPath } from "../lib/github-repo-root.mjs";

export const RULE_BUNDLE_DIR = ".github/scripts/pr-merge";
export const RULE_BUNDLE_MANIFEST = `${RULE_BUNDLE_DIR}/rule-bundle.json`;
export const RULE_BUNDLE_FILES = JSON.parse(readFileSync(repoPath(RULE_BUNDLE_MANIFEST), "utf8"));

export function copyRuleBundle(dir) {
  for (const file of RULE_BUNDLE_FILES) {
    cpSync(repoPath(`${RULE_BUNDLE_DIR}/${file}`), join(dir, file));
  }
}
