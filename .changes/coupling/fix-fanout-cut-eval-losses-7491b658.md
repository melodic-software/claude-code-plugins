---
bump: patch
---

### Changed

- `/coupling:reduce` changes existing files with the Edit tool and never with `sed`, a script or a whole-file Write (generated files and `change apply` aside), and a read-only `change` run names the `change apply` command that makes the edits.
