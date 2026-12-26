import { spawnSync } from "node:child_process";

import { repoPath } from "../lib/github-repo-root.mjs";

export const CHANGELOG_FIXTURE = repoPath(
  "plugins/harness-ops/skills/changelog/evals/fixtures/changelog-sample.md",
);
export const LEDGER_FIXTURE = repoPath(
  "plugins/harness-ops/skills/changelog/evals/fixtures/ledger-marker.md",
);

export function stageChangelogStatusScript() {
  const rel = "plugins/harness-ops/skills/changelog/scripts/changelog-status.sh";
  const res = spawnSync(
    "bash",
    [repoPath("scripts/ensure-assembled-plugins.sh"), "--resolve", rel],
    {
      cwd: repoPath(""),
      encoding: "utf8",
    },
  );
  if (res.status !== 0 || !res.stdout.trim()) {
    throw new Error(
      `ensure-assembled-plugins.sh failed (status ${res.status}): ${res.stderr?.trim() || "empty output"}`,
    );
  }
  return res.stdout.trim();
}
