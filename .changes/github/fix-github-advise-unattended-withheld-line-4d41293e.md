---
bump: patch
---

### Fixed

- `/github:advise --unattended` asks nothing: it states each open decision as a decision point (the options and the evidence that would settle it) rather than a question, reports a missing, ambiguous or every-area topic rather than asking about it, runs `--apply` as `propose` with an unresolved target reported as a decision point, makes no browser-automation offer, states proactive suggestions rather than offering them, and still finishes when a doc fetch or `gh` read is blocked.
