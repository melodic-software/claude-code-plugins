# Posting lanes overlap and claim details

Detailed concurrency and dedupe behavior for multi-step rows in [`posting-lanes.md`](posting-lanes.md).

## `pr-require-checks`

Uncovered. Label and body-edit events take per-run concurrency groups (`ci-contract-<pr>-<run_id>`), so runs do not serialize. Each status write sets a fresh status rather than read-modify-write. The comment upsert searches for the newest bot comment with `<!-- check-contract:linkage -->`; two racing runs finding none can each post once, and later runs edit only the newest. The duplicate is advisory (the gate is the status). Label adds/removals are idempotent and re-derived on the next contract event; duplicate sibling re-runs repeat the same contract check.

## Post-merge and release

- **`on-mutation-tests`**: reusable `run-mutation-tests.yml`'s `publish-mutation-report` job appends the survivor report to step summary and upserts one comment when a target pull request or issue resolves. Group `on-mutation-tests` (`cancel-in-progress: false`) serializes every run, and check-then-act edits the existing `<!-- automation-run-mutation-tests -->` `github-actions[bot]` or `melodic-automation-lanes[bot]` comment.
- **`release-publish-plugins`**: concurrency `release-plugins`. `cancel-in-progress` applies on scheduled/dispatched runs (could cancel between head write and PR edit); push runs and runs triggered when PR Require Checks completes on `release/plugins` wait.
