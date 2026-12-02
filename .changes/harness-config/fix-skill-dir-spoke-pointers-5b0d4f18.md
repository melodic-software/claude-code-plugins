---
bump: patch
---

### Fixed

- `/harness-config:audit-automation-gaps` names its implement spoke by its full skill-folder path, so it is read from the skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.
