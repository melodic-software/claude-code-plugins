---
bump: patch
---

### Fixed

- The merge readiness check never hands `gh` a repository name it could read as a file, and sends nothing to a host `gh` is not signed in to.
