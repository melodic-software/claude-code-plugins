---
bump: minor
---

### Changed

- The `pr-unblock` lane now runs each activity in its own workflow, `pr-unblock-<activity>.yml`, with its own lane id, and `pr-unblock.yml` is retiring. Check-run names, switches and removal are in [the pr-unblock activity workflows](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/pr-pipeline/README.md#the-pr-unblock-activity-workflows); a manual round is `gh workflow run pr-unblock-<activity>.yml -R melodic-software/claude-code-plugins -f pr-number=<n>`.
