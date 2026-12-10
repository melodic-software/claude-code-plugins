---
bump: patch
---

### Fixed

- `/instruction-placement:check` reports now say that a zero-match, bad-bracket or over-budget glob fails silently in Claude Code (no warning, the rule never fires), and that a missing index differs from a drifted index, which does fail the gate.
