---
bump: patch
---

### Changed

- The `PostToolBatch` row starts bash only when a `Write`, `Edit` or `MultiEdit` call in the batch names a file this plugin handles, through the shared launcher's new `--skip-unless-batch-writes` flag. A batch of only reads, greps and globs now costs the `node` launcher alone, even when it reads such a file. What the hook rewrites, and when, is unchanged.
