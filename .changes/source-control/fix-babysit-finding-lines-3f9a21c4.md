---
bump: patch
---

### Fixed

- The babysit readiness gate now counts one finding per line that carries a severity marker, not one per marker. It also skips negated and zero-tally mentions, so `No CRITICAL or IMPORTANT issues found; 1 SUGGESTION` counts as one finding, not three. The Python counter and the bash fallback count the same way. The gate's help and `review-discipline.md` say what to do when a summary line is still counted: add a classification row for it.
- `babysit-prs` `loop.md` no longer caps CI fixes at three per pass. It now matches `orchestration.md` and `SKILL.md`: fixes for blocking CI failures are uncapped and only reruns are capped. It also notes that the escalation guard in `monitor.md` §3.2 applies to the interactive single-PR flow only.
