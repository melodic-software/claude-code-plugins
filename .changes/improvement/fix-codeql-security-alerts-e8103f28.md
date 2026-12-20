---
bump: patch
---

### Fixed

- Fix the ISO timestamp character class in `hotspots.mjs` (`[\d:.+Z-]+`) so `-` is matched literally rather than as an ASCII range.
