---
bump: patch
---

### Changed

- Wire `lib/report-harness-problem.sh` into `/work-items:attend-queue`, `/work-items:work-loop`, and `reference/unattended-appended-prompt.md` for unified unattended defect reporting and deadline pacing. The lane passes the detail through a quoted heredoc, so the shell never expands it.
