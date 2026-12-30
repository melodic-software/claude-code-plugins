# Posting lanes overlap and claim details

Detailed concurrency and dedupe behavior for multi-step rows in [`posting-lanes.md`](posting-lanes.md).

## `pr-require-checks`

Uncovered. The only write cancels merge-group runs whose head has left the queue, so an overlapping run can only cancel a run that is already superseded.

## Post-merge and release

- **`release-publish-plugins`**: concurrency `release-plugins`. `cancel-in-progress` applies on scheduled/dispatched runs (could cancel between head write and PR edit); push runs wait.
