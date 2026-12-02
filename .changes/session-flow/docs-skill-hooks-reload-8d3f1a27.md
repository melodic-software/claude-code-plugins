---
bump: patch
---

### Fixed

- `/session-flow:handoff` never tells the user to quit and relaunch Claude Code after a plugin update: a skill loaded before `/reload-plugins` keeps its hooks only until `/clear`, so the existing restore step already loads the new version.
