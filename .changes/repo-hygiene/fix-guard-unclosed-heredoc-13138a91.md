---
bump: patch
---

### Fixed

- The shared Bash command reader refuses a here-doc with no closing delimiter line on every shfmt version, so the clean skill's destructive-command check no longer accepts such a command on shfmt v3.15.0.
