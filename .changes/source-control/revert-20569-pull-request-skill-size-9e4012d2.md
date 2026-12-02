---
bump: patch
---

### Changed

- `/source-control:pull-request`: each action's full description is back in `SKILL.md`. The split into phase spokes lost `pull-request-create-carries-brief-acceptance-criteria` (0.00 with the plugin and without) in its post-merge eval, so it is reverted until a re-land keeps the acceptance-criteria cue in the hub.
