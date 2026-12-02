---
bump: patch
---

### Fixed

- `/session-flow:handoff` names its full-path checklist by its full skill-folder path, so it is read from the skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.
