---
bump: patch
---

### Changed

- `/desktop-notification:setup check` no longer reads five hook scripts before it probes. Its probes answer every row, and it opens a script when a row needs explaining. This departs from the rule in `docs/plugin-philosophy.md` that `check` reads the artifact first; the owner approved it on 2026-12-22.
