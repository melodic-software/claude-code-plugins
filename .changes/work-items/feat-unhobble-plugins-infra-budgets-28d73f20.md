---
bump: patch
---

### Changed

- Wire `lib/report-harness-problem.sh` into two skills: `/work-items:work-loop` records harness problems with it, passing the detail through a quoted heredoc so the shell never expands it, and `/work-items:attend-queue` lists them with its `read` command.
