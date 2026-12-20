---
bump: patch
---

### Changed

- `hooks`: run the `SessionStart` `install-python-deps.sh` hook in the background (`"async": true`) and verify single-line JSON output in `install-python-deps.test.sh` (#20552, #20649).
