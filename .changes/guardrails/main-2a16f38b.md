---
bump: patch
---

### Fixed

- The pre-commit and pre-push content scans report every finding on a line, so a line holding both a secret and a machine-specific path (or two secret patterns) names both instead of only one; a finding reached through two passes is still reported once.
