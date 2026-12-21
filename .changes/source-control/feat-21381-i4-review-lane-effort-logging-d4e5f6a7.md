---
bump: minor
---

### Added

- Added optional `--effort <level>` (`low|medium|high|xhigh|max`) passthrough and resolved `model`, `effort`, and `cli_version` recording (verdict files via `lib/worktree-verdicts.sh` and `{"type":"lane"}` run-log summary lines) to `scripts/worktree-review-lane.sh` without changing default behavior when `--effort` is omitted.
