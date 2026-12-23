---
bump: patch
---

### Fixed

- Queue workers of `/source-control:babysit-prs` read the reference files their brief depends on, not all 18.
- `/source-control:pull-request create` shows the commit message and waits itself, since the commit skill has no approval step. An unattended run commits without waiting and reports the message.
