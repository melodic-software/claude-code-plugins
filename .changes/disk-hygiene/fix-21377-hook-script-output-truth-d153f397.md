---
bump: patch
---

### Fixed

- In audit-only mode, the `/disk-hygiene:clean` belt's Bash denial says the belt holds whether or not a clean run is open for as long as execution stays disabled, and names non-Bash read-only tools for inspection.
- `/disk-hygiene:clean` apply no longer aborts when the git or open-handle probe raises on a later candidate. That candidate is skipped as `vcs-state-unverified` or `handle-state-unverified`, nothing it could not verify is removed, and the report still lists the paths already removed.
