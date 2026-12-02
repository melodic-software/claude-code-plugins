---
bump: patch
---

### Fixed

- `/prototype:explore-directions` names its medium, levels, real-stack and feedback spokes by their full skill-folder path, so they are read from the skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.
