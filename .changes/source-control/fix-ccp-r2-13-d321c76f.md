---
bump: patch
---

### Fixed

- The pathspec commit sequence reads both paths of a staged copy, so with `diff.renames=copies` it still keeps every staged deletion.
- The configuration reference documents `worktree_regenerable_folders`, and the setup, worktree and babysit-prs references name where configured values, the schema URL and the dependency-manager logins come from.
