---
bump: patch
---

### Fixed

- `/playbooks:repo-sweep` opens its plan page through the shared `lib/open-file.mjs` helper instead of looking for `wslview`, `xdg-open` or `open`, so the page opens under WSL where those are absent. Unattended runs only report the path.
