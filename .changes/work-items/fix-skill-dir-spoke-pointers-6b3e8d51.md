---
bump: patch
---

### Fixed

- `/work-items:work` and `/work-items:triage` name their bug-path and CI-mode spokes by their full skill-folder path, so they are read from each skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.
