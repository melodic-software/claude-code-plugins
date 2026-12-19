---
bump: patch
---

### Fixed

- `babysit-prs`: the resolve-thread audit log is written under plugin data (the Claude config directory when none resolves, never `/tmp`) and rotates at 1 MiB, keeping one older generation.
