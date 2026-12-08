---
bump: patch
---

### Fixed

- `/codebase-health:audit` Phase 0 now reads each audited repository's `CLAUDE.md` and `AGENTS.md` along with its `.claude/rules/` files, so a cross-repository run no longer misses those conventions.
