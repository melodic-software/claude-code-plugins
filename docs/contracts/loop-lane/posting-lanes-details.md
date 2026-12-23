# Posting lanes overlap and claim details

Detailed concurrency and dedupe behavior for multi-step rows in [`posting-lanes.md`](posting-lanes.md).

## `pr-require-checks`

Uncovered. The only write cancels merge-group runs whose head has left the queue, so an overlapping run can only cancel a run that is already superseded.

## Post-merge and release

- **`on-mutation-tests`**: reusable `run-mutation-tests.yml`'s `publish-mutation-report` job appends the survivor report to step summary and upserts one comment when a target pull request or issue resolves. Group `on-mutation-tests` (`cancel-in-progress: false`) serializes every run, and check-then-act edits the existing `<!-- automation-run-mutation-tests -->` `github-actions[bot]` or `melodic-automation-lanes[bot]` comment.
- **`release-publish-plugins`**: concurrency `release-plugins`. `cancel-in-progress` applies on scheduled/dispatched runs (could cancel between head write and PR edit); push runs and runs triggered when PR Require Checks completes on `release/plugins` wait.
