---
bump: patch
---

### Fixed

- A command over 16,384 characters is still refused, and every guard that refuses it for its length now gives the same reason: use the Write tool for file content, or split the command. `block-windows-drive-tmp` and `block-exported-msys-pathconv` named an unrelated reason before, and `block-root-delete-target` advised running a script that the guards do not read (#23778).
