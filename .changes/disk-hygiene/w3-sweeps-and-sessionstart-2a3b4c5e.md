---
bump: patch
---

### Changed

- `hooks`: run the `SessionStart` `resume-notice.mjs` hook in the background (`"async": true`) and verify single-line JSON output in `resume-notice.test.mjs` (#20552, #20649).
