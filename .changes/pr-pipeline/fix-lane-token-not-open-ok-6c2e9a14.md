---
bump: patch
---

### Fixed

- pr-merge's `enable-auto-merge` job no longer fails red when its pull request merges or closes while the run waits in the concurrency queue. `request-lane-token` takes a new `pr-not-open-ok` input: a 403 `pr-not-eligible` whose detail is exactly `pull request <pr-number> is not open` ends green with a `lane-token-pr-closed` notice, no token and `skip-reason` `pr-not-open`. The broker still refuses the token; any other `pr-not-eligible` detail, another PR's number, or no `pr-number` still fails red.
