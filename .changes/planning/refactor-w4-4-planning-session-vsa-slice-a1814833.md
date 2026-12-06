---
bump: patch
---

### Changed

- Split `plugins/planning/shared/session.py` into vertical-slice modules under `plugins/planning/shared/session_lib/` behind a compatibility facade, and updated `session_bridge.py`'s `plugin_build()` to hash Python subpackage modules so stale-build restarts detect changes inside `session_lib/`.
