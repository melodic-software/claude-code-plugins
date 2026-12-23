---
bump: patch
---

### Changed

- `/testing:write` runs its checklist once, before reporting done, instead of after every cycle.
- `/testing:fix-failing` looks for shared state behind a test that fails only sometimes, and never answers with a rerun.
