---
bump: patch
---

### Changed

- `/code-tidying:audit-dead-code` deletes dead code when you ask it to. It removes only what it judged `dead`, keeps and names what is `uncertain`, leaves the change uncommitted, and says that it cannot see callers outside the repository. A plain audit still changes nothing.
