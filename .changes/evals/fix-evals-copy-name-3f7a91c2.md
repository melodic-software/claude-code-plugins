---
bump: patch
---

### Fixed

- `run-validity.py` reads the plugin's name from its manifest, so a run of a plugin copied under another directory name, as `reading-results.md` advises for one named `evals`, gets the same skill-fired and no-trigger readings as a run from its own directory.
