---
bump: patch
---

### Changed

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The shared `claude_projects.py` states each project-folder outcome once. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.
