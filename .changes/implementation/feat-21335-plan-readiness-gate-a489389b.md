---
bump: minor
---

### Changed

- `/implementation:implement` and `/implementation:implement-dispatch` run `/planning:plan ready` before starting against a PLAN.md, and stop, naming the failing criterion, when the plan is not ready. The no-plan path for a small change is unchanged.
