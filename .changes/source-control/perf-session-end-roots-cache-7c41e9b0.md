---
bump: patch
---

### Changed

- The `session-end-release-claims` hook caches its resolved worktree roots in the plugin data directory, so an exit whose git config has not changed starts no `git` or `realpath` process to find them. The cache is ignored when any config file it read (or an include it named that did not exist yet) changes, when `HOME`, `GIT_CONFIG_GLOBAL`, `XDG_CONFIG_HOME` or the working directory differs, and after an hour. On Windows Git Bash a no-claim exit measured p50 798 ms with the cache against 1,821 ms without it (20 interleaved pairs).
