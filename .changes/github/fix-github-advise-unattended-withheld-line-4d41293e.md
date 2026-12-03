---
bump: patch
---

### Fixed

- `/github:advise --unattended` asks nothing: it states each open decision as a decision point (the options and the evidence that would settle it) rather than a question, reports a missing topic rather than asking for one, and still finishes when a doc fetch or `gh` read is blocked.
