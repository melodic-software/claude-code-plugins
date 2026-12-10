---
bump: patch
---

### Fixed

- The `audit-permission-grants` detector lists files with `git ls-files` in a git working tree, so a gitignored nested clone stays skipped when the tree also holds an embedded repository or submodule. Before, that layout stopped `git check-ignore` and the clone's grants were reported. Outside git it walks the tree with `find`, pruning only `.git`.
