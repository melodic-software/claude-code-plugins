---
bump: patch
---

### Changed

- `/testing:write` checks once before reporting done instead of after every cycle, and prints its settings and glossary lines once.
- `/testing:fix-failing` looks for shared state behind a test that fails only sometimes, and never answers with a rerun.
- `/testing:plan` points to `/testing:write` where it repeated it.
