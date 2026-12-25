---
bump: patch
---

### Fixed

- `block-dangerous-git` now refuses a guarded git command behind more launchers (`stdbuf`, `setsid`, `flock`, `xargs` and others), in a `bash -c` that a launcher runs, and in the text of `eval`, `trap`, a here-doc or here-string fed to a shell, or a shell alias the same command defines and uses. `bash -euo pipefail -c '…'` is read too. The other git guards step over the same launchers in front of `git`. (#24072)
