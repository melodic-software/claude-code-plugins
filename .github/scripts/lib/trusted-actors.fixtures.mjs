import { readFileSync } from "node:fs";
import { join } from "node:path";

import { REPO_ROOT } from "./github-repo-root.mjs";

const CAPTURED_LIST_COMMITS = new URL("./fixtures/standards-list-commits.json", import.meta.url);
export function listCommits(date) {
  const commits = JSON.parse(readFileSync(CAPTURED_LIST_COMMITS, "utf8"));
  if (date !== undefined) commits[0].commit.committer.date = date;
  return commits;
}

export const TRUSTED_LIST = join(
  REPO_ROOT,
  ".shared-files/standards/components/trusted-actors/trusted-actors.json",
);
