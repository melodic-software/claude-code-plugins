---
bump: patch
---

### Fixed

- `/skill-quality:setup check` now resolves the skills root the same way `/skill-quality:check` does (configured root, project `.claude/skills`, then the git toplevel's `.claude/skills`), so setup no longer passes a root the checker cannot use.
