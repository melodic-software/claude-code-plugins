---
bump: patch
---

### Fixed

- `route` runs `delegate` calls in the background and waits for the exit notification instead of a foreground call that can time out first.
