---
bump: patch
---

### Changed

- `hooks`: run the `SessionStart` `install-python-deps.sh` hook in the background (`"async": true`) so package installation does not block session startup, and add an async single-line JSON output test (#20552, #20649).
