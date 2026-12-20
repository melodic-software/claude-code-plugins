---
bump: patch
---

### Changed

- `hooks`: run the `SessionStart` `peer-list.mjs` hook in the background (`"async": true`) and verify single-line JSON output in `peer-list.test.mjs` (#20552, #20649).
