---
bump: patch
---

### Fixed

- Scope `acquire-throttle.js` lock directories to `XDG_RUNTIME_DIR`, `CLAUDE_PLUGIN_DATA`, or a per-user `0o700` temp directory, and synced shared `html-escape.mjs` and `prerequisites.mjs`.
