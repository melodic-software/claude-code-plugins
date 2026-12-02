---
bump: patch
---

### Changed

- `worktree-root-resolve.sh` resolves each config file's path once per run, in one `realpath` call, and reads root keys from the config listing it already makes, so listing worktree roots starts a fixed number of processes however long the global git config is.
