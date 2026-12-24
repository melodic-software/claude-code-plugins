---
bump: patch
---

### Fixed

- A merge gate note about a setting in `docs/conventions/pr-pipeline.yaml` that is not a number (for example `merge.rung`, `merge.lane-prs`, `merge.diff-check.floor-paths` or `models.issue-status`) now names the file, the fix, and what is not a fix. Before, it said only what was wrong. The notes about the retired `merge.diff-check.c2-contradictions` and about `babysit_loop_merge` in `docs/conventions/source-control.yaml` do the same.
- `merge.diff-check.max-changed-lines` and `merge.diff-check.max-changed-files` now leave a note when the value is 0 or above 1000000000. The value itself still counts as before.
