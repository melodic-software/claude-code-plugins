---
bump: patch
---

### Changed

- `/pixel-art:sprite` and `/pixel-art:scene` open the gallery page through the shared `lib/open-file.mjs` helper and report the path it prints, instead of only handing back a `wslpath -w` path under WSL. Unattended runs only report the path.
