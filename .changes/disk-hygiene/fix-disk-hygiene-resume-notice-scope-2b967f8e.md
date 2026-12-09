---
bump: patch
---

### Fixed

- The notice a session gets when it resumes after `/disk-hygiene:clean` ran in it now bans only Bash or PowerShell commands, run directly or through a subagent, that delete, recycle, move or overwrite any path inside a directory a disk-hygiene audit scanned in this session (including through a parent directory, glob or wildcard, whether or not the audit list is still visible), plus `hygiene.py` removal (`apply` or `handoff-apply`), until the user types `/disk-hygiene:clean` again. It no longer bans Edit and Write file edits, which the clean skill's guard never covered. The clean safety model states the same scope, and the README and the unsupported-platform handoff point to it.
