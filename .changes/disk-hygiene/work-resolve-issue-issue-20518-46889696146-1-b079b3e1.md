---
bump: patch
---

### Fixed

- `/disk-hygiene:clean`'s `UserPromptExpansion` hook matcher is now `^disk-hygiene:clean$`, so a longer command name ending in `disk-hygiene:clean` no longer runs the engine-context hook.
