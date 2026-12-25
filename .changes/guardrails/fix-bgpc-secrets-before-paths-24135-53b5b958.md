---
bump: patch
---

### Fixed

- Deferred loading `hardcoded-path-patterns.sh` in `block-github-post-content.sh` until the path check runs after secret scanning, so a missing or empty path-pattern library cannot bypass secret, triage, or blocked-term checks while still reporting `rc=70` for clean posts.
