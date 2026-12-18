---
bump: patch
---

### Changed

- **`plugins`: `cache-content-check.sh` uses a disposable per-marketplace stat cache to skip re-hashing unchanged files on repeat runs** ([#20468](https://github.com/melodic-software/claude-code-plugins/issues/20468)). Regular files whose `(size, mtime, ctime, inode, mode)` match a prior verified run and whose `mtime` and `ctime` are strictly older than that scan's start second (racy-git protection) reuse their verified blob hash instead of entering the `git hash-object --stdin-paths` batch. Every file is re-hashed on the first run per install `(installPath, version, gitCommitSha, source_dir)` and after each catalog refresh (`known_marketplaces.json` `lastUpdated` or clone HEAD change). Plugin cache directories remain strictly read-only (`CACHE_CONTENT_STAT_CACHE_DIR=off` disables caching).
