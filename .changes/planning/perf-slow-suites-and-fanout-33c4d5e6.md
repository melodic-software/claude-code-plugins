---
bump: patch
---

### Changed

- Support optional `SHARED_TEST_WRITE_INTERVAL` in `shared/session_lib/core.py` (defaulting to `WRITE_INTERVAL = 1.0`), scoped exclusively to `tests/align.js` so `ui_*.js` keep the production 1.0s throttle.
- Split `align-b.test.sh` viewports into `align-b.test.sh` (`1024x768`) and `align-d.test.sh` (`1440x900`).
