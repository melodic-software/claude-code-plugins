---
bump: patch
---

### Changed

- `hooks`: run the `SessionStart` `observer-catchup.sh` hook in the background (`"async": true`) and verify single-line or empty stdout in `observer-catchup.test.sh` (#20552, #20649).
