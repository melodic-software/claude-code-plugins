---
bump: major
---

### Removed

- **Breaking:** `lanes[].profile` is no longer read. The `plugin-profiles` plugin is retired, so a lane
  starts with the plugins your Claude Code settings switch on, and the launcher warns about a leftover
  key. Remove the key from the lanes config. To switch plugins on or off for one lane, set
  `enabledPlugins` in the lane's `settings`.
- `/harness-ops:prerequisites` no longer reads `SESSION_SETTINGS_FILE`, which only
  `plugin-profiles` set.
