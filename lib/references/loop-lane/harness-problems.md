# Harness problem reporting and wall-clock pacing

Owner contract for unattended harness/environment problem reporting (`U12`) and wall-clock pacing (`G1`) across loop lanes (`work-loop`, `babysit-loop`), plugins, CI legs, and unattended launches.

## Harness problem reporting

Item and PR escalations (role label + machine-marked comment + `.claude/lane-escalations/*.json`) cover decisions tied to a single work item or PR. Task or environment defects that do not belong to one backlog item (missing plugin script, broken credential, stale/unreadable rate-limit snapshot, proxy refusal, hook misbehavior, or a tool returning empty output without an error) go to the shared local sink through `lib/report-harness-problem.sh`:

- **Writer helper:** `bash lib/report-harness-problem.sh --lane <lane> --kind <kind> --summary "<detail>" [--tool <path-or-tool>] [--repo <owner/repo>] [--bridge-findings-buffer] [--jsonl-out <path>]`
  - Enforces schema alignment (`loop-lane/harness-problems@1` + structured `harness-problem.v1` entries), scrubs credentials and control characters, caps entries at `<=300` characters, writes atomically (refusing symlinks), registers `/.claude/lane-problems/` in `$(git rev-parse --git-common-dir)/info/exclude`, and retains the newest 20 files per lane.
- **Path:** `.claude/lane-problems/<UTC-stamp>-<lane>.json` (`YYYYMMDDTHHMMSSZ`), optionally bridged to `<git-common-dir>/findings-buffer/findings.jsonl` (`--bridge-findings-buffer`).
- **Unified reader:** `bash lib/report-harness-problem.sh read [--root <dir>] [--lane <lane>]` aggregates `.claude/lane-problems/*.json` across every worktree of the clone together with `<git-common-dir>/findings-buffer/findings.jsonl`.
- **Schema** (aligned with `melodic-software/ci-workflows` `run-result.v1.json` `harnessProblems` and `harness-problem.v1`: max 10 concise entries, <=300 characters each, control characters stripped):

```json
{
  "schema": "loop-lane/harness-problems@1",
  "lane": "work-loop",
  "repo": "<owner>/<repo>",
  "written_at": "<UTC ISO-8601>",
  "harnessProblems": [
    "<kind>: <concise detail naming path or tool>"
  ],
  "problems": [
    {
      "schema": "harness-problem.v1",
      "category": "tool-missing|network-sandbox|auth-credential|silent-failure|checkout-drift|timeout|other",
      "kind": "<kind>",
      "tool": "<path or tool>",
      "silentFailure": false,
      "summary": "<concise detail, <=300 chars>",
      "runId": "<optional run id>",
      "stage": "<optional stage>",
      "lane": "work-loop",
      "repo": "<owner>/<repo>",
      "recordedAt": "<UTC ISO-8601>"
    }
  ]
}
```

- **Standard `<kind>` prefixes:** `missing_file`, `broken_credential`, `silent_tool_failure`, `hook_misbehavior`, `env_mismatch` (plus `harness-problem.v1` categories `tool-missing`, `network-sandbox`, `auth-credential`, `silent-failure`, `checkout-drift`, `timeout`, `other`).
- **Retention & visibility:** retain the newest 20 `*-<lane>.json` files per lane; surface non-zero counts, never the text, in the cycle report. `/work-items:attend-queue` and `/harness-ops:observability` surface the unified feed (`.claude/lane-problems/*.json` + bridged `findings-buffer/findings.jsonl`) as report-only `[harness]` rows. Never write secrets or raw tokens into a problem record, and never post its text to a tracker.

## Wall-clock pacing

Unattended lanes and deadline-bounded runs should not run blind to elapsed time:

- Inject concrete budget metadata at launch (`started_at`, `deadline_at`, remaining minutes, and `max_turns` when enforced) so the agent has both the clock and the ceiling.
- Check wall-clock time via `date -u` between items, PRs, or major workflow stages whenever running under a cycle, lock, or leg timeout budget.
- Prioritize verified completion cleanly within the budget rather than cutting verification short; parallelize independent subagents when behind schedule.
