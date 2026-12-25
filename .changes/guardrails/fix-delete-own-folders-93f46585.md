---
bump: patch
---

### Fixed

- `block-root-delete-target` allows a delete of unchanged or ignored paths in another worktree of the repository, and in a repository below a folder that `permissions.additionalDirectories` names in the user's settings, beside other commands.
- `block-root-delete-target` allows a delete strictly below the user's cache folders and `/dev/shm`.
- `block-root-delete-target` judges `find … -name <name>` with a delete by what the name can select, not by the start folder.
