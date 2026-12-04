---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-path.sh`, `hook-git.sh`, and `hook-file-path.sh` shared modules in `hooks/javascript-format.sh` (#20855). No runtime behavior change.
