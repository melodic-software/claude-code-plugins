---
bump: patch
---

### Fixed

- `/visualization:visualize` names its canvas, diagram-target and rich-page spokes by their full skill-folder path, so they are read from the skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.
