---
bump: patch
---

### Fixed

- `/work-items:work-loop`: the objection window rung covers a candidate whose comments could not all be read. The cycle skips it and lists it as `objection window unread: #<item>` with the error. It still counts as work in view for the no-progress streak, so a read that keeps failing while nothing else moves escalates.
