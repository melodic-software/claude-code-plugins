---
bump: patch
---

### Fixed

- Hardening of the check on a fix to a Dependabot pull request's requirements file: it refuses a fix that removes a named requirement line, including one a re-lock no longer needs (`requirements-package-removed`), that leaves a requirement without the hashes it had (`requirements-hash-removed`), or that changes the file's format (`requirements-format`).
