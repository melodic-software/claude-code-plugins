---
bump: patch
---

### Fixed

- The check on a fix to a Dependabot pull request's requirements file now also compares what the fix removes: it refuses a fix that drops a requirement (`requirements-package-removed`) or leaves one without the hashes it had (`requirements-hash-removed`).
