---
bump: patch
---

### Changed

- The shared `claude_projects.py` states each project-folder outcome once. Behavior is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.
