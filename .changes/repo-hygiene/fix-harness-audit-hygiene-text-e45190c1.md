---
bump: patch
---

### Fixed

- `/repo-hygiene:setup` runs the prerequisites checker, so it now reports missing `node` and `shfmt`, which the destructive-command guard needs. It no longer reads the whole clean skill first.
