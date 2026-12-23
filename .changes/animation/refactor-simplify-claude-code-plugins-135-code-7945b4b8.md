---
bump: patch
---

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.
