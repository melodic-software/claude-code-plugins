# Harness problem reporting and wall-clock pacing

Owner contract for unattended harness/environment problem reporting (`U12`) and wall-clock pacing (`G1`) across loop lanes (`work-loop`, `babysit-loop`), plugins, CI legs, and unattended launches.

## Harness problem reporting

Item and PR escalations (role label + machine-marked comment + `.claude/lane-escalations/*.json`) cover decisions tied to a single work item or PR. Task or environment defects that do not belong to one backlog item (missing plugin script, broken credential, stale/unreadable rate-limit snapshot, proxy refusal, hook misbehavior, or a tool returning empty output without an error) go to the shared local sink through `lib/report-harness-problem.sh`:

- **Writer helper:** plugins call the bundled copy, `"${CLAUDE_PLUGIN_ROOT}/lib/report-harness-problem.sh"`. Pass the detail through a quoted heredoc, in your own words. Never put it, or raw tool output, in a double-quoted argument, where the shell would run any `$(...)` or backtick in it:

  ```bash
  bash "${CLAUDE_PLUGIN_ROOT}/lib/report-harness-problem.sh" --lane <lane> --kind <kind> --bridge-findings-buffer --summary-stdin <<'EOF'
  <what failed, in your own words>
  EOF
  ```

  - `--summary-file <path>` reads the detail from a file written with the Write tool instead (a symlink or missing file is refused). Optional: `--tool <path-or-tool>`, `--root <checkout>` (when the lane runs outside the target repository), `--repo <owner/repo>`, `--run-id <id>`, `--stage <stage>`, `--keep <N>`, `--jsonl-out <path>`. `--help` prints the full usage.
  - Enforces schema alignment (`loop-lane/harness-problems@1` + structured `harness-problem.v1` entries), scrubs credentials and control characters, caps entries at `<=300` characters and `<lane>` at 64, writes atomically (refusing symlinks), registers `/.claude/lane-problems/` in `$(git rev-parse --git-common-dir)/info/exclude`, and retains the newest 20 files per lane.
- **Path:** `.claude/lane-problems/<UTC-stamp>-<NNNN>-<lane>.json` (stamp `YYYYMMDDTHHMMSSZ`; `<NNNN>` is a zero-padded sequence within that second), optionally bridged to `<git-common-dir>/findings-buffer/findings.jsonl` (`--bridge-findings-buffer`). A record written by hand, where the helper is unavailable, may omit `-<NNNN>`.
- **Unified reader:** `report-harness-problem.sh read [--root <dir>] [--lane <lane>] [--diagnostics-dir <dir>]` aggregates `.claude/lane-problems/*.json` across every worktree of the clone with the `harness-problem` rows of `<git-common-dir>/findings-buffer/findings.jsonl`, and emits a bridged problem once, matched by `obs_id`, so the same problem reported by two runs is two entries. The buffer's other rows (codify notes, scanner findings) are not harness problems and are skipped. `--diagnostics-dir` adds the `failures-*.jsonl` files of plugin-diagnostics.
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
      "obs_id": "<16 hex characters naming this report>",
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

- **Accepted `<kind>` values:** `missing_file`, `broken_credential`, `silent_tool_failure`, `hook_misbehavior`, `env_mismatch`, `timeout`, `other` (plus `harness-problem.v1` categories `tool-missing`, `network-sandbox`, `auth-credential`, `silent-failure`, `checkout-drift`).
- **Retention & visibility:** retain the newest 20 `*-<lane>.json` files per lane; surface non-zero counts, never the text, in the cycle report. `/work-items:attend-queue` and `/harness-ops:observability` surface the unified feed (`.claude/lane-problems/*.json` + bridged `findings-buffer/findings.jsonl`) as report-only `[harness]` rows. Never write secrets or raw tokens into a problem record, and never post its text to a tracker.

## Wall-clock pacing

Unattended lanes and deadline-bounded runs should not run blind to elapsed time:

- Inject concrete budget metadata at launch (`started_at`, `deadline_at`, `budget_minutes`, and `max_turns` when enforced) so the agent has both the clock and the ceiling.
- Check wall-clock time via `date -u` between items, PRs, or major workflow stages whenever running under a cycle, lock, or leg timeout budget.
- Prioritize verified completion cleanly within the budget rather than cutting verification short; parallelize independent subagents when behind schedule.
