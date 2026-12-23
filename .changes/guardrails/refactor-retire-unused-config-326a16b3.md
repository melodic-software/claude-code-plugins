---
bump: major
---

### Changed

- **Breaking:** `block_cd_prefix_enabled` is now off by default. The guard rejected the form of a command, not its effect. To keep it, set `block_cd_prefix_enabled` to `true` in the plugin options. No other guard changed.
