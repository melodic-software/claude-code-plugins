---
bump: patch
---

### Changed

- The merge gate reads only the pipeline file, not the team config, when it looks up when unattended merging was enabled, so that lookup runs fewer git commands.
