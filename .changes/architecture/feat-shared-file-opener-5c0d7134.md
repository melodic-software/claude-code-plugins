---
bump: patch
---

### Fixed

- `/architecture:improve` opens the deepening report through the shared `lib/open-file.mjs` helper, so the report also opens under WSL, and the path is still reported when no opener exists. Unattended runs only report the path.
