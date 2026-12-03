---
bump: major
---

### Removed

- `pr-unblock.yml` is gone from this repository: each activity runs only in its own `pr-unblock-<activity>.yml`, and this repository's `pr-unblock` grant row and `lanes.pr-unblock` slots are removed. `lanes.pr-unblock` keeps only its stage, and lane-rules.json its row, for the sandbox repository's `pr-unblock` lane, as for the other sandbox-only lanes. Readers count only the `pr-unblock-<activity> / <leaf>` check runs, no longer the old `pr-unblock / <leaf>` name. The reusables' `lane` input is required, and the lane gate reads only the lane's own block, so turning the family off takes all six blocks or the global switches ([the pr-unblock activity workflows](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/pr-pipeline/README.md#the-pr-unblock-activity-workflows)).
