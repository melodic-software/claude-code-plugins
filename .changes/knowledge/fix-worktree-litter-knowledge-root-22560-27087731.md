---
bump: patch
---

### Fixed

- **`work-root.mjs` and `video-digest` `resolveWorkRoot()`: stop falling back to the current working directory outside a git repository.** Outside git, both now resolve to `<CLAUDE_PLUGIN_DATA>/work` when `CLAUDE_PLUGIN_DATA` is set and fail closed with an actionable error when neither a git repository nor `CLAUDE_PLUGIN_DATA` is available.
