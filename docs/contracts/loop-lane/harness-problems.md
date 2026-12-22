# Harness problem reporting and wall-clock pacing

Owner contract for unattended harness/environment problem reporting (`U12`) and wall-clock pacing (`G1`) across loop lanes (`work-loop`, `babysit-loop`) and unattended launches.

## Harness problem reporting

Item and PR escalations (role label + machine-marked comment + `.claude/lane-escalations/*.json`) cover decisions tied to a single work item or PR. Task or environment defects that do not belong to one backlog item (missing plugin script, broken credential, stale/unreadable rate-limit snapshot, proxy refusal, hook misbehavior, or a tool returning empty output without an error) go to a sibling local sink:

- **Path:** `.claude/lane-problems/<UTC-stamp>-<lane>.json` (`YYYYMMDDTHHMMSSZ`; ensure `/.claude/lane-problems/` is listed in `$(git rev-parse --git-common-dir)/info/exclude` alongside `/.claude/lane-escalations/`).
- **Schema** (aligned with `melodic-software/ci-workflows` `run-result.v1.json` `harnessProblems`: max 10 concise entries, <=300 characters each, control characters stripped):

```json
{
  "schema": "loop-lane/harness-problems@1",
  "lane": "work-loop",
  "repo": "<owner>/<repo>",
  "written_at": "<UTC ISO-8601>",
  "harnessProblems": [
    "<kind>: <concise detail naming path or tool>"
  ]
}
```

- **Standard `<kind>` prefixes:** `missing_file`, `broken_credential`, `silent_tool_failure`, `hook_misbehavior`, `env_mismatch`.
- **Retention & visibility:** retain the newest 20 `*-<lane>.json` files per lane; surface non-zero counts, never the text, in the cycle report. `/work-items:attend-queue` is the reader: it lists the records of every worktree of the clone as `[harness]` rows. Never write secrets or raw tokens into a problem record, and never post its text to a tracker.

## Wall-clock pacing

Unattended lanes and deadline-bounded runs should not run blind to elapsed time:

- Check wall-clock time via `date -u` between items, PRs, or major workflow stages whenever running under a cycle, lock, or leg timeout budget.
- Prioritize verified completion cleanly within the budget rather than cutting verification short; parallelize independent subagents when behind schedule.
