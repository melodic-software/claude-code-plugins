---
bump: patch
---

### Changed

- `release-publish-plugins.yml` starts from `workflow_run` only when a PR Require Checks run on `release/plugins` completes. It no longer starts on PR Verify runs or on runs on `main`. The verdict re-runs ci-status, so the release queue still follows it.
