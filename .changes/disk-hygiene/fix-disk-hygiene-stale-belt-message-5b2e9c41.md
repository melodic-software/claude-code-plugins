---
bump: patch
---

### Fixed

- When a guard loaded before a plugin update denies the newly installed engine, the denial now says the engine is another installed version of this plugin and how to load the current guard: run `/reload-plugins`, then `/clear`, and load `/disk-hygiene:clean` again.
