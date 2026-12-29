# Block merges until the AI review of the head commit passes

This repository gates ready pull requests and merge-queue entries on a passing shared AI review of the head commit so routine changes merge unattended while risky ones stop for a human. The gate runs inside `CI Status` rather than as a standalone required check, complementing [github-iac ADR 0023](https://github.com/melodic-software/github-iac/blob/main/docs/adr/0023-require-only-ci-status-and-pr-check-contract-never-an-ai-review.md), because [GitHub treats a skipped required job as passing](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks) and would open the gate whenever review never started.

## Considered options

- **Advisory reviews earning blocking status over time**: the earlier stance, dropped once reviews became the unattended-merge gate.
- **Self-reported proofs in the pull request body**: trialed for five days; proofs were forgeable and missed pull requests opened outside the operator's session.
- **One review per pull request instead of per push**: left 14 of 40 merged pull requests unreviewed because GitHub skips `pull_request` workflows on conflicting branches.
- **Exempt bots by login alone**: an upstream default change silently exempted two unapproved bots.

## Consequences

- A model outage, expired credential, or lane-wide kill switch blocks merges until review passes or an organization owner bypasses the rule.
- The organization's master switch `WORKFLOWS_DISABLED` is different: while it is `true`, `CI Status` is skipped like every automatic job, and GitHub counts it as passed. Pull requests then merge without tests or review, as in every other repository; `PR Check Contract` still runs and blocks a merge, also in the merge queue, on `do-not-merge` and `needs-human`. The labels `pr-verify-failed` and `security: outside-actor` do not stop a queued pull request while the switch is on.
- Bot exemptions (releases, standards syncs, low-risk Dependabot updates) require verified account, branch, signed-commit, and path criteria rather than login alone; shared degradation and skip rules live in `ci-workflows`.
