# Posting lanes and overlapping runs

Record for the loop-lane [confirm-then-record pattern](README.md#confirm-then-record). Lists each lane with an external write and what prevents overlapping runs from passing a check-then-act dedupe. Read from `.github/workflows/*.yml` on the default branch. Output formatting: [`lane-output-format.md`](lane-output-format.md).

**Recheck trigger**: a workflow is added or changes `concurrency:` or write permissions. Marks: **concurrency** (workflow/job group), **claim** (atomic claim), **uncovered** (safe without serialization; rationale in [`posting-lanes-details.md`](posting-lanes-details.md)).

## Workflow lanes

| Lane (workflow) | External writes | Mark |
| --- | --- | --- |
| `on-*` (callers of `ci-workflows` reusable workflows) | each job's `permissions:` in its file (issue labels/comments, pushes, PR reviews/comments, merge) | concurrency: each file's per-PR, per-issue or repo-wide group ([Concurrency](../pr-pipeline.md#concurrency)) |
| `on-ad-hoc-agent` (standards-synced caller of `ci-workflows/ad-hoc-agent.yml`) | verified branches and PRs via OIDC broker in `draft-pr`/`pr` modes | concurrency: enforced inside `ci-workflows/.github/workflows/ad-hoc-agent.yml` (`ad-hoc-lane-<capability>-<base-branch>` for `draft-pr`/`pr`, `ad-hoc-lane-<capability>-<run_id>` for `readonly`/`verify`, `cancel-in-progress: false`) |
| `pr-check-contract` | linkage comment | concurrency: per PR, `cancel-in-progress: false` |
| `pr-require-checks` | cancels superseded merge-group runs (`clean-merge-group-zombies` job) | uncovered; [details](posting-lanes-details.md#pr-require-checks) |
| `release-generate-dependabot-changelog-fragments` | fragment commit | concurrency: `dependabot-fragments` |
| `maintenance-file-upstream-drift-issues` | files issues (`file` job only) | concurrency: `maintenance-file-upstream-drift-issues` |
| `maintenance-file-recurring-issues` | files/edits/closes issues & comments | concurrency: workflow name, `cancel-in-progress: false` |
| `file-demotion-issues` | alert issue or comment | concurrency: per workflow, event and head sha |
| `report-refused-trigger` job in `file-demotion-issues`, `on-claude-code-release` and `upstream-apply-changelog` | one issue per workflow and refused account, with comments | concurrency: `report-refused-trigger-file-demotion-issues`, `queue: max`; in the other two, the workflow's own group |
| `on-mutation-tests` | one sticky PR or issue comment on mutation findings (`publish-mutation-report` job) | concurrency: `on-mutation-tests`, `cancel-in-progress: false`; [details](posting-lanes-details.md#post-merge-and-release) |
| `release-publish-plugins` | release commit/branch/PR, auto-merge | concurrency: `release-plugins`; [details](posting-lanes-details.md#post-merge-and-release) |
| `pr-run-plugin-evals` | eval-pair record comment on the PR in compare mode (`compare-record` job) | concurrency: `compare-prepare` in `eval-compare-prepare-<pr>`, `queue: max`; each later stage in `eval-compare-<pr>-<sha256 of target, case, cases, tag and probes>-<stage>`, `cancel-in-progress: true` |
| `upstream-apply-changelog` | handoff issues | concurrency: `upstream-apply-changelog`, `queue: max` |
| `on-tidy-code` | tidy branches and PRs | concurrency: `on-tidy-code`, `cancel-in-progress: false` |
| `on-scan-architecture` | files issues | concurrency: `on-scan-architecture`, `cancel-in-progress: false` |
| `maintenance-file-dead-links` | one rollup issue | concurrency: `maintenance-file-dead-links`, `cancel-in-progress: false` |
| `maintenance-bump-pinned-versions` | `version-bump/*` branches and PRs, auto-merge | concurrency: workflow name, `cancel-in-progress: false` |
| `maintenance-delete-stale-branches` | deletes branches | concurrency: `maintenance-delete-stale-branches`, `cancel-in-progress: false` |
| `intake-label-outside-actor-activity` | label, Work status, one comment per outside actor | concurrency: `intake-label-outside-actor-<number>`, `cancel-in-progress: false` |
| `maintenance-monitor-signals` | files issues, escalates PRs | concurrency: `maintenance-monitor-signals`, `cancel-in-progress: false` |
| `maintenance-audit-test-selection` | one selection-gaps rollup issue (`file-selection-gaps` job) | concurrency: `selection-audit-rollup`, `cancel-in-progress: false` |
| `maintenance-check-links-online` (standards-synced), `on-review-signal`, `post-merge-detect-silent-revert`, `pr-test-platforms` | none (read-only or empty token) | not a posting lane |

## Local loop lanes

Local loop lane concurrency and claim partitions (`work-loop`, `attend-queue`, `babysit-loop`, telemetry comment, escalation record/marker): [`posting-lanes-local.md`](posting-lanes-local.md).

No follow-up issue is filed because every uncovered row documents why overlap cannot cause harm.
