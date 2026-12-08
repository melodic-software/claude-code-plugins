---
bump: patch
---

### Fixed

- `/codebase-health:audit` no longer asks you to copy a phase checklist into task notes, and the bundled `templates/checklist.md` is gone.
- Phase 1 discovery runs inline for a scope of a few short files and fans out one agent per primary-source file only when the files are more than one context can read in full and still verify every claim.
