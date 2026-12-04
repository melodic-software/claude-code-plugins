# Posting lanes and overlapping runs

Record for the loop-lane [confirm-then-record pattern](README.md#confirm-then-record). Lists each lane with an external write and what prevents overlapping runs from passing a check-then-act dedupe. Read from `.github/workflows/*.yml` on the default branch. Surface formatting: [`lane-output-format.md`](lane-output-format.md).

**Recheck trigger**: a workflow is added or changes `concurrency:` or write permissions. Marks: **concurrency** (workflow/job group), **claim** (atomic claim), **uncovered** (safe without serialization; rationale in [`posting-lanes-details.md`](posting-lanes-details.md)).

## Workflow lanes

| Lane (workflow) | External writes | Mark |
| --- | --- | --- |
| `work-resolve-issue` | PR, issue comment | concurrency: `work-resolve-issue-<issue>-<is agent-ready label>`, `cancel-in-progress: false` |
| `intake-triage` | issue labels, comments; `apply-verdict` also sets Work status, Size, Complexity, Uncertainty | concurrency: `intake-triage-<issue>`; `apply-verdict`: `intake-apply-verdict-<issue>` |
| `pr-unblock-<activity>` (via `pr-run-activity-write`) | PR comments, pushes, checks | concurrency: `pr-pipeline-write-<pr>`, `queue: max`; wrapper: `pr-unblock-<activity>-<pr>` |
| `pr-refine` (via `pr-run-activity-write`) | pushes, checks | concurrency: `pr-pipeline-write-<pr>`, `queue: max`; wrapper: `pr-refine-<activity>-<pr>` |
| `pr-unblock-dispatch`, `pr-dispatch-feedback` | start `pr-unblock-<activity>` / `pr-refine` runs | concurrency: `pr-unblock-dispatch`; `pr-dispatch-feedback-<head sha>` |
| `pr-review-hosted`, `pr-review-security-hosted` | review comments, check | concurrency: `<workflow>-<pr>`, `cancel-in-progress: true` |
| `pr-verify` | read-only token at job level | concurrency (per PR or head sha); not verified to post |
| `pr-require-checks` | statuses, linkage comment/label (`check-contract`), contract re-runs (`actions: write`) | uncovered; [details](posting-lanes-details.md#pr-require-checks) |
| `pr-run-activity-write` (reusable) | caller's writes | covered by caller group; [details](posting-lanes-details.md#pr-run-activity) |
| `pr-run-activity-read` (reusable) | check run, patch artifact for `apply-patch` | concurrency: caller group + `pr-pipeline-write-<pr>` (`queue: max`); [details](posting-lanes-details.md#pr-run-activity) |
| `pr-merge` | merge | concurrency: `pr-merge`, `queue: max` |
| `release-generate-dependabot-changelog-fragments` | fragment commit | concurrency: `dependabot-fragments` |
| `maintenance-audit-lane-runs`, `maintenance-audit-test-selection` | audit report | concurrency: own named group (write job only for second) |
| `maintenance-file-upstream-drift-issues` | files issues (`file` job only) | concurrency: `maintenance-file-upstream-drift-issues` |
| `maintenance-file-recurring-issues`, `maintenance-monitor-signals` | files/edits/closes issues & comments | concurrency: workflow name, `cancel-in-progress: false` |
| `post-merge-file-demotion-issues` | alert issue or comment | concurrency: per workflow, event and head sha |
| `post-merge-test-mutation` | one PR comment on surviving/uncovered mutants (`report` job) | concurrency: `post-merge-test-mutation-<head sha>`, `cancel-in-progress: false`; [details](posting-lanes-details.md#post-merge-and-release) |
| `release-publish-plugins` | release commit/branch/PR, auto-merge | concurrency: `release-plugins`; [details](posting-lanes-details.md#post-merge-and-release) |
| `intake-reenter` | Work status, marked release/reply comments, starts `intake-triage` | concurrency: `intake-reenter-<issue>`, `queue: max` + claims; [details](posting-lanes-details.md#intake-reenter) |
| `work-unblock` | Work status, `attended`, label cleanups, comments, triggers `work-resolve-issue` | concurrency: `work-unblock-label-unblocked`, `cancel-in-progress: false`; [details](posting-lanes-details.md#work-unblock) |
| `pr-run-plugin-evals`, `maintenance-check-links-online` (standards-synced), `post-merge-detect-silent-revert`, `post-merge-select-mutation-range`, `pr-test-platforms` | none (read-only token) | not a posting lane |

## Local loop lanes

Local loop lane concurrency and claim partitions (`work-loop`, `attend-queue`, `babysit-loop`, telemetry comment, escalation record/marker): [`posting-lanes-local.md`](posting-lanes-local.md).

No follow-up issue is filed because every uncovered row documents why overlap cannot cause harm.
