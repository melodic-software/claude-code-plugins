import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

import { fetchAtPin } from "./ci-workflows-at-pin.mjs";
import { repoPath } from "./github-repo-root.mjs";
import { tempDir } from "./github-test-helpers.mjs";

const LOCK = ".github/workflows/actions.lock";
const LIBRARY = ".github/actions/setup-api-budget/api-budget.bash";
const LOCKED_COMMIT =
  /^ {4}'melodic-software\/ci-workflows@main':\n(?: {8}.*\n)*? {8}commit: 'sha1-([0-9a-f]{40})'$/m;

export function lockedCommit(lock) {
  const [, commit] = LOCKED_COMMIT.exec(lock) ?? [];
  if (commit) return commit;
  throw new Error(
    `${LOCK} names no commit for melodic-software/ci-workflows@main, so this suite cannot load the code it takes from there. Fix: run \`git checkout origin/main -- ${LOCK}\`, then \`gh actions-lock --no-narrow --no-interactive\`, and commit the lock file. Not a fix: a commit written into this script, or a copy of that code.`,
  );
}

export async function writeApiBudgetLibrary(file) {
  writeFileSync(
    file,
    await fetchAtPin(lockedCommit(readFileSync(repoPath(LOCK), "utf8")), LIBRARY),
  );
  return file;
}

export const apiBudgetLibrary = () =>
  writeApiBudgetLibrary(join(tempDir("api-budget-library-"), "api-budget.bash"));

export const apiBudgetEnv = async () => ({
  API_BUDGET_SCRIPT: await apiBudgetLibrary(),
  API_BUDGET_FORMAT: "notice",
});

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href)
  await writeApiBudgetLibrary(process.argv[2]);
