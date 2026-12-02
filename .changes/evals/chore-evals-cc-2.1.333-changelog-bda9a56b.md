---
bump: patch
---

### Changed

- `plugin-eval`'s headless stay-attached source row is re-verified on 2026-12-02: Claude Code 2.1.333 changed SDK sessions to end background work once the host is gone, which fired the row's recheck trigger, and the headless docs still describe the same `-p` wait (#20293).
