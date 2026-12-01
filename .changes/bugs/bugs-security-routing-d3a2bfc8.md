---
bump: minor
---

### Changed

- `/bugs:scan` now recommends `/claude-security:claude-security` (if enabled) for a verified security-relevant finding in resting code, and keeps `/review:security-review` (if enabled) for a finding inside an open pull request's changes. It still files the finding and never starts either one. A `## Boundary` section and `reference/native-surfaces.md` hold the decision and its live pointers.
