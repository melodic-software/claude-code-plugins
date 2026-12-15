---
bump: patch
---

### Fixed

- `/work-items:work-loop`: a candidate whose comment read fails, or returns only some comments, is skipped for the cycle and listed as `objection window unread: #<item>` with the error, instead of read as having no objection window. It still counts as work in view for the no-progress streak, so a read that keeps failing while nothing else moves escalates.
