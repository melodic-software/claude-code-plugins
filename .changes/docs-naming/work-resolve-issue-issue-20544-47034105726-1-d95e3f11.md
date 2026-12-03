---
bump: patch
---

### Fixed

- `/docs-naming:audit-file-names` places the `docs-naming/file-names` worktree a multi-repository run adds under the root the `worktreeroot.path` git key names, in a directory named `<owner>-<name>-docs-naming-file-names` for each repository so the repositories sharing one root never collide. With the key unset, the repository gate failing, or the root inside a working tree, it keeps that repository's own convention, and an existing worktree on that branch is still reused wherever it is.
