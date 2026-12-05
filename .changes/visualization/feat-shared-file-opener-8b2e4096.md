---
bump: patch
---

### Fixed

- `/visualization:visualize` opens a rich page through the shared `lib/open-file.mjs` helper, so the page also opens under WSL, and the path is still reported when no opener exists. Unattended runs only report the path.
