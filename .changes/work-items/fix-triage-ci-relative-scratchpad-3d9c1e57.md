---
bump: patch
---

### Fixed

- `/work-items:triage --ci` reads a scratchpad path given relative, such as `.lane/scratch`, from the working directory, never joined to another checkout path.
