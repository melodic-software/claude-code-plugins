# Posting lanes overlap and claim details

Detailed concurrency and dedupe behavior for multi-step rows in [`posting-lanes.md`](posting-lanes.md).

## `pr-require-checks`

Uncovered. Label and body-edit events take per-run concurrency groups (`ci-contract-<pr>-<run_id>`), so runs do not serialize. Each status write sets a fresh status rather than read-modify-write. The comment upsert searches for the newest bot comment with `<!-- check-contract:linkage -->`; two racing runs finding none can each post once, and later runs edit only the newest. The duplicate is advisory (the gate is the status). Label adds/removals are idempotent and re-derived on the next contract event; duplicate sibling re-runs repeat the same contract check.

## Post-merge and release

- **`post-merge-test-mutation`**: model-free `report` job posts one comment only when mutants survive or lack coverage (other outcomes go to step summary; refusals/all-not-run emit `::warning::`). Group `post-merge-test-mutation-<head sha>` (`cancel-in-progress: false`) serializes per head, and check-then-act edits the existing `<!-- post-merge-test-mutation -->` `github-actions[bot]` comment.
- **`release-publish-plugins`**: concurrency `release-plugins`. `cancel-in-progress` applies on scheduled/dispatched runs (could cancel between head write and PR edit); push runs and runs triggered when PR Require Checks completes on `release/plugins` wait.
